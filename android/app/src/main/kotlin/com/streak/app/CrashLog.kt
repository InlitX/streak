package com.streak.app

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import org.json.JSONObject
import java.io.File
import kotlin.math.abs

object CrashLog {

    private const val PREFS = "crash_log"
    private const val SEEN = "seen"

    private var installed = false

    private fun file(context: Context) = File(context.filesDir, "last_crash.json")

    fun install(context: Context) {
        if (installed) return
        installed = true
        val before = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                file(context).writeText(
                    JSONObject()
                        .put("at", System.currentTimeMillis())
                        .put("error", error.toString())
                        .put("stack", error.stackTraceToString().take(4000))
                        .toString(),
                )
            } catch (e: Throwable) {
            }
            before?.uncaughtException(thread, error)
        }
    }

    fun take(context: Context): List<Map<String, Any>> {
        val own = own(context)
        val exits = if (Build.VERSION.SDK_INT >= 30) exits(context) else emptyList()
        return exits.filter { exit ->
            own == null || abs((exit["at"] as Long) - (own["at"] as Long)) > 10_000L
        } + listOfNotNull(own)
    }

    private fun own(context: Context): Map<String, Any>? = try {
        val file = file(context)
        if (!file.exists()) {
            null
        } else {
            val saved = JSONObject(file.readText())
            file.delete()
            mapOf(
                "at" to saved.getLong("at"),
                "error" to saved.getString("error"),
                "stack" to saved.getString("stack"),
            )
        }
    } catch (e: Exception) {
        null
    }

    @androidx.annotation.RequiresApi(30)
    private fun exits(context: Context): List<Map<String, Any>> = try {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val seen = prefs.getLong(SEEN, 0L)
        val fresh = context.getSystemService(ActivityManager::class.java)
            .getHistoricalProcessExitReasons(null, 0, 20)
            .filter { it.timestamp > seen }
        fresh.maxOfOrNull { it.timestamp }?.let { prefs.edit().putLong(SEEN, it).apply() }
        fresh.mapNotNull { exit ->
            val kind = when (exit.reason) {
                ApplicationExitInfo.REASON_CRASH -> "App crash"
                ApplicationExitInfo.REASON_CRASH_NATIVE -> "Native crash"
                ApplicationExitInfo.REASON_ANR -> "App not responding"
                ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "Could not start"
                else -> return@mapNotNull null
            }
            mapOf(
                "at" to exit.timestamp,
                "error" to listOfNotNull(kind, exit.description).joinToString(": "),
            )
        }
    } catch (e: Exception) {
        emptyList()
    }
}
