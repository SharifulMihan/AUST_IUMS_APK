# Phase 3 student features

Scope covers A1–A10, B1–B2, B4–B5, B7, B9–B10, B13–B18, C1–C9, D1–D6, E1–E6, G1–G7, H1–H8 and I1–I4. Attendance and design polish are excluded.

## Payment reminders

Android schedules local reminders for positive, unpaid fees with a real deadline. Fees due on the same calendar day share a notification at 09:00 Bangladesh time, seven, three and one calendar days beforehand. Android may delay inexact alarms. Past triggers are skipped. A date change replaces obsolete alarms. Paid records, disabled payment alerts, denied permission and sign-out cancel the applicable alarms.

The planner uses the active student's encrypted payment snapshot. It won't create a new schedule from data older than 24 hours. Missing, stale or failed reads preserve the last known schedule until fresh data arrives. After paying, refresh Payments to reconcile immediately. Taps open Payments. The payload contains neither the amount nor the student's identity.

## Notification contracts

Use FCM data messages for these events. Sender work for quiz withdrawals and releases was excluded. The client accepts the following fields.

| Type | Required data | Behavior |
| --- | --- | --- |
| quiz_withdrawn | sectionKey and quizId with letters, digits, hyphens or underscores in the ID | A withdrawal changes an active shared quiz to withdrawn. The matching section silently removes the cached quiz and cancels its alarms, including on the creator's device. Pinned copies remain viewable without reminders. Repeated or already removed IDs are harmless. |
| app_update | version such as v3.2.1 or 3.2.1+42 | Deduplicates the latest version. A tap opens What's New and checks the configured release source. Push data cannot select an APK or URL. |
| sync_nudge or data_updated | Existing data refresh signal | A verified routine or calendar file change triggers at most one visible sync alert per 24 hours. Unchanged data stays silent. Routine takes precedence if both change. Taps open Routine or Exams. |

Public data refresh can continue while signed out. Visible alerts require the active non-demo session, category preference and Android permission. Background changes invalidate the relevant in-memory data on resume. The existing Worker sends data_updated. There is no new results sender or release automation.

## Quiz edits

Use Quizzes → quiz options → Edit quiz for an upcoming personal quiz or your own active section quiz. The editable fields are time, date, room (60 characters) and topic (120 characters). The date must be in the future and less than 120 days away. Shared edits require connectivity, section membership and the original Firebase creator UID. A recovered local ownership label alone cannot grant write access. Authorized admins retain their existing moderation access.

A Firestore transaction checks the current quiz against the opened copy. Changes preserve the subject, section, ID, creator, creation time, reports and ownership record. A stale edit requires reopening the quiz. Classmates' reminders update when their app receives the changed Firestore snapshot. A closed device can retain the previous alarm until the next sync.

Deploy the updated backend/firestore.rules before distributing the student app. No backend deployment or push broadcast is part of this local change.

## Routines

The app saves lab and track choices per student and section, including term. The default lab comes from the profile. All labs disables subgroup filtering. Select one or more tracks to include them, or deselect all for the full list. Shared classes and untagged classes remain visible. Older snapshots without tags need a routine refresh before those choices appear. The day, week, Home, quiz course list and calculator use the same selection.

Week view assigns concurrent classes and unmatched quizzes separate columns. An end time equal to another start time is a free column. Exact duplicate slots are removed and invalid intervals are skipped.

## Notices

Ordinary AUST pages open inside the existing notice viewer. HTTPS PDF links and external sites open through Android's system handler. HTTP links to AUST are upgraded to HTTPS. Unsupported schemes, credentials in URLs and invalid hosts are rejected. Return with Android Back to keep the originating notice. Once Android accepts a link, its browser or viewer handles downloads and network errors.

## CGPA calculator

Choose a past semester to simulate changes to published grades, or project a semester using unique courses in the filtered routine. Adjust the suggested 3 theory credits, 1.5 lab credits and A grades using your course information. Tap the course to rename it or change credits. Switching modes resets the simulation. The calculator never writes to official results.

Target CGPA uses recorded CGPA and completed credits, independently of unsaved simulation edits. The required weighted average equals (target × total credits − current CGPA × completed credits) / remaining credits. The solver applies the chosen grade ceiling and shows the minimum uniform letter grade, or the maximum attainable CGPA for an unreachable goal. Example with 60 credits at 3.00 and 30 remaining, a 3.25 target requires 3.75 (A). These are estimates based on the app's existing grading scale and reported credits.

## Checks

Run Flutter analysis, the Flutter suite including test/phase3_selected_test.dart, the backend tests in the Firestore emulator, and an Android debug build. The automated tests simulate the Android notification plugin, foreground and background FCM data, launch and warm taps, and external link handoff. Live push delivery, actual inexact alarm timing, and device PDF applications still require device validation.
