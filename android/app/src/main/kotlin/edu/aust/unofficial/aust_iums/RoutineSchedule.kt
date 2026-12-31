package edu.aust.unofficial.aust_iums

import java.time.LocalDate
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale

internal data class Lesson(
    val day: Int, // AUST uses Saturday = 0.
    val start: Int,
    val end: Int,
    val title: String,
    val room: String,
    val lab: Boolean,
    val shortName: String,
) {
    val range get() = "${clock(start)}–${clock(end)}"

    companion object {
        private val short = DateTimeFormatter.ofPattern("h:mm", Locale.US)
        private val full = DateTimeFormatter.ofPattern("h:mm a", Locale.US)

        fun clock(minutes: Int, meridiem: Boolean = false): String =
            java.time.LocalTime.MIDNIGHT.plusMinutes(minutes.toLong())
                .format(if (meridiem) full else short)
    }
}

internal data class RoutineDay(
    val date: LocalDate,
    val lessons: List<Lesson>,
    val minute: Int,
    private val nextPreview: Int? = null,
) {
    val finish = lessons.maxOf { it.end }
    val clear = (nextPreview ?: finish + 5).coerceIn(finish, finish + 5)
    val done = lessons.count { it.end <= minute }
    val focus = lessons.firstOrNull { it.end > minute }
    val live = focus != null && minute >= focus.start
    val target = focus?.let { if (live) it.end else it.start }
    val timeLabel = target?.let {
        (if (live) "Ends " else "At ") + Lesson.clock(it, true)
    }
    val status = when {
        focus == null -> "Done for today"
        live -> "${if (focus.lab) "Lab" else "Class"} ${lessons.indexOf(focus) + 1} of ${lessons.size}"
        done == 0 -> "Starts soon"
        else -> "On break"
    }
    val summary = "$done of ${lessons.size} done  ·  " +
        if (focus == null) "Clears at ${Lesson.clock(clear, true)}"
        else "Ends at ${Lesson.clock(finish, true)}"
}

internal data class RoutinePlan(val card: RoutineDay?, val next: Long?)

internal class RoutineSchedule(
    lessons: List<Lesson>,
    private val excluded: List<ClosedRange<LocalDate>>,
) {
    private val week = lessons.filter { it.day in 0..6 && it.start in 0..1439 &&
        it.end > it.start && it.end <= 1440 }
        .distinct().sortedWith(compareBy(Lesson::start, Lesson::end)).groupBy { it.day }

    // Recompute from wall time on every delivery. Delayed broadcasts must never
    // resurrect yesterday's card, or advance only one slot after a long sleep.
    fun plan(now: ZonedDateTime, hidden: String?): RoutinePlan {
        if (week.isEmpty()) return RoutinePlan(null, null)
        // Include midnight crossings at either edge of the notification window.
        var date = now.toLocalDate().minusDays(1)
        while (true) {
            val blackout = excluded.firstOrNull { date in it }
            if (blackout != null) {
                date = blackout.endInclusive.plusDays(1)
                continue
            }
            val slots = week[(date.dayOfWeek.value + 1) % 7]
            if (slots != null && date.toString() != hidden) {
                val midnight = date.atStartOfDay(now.zone)
                fun at(m: Int) = midnight.plusMinutes(m.toLong()).toInstant().toEpochMilli()
                val minute = java.time.Duration.between(midnight, now).seconds
                    .let { Math.floorDiv(it, 60L).toInt() }
                val show = slots.first().start - 10
                if (minute < show) return RoutinePlan(null, at(show))
                // Shorten the completed card's grace period if the next preview overlaps it.
                val tomorrow = date.plusDays(1)
                val nextSlots = week[(tomorrow.dayOfWeek.value + 1) % 7]
                val nextPreview = nextSlots?.first()?.let {
                    if (tomorrow.toString() == hidden || excluded.any { tomorrow in it }) null
                    else 1440 + it.start - 10
                }
                val day = RoutineDay(date, slots, minute, nextPreview)
                if (minute < day.clear) {
                    val boundary = slots.flatMap { listOf(it.start, it.end) }
                        .filter { it > minute }.minOrNull() ?: day.clear
                    return RoutinePlan(day, at(boundary))
                }
            }
            date = date.plusDays(1)
        }
    }
}
