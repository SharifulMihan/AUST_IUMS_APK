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

Manage student messages directly in Google Sheets across three organized tabs:

1. **`Scheduled` tab** (`A:J`) — custom announcements targeted to specific dates, date ranges, or weekdays (all evaluated in **Asia/Dhaka** time), with per-row delivery control (`Notification`, `Home Card`, or `Both`).
2. **`Message Rules` tab** (`A:H`) — one clean control row per evergreen category (`After class`, `Thursday`, `Friday`, `Saturday`, `Exam Thursday`, `Exam Friday`, `Exam Saturday`, `Holidays`) to turn categories on/off, pick **When** (including `First day` vs `All days` for holidays), **Time** (Dhaka), **Delivery**, **Style**, and **Open** screen.
3. **`Messages` tab** (`A:H`) — evergreen rotating messages separated into 8 color-coded sections with checkboxes, `Holidays` grouped cleanly by holiday name, and optional per-row overrides (`Time`, `Delivery`, `Style`, `Open`). Served at both `/messages.json` (`schema: 1`, legacy APKs) and inside `/messages-v2.json` (`schema: 2`, with backwards-compatible `evergreen.rules` and `evergreen.overrides`).

| Column | Header | How to fill (`Scheduled` tab) |
| --- | --- | --- |
| A | `Active` | Checkbox (`✓` on / unchecked paused) |
| B | `Title` | Plain text (1–100 chars) |
| C | `Message` | Plain text (1–300 chars) |
| D | `Delivery` | Dropdown: `Notification` / `Home Card` / `Both` |
| E | `Start Date` | Calendar date picker (or `YYYY-MM-DD`) |
| F | `End Date` | Optional calendar date picker for multi-day ranges (up to 60 days) |
| G | `Days` | Dropdown/list when repeating instead of dates: `Daily`, `Weekdays` (Sun–Thu), `Weekend` (Fri–Sat), or e.g. `Sun, Tue` |
| H | `Time` | Dhaka time (`8:30 PM`, `8 PM`, `20:30`, or `All day` for Home Card only) |
| I | `Style` | Dropdown: `Normal` / `Important` / `Celebration` |
| J | `Open` | Dropdown: `None`, `Notices`, `Exams`, `Payments`, `Bus`, `Clubs`, `Routine`, `Holidays`, `Quizzes`, `Results`, etc. |

Paste [`aust-iums-data/tools/setup_scheduled_sheet.gs`](aust-iums-data/tools/setup_scheduled_sheet.gs) into **Extensions → Apps Script** and run `organizeMessagesTabs` once to build `Message Rules` and organize `Messages` without losing any rows. The **Amraust** menu provides **`+ New Scheduled Message`**, **`Manage Scheduled Messages`**, **`+ Add Evergreen Message`**, **`Manage Evergreen Messages`**, **`Edit Category Rules`**, **`Organize & Style Messages Tabs`**, and **`Fix Time Validation`**. *(Legacy `Messages A:C` and `Scheduled ID | Active | Schedule | When | ...` layouts remain supported.)*

Cloudflare watches saved changes (with a 1-minute cron backup), blocks formulas (`=`) in all rows, serves `GET /messages-v2.json` with `ETag`/`304`, and sends a silent `messages_updated` FCM refresh whenever message content changes so closed devices reschedule promptly. Offline the app uses the last valid cached feed, then the [bundled JSON fallback](assets/data/student_messages_fallback.json).

On Home, scheduled announcements appear in Today when there are no active or upcoming classes, or during holidays. They take priority over illustrated evergreen tips and greetings. Scheduled notifications stay in the Notifications Hub for 24 hours with unread dot tracking. When a student signs in or reopens the Android app, it can deliver missed alerts that are still current.

Settings provides two independent switches:
- **Weekend tips and holidays** (`student_messages` quiet channel)
- **Campus announcements** (`student_announcements` standard alert channel)

On Android, **Test student notification** schedules a sample alert 10 seconds later so students can check lock-screen delivery.

To verify locally, run `flutter test test/student_messages_test.dart`.

## Build From Source

```bash
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

Developed by AUST CSE 55.
