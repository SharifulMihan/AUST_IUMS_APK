# AUST IUMS

A Flutter Android & Tablet student companion app for **Ahsanullah University of Science & Technology (AUST)** connecting live to [iums.aust.edu](https://iums.aust.edu) and [aust.edu/notice](https://aust.edu/notice).

## Download Android APK (Instant Direct Download)

Click your device architecture below to start downloading the release APK immediately:

| Device Type | Architecture | Size | Instant Download |
|---|---|---:|---|
| **Most Modern Phones & Tablets** *(Recommended)* | `arm64-v8a` | 25.0 MB | [Download AUST IUMS (arm64-v8a).apk](https://github.com/SharifulMihan/AUST_IUMS_APK/raw/refs/heads/main/releases/AUST%20IUMS%20(arm64-v8a).apk) |
| **Older 32-bit Android Phones** | `armeabi-v7a` | 23.2 MB | [Download AUST IUMS (armeabi-v7a).apk](https://github.com/SharifulMihan/AUST_IUMS_APK/raw/refs/heads/main/releases/AUST%20IUMS%20(armeabi-v7a).apk) |
| **Emulators / x86_64 Tablets & Chromebooks** | `x86_64` | 26.4 MB | [Download AUST IUMS (x86_64).apk](https://github.com/SharifulMihan/AUST_IUMS_APK/raw/refs/heads/main/releases/AUST%20IUMS%20(x86_64).apk) |

> **Not sure which one to pick?** Choose **`AUST IUMS (arm64-v8a).apk`** — it works on virtually all Android phones and tablets made since 2017.

## Screenshots

| Sign In | Home Dashboard | Class Routine |
|:---:|:---:|:---:|
| <img src="docs/screenshots/01_login.png" width="240" alt="Sign In" /> | <img src="docs/screenshots/02_home_dashboard.png" width="240" alt="Home Dashboard" /> | <img src="docs/screenshots/03_spring26_routine.png" width="240" alt="Spring 2026 Routine" /> |

| Academic Results (Unlocked) | More & Services | Official 2027 Holidays |
|:---:|:---:|:---:|
| <img src="docs/screenshots/04_results_analytics.png" width="240" alt="Academic Results" /> | <img src="docs/screenshots/05_more_services.png" width="240" alt="More and Services" /> | <img src="docs/screenshots/06_holidays_2027.png" width="240" alt="AUST Holidays 2027" /> |

## Key Features

- **Stay Signed In & Encrypted Offline Cache (v2.0):** Logs in through the official IUMS portal in-app, caches Profile, Gradesheets, and Payments encrypted in Android Keystore so the app opens instantly even offline, with smart 24h auto-sync and optional biometric-gated silent re-login.
- **Section-Shared Quizzes & Exam Countdowns (v2.0):** Live countdowns for Midterm & Semester Final exams plus custom quizzes you can keep private or **share with your section** — classmates automatically receive them on Home with Pin, Hide, Report, and duplicate-detection support.
- **Real-Time Push Notifications (v2.0):** Firebase Cloud Messaging push alerts for new official AUST notices (filtered to the last 14 days), section quiz updates, and OTA data updates, plus 24-hour-before local quiz reminders and per-channel notification toggles.
- **Offline schedules** — [Automatic Google Sheets updates through Cloudflare Pages](aust-iums-data/README.md). The app saves verified routines, bus timetables, academic calendars and holidays after the first download.
- **CGPA Privacy Lock:** Hides CGPA on Home and locks the Results tab on every launch with a 4-digit PIN and optional Fingerprint unlock.
- **Tablet & Phone Responsive:** Adaptive bottom navigation with 3D kinetic tab transitions on phones and a `NavigationRail` + 2-column grids on tablets.

## Student messages

[Preview Home and Notifications](docs/screenshots/student_messages.png)

Edit [Messages in Google Sheets](https://docs.google.com/spreadsheets/d/1X9HDNEpp4Leq3z4UzpE-w_mi0Y2oUt1jLnl-pCXknT4/edit#gid=731892113) on a phone or computer. The same workbook holds bus and class schedules. Keep the header row and column order. Edit **Title** (up to 100 characters) and **Message** (up to 300), or copy a row with the same **Occasion** to add a choice. The [public feed](https://amraust-schedule-sync.mihanshariful.workers.dev/messages.json) includes all three columns, even in hidden rows. Keep private information out.

Cloudflare watches saved changes and checks every minute as a backup. Formulas or incomplete rows leave the last valid messages online. The old Windows publisher is retired. Local Excel files are offline copies.

Signed-in apps check on open and resume (two-minute cooldown), every ten minutes while open, and when students pull down on Home. The feed may be cached for 30 seconds. Android also checks roughly every six hours with a network connection when these notifications are enabled. Valid changes update Home and replace upcoming reminders. Offline the app uses the last valid feed, then the [bundled workbook](assets/data/student_messages.xlsx) as a fallback. Older installations need one upgrade to a build with feed support.

| Occasion | Home | Quiet notification (device time) |
| --- | --- | --- |
| After class | After the final scheduled class | None |
| Thursday | No Thursday special | 8 PM |
| Friday | Revision and homework | 10 AM |
| Saturday | Hobbies and activities | 11 AM |
| AUST holiday | Existing holiday details | 10 AM on the first day |

The same selection stays in place all day. The three weekly groups also have `Exam` variants. Holiday breaks take priority over weekly tips. To add a holiday greeting, use the calendar name without its parenthetical translation. Unmatched names use `Other holiday`, with `{holiday}` in the title replaced by the calendar name. Dates come from the app’s AUST calendar, including downloaded corrections.

Settings → **Weekend tips and holidays** controls the phone and in-app notifications independently of Home. Opening or resuming the app schedules the next 12 weeks and all remaining calendar holidays. Android may delay delivery. To check the bundled fallback, run `flutter test test/student_messages_test.dart`.

## Build From Source

```bash
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

Developed by AUST CSE 55.
