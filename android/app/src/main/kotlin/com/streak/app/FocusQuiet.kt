package com.streak.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.dexterous.flutterlocalnotifications.ReminderQueue
import com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver
import org.json.JSONObject

object FocusQuiet {

    private const val EXTRA_SINCE = "heldSince"
    private const val LONGEST_MS = 3 * 60 * 60 * 1000L
    private const val RECHECK_MS = 10 * 60 * 1000L
    private const val SETTLE_MS = 15_000L

    fun silences(context: Context, intent: Intent, details: JSONObject): Boolean {
        val every = details.optLong("timeoutAfter")
        if (every <= 0L) return hold(context, intent, details.optInt("id"))
        val now = System.currentTimeMillis()
        val rested = now - FocusState.lastEnd(context, details.optString("payload"))
        if (sessionEnd(context, now) == null && rested !in 0 until every) return false
        return ReminderQueue.skip(context, details.toString())
    }

    private fun hold(context: Context, intent: Intent, id: Int): Boolean {
        val now = System.currentTimeMillis()
        val since = intent.getLongExtra(EXTRA_SINCE, now)
        if (now - since >= LONGEST_MS) return false
        val end = sessionEnd(context, now) ?: return false
        return try {
            val again = Intent(context, ScheduledNotificationReceiver::class.java)
                .putExtras(intent)
                .putExtra(EXTRA_SINCE, since)
            val pending = PendingIntent.getBroadcast(
                context,
                id,
                again,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val at = minOf(end + SETTLE_MS, now + RECHECK_MS)
            val alarms = context.getSystemService(AlarmManager::class.java)
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            }
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun sessionEnd(context: Context, now: Long): Long? {
        val state = FocusState.read(context) ?: return null
        if (state.optString("phase") != "running" || !state.optBoolean("running")) return null
        val anchor = state.optLong("anchor")
        if (state.optBoolean("countDown")) return anchor.takeIf { it > now }
        return if (now - anchor < LONGEST_MS) now + RECHECK_MS else null
    }
}
