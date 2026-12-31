package com.ziweiliu.xiaojiudan.reminder

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout

/** The alarm itself, and everything that loses it or moves its hour: a restart, an update, another time or zone. */
class DailyReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action !in ACTIONS) return
        val app = context.applicationContext
        // Nobody asked for it, so nothing is read and nothing is set.
        if (DailyReminders.load(app).hour == null) return
        val pending = goAsync()
        work.launch {
            // Bounded local reading; a phone that cannot manage it says nothing today. A line that was due when the phone
            // was off is said now if it is not too late.
            try { withTimeout(8_000) { DailyReminders.speak(app) } }
            catch (error: Exception) { Log.w("DailyReminder", "Could not say today's drink", error) }
            finally { pending.finish() }
        }
    }

    companion object {
        const val ACTION_SPEAK = "com.ziweiliu.xiaojiudan.reminder.SPEAK"
        private val ACTIONS = setOf(ACTION_SPEAK, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED)
        private val work = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    }
}
