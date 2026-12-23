# AUST IUMS

A Flutter Android & Tablet student companion app for **Ahsanullah University of Science & Technology (AUST)** connecting live to [iums.aust.edu](https://iums.aust.edu) and [aust.edu/notice](https://aust.edu/notice).

## Download Android APK (Instant Direct Download)

Click your device architecture below to start downloading the release APK immediately:

| Device Type | Architecture | Size | Instant Download |
|---|---|---:|---|
| **Most Modern Phones & Tablets** *(Recommended)* | `arm64-v8a` | 21.8 MB | [Download AUST IUMS (arm64-v8a).apk](https://github.com/SharifulMihan/AUST_IUMS_APK/raw/refs/heads/main/releases/AUST%20IUMS%20(arm64-v8a).apk) |
| **Older 32-bit Android Phones** | `armeabi-v7a` | 19.9 MB | [Download AUST IUMS (armeabi-v7a).apk](https://github.com/SharifulMihan/AUST_IUMS_APK/raw/refs/heads/main/releases/AUST%20IUMS%20(armeabi-v7a).apk) |
| **Emulators / x86_64 Tablets & Chromebooks** | `x86_64` | 23.1 MB | [Download AUST IUMS (x86_64).apk](https://github.com/SharifulMihan/AUST_IUMS_APK/raw/refs/heads/main/releases/AUST%20IUMS%20(x86_64).apk) |

> **Not sure which one to pick?** Choose **`AUST IUMS (arm64-v8a).apk`** — it works on virtually all Android phones and tablets made since 2017.

## Screenshots

| Sign In | Home Dashboard | Class Routine |
|:---:|:---:|:---:|
| <img src="docs/screenshots/01_login.png" width="240" alt="Sign In" /> | <img src="docs/screenshots/02_home_dashboard.png" width="240" alt="Home Dashboard" /> | <img src="docs/screenshots/03_spring26_routine.png" width="240" alt="Spring 2026 Routine" /> |

| Academic Results (Unlocked) | More & Services | Official 2027 Holidays |
|:---:|:---:|:---:|
| <img src="docs/screenshots/04_results_analytics.png" width="240" alt="Academic Results" /> | <img src="docs/screenshots/05_more_services.png" width="240" alt="More and Services" /> | <img src="docs/screenshots/06_holidays_2027.png" width="240" alt="AUST Holidays 2027" /> |

## Key Features

- **Live IUMS Integration (Option 1 Hybrid Sync):** Signs in through the official IUMS portal in-app, captures the session token encrypted in Android Keystore, and syncs live Student Profile, Gradesheets, Payments, and Notices.
- **6-Department Class Routine & Explorer:** Structured offline-first routine database (`assets/data/aust_routines.json`) covering **BBA, CE, CSE, EEE, IPE & ME** (`ME` Spring 2026 included), with a dedicated **All Department Routines** filter explorer (`tool/convert_routines.dart` and `tool/update_me_routine.dart` to update each semester).
- **CGPA Privacy Lock:** Hides CGPA on Home and locks the Results tab on every launch. New users set a **4-digit PIN** first (stored hashed locally), then devices with real fingerprint hardware offer optional **Fingerprint** unlock shown right beside the PIN box on every unlock.
- **Spring 2026 Exam Countdown & Local Quiz Scheduler:** Live countdowns for Midterm & Semester Final exams plus custom per-account local quiz timers with automatic **24-hour-before** Android push notifications.
- **Official Notices & 2027 Holidays:** Live official notice scraping from `aust.edu/notice` with persistent read state, plus the official 2027 AUST holiday calendar.
- **Tablet & Phone Responsive:** Adaptive bottom navigation with 3D kinetic tab transitions on phones and a `NavigationRail` + 2-column grids on tablets.

## Build From Source

```bash
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

Developed by Terminal_55.
