# IUMS Admin (`admin_app`)

Standalone Flutter Admin APK (`edu.aust.unofficial.aust_iums.admin`) that installs side-by-side with the student app (`edu.aust.unofficial.aust_iums`).

## Features
- **Student Overview:** Real-time anonymous device counts — logged in right now, active in last 24h / 7d, signed out, legacy APKs, per-section breakdown, and app version distribution (no student ID, name, or email stored).
- **Quiz Control:** View, search, and filter quizzes across all sections; create new quizzes (with optional FCM push notification to that section via `POST /admin/quiz/notify`); edit, withdraw/restore, or permanently delete any quiz.
- **Reported Quizzes:** Moderation queue for student-reported quizzes with reason breakdown, one-tap Clear Reports, Withdraw/Restore, and Delete.

## One-Time Setup in Firebase Console
1. Open project **aust-iums-companion** in Firebase Console.
2. Go to **Authentication → Sign-in method** and enable **Email/Password**.
3. Go to **Authentication → Users → Add user** and create your admin email & password. Copy the generated **User UID**.
4. Go to **Firestore Database → Start collection**:
   - Collection ID: `admins`
   - Document ID: `<your admin User UID>`
   - Field: `active` (boolean) = `true`

## Build Release APKs
```bash
cd admin_app
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```
Output APKs:
- `admin_app/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`
- `admin_app/build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk`
- `admin_app/build/app/outputs/flutter-apk/app-x86_64-release.apk`

Copy them into `releases/` as `IUMS Admin (arm64-v8a).apk`, `IUMS Admin (armeabi-v7a).apk`, and `IUMS Admin (x86_64).apk`, then push an `admin-v*` tag (e.g. `admin-v1.0.1`) to publish the GitHub Release via `.github/workflows/release-admin.yml` (`--latest=false`, so the student app's `/releases/latest` feed is unaffected).

> **Release signing:** Copy `key.properties` into `admin_app/android/key.properties` if you want to sign with your release keystore; otherwise Gradle falls back to debug signing for local sideloading.
