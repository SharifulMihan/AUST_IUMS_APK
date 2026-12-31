package edu.aust.unofficial.aust_iums

import java.time.LocalDate
import java.time.ZoneId
import org.junit.Assert.*
import org.junit.Test

class RoutineScheduleTest {
    private val monday = LocalDate.of(2026, 5, 18)
    private val start = monday.atStartOfDay(ZoneId.of("Asia/Dhaka"))
    private val lecture = Lesson(2, 530, 580, "Computer Graphics", "7A03", false, "CG")
    private val second = Lesson(2, 580, 630, "Cloud Computing", "7A03", false, "CC")
    private val lab = Lesson(2, 780, 930, "Data Analytics Lab", "7B08", true, "DA Lab")
    private val week = RoutineSchedule(listOf(lab, second, lecture, lecture), emptyList())
    private fun time(minutes: Long) = start.plusMinutes(minutes).toInstant().toEpochMilli()

    @Test fun delayedWakeAt438ReplacesBreakWithLiveClassUntil510() {
        val last = lecture.copy(start = 980, end = 1030, title = "Electronic Devices and Circuits")
        val schedule = RoutineSchedule(listOf(lecture, second, lab, last), emptyList())
        val before = schedule.plan(start.plusMinutes(979).plusSeconds(59), null)
        assertEquals("At 4:20 PM", before.card!!.timeLabel)
        assertEquals(time(980), before.next)
        for (minute in listOf(980L, 998L, 1029L)) {
            val plan = schedule.plan(start.plusMinutes(minute).plusSeconds(50), null)
            assertTrue(plan.card!!.live)
            assertEquals("Class 4 of 4", plan.card.status)
            assertEquals("Ends 5:10 PM", plan.card.timeLabel)
            assertEquals(1030, plan.card.target)
            assertEquals(time(1030), plan.next)
        }
        assertNull(schedule.plan(start.plusMinutes(1030), null).card!!.timeLabel)
    }

    @Test fun oneCardAcrossAllStates() {
        fun plan(minutes: Long) = week.plan(start.plusMinutes(minutes), null)
        assertEquals(RoutinePlan(null, time(520)), plan(519))
        val early = plan(520)
        assertEquals(time(530), early.next)
        assertEquals(listOf(lecture, second, lab), early.card!!.lessons)
        assertFalse(early.card.live)
        assertEquals("Starts soon", early.card.status)
        assertEquals("Class 1 of 3", plan(530).card!!.status)
        val transition = plan(580)
        assertEquals(second, transition.card!!.focus)
        assertEquals(630, transition.card.target)
        assertEquals(1, transition.card.done)
        assertEquals("On break", plan(630).card!!.status)
        assertEquals(780, plan(730).card!!.target)
        assertEquals("Lab 3 of 3", plan(780).card!!.status)
        assertEquals(930, plan(802).card!!.target)
        val complete = plan(930)
        assertEquals("Done for today", complete.card!!.status)
        assertEquals(time(935), complete.next)
        assertNotNull(plan(934).card)
        assertEquals(RoutinePlan(null, time(7 * 1440 + 520)), plan(935))
    }

    @Test fun hiddenDateSurvivesRefreshButDoesNotSilenceTomorrow() {
        val daily = RoutineSchedule(listOf(lecture, lab.copy(day = 3)), emptyList())
        val hidden = monday.toString()
        assertEquals(RoutinePlan(null, time(1440 + 770)), daily.plan(start.plusMinutes(550), hidden))
        val tomorrow = daily.plan(start.plusMinutes(1440 + 770), hidden)
        assertNotNull(tomorrow.card)
        assertEquals(780, tomorrow.card!!.target)
    }

    @Test fun overnightAndEmptySchedules() {
        assertEquals(RoutinePlan(null, null), RoutineSchedule(emptyList(), emptyList()).plan(start, null))
        val overnight = RoutineSchedule(listOf(lab.copy(start = 5, end = 1440)), emptyList())
        assertEquals(monday, overnight.plan(start.minusMinutes(5), null).card!!.date)
        assertEquals(time(1445), overnight.plan(start.plusDays(1), null).next)
    }

    @Test fun nextDaysEarlyAlertTakesOverAsSoonAsLateClassEnds() {
        val late = lecture.copy(start = 1390, end = 1440)
        val early = second.copy(day = 3, start = 3, end = 53)
        val schedule = RoutineSchedule(listOf(late, early), emptyList())
        val beforeMidnight = schedule.plan(start.plusMinutes(1439), null)
        assertEquals(late, beforeMidnight.card!!.focus)
        assertEquals(time(1440), beforeMidnight.next)

        val afterMidnight = schedule.plan(start.plusDays(1), null)
        assertEquals(monday.plusDays(1), afterMidnight.card!!.date)
        assertEquals(early, afterMidnight.card.focus)
        assertEquals("Starts soon", afterMidnight.card.status)
        assertEquals(time(1443), afterMidnight.next)

        val holiday = monday.plusDays(1)
        val closed = RoutineSchedule(listOf(late, early), listOf(holiday..holiday))
        val onHoliday = closed.plan(start.plusDays(1), null)
        assertEquals("Done for today", onHoliday.card!!.status)
        assertEquals(time(1445), onHoliday.next)
    }

    @Test fun skipsClosedDaysAndUsesLatestEndEvenForOverlaps() {
        val closed = RoutineSchedule(listOf(lecture), listOf(monday..monday.plusDays(7)))
        assertEquals(RoutinePlan(null, time(14 * 1440 + 520)), closed.plan(start, null))
        val overlap = RoutineSchedule(listOf(lecture.copy(end = 990), lab), emptyList())
        val ongoing = overlap.plan(start.plusMinutes(940), null)
        assertEquals(995, ongoing.card!!.clear)
        assertEquals(1, ongoing.card.done)
        assertEquals(time(990), ongoing.next)
    }
}
