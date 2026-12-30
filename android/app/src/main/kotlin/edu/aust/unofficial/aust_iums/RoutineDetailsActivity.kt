package edu.aust.unofficial.aust_iums

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.os.Bundle
import android.util.TypedValue
import android.widget.ScrollView
import java.time.ZoneId

/** Displays the timetable locally, without starting Flutter or fetching data. */
class RoutineDetailsActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val preview = intent.getBooleanExtra(RoutineReceiver.IS_PREVIEW, false)
        val day = runCatching { RoutineReceiver.details(this, preview) }.getOrNull()
        val dialog = AlertDialog.Builder(this)
            .setTitle(if (preview) "Sample class routine" else "Today's class routine")
            .setNegativeButton("Close", null)
        if (day == null) {
            dialog.setMessage("There is no active timetable to show.")
        } else {
            val midnight = day.date.atStartOfDay(ZoneId.of("Asia/Dhaka"))
                .toInstant().toEpochMilli()
            val content = ScrollView(this)
            val padding = TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_DIP, 20f, resources.displayMetrics,
            ).toInt()
            content.setPadding(padding, padding / 2, padding, 0)
            content.addView(RoutineCard(this, day, midnight, false).details().apply(this, content))
            dialog.setView(content)
        }
        if (!preview) {
            dialog.setPositiveButton("Open Routine") { _, _ ->
                startActivity(Intent(this, MainActivity::class.java).setAction(RoutineReceiver.OPEN)
                    .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
            }
        }
        dialog.setOnDismissListener { finish() }.show()
    }
}
