package com.streak.app

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

object FocusVibration {

    private const val QUIET_FOR = 50_000L
    private val PATTERN = longArrayOf(0L, 500L, 250L, 500L, 250L, 700L)

    private var last = 0L

    @Synchronized
    fun run(context: Context, always: Boolean = false) {
        val now = SystemClock.elapsedRealtime()
        if (!always && last > 0L && now - last < QUIET_FOR) return
        if (!always) last = now
        try {
            val vibrator = if (Build.VERSION.SDK_INT >= 31) {
                context.getSystemService(VibratorManager::class.java)?.defaultVibrator
            } else {
                context.getSystemService(Vibrator::class.java)
            } ?: return
            val effect = VibrationEffect.createWaveform(PATTERN, -1)
            if (Build.VERSION.SDK_INT >= 33) {
                vibrator.vibrate(
                    effect,
                    VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM),
                )
            } else {
                vibrator.vibrate(
                    effect,
                    AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build(),
                )
            }
        } catch (e: Exception) {
        }
    }
}
