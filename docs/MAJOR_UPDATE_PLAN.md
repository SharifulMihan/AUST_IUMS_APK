# AUST IUMS Companion — Major Update Plan (v2.0)

> Audience: the AI agent (Gemini) executing this update, and the project owner.
> Execute phases **in order**. Every step lists files, implementation notes, and **acceptance criteria**.
> Do not start a phase until the previous phase's acceptance criteria pass (`flutter analyze` clean + `flutter test` green + manual check).

---

## 0. Current state (audit summary)

| Area | Today | File(s) |
|---|---|---|
| Login | WebView loads IUMS login, polls `sessionStorage` for the token, hands it to `IumsApiClient` | `lib/features/portal/presentation/iums_portal_screen.dart`, `lib/app/providers.dart` (`AppSessionNotifier`) |
| IUMS API | Dio, HTTPS + host allowlist, retries once with `refreshToken` on 401/403 | `lib/core/network/iums_api_client.dart` |
| Session expiry | When the token dies, every provider throws `SessionExpiredFailure` and the user has to log in again | `live_iums_repository.dart` (`_ensureSession`) |
| CGPA / payments | Fetched live every time, **no persistent cache** | `live_iums_repository.dart` (`fetchProfile`, `fetchResults`, `fetchPayments`) |
| Routine | Bundled asset `assets/data/aust_routines.json` + hardcoded `spring26_cse_routine.dart` | `routine_catalog_service.dart` |
| Academic calendar | **Hardcoded** `AustAcademicCalendar` | `lib/features/exams/domain/exam_models.dart` |
| Holidays | **Hardcoded** `AustHolidayCalendar` | `lib/features/holidays/domain/holiday_models.dart` |
| Quizzes | Local only (SharedPreferences per student) + local reminders | `ScheduledQuizzesNotifier` in `providers.dart`, `exam_notification_service.dart` |
| Notices | Scraped from `aust.edu/notice` only while the app is open; no date filter | `lib/core/network/aust_notice_service.dart` |
| Push | None (only local notifications) | — |
| Backend | None. Feedback goes to ntfy.sh; app updates come from GitHub Releases | `feedback_service.dart`, `app_update_service.dart` |

---

## 1. Target architecture (all free tier, no credit card)

```mermaid
flowchart LR
    subgraph Phone["Flutter app"]
        UI[UI / Riverpod]
        Cache[(Encrypted local snapshot cache)]
        LN[Local notifications: quiz, payment, exam]
        FCMc[FCM client]
    end

    IUMS[(iums.aust.edu)]
    AUSTWEB[(aust.edu/notice)]

    subgraph Free["Free cloud"]
        GH["GitHub repo + GitHub Pages: static JSON data"]
        FS[("Firebase Spark: Auth + Firestore + FCM + App Check")]
        CF["Cloudflare Worker (free): cron + push sender"]
    end

    UI <--> Cache
    UI -- "token, only when syncing" --> IUMS
    UI -- "manifest + data JSON" --> GH
    UI <-- "shared quizzes" --> FS
    CF -- "every 6h scrape" --> AUSTWEB
    CF -- "FCM HTTP v1 send" --> FS
    FS -- push --> FCMc
    UI -- "quiz created ping" --> CF
    GH -- "GitHub Action: data updated" --> CF
```

### Why this stack

| Need | Choice | Cost | Why |
|---|---|---|---|
| Static data you publish (routine, calendar, holidays) | **GitHub repo + GitHub Pages** (you already use GitHub for APK releases) | $0 | CDN, HTTPS, version history, edit from your browser, no database reads |
| Shared quizzes (realtime, per section) | **Cloud Firestore (Spark plan)** | $0 (50K reads / 20K writes per day) | Realtime listeners, offline cache, security rules |
| User identity for Firestore | **Firebase Auth – Anonymous** (optionally upgraded to a verified custom token later, see Phase 8) | $0 | No extra login for students |
| Push to closed or logged-out apps | **Firebase Cloud Messaging (topics)** | $0 | Delivered by Google Play Services even when the app is killed |
| Server logic (6-hour notice scraping, sending pushes) | **Cloudflare Workers + Cron Triggers + KV** | $0 (100K requests/day, no card) | Cloud Functions need the Blaze plan (credit card). The Worker sends FCM through the HTTP v1 API using a service account stored as a Worker **secret** |
| Abuse protection | **Firebase App Check (Play Integrity)** + Firestore rules | $0 | Blocks calls that don't come from your genuine APK |

> [!NOTE]
> If you later get a card, you can switch the Worker to Firebase Cloud Functions (Blaze, with a $1 budget alert). The app side doesn't change.

### Key principle: separate the "App session" from the "IUMS session"

- **App session** = the student's identity (ID, name, department, year-semester, section) + a Firebase uid. It lasts **until the user explicitly signs out**. Routine, notices, holidays, calendar, quizzes, payment reminders, and cached CGPA all work **without** a live IUMS token.
- **IUMS session** = the short-lived token (~30 min). It's only needed for a **sync** of CGPA, results, and payments. When it expires, the app keeps working and shows "Last synced 3 days ago · Sync now" instead of logging the user out.

---

## 2. Prerequisites (owner does these manually; the agent should ask the owner and confirm they're done)

1. **Firebase project** `aust-iums-companion` (Spark plan):
   - Add an Android app with the package name from `android/app/build.gradle.kts` (`applicationId`), and add the SHA-1 and SHA-256 of the **release** keystore.
   - Enable **Authentication → Anonymous**.
   - Create a **Firestore** database in `asia-south1` (Mumbai, closest to Dhaka), production mode.
   - Enable **App Check → Play Integrity** (enforce only after Phase 7 testing).
   - Install the CLIs: `dart pub global activate flutterfire_cli`, `npm i -g firebase-tools`, then run `firebase login`.
2. **Service account for push**: Firebase Console → Project settings → Service accounts → *Generate new private key*. **Never commit this file or put it in the app.**
3. **Cloudflare account** (free) + `npm i -g wrangler` + `wrangler login`.
4. **GitHub repo** `SharifulMihan/aust-iums-data` (public) with **GitHub Pages** enabled on the `main` branch.
5. Generate a random 32-byte secret, `ADMIN_PUSH_KEY`, used by GitHub Actions to call the Worker.

---

## 3. Phases and steps

### Phase 1 — Foundation and quick win (item 6: notices limited to 2 weeks)

#### Step 1.1 Add dependencies
- Add to `pubspec.yaml`: `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_messaging`, `firebase_app_check`, `workmanager`, `path_provider`, `uuid`, `json_annotation` (optional).
- Run `flutterfire configure --project=aust-iums-companion --platforms=android`. This generates `lib/firebase_options.dart` and `android/app/google-services.json`, and adds the Google Services Gradle plugin.
- Initialize Firebase in `lib/main.dart` **before** `runApp`: `Firebase.initializeApp`, then `FirebaseAppCheck.activate(androidProvider: kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity)`.
- **Accept:** the app builds and launches; `flutter analyze` is clean.

#### Step 1.2 New folder structure (keep the existing feature-first style)
```
lib/core/cache/           snapshot_cache.dart            (encrypted JSON snapshots)
lib/core/remote_config/   data_manifest_service.dart     (GitHub Pages data)
lib/core/push/            push_service.dart, topic_names.dart
lib/core/notifications/   notification_channels.dart, payment_reminder_service.dart
lib/core/background/      background_tasks.dart          (workmanager entrypoint)
lib/core/identity/        app_identity.dart, section_key.dart
lib/features/quizzes/     data/ shared_quiz_repository.dart, domain/ shared_quiz.dart, presentation/
backend/worker/           Cloudflare Worker (TypeScript)
backend/firestore.rules, backend/firestore.indexes.json, firebase.json
```

#### Step 1.3 Notices: show only the last 14 days (item 6)
- `notice_models.dart`: add `DateTime? publishedAt`.
- `aust_notice_service.dart`: parse `day/month/year` (`DateFormat('d MMM yyyy')`, also handle full month names) into `publishedAt`.
- Add `static List<NoticeItem> filterRecent(List<NoticeItem>, DateTime now, {Duration window = const Duration(days: 14)})`. Keep an item if `publishedAt >= startOfDay(now) - 14d`. **Drop** items whose date can't be parsed, except when *none* parse (layout change); in that case keep the first 10 items so the screen is never empty.
- Apply the filter in `LiveIumsRepository.fetchNotices()` and `DemoIumsRepository`.
- `notices_screen.dart`: empty state "No notices in the last 14 days" + a button "View all on aust.edu" (opens the existing portal WebView with `officialNoticeUrl`).
- Unit tests: `test/notice_filter_test.dart` (boundary at 14 days, unparsable dates, empty fallback).
- **Accept:** a notice dated 15 days ago is hidden, one dated 14 days ago is shown, and the tests pass.

---

### Phase 2 — Session architecture (item 1)

#### Step 2.1 Investigate IUMS token capabilities (research step; record findings in `docs/iums_auth_notes.md`)
- Decode the captured `rawTokenJson`: record `expires_in`, whether there's a `refresh_token`, and how long `IumsEndpoints.refreshToken` keeps working after the 30 minutes are up.
- With Chrome DevTools on `https://iums.aust.edu/ums-web/login/`, record the **login network request** (URL, method, body format, e.g. OAuth `grant_type=password` or a JSON `/login`).
- The result decides Step 2.4: **A) direct API login is possible** or **B) only WebView login works**.

#### Step 2.2 Persistent identity (`lib/core/identity/app_identity.dart`)
- `AppIdentity { studentId, name, department, departmentCode, yearSemester, section, programId, termId }` saved in `AppPreferences` (not secret).
- Saved after the first successful `fetchProfile()`. `AppSessionNotifier.build()` treats "identity exists" as **signed in** even when there's no valid token.
- Add `AuthMode.cachedSession` (the identity is known but the IUMS token is missing or expired).
- `SectionKey.from(identity, termId)` → `"spring2026_cse_3-2_a"` (lowercase, `[a-z0-9_-]` only, FCM-topic safe). Add unit tests covering dept/year/section normalization (e.g. "CSE", "Computer Science & Engineering" → `cse`).

#### Step 2.3 Encrypted snapshot cache (`lib/core/cache/snapshot_cache.dart`)
- Store `profile`, `results` (CGPA), `payments`, and `profilePhoto` as JSON in `flutter_secure_storage` (small items) or an AES-encrypted file in app documents with the key in secure storage (photo). Each snapshot has `{data, syncedAt, schemaVersion}`.
- Add `toJson` to `StudentProfile`, `ResultsSummary`/result models, and `PaymentSummary`/`PaymentRecord` where it's missing.
- Wrap the repository in a new `CachedIumsRepository implements IumsRepository`:
  - `fetchX()` → returns the cache immediately if it's present (stale-while-revalidate). If there's a live token, it refreshes in the background and updates the cache plus a `lastSyncedAt` provider.
  - On `SessionExpiredFailure` during a refresh → **don't** throw to the UI. Set `iumsSessionStateProvider = expired` and return the cache.
  - Throw only when there's no cache **and** no token.
- `providers.dart`: `iumsRepositoryProvider` returns `CachedIumsRepository(LiveIumsRepository(...), SnapshotCache(...))`.
- **Accept:** log in, kill the app, wait over 30 minutes (or clear the token manually) → the app opens straight to Home with CGPA, payments, and routine, and shows a small "Last synced …" chip.

#### Step 2.4 Smooth re-authentication
- **Sync banner/chip** component (`design/components/sync_status_chip.dart`): "Synced 2h ago" / "Session expired · Tap to sync". Tapping it opens `IumsPortalScreen(captureSessionMode: true)` in a **bottom sheet / modal** and returns to the same screen afterwards (don't route to `/login`).
- **If 2.1 = A (direct login API exists):** add an opt-in "Stay signed in (auto-sync)" toggle in More → Security:
  - Credentials are saved via the existing `SecureCredentialStore.saveCredentials` (Android Keystore, already implemented), gated by biometrics (`biometric_auth_service.dart`) when the toggle is turned on.
  - Add `IumsApiClient.silentLogin()`. On a 401 where the refresh fails → silent login once → retry. Never log credentials; never send them anywhere except `iums.aust.edu`.
- **If 2.1 = B:** keep the one-tap WebView re-login and pre-fill the student ID via JavaScript (never the password unless the user opted in).
- `signOut()` must clear the identity, snapshot cache, credentials, FCM section topics, and scheduled payment reminders.

#### Step 2.5 Smart sync policy (CGPA and payments change ~twice per 6 months)
- Auto-refresh in the foreground only if `syncedAt` is older than **24h** *or* we're inside a "sync window" from the data manifest (Phase 3, `syncWindows: [{from,to,reason}]`, e.g. result publication and semester start).
- The pull-to-refresh / "Sync now" button always refreshes.
- Inside a sync window, the Worker can send a `sync_nudge` push ("Results may be published, open the app to sync your CGPA").
- **Accept:** no IUMS request is made on a normal app open within 24h of the last sync (check with the Dio log interceptor in debug builds).

---

### Phase 3 — Remote data pipeline you control (item 5)

#### Step 3.1 Data repo layout (`aust-iums-data`, served by GitHub Pages)
```
manifest.json
routines/spring2026.json        (same schema as assets/data/aust_routines.json)
calendar/spring2026.json        (midterm, final, breaks, PL, result date, next term start)
holidays/2027.json
schemas/*.schema.json           (JSON Schema for each file)
.github/workflows/publish.yml
```
`manifest.json`:
```json
{
  "schemaVersion": 1,
  "currentTermId": "spring2026",
  "minAppVersion": "2.0.0",
  "files": {
    "routine":  { "path": "routines/spring2026.json", "version": 3, "sha256": "…" },
    "calendar": { "path": "calendar/spring2026.json", "version": 1, "sha256": "…" },
    "holidays": { "path": "holidays/2027.json",       "version": 1, "sha256": "…" }
  },
  "syncWindows": [{ "from": "2027-05-20", "to": "2027-06-10", "reason": "results" }],
  "updatedAt": "2026-12-23T12:00:00Z"
}
```

#### Step 3.2 App side: `DataManifestService`
- Base URL `https://sharifulmihan.github.io/aust-iums-data/`. Use its own Dio with an HTTPS + host allowlist (same pattern as `IumsApiClient`).
- On app start (at most once every **6h**, or when a `data_updated` silent push arrives):
  1. Fetch `manifest.json` (5s timeout).
  2. For each file whose `version` is newer than the cached one → download → verify `sha256` → parse/validate → write to app documents.
  3. Resolution order: **downloaded cache → bundled asset (fallback) → empty state**.
- Refactor:
  - `RoutineCatalogService.loadCatalog()` → takes a `DataSource` (remote cache first, then `assets/data/aust_routines.json`). Delete `spring26_cse_routine.dart` once the catalog covers CSE.
  - `AustAcademicCalendar` → `AcademicCalendar.fromJson`, exposed through `academicCalendarProvider` (FutureProvider). Keep the static data only as the bundled fallback `assets/data/calendar_fallback.json`.
  - `AustHolidayCalendar` → same pattern: `holidaysProvider`, `assets/data/holidays_fallback.json`.
  - Update `home_screen.dart`, `exams_screen.dart`, `exam_countdown_card.dart`, and `holidays_screen.dart` to read from the providers.
- If `minAppVersion` > the app's version → show the existing update sheet (`app_update_sheet.dart`).
- **Accept:** changing a holiday name in the repo and pushing → the app shows the new name after a restart (or within seconds with the silent push from 3.3), with no new APK.

#### Step 3.3 Owner publishing workflow (every 6 months / yearly)
- `publish.yml` (GitHub Action on push to `main`):
  1. Validate every JSON file against `schemas/` (`ajv-cli`). **Fail the build on invalid data**, so a broken file never reaches students.
  2. Recompute `sha256`, auto-bump `version` for changed files, and commit `manifest.json`.
  3. `curl -X POST $WORKER_URL/admin/data-updated -H "Authorization: Bearer $ADMIN_PUSH_KEY"` → the Worker sends a silent FCM `data_updated` to topic `all_users`.
- Optional, easier editing: a **Google Sheet** per dataset + `tools/sheet_to_json.py` (in the data repo) that converts CSV exports to the JSON schema. The owner's routine is: *edit the sheet → run the script (or paste the CSV) → commit*.
- Document the routine in `aust-iums-data/README.md`: "New semester checklist" (routine, calendar, `currentTermId`, `syncWindows`) and "New year checklist" (holidays).

---

### Phase 4 — Push notification infrastructure (item 3)

#### Step 4.1 Notification channels (`notification_channels.dart`)
| Channel id | Name | Importance |
|---|---|---|
| `notices` | AUST Notices | default |
| `quizzes` | Section Quizzes | high |
| `payments` | Payment Due Alerts | high |
| `exams` | Exams & Quiz Reminders (existing) | high |
| `sync` | Sync & Data Updates | low |

- Create them at startup. Request `POST_NOTIFICATIONS` (Android 13+) after first login with a short explanation dialog (not on cold start).

#### Step 4.2 `PushService` (`lib/core/push/push_service.dart`)
- `FirebaseMessaging.onBackgroundMessage(top-level handler)` registered in `main.dart`.
- Topics:
  - `all_users`: subscribed on first launch, **even when logged out**. Used for notices, data updates, and sync nudges.
  - `sec_<sectionKey>`: subscribed when the identity is known; unsubscribe the old topic when the section or term changes, and on sign-out.
- Message types (`data.type`): `notice`, `quiz_new`, `quiz_withdrawn`, `data_updated`, `sync_nudge`.
- Foreground messages → show a local notification through `flutter_local_notifications` in the right channel. Background `data_updated` → trigger `DataManifestService.refresh()`.
- Tapping a notification → deep link via `go_router` (`/notices`, `/home?quiz=<id>`, `/payments`).
- Suppress a `quiz_new` notification if `data.createdByUid == FirebaseAuth.currentUser.uid`.
- Settings toggles in `more_screen.dart` for each category (subscribe/unsubscribe topics or locally suppress).

#### Step 4.3 Cloudflare Worker (`backend/worker/`, TypeScript, `wrangler.toml`)
- Secrets (`wrangler secret put`): `FCM_SERVICE_ACCOUNT_JSON`, `ADMIN_PUSH_KEY`, `FIREBASE_PROJECT_ID`.
- KV namespace `STATE`: `lastNoticeIds` (array of the 50 latest IDs), and quiz push de-duplication keys.
- **Cron `0 */6 * * *`** → fetch `https://aust.edu/notice` → parse `.single_notice_wrapper` (port the logic from `aust_notice_service.dart`) → new IDs that are not in KV **and** dated within 14 days → one FCM message per new notice (max 3, then a single summary message) to topic `all_users` → update KV. The **first run** only seeds KV (no push storm).
- FCM sending: build a JWT signed with RS256 from the service account (WebCrypto) → exchange it at `oauth2.googleapis.com/token` (cache the access token in KV for 50 min) → `POST https://fcm.googleapis.com/v1/projects/{id}/messages:send`.
- `POST /quiz/notify` body `{sectionKey, quizId}` with header `Authorization: Bearer <Firebase ID token>`:
  1. Verify the ID token (Google JWKs, `aud` = project id, `iss`).
  2. Read the quiz doc through the Firestore REST API (using the service account) and confirm `createdByUid == token.uid`, `status == active`, and that it was created less than 10 minutes ago.
  3. De-duplicate via KV `quizpush:<quizId>`. Rate limit: 10 notifies per uid per day (KV counter).
  4. Send to topic `sec_<sectionKey>`: "New quiz added: <Subject> · <date time>. Added by a classmate."
- `POST /admin/data-updated` (needs `ADMIN_PUSH_KEY`) → silent push to `all_users`.
- Daily cron `0 3 * * *` → delete Firestore quizzes whose `dateTime` is more than 2 days in the past (cleanup).
- Add the backup client path: workmanager periodic task every 6h (`background_tasks.dart`) that fetches notices and shows local notifications for IDs not seen yet. It's **disabled by default** and only runs if FCM token retrieval fails (devices without Play Services).
- **Accept:** force-stop is *not* used, the app is swiped away and logged out → a test notice (call the Worker's debug endpoint, protected by the admin key, or point it at a fixture) appears in the notification panel.

---

### Phase 5 — Shared section quizzes (item 2)

#### Step 5.1 Data model (Firestore)
```
sections/{sectionKey}/quizzes/{quizId}
  subjectName: string (1..60)
  topic: string (0..120)
  dateTime: timestamp           (must be in the future, < 120 days ahead)
  createdByUid: string
  createdAt: serverTimestamp
  status: "active" | "withdrawn"
  withdrawnAt: timestamp?
  reportCount: int
sections/{sectionKey}/quizzes/{quizId}/reports/{uid}
  reason: "wrong_date" | "duplicate" | "fake" | "other", createdAt
users/{uid}
  sectionKey, quizCreatesToday, quizCreateDay (yyyy-mm-dd)
```
- Personal state stays **local** (SharedPreferences, per student, like today): `hiddenQuizIds`, `pinnedQuizzes` (full snapshot copies), `myCreatedQuizIds`.

#### Step 5.2 Firestore security rules (`backend/firestore.rules`), deploy with `firebase deploy --only firestore:rules,firestore:indexes`
Rules must enforce:
- Every read/write requires `request.auth != null` (App Check enforced in the console).
- Read quizzes only in `users/{uid}.sectionKey == sectionKey` (look up the user doc with `get()`).
- **Create:** `createdByUid == request.auth.uid`, `status == 'active'`, `reportCount == 0`, field types and lengths valid, `dateTime > request.time`, and the user's daily create count is under 10 (use `getAfter` on `users/{uid}` in the same batch).
- **Update by creator:** only `status: active → withdrawn` + `withdrawnAt`.
- **Update by others:** only `reportCount` +1, and only if `reports/{uid}` is created in the same batch (`existsAfter`) and didn't exist before (one report per student).
- No deletes from clients (the Worker cleans up).
- `users/{uid}`: the owner only; `sectionKey` must match the regex `^[a-z0-9_-]{5,40}$`.
- Write rules unit tests with `@firebase/rules-unit-testing` in `backend/test/` and run them on the emulator.

#### Step 5.3 `SharedQuizRepository` + merged quiz state
- `watchSectionQuizzes(sectionKey)` → snapshot listener: `status == 'active' && dateTime >= now`, ordered by `dateTime`, limit 30 (add the composite index to `firestore.indexes.json`).
- Rewrite `ScheduledQuizzesNotifier` into a combined `homeQuizzesProvider` that merges:
  1. **Private quizzes** (existing local ones, still supported: "Only me" option).
  2. **Shared active quizzes** from Firestore, minus `hiddenQuizIds`.
  3. **Pinned snapshots** whose remote doc is withdrawn or gone (shown with the label "Removed by the original poster · kept because you pinned it").
- Extend `ScheduledQuiz` with `source: private | shared | pinned`, `remoteId`, `sectionKey`, `isMine`, `reportCount`, `isPinned`. Keep `encodeList`/`decodeList` backward compatible (default `source = private`).
- **Withdraw rule (owner's requirement):** when the creator removes a quiz, set `status = withdrawn` → it disappears for everyone **except** students who pinned it (they keep their local snapshot). Local reminders for the quiz are cancelled for non-pinners on the next sync.
- Auto-hide: if `reportCount >= 3`, hide it for everyone except the creator (who sees "Reported by classmates, please verify").
- Reminders: `examNotificationService.syncReminders` receives the merged visible list (shared quizzes included), so classmates get the same countdown alarms.

#### Step 5.4 UI (`exam_countdown_card.dart`, the add-quiz sheet, `home_screen.dart`)
- Add-quiz sheet: a segmented control **"Share with my section (recommended)" / "Only me"**, the target section shown read-only ("CSE · 3-2 · A"), and a duplicate warning if a shared quiz exists for the same subject within ±2h ("Already added by a classmate. Pin it instead?").
- Shared quiz card: a small hint chip `👥 Added by a classmate from your section` (`Added by you` for the creator). Overflow menu:
  - **Pin** / Unpin
  - **Hide from my home** (local only, with an Undo snackbar)
  - **Report…** (choose a reason → confirmation)
  - Creator only: **Remove for everyone** (confirmation dialog explains that pinned copies stay)
- After a successful create → call the Worker's `/quiz/notify` (fire-and-forget; retry once).
- Offline: Firestore offline persistence is on by default; show a "Pending upload" state until the server acknowledges.
- **Accept (two test phones, same section key):** A adds → B gets a push and sees the card with the hint. B pins it. C (third phone/emulator) doesn't pin. A removes → C's card disappears, B's stays with the "removed by poster" label. B hides a different quiz → it's hidden only on B.

---

### Phase 6 — Payment due alerts (item 4)

#### Step 6.1 Parse due dates
- `PaymentRecord`: add `DateTime? dueDate` parsed from `payBefore` / `dueDateLabel` (support ISO strings, `dd/MM/yyyy`, `dd-MMM-yyyy`, and epoch ms). Add `String stableKey` (receipt number or `semester|title|amount`). Unit tests for every format.
- Categorize: `semesterFee`, `transportFee`, `other` (keyword match on title: "transport", "bus" → transport).

#### Step 6.2 `PaymentReminderService` (`lib/core/notifications/payment_reminder_service.dart`)
- Runs after every successful payments sync (in `CachedIumsRepository`) **and** on app start using cached data.
- **New due detection:** compare the due `stableKey`s with the previous snapshot. New ones → immediate notification "New semester fee due: ৳X, pay before DD MMM" (channel `payments`) + add to `unseenDueKeys`.
- **Deadline reminders:** for each due with a future `dueDate`, schedule `zonedSchedule` notifications at **09:00 Asia/Dhaka** on D-7, D-3, and D-1 (skip offsets already in the past; if a due appears with less than 7 days left, schedule only the remaining ones). Use deterministic IDs (`hash(stableKey + offset) & 0x7fffffff`), inexact mode (`AndroidScheduleMode.inexactAllowWhileIdle`, no exact-alarm permission needed).
- **Cancel** all reminders for a key when the next sync shows it paid or no longer due. Notification text: "…If you've already paid, open the app to refresh." Add an action button **"I've paid"** → cancels the remaining reminders for that key locally and marks it to re-check on the next sync.
- If the due date can't be parsed → only the "new due" notification + red dot, no countdown reminders.
- Persist the schedule state in prefs so reboots are handled (`flutter_local_notifications` reschedules on boot via its boot receiver; verify `RECEIVE_BOOT_COMPLETED` in the manifest).

#### Step 6.3 Red dot on the Payment tab
- `unseenDuesCountProvider` (from `unseenDueKeys`) → `Badge` on the Payments destination in `app_shell.dart` (same pattern as `unreadNoticeCountProvider`).
- Opening `payments_screen.dart` marks the keys as seen. Highlight newly added dues with a "NEW" chip and show "Due in N days" with a color scale (≤3 days red, ≤7 amber).
- **Accept:** use the demo repository with an injected due 8 days out → 3 pending notifications are scheduled (check `pendingNotificationRequests()` in a debug screen/log); marking it paid → 0 pending; the red dot appears on new dues and clears after viewing.

---

### Phase 7 — Security, privacy, QA, release

1. **Privacy:** Firestore never stores student ID, name, or email; only the Firebase uid and the section key. Update the in-app Privacy section in More: what's shared (quiz subject/time) and what isn't.
2. **Secrets:** confirm that no service account, admin key, or Worker secret is in the repo or APK (`git grep -i "private_key"` must return nothing). Add `backend/worker/.dev.vars` and `*.json` keys to `.gitignore`.
3. **App Check:** register the debug token for test devices → switch Firestore to **Enforced** in the console.
4. **R8/ProGuard:** check `proguard-rules.pro` for Firebase/Gson keep rules if a release build crashes.
5. **Tests:** unit (notice filter, section key, payment date parse, reminder scheduling math, quiz merge logic), Firestore rules tests, and a widget test for the shared quiz card states.
6. **Manual matrix:** logged out / cached session / live session × app foreground / background / swiped away, on Android 10, 13, and 14+. Also Xiaomi/Oppo battery optimization: add a one-time tip "Allow background activity for reliable reminders".
7. **Migration for existing users (v1.0.3 → v2.0):** keep existing local quizzes as `private`, keep saved tokens, and build the identity from the first profile fetch. No forced logout.
8. Bump `version: 2.0.0+5`, update the GitHub release notes, and publish the APK through the existing `AUST_IUMS_APK` pipeline.

### Phase 8 — Optional hardening (after v2.0 is stable)
- **Verified section identity:** the Worker exposes `/auth/exchange`. The app sends the IUMS access token once, the Worker calls the IUMS profile endpoint to read the real department/semester/section, then mints a **Firebase custom token** with claims `{sectionKey}` (the token is never stored). Firestore rules then use `request.auth.token.sectionKey` instead of the user doc, so students can't post into other sections. Check first that IUMS is reachable from Cloudflare IPs.
- Move feedback from ntfy.sh into Firestore `feedback/` (or keep ntfy).
- Admin mini-dashboard (a simple web page on GitHub Pages using Firebase Auth with your Google account) to review reported quizzes.

---

## 4. Free-tier capacity check (approximately 3,000 active students)

| Resource | Estimated daily usage | Free limit |
|---|---|---|
| Firestore reads | 3,000 users × 4 opens × ~8 docs ≈ 96K **worst case**; realistically ~30K with offline cache and `limit(30)` | 50K/day. ⚠️ Watch this: use the cache, `limit`, and only the `dateTime >= now` filter |
| Firestore writes | under 500 | 20K/day |
| FCM | unlimited | free |
| Cloudflare Worker requests | ~4 cron runs + ≤ 1K quiz notifies | 100K/day |
| GitHub Pages bandwidth | manifest ~1 KB × 12K/day ≈ 12 MB | 100 GB/month (soft limit) |

> [!WARNING]
> If Firestore reads get close to 50K/day, reduce them by only attaching the quiz listener while Home is visible, and use `GetOptions(source: Source.cache)` before the server fetch.

---

## 5. Execution order checklist (for the Gemini agent)

- [x] P0 Owner confirms the prerequisites in §2
- [x] 1.1 Dependencies + Firebase init
- [x] 1.2 Folder structure
- [x] 1.3 Notices limited to 14 days + tests
- [x] 2.1 IUMS auth research → `docs/iums_auth_notes.md` (**confirmed: Option A**)
- [x] 2.2 AppIdentity + SectionKey + tests
- [x] 2.3 Snapshot cache + CachedIumsRepository
- [x] 2.4 Sync chip + re-auth flow (Option A)
- [x] 2.5 Smart sync policy
- [x] 3.1 Create the data repo + schemas (owner pushes)
- [x] 3.2 DataManifestService + refactor routine/calendar/holidays
- [x] 3.3 GitHub Action publish workflow + README checklists
- [x] 4.1 Notification channels + permission flow
- [x] 4.2 PushService + topics + deep links + settings toggles
- [x] 4.3 Cloudflare Worker (notices cron, quiz notify, admin data push, cleanup)
- [x] 5.1–5.2 Firestore model + rules + rule tests
- [x] 5.3 SharedQuizRepository + merged provider
- [x] 5.4 Quiz UI (share, pin, hide, report, remove for everyone)
- [ ] 6.1–6.3 Payment parsing, reminders (D-7/3/1), red dot *(deferred by owner for post-v2.0)*
- [x] 7 Security / privacy / ProGuard / v2.0.0+5 prep *(owner final step: add `android/key.properties`, build signed split APKs, push `aust-iums-data`, enforce App Check after device smoke test)*
- [ ] 8 Optional hardening

### Rules for the executing agent
- Follow the existing style: Riverpod `Notifier`/`FutureProvider`, the `material_ui` package, design tokens in `lib/design/`, and `AppFailure` types.
- Never widen the `IumsApiClient` host allowlist; new hosts get their **own** Dio instance with their own allowlist.
- Never send IUMS credentials anywhere except `iums.aust.edu` (Phase 8 sends only the short-lived **token**, and only after the owner approves).
- Run `flutter analyze` and `flutter test` after each step; commit after each step with message `feat(v2): <step id> <summary>`.
- If a step needs an owner action (console clicks, secrets, pushing the data repo), stop and ask.

---

## 6. Open decisions for the owner
1. Card available? If yes, Cloud Functions (Blaze, $1 budget alert) can replace the Cloudflare Worker. **Decided: Cloudflare Worker (free tier, no card).**
2. Is an opt-in "Stay signed in" with saved credentials (Keystore + biometric) acceptable to you and your students? It's the only way to sync CGPA and payments without a manual re-login. **Decided: Yes (opt-in, Android Keystore + biometric).**
3. Report threshold for auto-hiding a shared quiz. **Decided: 3.**
4. Should "Share with my section" be the default when adding a quiz? **Decided: Yes.**
