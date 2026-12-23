# IUMS Admin (`admin_app`)

Standalone Flutter Admin APK (`edu.aust.unofficial.aust_iums.admin`) that installs side-by-side with the student app (`edu.aust.unofficial.aust_iums`).

> Admin APKs are distributed privately through **Vercel Blob** (`aust-iums-admin-apks`) behind Firebase Admin auth at `https://aust-iums.vercel.app` — never committed to the public GitHub repo.

## Features
- **Student Overview:** Real-time anonymous device counts — logged in right now, active in last 24h / 7d, signed out, legacy APKs, per-section breakdown, and app version distribution (no student ID, name, or email stored).
- **Quiz Control:** View, search, and filter quizzes across all sections; create new quizzes (with optional FCM push notification to that section via `POST /admin/quiz/notify`); edit, withdraw/restore, or permanently delete any quiz.
- **Reported Quizzes:** Moderation queue for student-reported quizzes with reason breakdown, one-tap Clear Reports, Withdraw/Restore, and Delete.
- **Private Auto In-App Updates:** Authenticates with the signed-in admin's Firebase ID token against `https://aust-iums.vercel.app/api/admin/update` and streams the matching ABI APK from `/download/admin/{arch}` with SHA-256 and signing-certificate verification.

## One-Time Setup in Firebase Console
1. Open project **aust-iums-companion** in Firebase Console.
2. Go to **Authentication → Sign-in method** and enable **Email/Password**.
3. Go to **Authentication → Users → Add user** and create your admin email & password. Copy the generated **User UID**.
4. Go to **Firestore Database → Start collection**:
   - Collection ID: `admins`
   - Document ID: `<your admin User UID>`
   - Field: `active` (boolean) = `true`

## Build & Publish Private Release to Vercel Blob
```bash
cd admin_app
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```
From the repo root, stage the 3 split APKs and `admin-latest.json` into `admin_app/build/vercel_blob_upload/admin/` (gitignored):
```bash
dart run tool/generate_admin_release_manifest.dart --notes-file path/to/notes.md
```
Upload all 4 files into private Vercel Blob (`admin/` prefix):
```bash
BLOB_READ_WRITE_TOKEN=<token> node tool/publish_admin_blob.mjs
```
> **Release signing:** Copy `key.properties` into `admin_app/android/key.properties` if you want to sign with your release keystore; otherwise Gradle falls back to debug signing for local sideloading. Keep the same signing certificate across releases so in-app upgrades install cleanly in-place.
