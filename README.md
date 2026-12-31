<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo/logo-on-dark.png">
    <img src="assets/logo/logo-on-light.png" width="300" alt="Amraust">
  </picture>
</h1>

<p align="center">
  <strong>An unofficial Android companion for students at Ahsanullah University of Science and Technology (AUST).</strong><br>
  Find your next classroom, check a quiz deadline, catch the bus and review your IUMS results.
</p>

<p align="center">
  <a href="#download">Download</a> ·
  <a href="#app-tour">App tour</a> ·
  <a href="#student-privacy">Student privacy</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#development">Development</a>
</p>

## Download

**[Download the Android APK for most phones and tablets](https://github.com/SharifulMihan/AUST_IUMS_APK/releases/latest/download/app-arm64-v8a-release.apk)** · [Older 32-bit devices](https://github.com/SharifulMihan/AUST_IUMS_APK/releases/latest/download/app-armeabi-v7a-release.apk) · [x86-64 devices](https://github.com/SharifulMihan/AUST_IUMS_APK/releases/latest/download/app-x86_64-release.apk)

> The [published APK](https://github.com/SharifulMihan/AUST_IUMS_APK/releases/latest) is **2.2.0**. This guide covers [Amraust **3.2.0**](pubspec.yaml), so some screens and features are newer than the download.

## App tour

Sign in with your [AUST IUMS](https://iums.aust.edu/) account while online. After the first sync, you can open saved schedules and academic records offline. The screenshots below use fictional student data and sample announcements.

| Home | Routine | Quiz |
|:---:|:---:|:---:|
| <img src="docs/screenshots/02_home_dashboard.png" width="260" alt="Home with a payment deadline, a live lab in room 7B06 and the next classes"> | <img src="docs/screenshots/03_spring26_routine.png" width="260" alt="Daily routine with the current lab, rooms, teachers and remaining time"> | <img src="docs/screenshots/08_quiz.png" width="260" alt="A classmate’s quiz, exam countdowns and the academic calendar"> |

- **Plan your week.** Switch between Day and Week, pinch to zoom, filter by lab group or compare another department’s timetable. Turn on **Live class routine** in Settings to see classes and rooms on your lock screen.
- **Organize quizzes.** Tap **Add quiz** and check the audience. Section sharing is preselected when available. Choose **Only me** for a reminder that stays on your device. Pin, hide or report a shared quiz from its menu.
- **Check your grades.** Open your profile, unlock Results and tap a semester for course grades. Try different grades in the calculator without changing your official results.

| More | Bus kokhon? | Clubs |
|:---:|:---:|:---:|
| <img src="docs/screenshots/05_more_services.png" width="260" alt="More with profile, notices, clubs, holidays, buses and tuition"> | <img src="docs/screenshots/bus.png" width="260" alt="Bus departures from campus with stop search and alert buttons"> | <img src="docs/screenshots/clubs.png" width="260" alt="Club announcements with event times, locations and follow controls"> |

- **Get around campus.** Search by stop, compare trips to or from campus and set a departure alert. Check holidays before planning a trip.
- **Follow campus updates.** Search [official AUST notices](https://aust.edu/notice), follow clubs and set a reminder an hour before an event. Club coordinators can publish posters and announcements.
- **Track tuition.** Review receipts and upcoming fees. Enable reminders a week, three days and one day before a deadline. Pay through the IUMS website.
- **Choose your alerts.** Tap the bell to see announcements, club posts and app updates. In Settings, you can control each category, including separate switches for campus announcements and weekend or holiday tips.

<details>
<summary><strong>See the results lock, semester grades and CGPA calculator</strong></summary>

| PIN or fingerprint | Semester results | Try different grades |
|:---:|:---:|:---:|
| <img src="docs/screenshots/results.png" width="260" alt="Locked Results screen with a four-digit PIN pad and fingerprint option"> | <img src="docs/screenshots/04_results_analytics.png" width="260" alt="Unlocked CGPA, completed credits and GPA by semester"> | <img src="docs/screenshots/calculator.png" width="260" alt="CGPA calculator with editable course grades and a target CGPA option"> |

</details>

<details>
<summary><strong>See the weekly grid, department routines, holidays and tablet layout</strong></summary>

| Week | All departments | Holidays |
|:---:|:---:|:---:|
| <img src="docs/screenshots/07_week.png" width="260" alt="Zoomable weekly timetable with classes arranged by day and hour"> | <img src="docs/screenshots/all-routines.png" width="260" alt="Timetable browser with department, semester and section filters"> | <img src="docs/screenshots/06_holidays_2027.png" width="260" alt="Next holiday countdown and monthly holiday list"> |

![Landscape tablet showing the full weekly grid and navigation rail](docs/screenshots/tablet-week.png)

</details>

<details>
<summary><strong>See sign-in, payments, alerts, settings and dark mode</strong></summary>

| Sign in | Tuition and payments | Dark mode |
|:---:|:---:|:---:|
| <img src="docs/screenshots/01_login.png" width="260" alt="IUMS sign-in with website and password recovery options"> | <img src="docs/screenshots/payments.png" width="260" alt="Tuition balance, due date, IUMS payment link and receipt history"> | <img src="docs/screenshots/more-dark.png" width="260" alt="Campus services in the dark theme"> |

| Notices | Notifications | Settings |
|:---:|:---:|:---:|
| <img src="docs/screenshots/notices.png" width="260" alt="Search and category filters for recent AUST notices"> | <img src="docs/screenshots/notifications.png" width="260" alt="A scheduled routine announcement above university notices and club posts"> | <img src="docs/screenshots/settings.png" width="260" alt="Theme, auto-sync and individual notification switches"> |

</details>

## Student privacy

**Sharing a quiz does not share your grades, payment history or IUMS password with classmates.** Amraust fetches academic records from IUMS and keeps [encrypted offline copies](lib/core/cache/snapshot_cache.dart) of your profile, photo, results and payments on the device.

- **Protect your grades.** A four-digit PIN hides your CGPA and locks Results. Fingerprint unlock is optional. Use your Android screen lock to protect other screens and review which alerts appear on the lock screen.
- **Control saved sign-in.** Signing in with a password enables Auto-sync when the app can save your credentials in [encrypted storage](lib/core/storage/secure_credential_store.dart). Turn off **Settings → Auto-sync** to remove the saved password. Sign out before lending your device to clear the local session and cached records.
- **Understand online checks.** For online PIN checks and bus reminder sync, the app sends your student ID and IUMS session token to a Cloudflare Worker over HTTPS. The Worker checks your identity with IUMS. It stores bus reminders and a verifier derived from your PIN in restricted Firestore records. During password-confirmed PIN recovery, the Worker forwards your password to IUMS without saving it.

<details>
<summary><strong>What else goes online, and who can see it?</strong></summary>

| Feature | Data and access |
|---|---|
| App activity | Firebase creates an anonymous app account. Administrators can see [activity records](lib/core/identity/student_presence_service.dart) such as section, installation ID, platform, app version, sign-in status and last active time. |
| Shared quizzes | The section and administrators can read the quiz details. The app uses a Firebase user ID and a hashed student ID to track ownership. |
| Clubs | The app syncs the list of clubs you follow. Signed-in users can read active posts. Uploaded posters have public URLs. Coordinator records can include student ID, display name and department. |
| Feedback | Administrators can review submissions with section and app version. The Worker can also send your display name and message to the team's private ntfy channel. Leave passwords and PINs out of messages. |

Review the [Firestore access rules](backend/firestore.rules), [PIN handling](backend/worker/src/cgpa-pin.ts) and [bus reminder sync](backend/worker/src/bus-reminders.ts). These describe the safeguards in this source tree. No app can guarantee complete security.

</details>

## How it works

![Amraust gets academic records from AUST, downloads schedules from Cloudflare Pages, sends account checks to Workers and uses Firebase for shared updates and alerts](docs/system.svg)

**When you sign in**, Amraust requests your academic records directly from IUMS. It reads official notices from aust.edu and can use a cached copy from a Cloudflare Worker if that site is unreachable.

**When a timetable changes**, a Cloudflare Worker validates the update and publishes the schedule files to Cloudflare Pages. Firebase Cloud Messaging asks phones to refresh. Amraust checks downloaded files against the published checksums and keeps the last verified copy for offline use.

**When you tap Share with section**, the app saves the quiz to Cloud Firestore. A Worker checks the sender and quiz before asking Firebase Cloud Messaging to alert subscribed classmates. Their apps load the quiz and schedule reminders locally.

**When a campus announcement is due**, the app uses the latest valid message feed from Cloudflare Workers and the Dhaka time zone to decide when to show a Home card, a notification or both. A bundled set of messages is available if there is no cached feed.

## Development

Use Flutter with Dart 3.14 or later in the 3.x series, the Android SDK and JDK 17. Run these commands from the repository root.

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

[Android releases and signing](docs/releasing.md) · [Cloudflare Worker setup](backend/worker/README.md) · [Schedule publishing](aust-iums-data/README.md) · [Student messages](docs/student-messages.md)

Developed by AUST CSE 55. Amraust is an independent student project. For official records and notices, refer to [IUMS](https://iums.aust.edu/) and [AUST](https://aust.edu/notice).
