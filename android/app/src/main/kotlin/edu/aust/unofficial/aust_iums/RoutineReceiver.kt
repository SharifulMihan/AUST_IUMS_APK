package edu.aust.unofficial.aust_iums

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import android.util.Log
import org.json.JSONObject
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

class RoutineReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == SHOW_PREVIEW) {
            postPreview(context)
            return
        }
        if (intent.action == EXPIRE_PREVIEW) {
            context.getSystemService(NotificationManager::class.java).cancel(PREVIEW_ID)
            context.getSystemService(AlarmManager::class.java).cancel(previewExpire(context))
            return
        }
        // A system swipe on newer Android versions leaves the card dismissed
        // until the next scheduled class transition.
        if (intent.action == PROGRESS &&
            context.getSystemService(NotificationManager::class.java)
                .activeNotifications.none { it.id == ID }
        ) return
        if (intent.action == Intent.ACTION_TIME_CHANGED) {
            // JobScheduler delays are relative to elapsed time, not wall time.
            RoutineTransitionJob.update(context, null)
        }
        restore(context)
    }

    companion object {
        const val OPEN = "amraust.routine.OPEN"
        const val IS_PREVIEW = "preview"
        private const val SHOW_PREVIEW = "amraust.routine.SHOW_PREVIEW"
        private const val EXPIRE_PREVIEW = "amraust.routine.EXPIRE_PREVIEW"
        private const val CHANGE = "amraust.routine.CHANGE"
        private const val PROGRESS = "amraust.routine.PROGRESS"
        private const val STORE = "daily_routine"
        private const val LEGACY_CHANNEL = "live_class_routine"
        private const val CHANNEL = "live_class_routine_v2"
        private const val DATA = "schedule"
        private const val RECOVERY = "amraust.routine.RECOVERY"
        // Keep outside the exam, quiz and club reminder ID ranges.
        private const val ID = 4_000_001
        private const val PREVIEW_ID = 4_000_002
        private const val PREVIEW_TIMEOUT_MILLIS = 120_000L
        private const val PREVIEW_DELAY_MILLIS = 30_000L
        private const val PREVIEW_STARTED = "preview_started"
        private val zone = ZoneId.of("Asia/Dhaka")
        private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT

        fun restore(context: Context) {
            val data = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
                .getString(DATA, null) ?: return
            try {
                refresh(context, data)
            } catch (e: Exception) {
                Log.e(STORE, "Could not refresh routine", e)
            }
        }

        fun sync(context: Context, data: String?) {
            val prefs = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
            val edit = prefs.edit()
            if (data == null) edit.clear() else edit.putString(DATA, data)
            edit.apply()
            if (data == null) {
                context.getSystemService(NotificationManager::class.java).cancel(PREVIEW_ID)
                val alarms = context.getSystemService(AlarmManager::class.java)
                alarms.cancel(previewExpire(context))
                alarms.cancel(previewStart(context))
            }
            refresh(context, data)
        }

        fun showPreview(context: Context): Boolean {
            val manager = context.getSystemService(NotificationManager::class.java)
            if (!canPost(manager)) return false
            val alarms = context.getSystemService(AlarmManager::class.java)
            schedule(alarms, System.currentTimeMillis() + PREVIEW_DELAY_MILLIS, previewStart(context), true)
            return true
        }

        private fun sample(now: ZonedDateTime): RoutineDay {
            val date = now.toLocalDate()
            val minute = now.hour * 60 + now.minute
            val weekday = (date.dayOfWeek.value + 1) % 7
            // Offsets keep the same live classroom state any time of day.
            val lessons = listOf(
                Lesson(weekday, minute - 82, minute - 32, "Computer Graphics", "7A03", false, "CG"),
                Lesson(weekday, minute - 32, minute + 18, "Cloud Computing", "7A03", false, "CC"),
                Lesson(weekday, minute + 68, minute + 118, "Digital Image Processing", "7A03", false, "DIP"),
                Lesson(weekday, minute + 168, minute + 318, "Data Analytics Lab", "7B08", true, "DA Lab"),
                Lesson(weekday, minute + 318, minute + 368, "Data Analytics", "7A07", false, "DA"),
            )
            return RoutineDay(date, lessons, minute)
        }

        private fun postPreview(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java)
            if (!canPost(manager)) return
            val now = ZonedDateTime.now(zone)
            val day = sample(now)
            val midnight = day.date.atStartOfDay(zone).toInstant().toEpochMilli()
            val notification = RoutineCard(context, day, midnight, true).build(
                CHANNEL, openDetails(context, true), PREVIEW_TIMEOUT_MILLIS,
            )
            try {
                manager.notify(PREVIEW_ID, notification)
                context.getSharedPreferences(STORE, Context.MODE_PRIVATE).edit()
                    .putLong(PREVIEW_STARTED, now.toInstant().toEpochMilli()).apply()
                if (Build.VERSION.SDK_INT < 26) {
                    // Older SystemUI versions lack Notification.Builder.setTimeoutAfter.
                    context.getSystemService(AlarmManager::class.java).setExact(
                        AlarmManager.ELAPSED_REALTIME,
                        SystemClock.elapsedRealtime() + PREVIEW_TIMEOUT_MILLIS,
                        previewExpire(context),
                    )
                }
            } catch (_: SecurityException) {
                manager.cancel(PREVIEW_ID)
            }
        }

        internal fun details(context: Context, preview: Boolean): RoutineDay? {
            val prefs = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
            val now = ZonedDateTime.now(zone)
            if (preview) {
                val elapsed = now.toInstant().toEpochMilli() - prefs.getLong(PREVIEW_STARTED, 0)
                if (elapsed !in 0 until PREVIEW_TIMEOUT_MILLIS) return null
                return sample(now.minusNanos(elapsed * 1_000_000))
            }
            return prefs.getString(DATA, null)?.let { parse(it).plan(now, null).card }
        }

        private fun previewStart(context: Context) = PendingIntent.getBroadcast(
            context, PREVIEW_ID,
            Intent(context, RoutineReceiver::class.java).setAction(SHOW_PREVIEW),
            FLAGS,
        )

        private fun previewExpire(context: Context) = PendingIntent.getBroadcast(
            context, PREVIEW_ID,
            Intent(context, RoutineReceiver::class.java).setAction(EXPIRE_PREVIEW),
            FLAGS,
        )

        private fun openDetails(context: Context, preview: Boolean) = PendingIntent.getActivity(
            context, if (preview) PREVIEW_ID else ID,
            Intent(context, RoutineDetailsActivity::class.java).putExtra(IS_PREVIEW, preview),
            FLAGS,
        )

        private fun ensureChannel(manager: NotificationManager): Boolean {
            if (Build.VERSION.SDK_INT < 26) return true
            if (manager.getNotificationChannel(CHANNEL) == null) {
                val legacy = manager.getNotificationChannel(LEGACY_CHANNEL)
                if (legacy != null) {
                    if (legacy.importance == NotificationManager.IMPORTANCE_NONE) {
                        // Respect an explicit user block on the previous channel.
                        return false
                    }
                    manager.deleteNotificationChannel(LEGACY_CHANNEL)
                }
                // A LOW/silent channel is hidden by default on Android/OEM lock
                // screens. Use DEFAULT importance with sound and vibration off.
                val channel = NotificationChannel(
                    CHANNEL, "Live class routine", NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "Today's classes, labs and remaining time"
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    setShowBadge(false)
                    enableVibration(false)
                    setSound(null, null)
                }
                manager.createNotificationChannel(channel)
            }
            return manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
        }

        private fun canPost(manager: NotificationManager): Boolean {
            if (!manager.areNotificationsEnabled()) return false
            return ensureChannel(manager)
        }

        private fun parse(data: String): RoutineSchedule {
            val json = JSONObject(data)
            val slots = json.getJSONArray("slots")
            val lessons = List(slots.length()) {
                val row = slots.getJSONObject(it)
                Lesson(
                    row.getInt("day"), row.getInt("start"), row.getInt("end"),
                    row.getString("title"), row.getString("room"), row.getBoolean("lab"),
                    row.getString("short"),
                )
            }
            val ranges = json.getJSONArray("excluded")
            val excluded = List(ranges.length()) {
                val pair = ranges.getJSONArray(it)
                LocalDate.parse(pair.getString(0))..LocalDate.parse(pair.getString(1))
            }
            return RoutineSchedule(lessons, excluded)
        }

        private fun refresh(context: Context, data: String?) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val manager = context.getSystemService(NotificationManager::class.java)
            fun event(action: String): PendingIntent {
                val intent = Intent(context, RoutineReceiver::class.java).setAction(action)
                return PendingIntent.getBroadcast(context, 0, intent, FLAGS)
            }
            val change = event(CHANGE)
            val progress = event(PROGRESS)
            val recovery = event(RECOVERY)
            val now = ZonedDateTime.now(zone)
            val plan = data?.let { parse(it).plan(now, null) }
            val next = plan?.next
            val exact = if (next == null) {
                alarms.cancel(change)
                false
            } else {
                // The wakeup alarm only handles user-visible start/end transitions.
                schedule(alarms, next, change, true)
            }
            // Revoking exact alarm access kills the process and removes exact
            // alarms. Keep a single inexact recovery alarm across that event.
            if (exact && next != null) {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next + 120_000L, recovery)
            } else {
                alarms.cancel(recovery)
            }
            RoutineTransitionJob.update(context, if (exact) null else next)
            val day = plan?.card
            alarms.cancel(progress)
            if (data != null && Build.VERSION.SDK_INT >= 26) {
                ensureChannel(manager)
            }
            if (day == null || !canPost(manager)) {
                manager.cancel(ID)
                return
            }
            val midnight = day.date.atStartOfDay(zone).toInstant().toEpochMilli()
            val notification = RoutineCard(context, day, midnight, exact && Build.VERSION.SDK_INT >= 26)
                .build(CHANNEL, openDetails(context, false))
            try {
                manager.notify(ID, notification)
            } catch (e: SecurityException) {
                // POST_NOTIFICATIONS can be revoked while the card is being built.
                Log.w(STORE, "Notification permission unavailable", e)
                return
            }
            // The system Chronometer ticks independently. Only the progress bar
            // needs a periodic redraw, and it must never wake a sleeping phone.
            val tick = midnight + (day.minute + 1) * 60_000L
            if (day.live && next != null && tick < next) {
                schedule(alarms, tick, progress, false)
            }
        }

        private fun schedule(alarms: AlarmManager, at: Long, intent: PendingIntent, wake: Boolean): Boolean {
            if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
                try {
                    if (wake) alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
                    else alarms.setExact(AlarmManager.RTC, at, intent)
                    return true
                } catch (_: SecurityException) {
                    // Special access changed between checking and scheduling.
                }
            }
            if (wake) alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
            else alarms.set(AlarmManager.RTC, at, intent)
            return false
        }
    }
}
