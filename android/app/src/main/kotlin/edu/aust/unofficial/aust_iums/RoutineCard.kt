package edu.aust.unofficial.aust_iums

import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.os.SystemClock
import android.text.SpannableString
import android.text.style.StyleSpan
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import kotlin.math.roundToInt

/** Renders the compact notification and the timetable opened by tapping it. */
internal class RoutineCard(
    private val context: Context,
    private val day: RoutineDay,
    private val midnight: Long,
    private val countdownEnabled: Boolean,
) {
    private val width = context.resources.configuration.screenWidthDp
    private val narrow = width < 380
    private val ink = context.getColor(R.color.routine_ink)
    private val muted = context.getColor(R.color.routine_muted)
    private val action = context.getColor(R.color.routine_action)
    private val done = context.getColor(R.color.routine_done)
    private val blue = context.getColor(R.color.routine_blue)
    private val yellow = Color.rgb(255, 230, 69)
    private val title = day.focus?.let { "${it.title} · ${it.room}" } ?: "Done for today"
    private fun view(layout: Int) = RemoteViews(context.packageName, layout)
    private fun dp(value: Int) = (value * context.resources.displayMetrics.density).roundToInt()
    private fun at(minute: Int) = midnight + minute * 60_000L

    fun build(
        channel: String,
        openDetails: PendingIntent,
        previewTimeoutMillis: Long? = null,
    ): Notification {
        val preview = previewTimeoutMillis != null
        val compact = view(R.layout.routine_compact)
        compact.removeAllViews(R.id.routine_strip)
        for (lesson in day.lessons) {
            compact.addView(R.id.routine_strip, chip(lesson))
        }
        val compactTitle = day.focus?.let {
            when {
                preview -> "Test · ${it.shortName} · ${it.room}"
                narrow || it.title.length > 19 -> "${it.shortName} · ${it.room}"
                else -> title
            }
        } ?: title
        compact.setTextViewText(R.id.routine_title, compactTitle)
        countdown(compact, compact = true)
        return NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_notification)
            .setColor(context.getColor(R.color.notification_accent))
            .setContentTitle(title)
            .setContentText(day.timeLabel ?: day.summary)
            .setSubText(if (preview) "Test notification" else day.status)
            .setShowWhen(false)
            .setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setCustomContentView(compact)
            // SystemUI may expand the top row automatically. It must still
            // show the compact content. The timetable opens only on a tap.
            .setCustomBigContentView(compact)
            .setContentIntent(openDetails)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setCategory(NotificationCompat.CATEGORY_EVENT)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSound(null)
            .setDefaults(0)
            .setTimeoutAfter(
                previewTimeoutMillis ?: timeoutMillis(),
            )
            .build()
    }

    fun details(): RemoteViews = view(R.layout.routine_expanded).apply {
        for ((index, lesson) in day.lessons.withIndex()) {
            addView(R.id.routine_list, row(index, lesson, 40))
        }
        setTextViewText(R.id.routine_summary, day.summary)
    }

    private fun timeoutMillis(): Long {
        // A Chronometer has no stop-at-zero option. Bound its lifetime even
        // if a sleeping device delivers the transition broadcast late.
        val end = if (countdownEnabled && day.target != null) at(day.target) - 1000 else at(day.clear)
        return (end - System.currentTimeMillis()).coerceAtLeast(1)
    }

    private fun countdown(views: RemoteViews, compact: Boolean = false) {
        val id = R.id.routine_countdown
        val target = day.target
        // SystemUI may reapply these actions to the previous layout. Reset
        // both views on every transition, including permission changes.
        val remaining = target?.let { at(it) - System.currentTimeMillis() } ?: 0
        val ticking = countdownEnabled && remaining > 1000
        views.setViewVisibility(id, if (ticking) View.VISIBLE else View.GONE)
        views.setViewVisibility(R.id.routine_deadline,
            if (target != null && !ticking) View.VISIBLE else View.GONE)
        if (target == null) return
        if (!ticking) {
            val label = if (compact && narrow) day.timeLabel?.substringBeforeLast(' ') else day.timeLabel
            views.setTextViewText(R.id.routine_deadline, label)
            views.setContentDescription(R.id.routine_deadline, day.timeLabel)
            return
        }
        val base = SystemClock.elapsedRealtime() + remaining
        views.setChronometerCountDown(id, true)
        views.setChronometer(id, base, if (day.live) "%s left" else "In %s", true)
    }

    private fun chip(slot: Lesson) = view(R.layout.routine_strip_item).apply {
        val id = R.id.routine_abbreviation
        val finished = slot.end <= day.minute
        val active = slot == day.focus
        val background = when {
            active -> R.drawable.routine_chip
            finished -> R.drawable.routine_quiet
            else -> R.drawable.routine_tint
        }
        setInt(id, "setBackgroundResource", background)
        setTextColor(id, if (active) Color.WHITE else if (finished) done else action)
        val short = if (day.lessons.size > 5 || width < 350) {
            slot.shortName.replace(" Lab", "L")
        } else slot.shortName
        setTextViewText(id, (if (finished) "✓" else "") + short)
        setContentDescription(id, "${slot.title}, ${slot.range}, ${slot.room}")
    }

    // The timeline's connectors stop at the highlighted row. Draw just the
    // marker so all timetable text remains native and accessible to TalkBack.
    private fun marker(index: Int, height: Int, selected: Boolean, finished: Boolean): Bitmap {
        val density = context.resources.displayMetrics.density
        val bitmap = Bitmap.createBitmap(dp(16), dp(height), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(density, density)
        val y = height / 2f
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        if (selected) {
            paint.color = if (day.live) yellow else action
            paint.alpha = 65
            canvas.drawCircle(8f, y, 7f, paint)
            paint.alpha = 255
            canvas.drawCircle(8f, y, 3.5f, paint)
            return bitmap
        }
        paint.color = context.getColor(R.color.routine_line)
        paint.strokeWidth = 1.5f
        val gap = if (finished) 8f else 6f
        if (index > 0 && day.lessons[index - 1] != day.focus) {
            canvas.drawLine(8f, 0f, 8f, y - gap, paint)
        }
        if (index < day.lessons.lastIndex && day.lessons[index + 1] != day.focus) {
            canvas.drawLine(8f, y + gap, 8f, height.toFloat(), paint)
        }
        if (finished) {
            paint.color = context.getColor(R.color.routine_tint)
            canvas.drawCircle(8f, y, 7f, paint)
            paint.color = action
            paint.strokeCap = Paint.Cap.ROUND
            canvas.drawLine(4.5f, y, 7f, y + 2.5f, paint)
            canvas.drawLine(7f, y + 2.5f, 11.5f, y - 2.5f, paint)
        } else {
            paint.color = action
            paint.alpha = 140
            paint.style = Paint.Style.STROKE
            canvas.drawCircle(8f, y, 3.3f, paint)
        }
        return bitmap
    }

    private fun row(index: Int, slot: Lesson, height: Int) = view(R.layout.routine_row).apply {
        val selected = slot == day.focus
        val finished = slot.end <= day.minute
        val current = selected && day.live
        val upcoming = selected && !day.live
        val onBreak = upcoming && day.done > 0
        val secondary = when {
            current -> Color.rgb(211, 242, 221)
            onBreak -> blue
            upcoming -> action
            finished -> done
            else -> muted
        }
        val roomBg = when {
            selected -> R.drawable.routine_white
            finished -> R.drawable.routine_quiet
            slot.lab -> R.drawable.routine_lab
            else -> R.drawable.routine_tint
        }
        val roomColor = when {
            selected -> Color.rgb(12, 90, 46)
            finished -> done
            slot.lab -> blue
            else -> action
        }
        setInt(R.id.routine_room, "setBackgroundResource", roomBg)
        setTextViewText(R.id.routine_room, slot.room)
        setTextColor(R.id.routine_room, roomColor)
        setInt(R.id.routine_room, "setWidth", dp(if (narrow) 33 else 40))
        setInt(R.id.routine_room, "setHeight", dp(minOf(22, height - 1)))
        val stacked = narrow && slot.range.length > 9 && height >= 26
        setTextViewText(R.id.routine_time, if (stacked) slot.range.replace("–", "\n–") else slot.range)
        setTextColor(R.id.routine_time, secondary)
        setInt(R.id.routine_time, "setWidth", dp(if (narrow) 50 else 66))
        setInt(R.id.routine_time, "setMaxLines", if (stacked) 2 else 1)
        setTextViewTextSize(R.id.routine_time, TypedValue.COMPLEX_UNIT_DIP, if (narrow) 10f else 11.5f)
        setInt(R.id.routine_time, "setHeight", dp(height))
        val subject = SpannableString(slot.title)
        if (selected) subject.setSpan(StyleSpan(Typeface.BOLD), 0, subject.length, 0)
        setTextViewText(R.id.routine_subject, subject)
        setInt(R.id.routine_subject, "setHeight", dp(height))
        setInt(R.id.routine_subject, "setMaxLines", if (height >= 26) 2 else 1)
        setTextColor(R.id.routine_subject, if (current) Color.WHITE else if (finished) done else ink)
        val fontSize = if (narrow || height < 23) 12f else if (selected) 15f else 14f
        setTextViewTextSize(R.id.routine_subject, TypedValue.COMPLEX_UNIT_SP, fontSize)
        setContentDescription(R.id.routine_subject, slot.title)
        setImageViewBitmap(R.id.routine_marker, marker(index, height, selected, finished))
        setContentDescription(R.id.routine_marker, when {
            finished -> "Completed"
            selected -> day.status
            else -> "Upcoming"
        })
        if (selected) {
            val background = when {
                current -> R.drawable.routine_green
                onBreak -> R.drawable.routine_next
                else -> R.drawable.routine_before
            }
            setInt(R.id.routine_row, "setBackgroundResource", background)
            setViewVisibility(R.id.routine_detail, View.VISIBLE)
            countdown(this)
            if (current) {
                setProgressBar(R.id.routine_progress, slot.end - slot.start, day.minute - slot.start, false)
            } else {
                setViewVisibility(R.id.routine_progress, View.GONE)
                setViewVisibility(R.id.routine_next, View.VISIBLE)
                setTextColor(R.id.routine_next, secondary)
                val prefix = if (onBreak) "Next" else "First"
                val text = if (countdownEnabled && narrow) "$prefix ${Lesson.clock(slot.start)}"
                    else if (countdownEnabled) "$prefix class at ${Lesson.clock(slot.start, true)}"
                    else "$prefix ${if (slot.lab) "lab" else "class"}"
                setTextViewText(R.id.routine_next, text)
            }
        }
    }
}
