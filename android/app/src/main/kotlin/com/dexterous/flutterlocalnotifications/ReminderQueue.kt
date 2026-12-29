package com.dexterous.flutterlocalnotifications

import android.content.Context
import com.dexterous.flutterlocalnotifications.models.NotificationDetails

object ReminderQueue {

    fun skip(context: Context, details: String): Boolean = try {
        FlutterLocalNotificationsPlugin.scheduleNextNotification(
            context,
            FlutterLocalNotificationsPlugin.buildGson().fromJson(details, NotificationDetails::class.java),
        )
        true
    } catch (e: Exception) {
        false
    }
}
