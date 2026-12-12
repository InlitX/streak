package com.streak.app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.SweepGradient
import android.graphics.Typeface
import android.text.TextPaint
import android.text.TextUtils
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.dp
import androidx.core.graphics.ColorUtils
import androidx.core.graphics.PathParser
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.layout.height
import androidx.glance.layout.width
import kotlin.math.cos
import kotlin.math.sin

enum class DayKind { DONE, MISSED, TODAY, REST }

enum class ButtonKind { DONE, TODO, AMOUNT, RELAPSE }

enum class WeekMark { DONE, PART, MISSED, RELAPSE, TODAY, EMPTY, OFF }

object WidgetDraw {

    private const val FONT = "flutter_assets/fonts/GoogleSansFlex.ttf"
    private val GREEN_A = 0xFF6EE78C.toInt()
    private val GREEN_B = 0xFF24B25C.toInt()
    private val faces = HashMap<Int, Typeface>()
    private val cache = LinkedHashMap<String, Bitmap>()

    private fun face(context: Context, weight: Int): Typeface = synchronized(faces) {
        faces.getOrPut(weight) {
            try {
                Typeface.Builder(context.assets, FONT)
                    .setFontVariationSettings("'wght' $weight, 'ROND' 100, 'opsz' 14")
                    .build() ?: Typeface.DEFAULT_BOLD
            } catch (e: Exception) {
                Typeface.DEFAULT_BOLD
            }
        }
    }

    fun density(context: Context): Float = context.resources.displayMetrics.density

    fun textScale(context: Context): Float = context.resources.configuration.fontScale.coerceIn(1f, 1.3f)

    private fun scale(context: Context): Float = density(context) * textScale(context)

    private fun remember(key: String, make: () -> Bitmap): Bitmap {
        synchronized(cache) { cache[key]?.let { return it } }
        val bitmap = make()
        synchronized(cache) {
            if (cache.size > 160) cache.remove(cache.keys.first())
            cache[key] = bitmap
        }
        return bitmap
    }

    private fun paint(context: Context, sizeSp: Float, color: Int, weight: Int) =
        TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = face(context, weight)
            textSize = sizeSp * scale(context)
            this.color = color
        }

    fun fit(context: Context, value: String, maxSp: Float, minSp: Float, weight: Int, maxWidthDp: Float): Float {
        val width = paint(context, maxSp, 0, weight).measureText(value)
        val room = maxWidthDp * density(context) * 0.95f
        return if (width <= room) maxSp else (maxSp * room / width).coerceAtLeast(minSp)
    }

    fun text(
        context: Context,
        value: String,
        sizeSp: Float,
        color: Color,
        weight: Int,
        maxWidthDp: Float = 10_000f,
        strike: Boolean = false,
        liftDp: Float = 0f,
    ): Bitmap {
        val argb = color.toArgb()
        val key = "t:$value:$sizeSp:$argb:$weight:${maxWidthDp.toInt()}:$strike:$liftDp:${scale(context)}"
        return remember(key) {
            val paint = paint(context, sizeSp, argb, weight)
            val shown = TextUtils.ellipsize(
                value, paint, maxWidthDp * density(context), TextUtils.TruncateAt.END,
            ).toString()
            val metrics = paint.fontMetrics
            val width = paint.measureText(shown).coerceAtLeast(1f)
            val height = metrics.descent - metrics.ascent + liftDp * density(context)
            val bitmap = Bitmap.createBitmap(
                (width + 2).toInt(), height.toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888,
            )
            val canvas = Canvas(bitmap)
            canvas.drawText(shown, 1f, -metrics.ascent, paint)
            if (strike) {
                val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = argb
                    strokeWidth = density(context) * 1.3f
                }
                val y = -metrics.ascent - paint.textSize * 0.32f
                canvas.drawLine(1f, y, width + 1, y, line)
            }
            bitmap
        }
    }

    fun descentDp(context: Context, sizeSp: Float, weight: Int): Float =
        paint(context, sizeSp, 0, weight).fontMetrics.descent / density(context)

    fun haloText(
        context: Context,
        value: String,
        maxSp: Float,
        color: Color,
        halo: Color,
        weight: Int,
        maxWidthDp: Float,
    ): Bitmap {
        val sizeSp = fit(context, value, maxSp, maxSp * 0.7f, weight, maxWidthDp)
        val argb = color.toArgb()
        val key = "h:$value:$sizeSp:$argb:${halo.toArgb()}:$weight:${maxWidthDp.toInt()}:${scale(context)}"
        return remember(key) {
            val paint = paint(context, sizeSp, argb, weight)
            val shown = TextUtils.ellipsize(
                value, paint, maxWidthDp * density(context), TextUtils.TruncateAt.END,
            ).toString()
            val blur = paint.textSize * 0.3f
            val metrics = paint.fontMetrics
            val width = paint.measureText(shown).coerceAtLeast(1f)
            val height = metrics.descent - metrics.ascent + blur
            val bitmap = Bitmap.createBitmap(
                (width + 1 + blur).toInt(), height.toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888,
            )
            val canvas = Canvas(bitmap)
            val y = blur / 2 - metrics.ascent
            paint.setShadowLayer(blur, 0f, 0f, halo.copy(alpha = 0.9f).toArgb())
            canvas.drawText(shown, 1f, y, paint)
            canvas.drawText(shown, 1f, y, paint)
            paint.clearShadowLayer()
            canvas.drawText(shown, 1f, y, paint)
            bitmap
        }
    }

    fun ring(
        context: Context,
        progress: Float,
        sizeDp: Float,
        strokeDp: Float,
        ink: Color,
        label: String? = null,
        labelSp: Float = 12f,
    ): Bitmap {
        val p = progress.coerceIn(0f, 1f)
        val key = "r:${(p * 100).toInt()}:$sizeDp:$strokeDp:${ink.toArgb()}:$label:$labelSp:${scale(context)}"
        return remember(key) {
            val d = density(context)
            val px = (sizeDp * d).toInt().coerceAtLeast(1)
            val stroke = strokeDp * d
            val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val inset = stroke / 2 + d
            val rect = RectF(inset, inset, px - inset, px - inset)
            val arc = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = stroke
                strokeCap = Paint.Cap.ROUND
                color = ink.copy(alpha = 0.16f).toArgb()
            }
            canvas.drawArc(rect, 0f, 360f, false, arc)
            if (p > 0f) {
                val center = px / 2f
                val sweep = SweepGradient(center, center, intArrayOf(GREEN_A, GREEN_B), floatArrayOf(0f, p))
                sweep.setLocalMatrix(Matrix().apply { setRotate(-92f, center, center) })
                arc.shader = sweep
                arc.color = GREEN_A
                canvas.drawArc(rect, -90f, 360f * p, false, arc)
                val angle = Math.toRadians((-90f + 360f * p).toDouble())
                val radius = (px - inset * 2) / 2f
                val dot = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xE6FFFFFF.toInt() }
                canvas.drawCircle(
                    center + radius * cos(angle).toFloat(),
                    center + radius * sin(angle).toFloat(),
                    stroke * 0.22f,
                    dot,
                )
            }
            if (label != null) {
                val text = paint(context, labelSp, ink.toArgb(), 800).apply { textAlign = Paint.Align.CENTER }
                val metrics = text.fontMetrics
                canvas.drawText(label, px / 2f, px / 2f - (metrics.ascent + metrics.descent) / 2f, text)
            }
            bitmap
        }
    }

    fun chip(
        context: Context,
        widthDp: Float,
        heightDp: Float,
        kind: DayKind,
        label: String,
        ink: Color,
        progress: Float,
    ): Bitmap {
        val key = "c:$widthDp:$heightDp:$kind:$label:${ink.toArgb()}:${(progress * 100).toInt()}:${scale(context)}"
        return remember(key) {
            val d = density(context)
            val w = (widthDp * d).toInt().coerceAtLeast(1)
            val h = (heightDp * d).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val today = kind == DayKind.TODAY
            val on = if (ColorUtils.calculateLuminance(ink.toArgb()) > 0.5) Color(0xFF14141A) else Color.White
            val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = ink.copy(alpha = if (today) 0.95f else 0.07f).toArgb()
            }
            canvas.drawRoundRect(RectF(0f, 0f, w.toFloat(), h.toFloat()), 16 * d, 16 * d, fill)
            val cx = w / 2f
            val cy = h * 0.4f
            val mark = 20 * d
            when (kind) {
                DayKind.DONE -> {
                    val g = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        shader = LinearGradient(0f, cy - mark / 2, 0f, cy + mark / 2, GREEN_A, GREEN_B, Shader.TileMode.CLAMP)
                    }
                    canvas.drawCircle(cx, cy, mark / 2, g)
                    glyph(context, canvas, R.drawable.ic_widget_check, cx, cy, mark * 0.62f, android.graphics.Color.WHITE)
                }
                DayKind.MISSED -> {
                    canvas.drawCircle(cx, cy, mark / 2, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0x38FF5448 })
                    centered(canvas, paint(context, 13f, 0xFFFF5448.toInt(), 900), "!", cx, cy)
                }
                DayKind.TODAY -> {
                    val ring = ring(context, progress, 20f, 2.8f, on)
                    canvas.drawBitmap(ring, cx - ring.width / 2f, cy - ring.height / 2f, null)
                }
                DayKind.REST -> centered(canvas, paint(context, 10.5f, ink.copy(alpha = 0.32f).toArgb(), 800), "zz", cx, cy)
            }
            val labelColor = if (today) on else ink.copy(alpha = 0.62f)
            centered(canvas, paint(context, 10.5f, labelColor.toArgb(), if (today) 800 else 650), label, cx, h * 0.8f)
            bitmap
        }
    }

    fun chipFits(context: Context, widthDp: Float, label: String): Boolean =
        paint(context, 10.5f, 0, 800).measureText(label) <= (widthDp - 8f) * density(context)

    private val flameFill: Path by lazy { PathParser.createPathFromPathData(FLAME_FILL) }
    private val flameRing: Path by lazy { PathParser.createPathFromPathData(FLAME_RING) }

    private fun flame(size: Float, ring: Boolean): Path {
        val out = Path()
        val m = Matrix()
        m.setScale(size / 24f, size / 24f)
        (if (ring) flameRing else flameFill).transform(m, out)
        return out
    }

    private fun flameCore(canvas: Canvas, size: Float) {
        val out = Path()
        val m = Matrix()
        m.setScale(0.5f, 0.5f, 12f, 21.2f)
        m.postScale(size / 24f, size / 24f)
        flameFill.transform(m, out)
        canvas.drawPath(out, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                0f, size * 22f / 24f, 0f, size * 2f / 24f,
                0xFFFFF6D6.toInt(), 0xFFFFD66B.toInt(),
                Shader.TileMode.CLAMP,
            )
        })
    }

    fun button(
        context: Context,
        sizeDp: Float,
        color: Color,
        kind: ButtonKind,
        fill: Float,
        ink: Color,
        round: Boolean,
        tick: Boolean = true,
        fire: Boolean = false,
    ): Bitmap {
        val key = "b:$sizeDp:${color.toArgb()}:$kind:${(fill * 100).toInt()}:${ink.toArgb()}:$round:$tick:$fire"
        return remember(key) {
            val d = density(context)
            val px = (sizeDp * d).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val r = if (round) px / 2f else px * 0.34f
            val rect = RectF(0f, 0f, px.toFloat(), px.toFloat())
            val argb = color.toArgb()
            val gradient = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = LinearGradient(
                    0f, 0f, 0f, px.toFloat(),
                    ColorUtils.blendARGB(argb, android.graphics.Color.WHITE, 0.18f),
                    ColorUtils.blendARGB(argb, android.graphics.Color.BLACK, 0.06f),
                    Shader.TileMode.CLAMP,
                )
            }
            val c = px / 2f
            fun shape(paint: Paint) = when {
                fire -> canvas.drawPath(flame(px.toFloat(), false), paint)
                else -> canvas.drawRoundRect(rect, r, r, paint)
            }
            when (kind) {
                ButtonKind.DONE -> {
                    shape(gradient)
                    if (fire) {
                        flameCore(canvas, px.toFloat())
                    } else if (tick) {
                        glyph(context, canvas, R.drawable.ic_widget_check, c, c, px * 0.56f, CardBitmaps.inkOn(argb))
                    }
                }
                ButtonKind.AMOUNT -> {
                    shape(Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color.copy(alpha = 0.2f).toArgb() })
                    canvas.save()
                    canvas.clipRect(0f, px * (1f - fill.coerceIn(0f, 1f)), px.toFloat(), px.toFloat())
                    shape(gradient)
                    canvas.restore()
                    centered(canvas, paint(context, sizeDp * 0.6f, if (fill >= 0.5f) CardBitmaps.inkOn(argb) else android.graphics.Color.WHITE, 700), "+", c, c)
                }
                ButtonKind.TODO -> if (fire) {
                    canvas.drawPath(flame(px.toFloat(), true), Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        this.color = color.copy(alpha = 0.75f).toArgb()
                    })
                } else {
                    shape(Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color.copy(alpha = 0.14f).toArgb() })
                    val stroke = 2 * d
                    val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        style = Paint.Style.STROKE
                        strokeWidth = stroke
                        this.color = color.copy(alpha = 0.75f).toArgb()
                    }
                    val inner = RectF(stroke / 2, stroke / 2, px - stroke / 2, px - stroke / 2)
                    canvas.drawRoundRect(inner, r - stroke / 2, r - stroke / 2, ring)
                }
                ButtonKind.RELAPSE -> {
                    shape(Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color.copy(alpha = 0.18f).toArgb() })
                    glyph(context, canvas, R.drawable.ic_widget_cross, c, c, px * 0.56f, ink.toArgb())
                }
            }
            bitmap
        }
    }

    fun play(context: Context, sizeDp: Float, color: Color): Bitmap =
        remember("play:$sizeDp:${color.toArgb()}") {
            val px = (sizeDp * density(context)).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val c = px / 2f
            val soft = color.copy(alpha = 0.1f).toArgb()
            canvas.drawCircle(c, c, c, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = soft })
            glyph(context, canvas, R.drawable.ic_focus_play, c + px * 0.03f, c, px * 0.42f, color.toArgb())
            bitmap
        }

    fun plus(context: Context, sizeDp: Float, color: Color): Bitmap =
        remember("plus:$sizeDp:${color.toArgb()}") {
            val px = (sizeDp * density(context)).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val c = px / 2f
            canvas.drawCircle(c, c, c, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color.copy(alpha = 0.1f).toArgb() })
            glyph(context, canvas, R.drawable.ic_focus_plus, c, c, px * 0.62f, color.toArgb())
            bitmap
        }

    fun roundCheck(context: Context, sizeDp: Float, ink: Color, done: Boolean): Bitmap {
        val key = "k:$sizeDp:${ink.toArgb()}:$done"
        return remember(key) {
            val d = density(context)
            val px = (sizeDp * d).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val c = px / 2f
            if (done) {
                canvas.drawCircle(c, c, c, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    shader = LinearGradient(0f, 0f, 0f, px.toFloat(), GREEN_A, GREEN_B, Shader.TileMode.CLAMP)
                })
                glyph(context, canvas, R.drawable.ic_widget_check, c, c, px * 0.58f, android.graphics.Color.WHITE)
            } else {
                val stroke = 2 * d
                canvas.drawCircle(c, c, c - stroke / 2 - d / 2, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = stroke
                    color = ink.copy(alpha = 0.45f).toArgb()
                })
            }
            bitmap
        }
    }

    fun bar(context: Context, widthDp: Float, heightDp: Float, value: Float, ink: Color): Bitmap {
        val key = "bar:$widthDp:$heightDp:${(value * 100).toInt()}:${ink.toArgb()}"
        return remember(key) {
            val d = density(context)
            val w = (widthDp * d).toInt().coerceAtLeast(1)
            val h = (heightDp * d).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val r = w / 2f
            canvas.drawRoundRect(RectF(0f, 0f, w.toFloat(), h.toFloat()), r, r, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = ink.copy(alpha = 0.12f).toArgb()
            })
            if (value > 0f) {
                val top = h - maxOf(w.toFloat(), h * value.coerceIn(0f, 1f))
                canvas.drawRoundRect(RectF(0f, top, w.toFloat(), h.toFloat()), r, r, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    shader = LinearGradient(0f, top, 0f, h.toFloat(), GREEN_A, GREEN_B, Shader.TileMode.CLAMP)
                })
            }
            bitmap
        }
    }

    fun weekBars(
        context: Context,
        widthDp: Float,
        heightDp: Float,
        values: IntArray,
        labels: List<String>,
        ink: Color,
        stacks: List<Pair<Int, IntArray>> = emptyList(),
    ): Bitmap {
        val parts = stacks.joinToString(";") { "${it.first}=${it.second.joinToString(",")}" }
        val key = "weekBars:$widthDp:$heightDp:${values.joinToString(",")}:$labels:${ink.toArgb()}:$parts:${scale(context)}"
        return remember(key) {
            val d = density(context)
            val w = (widthDp * d).toInt().coerceAtLeast(1)
            val h = (heightDp * d).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val text = paint(context, 10f, ink.copy(alpha = 0.6f).toArgb(), 700)
            val strip = if (labels.isEmpty()) 0f else text.fontMetrics.let { it.descent - it.ascent } + 3f * d
            val chart = h - strip
            val slot = w / values.size.toFloat()
            val bar = minOf(slot * 0.56f, 14f * d)
            val r = bar / 2f
            val most = values.maxOrNull()?.takeIf { it > 0 } ?: 1
            val track = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ink.copy(alpha = 0.12f).toArgb() }
            val fill = Paint(Paint.ANTI_ALIAS_FLAG)
            values.forEachIndexed { i, value ->
                val cx = slot * i + slot / 2f
                val left = cx - bar / 2f
                canvas.drawRoundRect(RectF(left, 0f, left + bar, chart), r, r, track)
                if (value > 0) {
                    val top = chart - maxOf(bar, chart * value / most.toFloat())
                    val shape = RectF(left, top, left + bar, chart)
                    fill.color = ink.copy(alpha = if (i == values.lastIndex) 1f else 0.55f).toArgb()
                    if (stacks.isEmpty()) {
                        canvas.drawRoundRect(shape, r, r, fill)
                    } else {
                        val alpha = if (i == values.lastIndex) 255 else 200
                        canvas.save()
                        canvas.clipPath(Path().apply { addRoundRect(shape, r, r, Path.Direction.CW) })
                        canvas.drawRect(shape, fill)
                        var bottom = chart
                        for ((color, days) in stacks) {
                            val part = days.getOrElse(i) { 0 }
                            if (part <= 0) continue
                            val tall = (chart - top) * part.coerceAtMost(value) / value.toFloat()
                            fill.color = ColorUtils.setAlphaComponent(color, alpha)
                            canvas.drawRect(left, bottom - tall, left + bar, bottom, fill)
                            bottom -= tall
                        }
                        canvas.restore()
                    }
                }
                labels.getOrNull(i)?.let { centered(canvas, text, it, cx, h - strip / 2f + d) }
            }
            bitmap
        }
    }

    fun legend(
        context: Context,
        color: Int,
        name: String,
        time: String,
        sizeSp: Float,
        ink: Color,
        halo: Color,
        maxWidthDp: Float,
    ): Bitmap {
        val key = "legend:$color:$name:$time:$sizeSp:${ink.toArgb()}:${halo.toArgb()}:${maxWidthDp.toInt()}:${scale(context)}"
        return remember(key) {
            val d = density(context)
            val paint = paint(context, sizeSp, ink.toArgb(), 650)
            val blur = paint.textSize * 0.3f
            val dot = paint.textSize * 0.62f
            val gap = paint.textSize * 0.45f
            val tail = "  $time"
            val room = maxWidthDp * d - dot - gap - paint.measureText(tail) - blur
            val shown = TextUtils.ellipsize(name, paint, room.coerceAtLeast(0f), TextUtils.TruncateAt.END).toString() + tail
            val metrics = paint.fontMetrics
            val width = dot + gap + paint.measureText(shown) + blur + 1
            val height = metrics.descent - metrics.ascent + blur
            val bitmap = Bitmap.createBitmap(width.toInt().coerceAtLeast(1), height.toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val y = blur / 2 - metrics.ascent
            val cy = blur / 2 + (metrics.descent - metrics.ascent) / 2f
            canvas.drawCircle(blur / 2 + dot / 2f, cy, dot / 2f, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color })
            val x = blur / 2 + dot + gap
            paint.setShadowLayer(blur, 0f, 0f, halo.copy(alpha = 0.9f).toArgb())
            canvas.drawText(shown, x, y, paint)
            paint.clearShadowLayer()
            canvas.drawText(shown, x, y, paint)
            bitmap
        }
    }

    fun pill(context: Context, sizeDp: Float, letter: String, ink: Color): Bitmap {
        val key = "pill:$sizeDp:$letter:${ink.toArgb()}:${scale(context)}"
        return remember(key) {
            val px = (sizeDp * density(context)).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val c = px / 2f
            canvas.drawCircle(c, c, c, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ink.copy(alpha = 0.95f).toArgb() })
            val on = if (ColorUtils.calculateLuminance(ink.toArgb()) > 0.5) 0xFF14141A.toInt() else android.graphics.Color.WHITE
            centered(canvas, paint(context, 10.5f, on, 800), letter, c, c)
            bitmap
        }
    }

    fun band(
        context: Context,
        widthDp: Float,
        heightDp: Float,
        ink: Color,
        openTop: Boolean = false,
        openBottom: Boolean = false,
    ): Bitmap {
        val key = "band:$widthDp:$heightDp:${ink.toArgb()}:$openTop:$openBottom"
        return remember(key) {
            val d = density(context)
            val w = (widthDp * d).toInt().coerceAtLeast(1)
            val h = (heightDp * d).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val r = w / 2f
            val rect = RectF(
                d / 2,
                if (openTop) -w.toFloat() else d / 2,
                w - d / 2,
                if (openBottom) h + w.toFloat() else h - d / 2,
            )
            canvas.drawRoundRect(rect, r, r, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ink.copy(alpha = 0.12f).toArgb() })
            canvas.drawRoundRect(rect, r, r, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = d
                color = ink.copy(alpha = 0.22f).toArgb()
            })
            bitmap
        }
    }

    fun dot(
        context: Context,
        sizeDp: Float,
        color: Color,
        mark: WeekMark,
        fill: Float,
        ink: Color,
        round: Boolean,
        tick: Boolean = true,
        fire: Boolean = false,
    ): Bitmap {
        val key = "dot:$sizeDp:${color.toArgb()}:$mark:${(fill * 100).toInt()}:${ink.toArgb()}:$round:$tick:$fire"
        return remember(key) {
            val d = density(context)
            val px = (sizeDp * d).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val c = px / 2f
            val argb = color.toArgb()
            val gradient = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = LinearGradient(
                    0f, 0f, 0f, px.toFloat(),
                    ColorUtils.blendARGB(argb, android.graphics.Color.WHITE, 0.2f),
                    ColorUtils.blendARGB(argb, android.graphics.Color.BLACK, 0.06f),
                    Shader.TileMode.CLAMP,
                )
            }
            val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
            val corner = if (round) c else px * 0.3f
            fun outline(alpha: Float, base: Color) = canvas.drawPath(
                flame(px.toFloat(), true),
                Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = base.copy(alpha = alpha).toArgb() },
            )
            fun shape(paint: Paint, inset: Float = 0f) = if (fire) {
                canvas.drawPath(flame(px.toFloat(), false), paint)
            } else {
                canvas.drawRoundRect(RectF(inset, inset, px - inset, px - inset), corner - inset, corner - inset, paint)
            }
            when (mark) {
                WeekMark.DONE -> {
                    shape(gradient)
                    if (fire) {
                        flameCore(canvas, px.toFloat())
                    } else if (tick) {
                        glyph(context, canvas, R.drawable.ic_widget_check, c, c, px * 0.58f, CardBitmaps.inkOn(argb))
                    }
                }
                WeekMark.PART -> {
                    shape(Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color.copy(alpha = 0.18f).toArgb() })
                    canvas.save()
                    canvas.clipRect(0f, px * (1f - fill.coerceIn(0f, 1f)), px.toFloat(), px.toFloat())
                    shape(gradient)
                    canvas.restore()
                }
                WeekMark.RELAPSE -> {
                    shape(Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = 0x24FF5448 })
                    glyph(context, canvas, R.drawable.ic_widget_cross, c, c, px * 0.5f, 0xCCFF5448.toInt())
                }
                WeekMark.TODAY -> if (fire) {
                    outline(0.9f, color)
                } else {
                    shape(Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color.copy(alpha = 0.14f).toArgb() })
                    ring.strokeWidth = 2 * d
                    ring.color = color.copy(alpha = 0.9f).toArgb()
                    shape(ring, d)
                }
                WeekMark.EMPTY, WeekMark.MISSED -> if (fire) {
                    outline(0.28f, ink)
                } else {
                    ring.strokeWidth = 1.6f * d
                    ring.color = ink.copy(alpha = 0.16f).toArgb()
                    shape(ring, 0.8f * d)
                }
                WeekMark.OFF -> canvas.drawCircle(c, c, px * 0.09f, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = ink.copy(alpha = 0.22f).toArgb()
                })
            }
            bitmap
        }
    }

    private fun centered(canvas: Canvas, paint: Paint, value: String, cx: Float, cy: Float) {
        paint.textAlign = Paint.Align.CENTER
        val metrics = paint.fontMetrics
        canvas.drawText(value, cx, cy - (metrics.ascent + metrics.descent) / 2f, paint)
    }

    private fun glyph(context: Context, canvas: Canvas, res: Int, cx: Float, cy: Float, size: Float, color: Int) {
        val drawable = context.getDrawable(res)?.mutate() ?: return
        drawable.colorFilter = PorterDuffColorFilter(color, PorterDuff.Mode.SRC_IN)
        drawable.setBounds((cx - size / 2).toInt(), (cy - size / 2).toInt(), (cx + size / 2).toInt(), (cy + size / 2).toInt())
        drawable.draw(canvas)
    }
}

@Composable
fun Drawn(bitmap: Bitmap, density: Float, description: String? = null) {
    Image(
        provider = ImageProvider(bitmap),
        contentDescription = description,
        modifier = GlanceModifier
            .width((bitmap.width / density).dp)
            .height((bitmap.height / density).dp),
    )
}

private const val FLAME_FILL =
    "M6.15636 9.3231L6.15395 9.32491L6.15 9.3279L6.13963 9.33586C6.13164 9.34204 6.12151 9.34999 6.10942 9.35973C6.08524 9.37919 6.05314 9.40581 6.01442 9.43966C5.93703 9.50732 5.83284 9.6042 5.71236 9.73104C5.47171 9.98437 5.16368 10.3598 4.8751 10.8629C4.29291 11.8779 3.80368 13.3906 4.07868 15.4142C4.34997 17.4107 5.18833 19.0801 6.60711 20.244C8.02084 21.4038 9.93533 22 12.25 22C14.6375 22 16.5425 21.1054 17.8042 19.5699C19.0544 18.0486 19.6122 15.9741 19.4787 13.706C19.3508 11.5302 18.1656 9.87945 17.1188 8.42123C17.0177 8.28043 16.9179 8.14142 16.8205 8.00391C15.6785 6.39222 14.7768 4.90657 14.9959 2.82863C15.0182 2.61721 14.9497 2.40625 14.8075 2.24824C14.6652 2.09023 14.4626 2 14.25 2C13.868 2 13.4309 2.11822 13.0077 2.29599C12.5715 2.47923 12.0984 2.74751 11.6351 3.09694C10.7104 3.79438 9.78589 4.84563 9.29236 6.25159C8.80006 7.65408 9.04947 8.99089 9.41008 9.9632C9.64689 10.6017 9.39005 11.233 9.00347 11.4165C8.66159 11.5789 8.25252 11.4427 8.07619 11.1078L7.26887 9.57452C7.16673 9.38052 6.98481 9.24093 6.77099 9.19248C6.55717 9.14403 6.33215 9.19209 6.15636 9.3231Z"

private const val FLAME_RING =
    "M12.5383 4.29449C12.8615 4.05075 13.182 3.86356 13.4688 3.73169C13.5555 5.85881 14.5955 7.45829 15.5965 8.87109C15.6881 9.00031 15.779 9.12767 15.8688 9.25354C16.9522 10.7721 17.8801 12.0725 17.9813 13.794C18.0979 15.7759 17.6036 17.4514 16.6453 18.6176C15.6986 19.7696 14.2385 20.5 12.25 20.5C10.1887 20.5 8.6396 19.9712 7.55849 19.0843C6.48244 18.2015 5.79472 16.9026 5.56502 15.2123C5.33902 13.5492 5.74149 12.3672 6.17625 11.6092C6.26176 11.4601 6.34906 11.3266 6.43394 11.2084L6.74894 11.8066C7.29998 12.8532 8.57839 13.2789 9.64684 12.7716C10.9525 12.1516 11.2311 10.5595 10.8165 9.4416C10.5264 8.65954 10.3721 7.70456 10.7077 6.74841C11.084 5.67629 11.7985 4.85253 12.5383 4.29449ZM6.15636 9.3231L6.15395 9.32491L6.15 9.3279L6.13963 9.33586C6.13164 9.34204 6.12151 9.34999 6.10942 9.35973C6.08524 9.37919 6.05314 9.40581 6.01442 9.43966C5.93703 9.50732 5.83284 9.6042 5.71236 9.73104C5.47171 9.98437 5.16368 10.3598 4.8751 10.8629C4.29291 11.8779 3.80368 13.3906 4.07868 15.4142C4.34997 17.4107 5.18833 19.0801 6.60711 20.244C8.02084 21.4038 9.93533 22 12.25 22C14.6375 22 16.5425 21.1054 17.8042 19.5699C19.0544 18.0486 19.6122 15.9741 19.4787 13.706C19.3508 11.5302 18.1656 9.87945 17.1188 8.42123C17.0177 8.28043 16.9179 8.14142 16.8205 8.00391C15.6785 6.39222 14.7768 4.90657 14.9959 2.82863C15.0182 2.61721 14.9497 2.40625 14.8075 2.24824C14.6652 2.09023 14.4626 2 14.25 2C13.868 2 13.4309 2.11822 13.0077 2.29599C12.5715 2.47923 12.0984 2.74751 11.6351 3.09694C10.7104 3.79438 9.78589 4.84563 9.29236 6.25159C8.80006 7.65408 9.04947 8.99089 9.41008 9.9632C9.64689 10.6017 9.39005 11.233 9.00347 11.4165C8.66159 11.5789 8.25252 11.4427 8.07619 11.1078L7.26887 9.57452C7.16673 9.38052 6.98481 9.24093 6.77099 9.19248C6.55717 9.14403 6.33215 9.19209 6.15636 9.3231Z"
