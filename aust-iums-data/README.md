# AmrAUST schedule publishing

[Open the private Google Sheet](https://docs.google.com/spreadsheets/d/1X9HDNEpp4Leq3z4UzpE-w_mi0Y2oUt1jLnl-pCXknT4/edit) · [Check the public release](https://amraust-data.pages.dev/manifest.json)

## Publish a change

Edit a schedule in the Sheet and let Google Sheets save it. Your PC can be off. The Windows shortcut is retired. Every saved, valid edit can go live, so prepare a group of related changes elsewhere and paste the finished rows together. Keep tab names and headers intact. Never put private information in the published fields.

Google Drive signals the Cloudflare Worker, which waits briefly for edits to settle, checks the complete workbook and publishes only changed files through the existing Pages address. Cloudflare also checks the Drive revision every minute and renews the subscription before expiry. An invalid row prevents the entire release from replacing the previous one.

Firebase requests an app refresh after the public manifest is verified. Push delivery depends on Android, connectivity and topic registration. Opening the app or pulling to refresh checks for updates. Students can keep using their last verified copy offline.

## Editing rules

Edit evergreen student advice in the organized **Messages** tab (`A:H`: `Active | Category | Title | Message | Time | Delivery | Style | Open`, or legacy `A:C`), control per-category schedules/delivery/style/tap-targets in **Message Rules** (`A:H`: `Active | Category | When | Time | Delivery | Style | Open | Notes`), and manage custom dated/weekday announcements in **Scheduled** (`A:J`: `Active | Title | Message | Delivery | Start Date | End Date | Days | Time | Style | Open`, or legacy `ID | Active | Schedule | When | ...`). Paste [`tools/setup_scheduled_sheet.gs`](tools/setup_scheduled_sheet.gs) into **Extensions → Apps Script** and run `organizeMessagesTabs` once to style and separate all 8 categories safely without touching `Scheduled`. Legacy APKs continue reading [messages.json](https://amraust-schedule-sync.mihanshariful.workers.dev/messages.json) (`schema: 1`), while updated APKs read [messages-v2.json](https://amraust-schedule-sync.mihanshariful.workers.dev/messages-v2.json) (`schema: 2`, with backwards-compatible `evergreen.rules` and `evergreen.overrides`) with `ETag`/`304` caching. Formulas (`=`) or invalid rows leave the last valid feed in place and record the exact row error under `status` (`messages_error`). When message content changes, the Worker sends a silent `messages_updated` FCM refresh push to `all_users`. See [student messages](../README.md#student-messages) for allowed dropdown values and limits.

| Tab | What to edit |
| --- | --- |
| Settings | Set the current term ID, label, reference numbers, holiday year, holiday title and minimum compatible app version. Keep the ID lowercase. |
| Trips | Edit departure or arrival in 24-hour Dhaka time, such as 07:45. An arrival can be blank. Keep both IDs when moving a departure so existing reminders follow it. Give a new trip a new ID within its service. Delete a cancelled departure. |
| Buses | Keep service IDs stable. Use a unique integer from 0 to 43999 for each direction. Separate stops with a vertical bar. Include Campus at the appropriate end. Remove the service and all its trips together. |
| Routines | Use one row per class. Keep course codes as text, including leading zeros. Enter the day name and start and end times in HH:MM format. Keep one semester ID per department, year and semester. |
| Departments | Each listed department must have classes. Check each department term separately when changing semesters. |
| Calendar | Use Dhaka local date and time in YYYY-MM-DDTHH:MM:SS format. Update the displayed date label too. Major exams feed reminders. |
| Holidays | Use YYYY-MM-DD dates. Keep the date label, days and badges consistent with the new dates. |
| Sync | Set the periods when the app should check results or payments more often. |

The first release preserves the original IPE label of Fall 2025. Other departments use Spring 2026. Confirm the IPE schedule before changing that label.

## Recovery and operations

- To undo a mistake, restore the correct Sheet revision from **File → Version history**. The restored data publishes with increasing version numbers.
- The private workbook grants reader access to the schedule publisher service account. Google Cloud grants this account only the permission to send Firebase messages in the app project. Its credential is held in the publisher's GOOGLE_SA secret. No Google credentials are stored on student devices.
- Cloudflare Worker **amraust-schedule-sync** writes immutable assets and a single active manifest in **amraust-schedules** D1. The Pages project **amraust-data** reads these through the SCHEDULES binding. It serves public data only. The initial static files remain available for older manifest links.
- For diagnostics in the D1 console, run `SELECT name,value,at FROM status` and `SELECT drive_version,pending,last_push FROM publication`. Times are UTC. A failed edit leaves the previous version active. Correct the indicated row in Sheets. The next edit or periodic check retries the release.
- Cloud code lives in `cloud/`. To update the publisher after changing its code, run the project Wrangler CLI from that directory. Use `node cloud/deploy-pages.mjs` only for reader changes. Never deploy a plain static folder over the reader.
- For disaster recovery, recreate the D1 tables with `cloud/schema.sql`, seed publication row 1 with the last verified manifest JSON and restore its assets, then bind the database to both deployments and restore the Worker secret. Keep the D1 watch table private.
- Repo snapshots are test fixtures. GitHub Actions validates them without publishing.

## Local checks

From this directory, run these commands to validate an exported workbook without publishing.

```powershell
npm ci --ignore-scripts
npm test
node tools/publish.mjs "C:\path\to\AmrAUST Schedules.xlsx"
```

From the app root, run the live verification test with `flutter test --dart-define=LIVE_SCHEDULES=true test/data_manifest_service_test.dart`. It downloads the live release into a temporary directory and opens it again with a disconnected client.
