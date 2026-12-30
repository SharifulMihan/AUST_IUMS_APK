package edu.aust.unofficial.aust_iums

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.PersistableBundle
import android.util.Log

/**
 * Without exact alarm access an alarm set hours ahead can be batched well
 * past the class start. Give Android a single offline job at that boundary
 * as well. Whichever runs first recomputes the whole state and replaces both.
 */
class RoutineTransitionJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        RoutineReceiver.restore(applicationContext)
        return false
    }

    override fun onStopJob(params: JobParameters) = false

    companion object {
        private const val JOB = 4_000_003
        private const val AT = "transition"

        fun update(context: Context, at: Long?) {
            val scheduler = context.getSystemService(JobScheduler::class.java)
            try {
                val pending = scheduler.getPendingJob(JOB)
                if (at == null) {
                    if (pending != null) scheduler.cancel(JOB)
                    return
                }
                if (pending?.extras?.getLong(AT) == at) return
                val delay = (at - System.currentTimeMillis()).coerceAtLeast(0)
                val job = JobInfo.Builder(JOB, ComponentName(context, RoutineTransitionJob::class.java))
                    .setExtras(PersistableBundle().apply { putLong(AT, at) })
                    .setMinimumLatency(delay)
                    .setOverrideDeadline(delay + 1000)
                    .build()
                scheduler.schedule(job)
            } catch (e: RuntimeException) {
                // The inexact alarm remains scheduled if jobs are restricted.
                Log.w("daily_routine", "Unable to schedule transition job", e)
            }
        }
    }
}
