# Full-Stack Engineering & UI/UX Audit Report: Amraust Student App, IUMS Admin App & Server Delivery System

> **Generated:** 2026-12-26  
> **Purpose:** Actionable, self-contained audit report ready to hand directly to an AI coding assistant (e.g., GPT / Codex / Claude) or engineering team to diagnose, fix, and verify every issue end-to-end.

---

## 0. Project & Workspace Context

| Component | Local Path | Version / Stack |
|---|---|---|
| **Student App (`aust_iums` / "amraust")** | `d:\AndroidProjects\Test` | `3.2.0+15` · Flutter (Riverpod, GoRouter, Dio, WebView, Firebase Auth/Firestore/FCM/App Check, Workmanager, `flutter_local_notifications`, `flutter_secure_storage`) |
| **Admin App (`aust_iums_admin` / "IUMS Admin")** | `d:\AndroidProjects\amraustAdmin` | `1.4.0+7` · Flutter (Riverpod, Firebase Auth/Firestore/App Check, Dio, private Vercel Blob updater) |
| **Cloudflare Worker Backend** | `d:\AndroidProjects\Test\backend\worker` | TypeScript · KV (`STATE`) · Crons (`0 */6 * * *`, `0 3 * * *`) · FCM HTTP v1 · Firestore REST API |
| **Firestore Security Rules & Indexes** | `d:\AndroidProjects\Test\backend\firestore.rules`, `backend\firestore.indexes.json` | Cloud Firestore (`asia-south1`, project `aust-iums-companion`) |
| **OTA Static Data Repository** | `d:\AndroidProjects\Test\aust-iums-data` | GitHub Pages JSON (`manifest.json`, `routines/`, `calendar/`, `holidays/`, `schemas/`, `.github/workflows/publish.yml`) |
| **Student APK Release Pipeline** | `d:\AndroidProjects\Test\.github\workflows\release.yml`, `releases\latest.json` | Split APKs via GitHub Releases (`SharifulMihan/AUST_IUMS_APK`) |
| **Admin Private Update Portal** | `https://aust-iums.vercel.app` *(server source NOT in workspace)* | Vercel Blob private storage (`admin/admin-latest.json`, `/api/admin/update`, `/download/admin/{arch}`) |

---

## Executive Health Summary

| Subsystem | Status | Key Verdict |
|---|---|---|
| **IUMS Sync & Encrypted Cache** | **Critical Risk** | Stale-while-revalidate architecture is solid, **but** an unthrottled background loop continuously scrapes `aust.edu/notice`, and IUMS 5xx outages overwrite cached CGPA/payments with `0.00` / `0 BDT`. |
| **OTA Static Data Delivery (`aust-iums-data`)** | **Broken End-to-End** | JSON schema mismatch (`name` vs `program`), CRLF/LF SHA-256 mismatch, and an out-of-scope GitHub Actions `if:` expression prevent OTA updates and `data_updated` pushes from ever reaching students. |
| **FCM Push & Local Reminders** | **Partially Broken** | Top-level FCM `notification` payloads bypass all background mute toggles, signed-out silence, and creator self-suppression; 3 advertised Settings toggles (`Payments due`, `Results & data`, `App updates`) have no sender implementation. |
| **Admin Management System (`amraustAdmin`)** | **Incomplete & Truncated** | Mis-ordered/capped Firestore queries (`orderBy('lastSeenAt').limit(500)`, `orderBy('dateTime').limit(300)`) hide legacy devices and future/reported quizzes; no UI exists for Feedback, Notices, OTA Data, or Poster inspection. |
| **Firestore Security & Identity** | **Moderate Risk** | Field validation is thorough, **but** Anonymous Firebase Auth allows trivial UID-cycling to bypass daily quiz/report/feedback limits and permanently inflates club `followerCount`. |
| **Amraust v3.2 UI/UX Design** | **Strong Base, Key Rough Edges** | Clean typography and flat token system, **but** broken deep-links, missing Android status-bar/3-button nav insets, opaque overlapping lab/major slots in Week Grid, and fast 2s carousel motion hurt usability. |

---

## Part 1 — Server Data Delivery, Backend Worker & Security Audit

### 1.1 Broken OTA Static Data Pipeline (`aust-iums-data` → Worker → Student App)

#### [P0-1] CI Schema Validation Fails 100% of Runs
- **Files:** `aust-iums-data/schemas/routine.schema.json:13-16`, `aust-iums-data/routines/spring2026.json:1`, `aust-iums-data/.github/workflows/publish.yml:29-33`, `lib/features/shared/data/routine_catalog_service.dart:292`
- **Root Cause:** `routine.schema.json` requires `"required": ["code", "name", "semesters"]`, whereas `routines/spring2026.json` (and `DepartmentRoutine.fromJson`) uses `"program"` and `"term"` with no `"name"` key. `ajv validate` fails on every push before `update_manifest.mjs` or `git push` can run.
- **Fix:** Update `routine.schema.json` to match the real schema (`program`, `term`, optional `id` on semesters, `schemaVersion` on root) or migrate data + parser consistently. Add a CI/test check validating bundled `assets/data/*.json` against `aust-iums-data/schemas/*.json`.

#### [P0-2] CRLF vs LF SHA-256 Digest Mismatch Rejects Remote Datasets
- **Files:** `aust-iums-data/manifest.json:11-20`, `lib/core/remote_config/data_manifest_service.dart:359-386`
- **Verified Disk Hashes (CRLF on Windows):**
  - `calendar/spring2026.json`: `DB370EC19F4B8DC23E4D7F9A395DE4D67695CBA4B3E1237BE20557B437291179`
  - `holidays/2027.json`: `2114B10F3FC25F29459F9E43B97A9BC2144DE13F3FAF0B62967E7446A903BB5E`
  - `routines/spring2026.json`: `038B3A4F7874A4032C007E82FD204E64E7D0DF3B33A0B8363F46A6032AFA2ABF`
- **Root Cause:** `manifest.json` commits Windows CRLF SHA-256 hashes for `calendar/spring2026.json` and `holidays/2027.json`. GitHub Pages serves LF-normalized bytes, so `DataManifestService._downloadVerifyAndValidate` rejects both files on hash mismatch — yet line `359` still calls `setLastManifestFetchAt(now)`, suppressing retries for 6 hours.
- **Fix:** Add `.gitattributes` with `* text=auto eol=lf` in `aust-iums-data/`, re-normalize line endings to LF, recompute `manifest.json` SHA-256 digests in CI on Linux, and only update `lastManifestFetchAt` when downloads succeed (or use shorter backoff on failure).

#### [P0-3] Silent `data_updated` Push Step in GitHub Actions Never Executes
- **Files:** `aust-iums-data/.github/workflows/publish.yml:63-73`, `lib/core/remote_config/data_manifest_service.dart:251`
- **Root Cause:** `if: env.WORKER_URL != '' && env.ADMIN_PUSH_KEY != ''` references step-level `env:` variables, which are out of scope in GitHub Actions step `if:` expressions (always evaluate to `''` → `false`). Even once fixed, firing `/admin/data-updated` immediately after `git push` races GitHub Pages deploy propagation (30–90s) and Fastly CDN caching, while `DataManifestService.refresh(force: true)` sends no cache-busting query string or `Cache-Control: no-cache`.
- **Fix:** Move `WORKER_URL` and `ADMIN_PUSH_KEY` to job-level `env:` (or use a step output / `workflow_run` triggered after `pages-build-deployment` succeeds). In `DataManifestService.refresh(force: true)`, append `?t=<epochSec>` and send `Cache-Control: no-cache`.

---

### 1.2 Push Delivery & Cloudflare Worker Defects

#### [P0-4] FCM `notification` Payload Defeats Background Mute Toggles, Sign-Out Silence & Self-Quiz Suppression
- **Files:** `backend/worker/src/fcm.ts:24-44`, `lib/core/push/push_service.dart:16-33`, `176-237`, `362-366`
- **Root Cause:** `PushService.syncTopics` keeps `TopicNames.allUsers` subscribed permanently (even when signed out or when categories are toggled off in Settings) relying on client-side filtering. Because `sendFcmTopicMessage` attaches a top-level `message.notification = { title, body }`, Android Play Services renders notifications directly in the OS tray whenever the app is backgrounded or killed — bypassing `firebaseMessagingBackgroundHandler`, ignoring mute toggles, notifying signed-out devices, and notifying quiz creators of their own quiz if they background the app within 1–3s of posting.
- **Fix:** Either:
  1. Split `all_users` into per-category FCM topics (`notices_all`, `app_updates_all`, `sync_updates_all`) so Settings toggles and sign-out truly unsubscribe server-side, AND/OR
  2. Switch `quiz_new` (and muted-capable notifications) to data-only high-priority messages rendered via `flutter_local_notifications` inside `firebaseMessagingBackgroundHandler` so `createdByUid == currentUid` and local mute prefs work in all app states (note: verify OEM battery optimization trade-offs on Xiaomi/Oppo/Realme).

#### [P1-1] Notice Cron Push Races Stale `/notices` KV & Edge Cache + Uses Blockable User-Agent
- **Files:** `backend/worker/src/notices.ts:43-81`, `229-316`, `backend/worker/src/index.ts:469-482`
- **Root Cause:** `getOfficialNotices` uses `BROWSER_USER_AGENT` to bypass WAF blocks and caches notices in KV (`cachedNoticesPayload_v1`) for 15m + `Cache-Control: public, max-age=300`. However, `checkAndPushNewNotices` (6h cron) sends `'User-Agent': 'AUST-IUMS-Worker/2.0'` and **never updates or invalidates `KV_CACHED_NOTICES` / `KV_STALE_NOTICES`** when pushing new notices — so students tapping a fresh `"New AUST Notice"` push receive stale pre-notice JSON from `/notices`.
- **Fix:** Reuse `BROWSER_USER_AGENT` in `checkAndPushNewNotices`, update `KV_CACHED_NOTICES` and `KV_STALE_NOTICES` whenever fresh notices are parsed in the cron job, and consider lowering `Cache-Control` or busting `/notices?t=...` on notification tap.

#### [P1-2] Unwired Notification Pipelines Advertised in UI
- **Files:** `lib/features/settings/presentation/settings_screen.dart:546-595`, `lib/core/push/topic_names.dart:27-36`, `backend/worker/src/index.ts:231-285`
- **Gaps:**
  - **Payments due (`7, 3 and 1 day before`):** Toggle and channel (`NotificationChannels.payments`) exist, but no local alarm scheduler or worker sender exists.
  - **Results & data (`New results, new semester routine`):** No sender emits `sync_nudge`, and `data_updated` never posts a user-visible notification when a routine/calendar updates.
  - **App updates (`app_update`):** Handled in `PushService` and `SettingsScreen`, but neither `release.yml` nor the Worker broadcasts `type: 'app_update'`.
  - **Quiz withdrawal (`quiz_withdrawn`):** Neither direct Firestore withdrawal nor Worker `/quiz/withdraw` sends a `quiz_withdrawn` push, and `firebaseMessagingBackgroundHandler` does not cancel local alarms — so classmates still wake up to 3-day / 24-hour alarms for withdrawn quizzes unless they open the app first.
- **Fix:** Implement the missing local schedulers and Worker broadcasts, or hide/label unshipped toggles honestly until wired.

#### [P1-3] Worker Firestore Transaction, Cleanup & Observability Limits
- **Files:** `backend/worker/src/firestore.ts:118-167`, `236-271`, `backend/worker/src/clubs.ts:2758-2922`, `backend/worker/src/index.ts:25`, `135-151`, `backend/scripts/seed-clubs.mjs:113-131`, `backend/worker/wrangler.toml:14-15`
- **Defects:**
  1. `cleanupExpiredQuizzes` caps at `limit: 100`/day without looping until drained and **never deletes `quizOwners/{quizId}`** (unbounded Firestore doc leak).
  2. `quizOwners/{quizId}` is only written inside `handleQuizNotify` (`/quiz/notify`), which rejects quizzes older than `MAX_QUIZ_AGE_MS` (10 min) or rate-limited (`429`). Transient/offline delays permanently break ownership recovery (`/quiz/mine`, `/quiz/withdraw`).
  3. `deriveQuizOwnerHash` falls back `env.CLUB_CODE_SECRET ?? env.ADMIN_PUSH_KEY`, silently invalidating stored hashes if `CLUB_CODE_SECRET` is later added or rotated.
  4. `listActiveSectionQuizIds` (`/quiz/mine`) queries `status == 'active'` with `limit: 30` and **no `dateTime` filter or `orderBy`**.
  5. `handleAdminDeleteClub` and `handleAdminRemoveCoordinators(all: true)` perform unbounded reads/writes inside a single Firestore transaction (hard-fails at Firestore's 500-write transaction limit as clubs grow).
  6. `clubPosterUploads`, `clubLogoUploads`, and KV/Vercel Blob media binaries are never garbage-collected when posts/logos/clubs are deleted or replaced.
  7. `seed-clubs.mjs` runs REST `PATCH` without `updateMask.fieldPaths`, wiping `followerCount`, `logoUrl`, and `defaultDepartments` if executed on live Firestore.
  8. `wrangler.toml` enables `[observability]` without `[observability.traces] enabled = true` and lacks structured JSON request logging.

---

### 1.3 Firestore Security Rules & Identity Audit

#### [P1-4] Anonymous Auth UID-Cycling Bypasses All Per-UID Quotas & Inflates `followerCount`
- **Files:** `backend/firestore.rules:201-343`, `backend/worker/src/index.ts:116-122`, `backend/worker/src/clubs.ts:2461-2538`
- **Root Cause:** Students authenticate via Firebase Anonymous Auth (Phase 8 `/auth/exchange` custom tokens were never built). Cycling `signOut()` + `signInAnonymously()` produces unlimited UIDs, bypassing:
  - `quizCreatesToday <= 10`
  - 15-minute `sectionChangedAt` cooldown
  - 1-report-per-student limit (`reports/{uid}` — 3 fake UIDs auto-hide any classmate's quiz!)
  - `/feedback` and `/quiz/notify` per-UID daily rate limits
  - Club follower deduplication (`clubFollowers/{uid}` — every reinstall or account switch on a shared device leaves the old UID counted, permanently inflating `clubs/{id}.followerCount`).
- **Fix:** Implement Phase 8 (`/auth/exchange`: verify IUMS token once, mint Firebase custom token with stable hashed student UID + verified `sectionKey` claim without storing raw student ID), or add IP/device-attestation throttling and follower doc cleanup/TTL recalculation.

#### [P2-1] Security & Privacy Mismatches in `firestore.rules` & Coordinator Join
- **Admin Claim Revocation Lag:** `backend/firestore.rules:93-106` grants `isAdmin()` if `request.auth.token.admin == true` **OR** `admins/{uid}.active == true`. Deactivating `admins/{uid}.active = false` does not revoke Firestore access for an admin holding custom claim `admin: true` (unlike Worker `isAdminUser`, which checks Firestore live).
- **Unverified Student ID & PII on Coordinator Join:** `backend/worker/src/clubs.ts:1142-1152`, `1239` accept unverified `body.studentId` / `body.displayName` whenever `X-IUMS-Token` is missing or expired. `WorkerClubCoordinatorApi.joinClub` (`lib/features/clubs/data/club_coordinator_api.dart:199-236`) does **not** refresh expired IUMS tokens before `/club/join`, silently omitting `verifiedStudentHash` and skipping `clubCoordinatorLinks` creation (breaking post-reinstall coordinator recovery) while allowing spoofed names/IDs in Admin App. Raw `studentId` and `displayName` are also stored in Firestore despite privacy copy claiming no student ID or name is ever stored.
- **Deleted Clubs Readable by Direct Doc Fetch:** `backend/firestore.rules:417-419` allows `read: if isAuthenticated()` on `/clubs/{clubId}` without checking `resource.data.active == true`.
- **Missing Explicit Deny Blocks:** `backend/firestore.rules:441-467` omits explicit deny blocks for `quizOwners`, `clubFollowers`, `clubCoordinatorLinks`, and `clubLogoUploads` (protected only implicitly by catch-all deny).
- **App Check Sideload Conflict:** `lib/main.dart:35-43` and `amraustAdmin/lib/main.dart:36-41` enable `AndroidPlayIntegrityProvider` in release builds even though both APKs are sideloaded outside Google Play and `google-services.json` has `"oauth_client": []`. Enforcing App Check in Firebase Console will lock out production release APKs.

---

## Part 2 — Student App (`aust_iums`) Bugs & Technical Defects

### 2.1 Data, Sync, Caching & Native Android Bugs

#### [P0-5] Infinite Unthrottled Foreground HTTP & Disk-Write Loop in `fetchNotices()`
- **Files:** `lib/features/shared/data/cached_iums_repository.dart:431-457`, `lib/app/providers.dart:805-812`, `858-864`, `lib/features/notifications/presentation/notifications_providers.dart:52-57`, `lib/features/home/presentation/home_screen.dart:159`, `lib/features/more/presentation/more_screen.dart:81`, `lib/app/app_shell.dart:535-552`
- **Root Cause:** Unlike `_fetchWithCache`, `CachedIumsRepository.fetchNotices()` has **no cooldown or timestamp check**. When `cached.isNotEmpty && !force`, it checks only `if (_inFlight.add(scopeNotices))`, fetches `_remote.fetchNotices()`, writes to `SharedPreferences`, calls `_onBackgroundRefreshed(scopeNotices)` (incrementing `cacheRefreshRevisionProvider[scopeNotices]` in a microtask), and removes `scopeNotices` from `_inFlight` in `finally`. Because `HomeScreen` and `MoreScreen` remain mounted (`Offstage`) and watch `noticesProvider`, the revision bump immediately triggers another `fetchNotices()` in an endless ~1–2 req/s loop.
- **Fix:** Add `_lastBackgroundRefreshAt[scopeNotices]` + persisted `noticesSyncedAt` cooldown (e.g., 15–30 minutes for notices) inside `fetchNotices()`, matching `_shouldRefreshInBackground`.

#### [P0-6] IUMS 5xx / Network Errors Overwrite Encrypted `SnapshotCache` With `0.00` CGPA & `0 BDT` Dues
- **Files:** `lib/features/shared/data/live_iums_repository.dart:51-85`, `465-531`, `628-702`, `lib/features/shared/data/cached_iums_repository.dart:164-166`, `215-217`, `303-323`
- **Root Cause:** `LiveIumsRepository` (`_resolveStudentId`, `fetchResults`, `fetchPayments`) only rethrows `SessionExpiredFailure` (401/403) and swallows all `NetworkFailure` / `ServerFailure` via `catch (_) {}`, returning valid-looking `AcademicResults(cgpa: 0.0, completedCredits: 0.0, semesters: [])` and `PaymentSummary(totalDueBdt: 0, totalPaidThisYearBdt: 0, records: [])`. `CachedIumsRepository` passes `shouldCache: null` for both scopes, overwriting real encrypted snapshots with zeroes during IUMS outages (especially during result publication windows).
- **Fix:** Propagate `NetworkFailure`/`ServerFailure` in `LiveIumsRepository` when core endpoints fail (never fabricate empty summaries on error), AND add `shouldCache` sanity guards in `CachedIumsRepository` (e.g., refuse to overwrite non-empty cached results/payments with empty payloads unless explicitly validated).

#### [P1-5] Native Android APK Signature Verification Fails on Android 9–12 (API 28–32) + Cold-Start `cleanupOldApks()` Race + Frozen `releases/latest.json`
- **Files:** `android/app/src/main/kotlin/edu/aust/unofficial/aust_iums/MainActivity.kt:90-103`, `236-243`, `295-339`, `lib/app/app_shell.dart:198-200`, `lib/core/update/app_update_platform.dart:112-122`, `releases/latest.json:2-28`, `.github/workflows/release.yml:20-69`
- **Root Cause:**
  1. On API 28–32, `packageManager.getPackageArchiveInfo(apkPath, PackageManager.GET_SIGNING_CERTIFICATES)` leaves `signingInfo == null` (AOSP bug `b/135135071`) unless `GET_SIGNATURES` is also passed or used as a fallback — failing with `"signature_verification_failed"` (also unmapped in `_mapInstallErrorCode`).
  2. `AppShell._checkForAppUpdate(isColdStart: true)` runs `unawaited(service.cleanupOldApks())` on every cold start, deleting freshly downloaded `.apk` files if Android recreates the process after toggling `"Install unknown apps"`, forcing a 26 MB re-download.
  3. `releases/latest.json` on `main` is frozen at `v2.2.0` while `pubspec.yaml` is `3.2.0+15`, and `release.yml` does not validate `assets[].size` (which `downloadAndVerifyUpdate` strictly checks).
- **Fix:** On API 28–32 fallback to `GET_SIGNATURES` when `signingInfo == null` (or pass `GET_SIGNING_CERTIFICATES | GET_SIGNATURES` on API 28–32), map `signature_verification_failed` in Dart, only delete `.part`/stale APKs older than e.g. 24h (or matching old tags) instead of wiping the active download, automate `releases/latest.json` updates + size check in CI.

#### [P1-6] Concurrent 401/403 Token Refresh & Silent Re-Auth Race Condition in `IumsApiClient`
- **Files:** `lib/core/network/iums_api_client.dart:98-99`, `124-136`, `167-177`, `349-443`, `471-474`, `lib/app/providers.dart:621-627`
- **Root Cause:** When `profile`, `results`, `routine`, and `payments` hit 401/403 simultaneously on cold start, `_recoverSession()` has no shared single-flight `Future<bool>?`. Request #1 sets `_silentLoginInFlight = true`; Requests #2–#4 immediately `return false` instead of awaiting Request #1, throw `SessionExpiredFailure`, and flip `iumsSessionStateProvider` to `expired` even when Request #1 succeeds. Also `getJson()` skips recovery on HTTP 200 HTML login responses, and `postJson()` lacks `allowRefresh` recovery.
- **Fix:** Store a single `Future<bool>? _recoveryInFlight` so concurrent callers await the same recovery attempt. Handle `_looksLikeHtmlLogin` in recovery and add `allowRefresh` to `postJson()`.

#### [P1-7] Unbounded 1.5s Firestore Retry Storm on `permission-denied` + 15-Minute `sectionChangedAt` Cooldown Trap
- **Files:** `lib/features/quizzes/data/shared_quiz_repository.dart:118-160`, `backend/firestore.rules:111-115`, `216-231`
- **Root Cause:** `_defaultRetryBackoff` returns a flat `1500ms` on `permission-denied` with no exponential backoff or max retry cap. In `firestore.rules`, `isLegacyOrIncompleteSectionKey` hardcodes `^(current_|fall2025_).*` (missing `spring2026_`). If `fetchProfile()` writes an unpromoted section first (setting `sectionChangedAt`) and `fetchResults()` promotes the semester seconds later (`3-1` → `3-2`), Firestore rejects the second `sectionKey` change for 15 minutes — triggering ~600 retries (~1,200 Firestore ops per device).
- **Fix:** Add exponential backoff + max retry cap on `permission-denied` in `resilientWatch`, and either allow one-time promotion/term-rollover transitions in `firestore.rules` or wait for `resultsProvider` before writing `users/{uid}.sectionKey`.

#### [P1-8] Timezone / UTC Serialization Off-By-One-Day Bug on Cached Notices & Naive Calendar Dates
- **Files:** `lib/features/shared/domain/models/notice_models.dart:85`, `98-105`, `172`, `lib/features/notices/presentation/notice_detail_screen.dart:14-35`, `aust-iums-data/calendar/spring2026.json:14-64`, `lib/features/exams/domain/exam_models.dart:65-66`
- **Root Cause:** Local midnight `2026-12-26 00:00+06:00` is serialized via `.toUtc().toIso8601String()` (`"2026-12-25T18:00:00.000Z"`) and deserialized without `.toLocal()`, so `dt.day` displays `25 Dec` instead of `26 Dec` across Bangladesh (`UTC+6`). Naive calendar ISO strings parse in the device's OS timezone instead of `Asia/Dhaka` (`+06:00`).
- **Fix:** Convert deserialized `publishedAt` via `.toLocal()` (or store `yyyy-MM-dd` date-only strings), and parse calendar event timestamps explicitly in `Asia/Dhaka`.

#### [P1-9] Global `limit(30)` Club Feed Reconciliation Deletes Active Local Event Reminders
- **Files:** `lib/app/app.dart:260-267`, `lib/features/clubs/data/clubs_repository.dart:181-196`, `lib/features/clubs/presentation/clubs_providers.dart:290-314`
- **Root Cause:** `clubPostsProvider` watches only the 30 latest posts across *all* clubs (`collectionGroup('posts').limit(30)`). `reconcileWithActivePosts` cancels and deletes any saved reminder whose `postId` is missing from that 30-post slice — or deletes *all* reminders if unauthenticated fallback `[]` emits.
- **Fix:** Only remove a reminder when a direct post fetch confirms `status == 'removed'` or `404` (never from a truncated feed window or unauthenticated empty emission), and add cursor pagination.

#### [P1-10] FCM Topic & Preference Leak Across Sign-Out / Shared-Phone Account Switch
- **Files:** `lib/core/push/push_service.dart:349-439`, `lib/app/providers.dart:410-463`, `536-573`, `lib/core/storage/app_preferences.dart:211-218`
- **Root Cause:**
  1. `PushService.syncTopics()` lacks async serialization, swallows offline `subscribeToTopic`/`unsubscribeFromTopic` exceptions, and **still persists** desired topic state into `AppPreferences` — permanently skipping retries for failed subscribes/unsubscribes.
  2. `AppSessionNotifier.signOut()` does not unsubscribe `club_*` topics, does not call `syncFollowedClubs({})`, and `AppPreferences.clearSession()` fails to clear `_keyFollowedClubIds`, `_keyHasUserCustomizedClubs`, `_keySeenClubPostIds`, `_keyClubRemindersJson`, `_keyVisitedMoreSections`, `_keyCachedClubs`, `_keyCachedClubPosts`, `_keyCachedNotices`, and `_cachedSharedQuizKeyPrefix*`.
- **Fix:** Serialize `syncTopics()`, only persist topic state after the transport call succeeds, unsubscribe `club_*` topics and clear per-account club/notice/quiz prefs on sign-out, and decrement/clear `clubFollowers/{oldUid}` on account switch.

#### [P2-2] Additional Data Accuracy, Resilience & Native Issues
- **Lifetime Payments Mislabeled as Annual:** `lib/features/shared/data/live_iums_repository.dart:684-702` sums all historical payments into `totalPaidThisYearBdt` without filtering by year, and sets `nextDeadline ??= ...` to the first unpaid entry in raw API order instead of the earliest `dueDate`.
- **BBA 8-Digit BNQF Course Codes Rejected:** `lib/features/shared/data/routine_catalog_service.dart:257-266` regex `(?:^|\D)$prefix\d{2}(?:\D|$)` rejects BBA codes like `04131201`, discarding valid live IUMS routines for BBA.
- **Duplicate Cold-Start IUMS Fan-Out:** `CachedIumsRepository._fetchWithCache` has no foreground in-flight request coalescing — simultaneous `profile`/`results`/`routine`/`payments` loads trigger 3× gradesheet fetches and 4× `/academic/student` fetches.
- **Shared Quiz Creation Edge Cases:** `lib/features/quizzes/data/shared_quiz_repository.dart:335-388` reads `users/{uid}` without `GetOptions(source: Source.server)` (stale cache fails `firestore.rules:281`), sends a single client UTC date (breaks near 6:00 AM Dhaka / `00:00 UTC` on minor clock drift), and awaits `batch.commit()` with no timeout when offline.
- **Sync Policy Over-Polling:** `lib/core/cache/sync_policy.dart:102-112` returns `true` unconditionally during `syncWindows`, ignoring `syncedAt` (only the 60s in-memory cooldown throttles refreshes during the 22-day May–June window).
- **Main-Isolate Sync Disk I/O:** `lib/core/remote_config/data_manifest_service.dart:199-216, 305, 325-326, 354-355` (sync reads/writes on 463 KB `routine.json`) and `lib/core/cache/media_disk_cache.dart:159, 173, 190-204` (`listSync()` + `statSync()` inside sort comparator).
- **Keystore Permanent Failure Risk:** `lib/core/cache/snapshot_cache.dart:40-43` and `lib/core/storage/secure_credential_store.dart:17-20` enable `encryptedSharedPreferences: true` without `resetOnError: true`.
- **Inexact 15m/1h Alarms:** `lib/core/notifications/exam_notification_service.dart:376, 436` uses `AndroidScheduleMode.inexactAllowWhileIdle`, which can fire after a quiz/event begins under Android Doze.
- **WebView Session Clear No-Op:** `lib/features/portal/presentation/iums_portal_screen.dart:191-195` runs `sessionStorage.removeItem("ums.token")` while still on `about:blank` before loading `iums.aust.edu`.
- **Zero Crash Reporting / Telemetry:** `firebase_crashlytics` is absent and empty `catch (_) {}` blocks hide production failures.
- **Cold-Start `main()` Wipes Unpinned Shared Quiz Alarms:** `lib/main.dart:80-88` passes only pinned + private quizzes to `syncReminders`, cancelling pending IDs `[1000..999999)` (including classmates' shared quizzes) until `homeQuizzesProvider` mounts.

---

### 2.2 Presentation, Navigation, State, Layout & Accessibility Bugs

#### [P0-7] Broken Notification Deep-Links (`/home?quiz=<id>`, Shell Routes & `/whats-new` Clobber)
- **Files:** `lib/core/push/topic_names.dart:59-74, 108-112, 153-157`, `lib/app/router.dart:250-253`, `lib/app/app.dart:54-71, 126-140`, `lib/features/splash/presentation/splash_screen.dart:71-77`, `lib/features/auth/presentation/cgpa_pin_setup_screen.dart:72-78`
- **Bugs:**
  1. `/home` ignores `?quiz=<id>` and `HomeScreen` only displays the single nearest quiz (`nextQuiz.firstOrNull`), so tapping any non-first quiz notification drops the target quiz.
  2. `app.dart:135` calls `router.push(...)` instead of `router.go(...)` for shell branch routes `/routine`, `/results`, and `/more`.
  3. `splash_screen.dart:71-77` and `cgpa_pin_setup_screen.dart:72-78` run `context.go('/home')` then `if (pendingRoute != '/home') context.push(pendingRoute)` — pushing a duplicate `/home` when `pendingRoute` is `'/home?quiz=123'`.
  4. `_maybeOpenWhatsNewOnce()` races `_initPushService()` and overwrites `pendingDeepLinkRouteProvider` with `'/whats-new'`, discarding tapped push notifications after app upgrades.
  5. `feedback_screen.dart:205` calls unconditional `Navigator.of(context).pop()` on `"Done"`, and 9 screens call `Navigator.of(context).maybePop()` with no `else context.go(...)` fallback (`club_post_detail_screen.dart:282`, `clubs_screen.dart:61`, `follow_clubs_screen.dart:42,153`, `coordinator_hub_screen.dart:257`, `join_coordinator_screen.dart:226`, `post_composer_screen.dart:546`, `notifications_screen.dart:60`, `whats_new_screen.dart:65,172`, `all_routines_screen.dart:293`).
  6. `ResultsScreen:105-117` and `NoticesScreen:76-80` push `CgpaCalculatorScreen`, `SemesterDetailScreen`, and `NoticeDetailScreen` imperatively via `MaterialPageRoute` onto the nested branch navigator, leaking the bottom tab bar beneath detail screens.

#### [P1-11] Missing `SystemUiOverlayStyle` & `SafeArea(bottom: false)` Clipping
- **Files:** `lib/app/app.dart:279-287`, `lib/design/theme/app_theme.dart:102-110`, `lib/features/splash/presentation/splash_screen.dart:100`, `all_routines_screen.dart:257,491`, `exams_screen.dart:510,545`, `notices_screen.dart:159,369`, `payments_screen.dart:109,290`, `holidays_screen.dart:168,232`, `profile_screen.dart:77,270`, `settings_screen.dart:102,136`, `semester_detail_screen.dart:231`, `cgpa_calculator_screen.dart:495,540`
- **Bugs:**
  1. Zero `AnnotatedRegion<SystemUiOverlayStyle>` calls exist; screens omit `AppBar`, leaving white status-bar icons invisible on light `#FBFEFC` screens after leaving dark-green `SplashScreen`.
  2. Full-screen pushed routes set `SafeArea(bottom: false)` with hardcoded `28–32dp` bottom padding, clipping bottom CTAs (`"Sign out"`, `"Older notices"`, `"Add a course"`) beneath Android's `48dp` 3-button nav bar.

#### [P1-12] Stale/Corrupted Screen States
- **Stale Club Post After Edit:** `club_post_detail_screen.dart:41, 50-62, 169, 442` caches `_post` in local `State` and does not await `/clubs/post/edit` or refresh on return. Also `backend/worker/src/clubs.ts:1991-2005` omits `mine: true` in `/club/posts/update` response.
- **Pull-to-Refresh Strips `"New"` Badges:** `notices_screen.dart:50-59, 416-418` immediately marks every fetched notice as seen before the student reads any notice.
- **CGPA Calculator Corrupts In-Progress Baseline:** `cgpa_calculator_screen.dart:43-69, 206-218` coerces ungraded `'N/A'` courses (`0.0` GP) to `'A'` (`3.75`) and subtracts `3.75 * credits` from historical `completedCredits` and `cgpa`.
- **Post Composer Hardcoded `'austpic'` Race:** `post_composer_screen.dart:512-527, 581-593` defaults `activeClubId` to `'austpic'` while `myCoordinatedClubsProvider` loads, causing 403 upload failures for non-AUSTPIC coordinators; `router.dart:182` turns `/clubs/post/edit` into "Create new post" if `state.extra` is lost on restoration.
- **Frozen Class Timers & Day Tab:** `providers.dart:789-791`, `home_screen.dart:175`, and `routine_screen.dart:34` have no 1-minute ticker or `AppLifecycleState.resumed` refresh — countdowns freeze and `RoutineScreen` stays on yesterday's day tab across midnight.
- **SettingsScreen Wrong PIN Account Key & Leaked Controllers:** `settings_screen.dart:288-291, 617-653, 709-716` resolves `_studentId` synchronously in `initState` (falling back to `'default'`), leaks `TextEditingController`s inside async sheets, and skips `remainingLockout`.
- **Opaque Overlapping Week-Grid Slots:** `routine_week_grid.dart:437-653` paints colliding slots (`B1`/`B2` lab groups or BBA 4.1's 5 simultaneous major tracks) 100% opaque at identical `left`/`width`, completely hiding courses underneath.

#### [P2-3] Responsive, Accessibility, Contrast & Hardcoded Values
- **Medium Tablet Breakpoint (`600–899dp`):** `AppShell` activates the tablet rail at `>= 600dp`, yet most screens check `isLargeTablet` (`>= 900dp`), stretching 2:1 club posters full-width (~720×360dp) on portrait tablets.
- **ExamsScreen Drops 3rd+ Major Exam:** `exams_screen.dart:451-492` hardcodes `majorExams[0]` and `majorExams[1]` inside a `Row`.
- **Asymmetric Padding:** `routine_screen.dart:414-417` and `all_routines_screen.dart:436-438` apply `EdgeInsets.only(right: 12)` (`left: 0`).
- **Sticky Bottom Bars Crush Keyboard Viewport:** `post_composer_screen.dart:842-901` and `join_coordinator_screen.dart:396-457`.
- **Touch Targets `< 44×44dp`:** `_PickerTile` clear `'×'` (`20×16dp`, `post_composer_screen.dart:1070-1080`), `_QuickDatePresetChip` (`~30dp`, `exams_screen.dart:1318-1352`), Notice search clear (`36×36dp`, `notices_screen.dart:273-286`), `SyncStatusChip` (`~28dp`, `sync_status_chip.dart:77-80`).
- **WCAG Contrast Failures:** Light-mode `Switch` white thumb on `#BDE3CA` track (`1.32:1`, `app_theme.dart:229-247`); white carousel dots over light club posters with no scrim pill (`home_screen.dart:257`, `home_banner_carousel.dart:183-185`); dark-mode nested tiles `cardDark #161616` vs `tintDark #1C1C1C` (`1.06:1`); weak light modal scrim (`app_tokens.dart:71`); font-dependent Unicode `'⋮'` (`exam_countdown_card.dart:382-391`).
- **Hardcoded Dates / Terms / Versions / Clubs:** Only 2027 holidays bundled (missing 2026!); `'Spring 2026'`/`'Fall, 2025'` hardcoded fallbacks in `exam_countdown_card.dart:76`, `student_profile.dart:107,116`, `live_iums_repository.dart:318-319`, `routine_catalog_service.dart:83`, `exam_notification_service.dart:59`; hardcoded `'3.2.0'`/`'v1.0.0'` in `notifications_providers.dart:9,14,43` and `more_screen.dart:500`; static `WhatsNewCatalog` ignores version (`whats_new_catalog.dart:35-70`); hardcoded `'AUSTPIC, AUSTIDC and AUSTRC'` copy (`more_screen.dart:257`, `clubs_screen.dart:183`).

---

## Part 3 — Admin App (`amraustAdmin`) & Full Management System Audit

### 3.1 Admin App Bugs & Defects

#### [P0-8] `watchUsers()` Drops 100% of Legacy Devices & Silently Caps Analytics at 500 Devices
- **Files:** `amraustAdmin/lib/data/admin_firestore_repository.dart:90-119`, `amraustAdmin/lib/models/admin_models.dart:142-253`
- **Root Cause:** `.collection('users').orderBy('lastSeenAt', descending: true).limit(500)` excludes every document missing the optional `lastSeenAt` field (forcing `legacyCount = 0`) and truncates university-scale device lists at 500 with no Firestore `count()` aggregation or truncation banner.
- **Fix:** Use Firestore aggregate `count()` queries for KPI totals (`totalDevices`, `loggedInCount`, `active24h`, `active7d`), query legacy/unseen devices separately (or backfill `lastSeenAt`), and paginate section lists.

#### [P0-9] `watchQuizzes()` Ascending `limit(300)` Hides Future & Reported Quizzes
- **Files:** `amraustAdmin/lib/data/admin_firestore_repository.dart:121-154`, `amraustAdmin/lib/providers/admin_providers.dart:139-154`, `backend/firestore.indexes.json:29-41`
- **Root Cause:** `collectionGroup('quizzes').orderBy('dateTime').limit(300)` sorts **oldest-first** with no `where` clause. Once past + active + withdrawn quizzes exceed 300 across ~80 sections, newer upcoming quizzes and student-reported quizzes vanish from `QuizzesScreen` and `ReportsScreen` — even though `firestore.indexes.json` already defines a `reportCount DESC, dateTime ASC` index that is never queried.
- **Fix:** Add a dedicated `watchReportedQuizzes()` using `where('reportCount', isGreaterThan: 0).orderBy('reportCount', descending: true).orderBy('dateTime')` and scope `watchQuizzes()` by active status filter + `dateTime` cutoff (or pagination).

#### [P1-13] Drill-Down → "Add Quiz" Silently Hardcodes `'spring2026'`
- **Files:** `amraustAdmin/lib/screens/students_dashboard_screen.dart:228-241`, `amraustAdmin/lib/screens/quizzes_screen.dart:29-43`, `amraustAdmin/lib/screens/quiz_editor_sheet.dart:32`
- **Root Cause:** Tapping a section row (e.g. `fall2026_cse_3-2_a`) clears `quizSectionFilterProvider` and saves only `dept`, `yearSem`, and `section`. Tapping **"Add Quiz"** then reconstructs the key with hardcoded `term: 'spring2026'`, placing quizzes into the wrong term.
- **Fix:** Preserve `term` (and read `currentTermId` from `aust-iums-data/manifest.json` as the default term across `QuizEditorSheet`, `QuizzesScreen`, and `_MoveQuizSectionDialog`).

#### [P1-14] Non-Atomic Mutations & Missing Confirmation Guardrails
- **Files:** `amraustAdmin/lib/data/admin_firestore_repository.dart:273-365`, `amraustAdmin/lib/screens/reports_screen.dart:346-377`, `amraustAdmin/lib/screens/quizzes_screen.dart:138-152`
- **Bugs:**
  - `moveQuizSection` writes the new quiz and deletes the old quiz/reports in separate network commits (risking duplicates on failure), overwrites `createdByUid` with the admin's UID, orphans `quizOwners/{oldId}`, and offers no push notification to the target section.
  - `clearQuizReports` deletes reports and resets `reportCount: 0` in separate calls instead of a single atomic `WriteBatch`.
  - `QuizReportsSheet`'s **"Delete Quiz"** button has **no confirmation dialog**, **no `try/catch`**, and **no busy disable guard**.
  - `QuizzesScreen`'s **"Send Section Push"** fires `force: true` FCM immediately on menu tap with **no confirmation dialog**.

#### [P1-15] Admin App Updater, Theme & Access Bugs
- **Files:** `amraustAdmin/android/app/src/main/kotlin/edu/aust/unofficial/aust_iums/admin/MainActivity.kt:273-290`, `amraustAdmin/lib/screens/admin_shell.dart:113-124`, `amraustAdmin/lib/providers/admin_providers.dart:18-54`
- **Bugs:**
  - Same API 28–32 `GET_SIGNING_CERTIFICATES` null `signingInfo` APK install failure and cold-start `cleanupOldApks()` race.
  - AppBar theme toggle checks `themeMode == ThemeMode.dark` instead of `Theme.of(context).brightness == Brightness.dark` and does not persist to `SharedPreferences`.
  - `adminAccessProvider` is a one-shot `FutureProvider` rather than a live Firestore snapshot listener on `admins/{uid}`.

### 3.2 Missing Capabilities in the Management System
To function as a complete platform management console, `IUMS Admin` is missing:
1. **Club Post & Poster Visual Moderation:** `club_detail_screen.dart:696-742` shows only a 1-line title + date; add poster thumbnail preview (tap-to-zoom), full `details`, `eventAt`, edit/create-official-post capability, and a global **All Club Posts** feed tab.
2. **Student Feedback & Bug Report Inbox:** Persist `/feedback` submissions into a server-managed Firestore `feedback/{id}` collection (`status: open | resolved`, `category`, `appVersion`, `sectionKey`) so admins can triage and resolve student reports in-app instead of ephemeral `ntfy.sh` pings.
3. **Broadcast & Official Notice Control Center:** Inspect Worker's scraped `/notices` cache, force-refresh notices, trigger `/admin/test-notice`, and send global/targeted announcements (`sync_nudge`, maintenance notices, `app_update`).
4. **OTA Data Manifest & Semester Rollover Console:** View live `aust-iums-data/manifest.json` (`currentTermId`, dataset versions, `syncWindows`) and trigger `/admin/data-updated` using Firebase Admin Auth (replacing static `ADMIN_PUSH_KEY` where appropriate).
5. **Release & Version Adoption Monitor:** View live `releases/latest.json`, configure `minAppVersion`, and broadcast `app_update` push alerts.
6. **Co-Admin & Audit Log Management:** Manage `admins/{uid}` and record `adminAuditLogs` (club deletes, code rotations, forced pushes, quiz deletions/moves).
7. **Missing Private Admin Update Portal Source:** The Vercel routes backing `https://aust-iums.vercel.app` (`/api/admin/update`, `/download/admin/{arch}`) are not version-controlled in either workspace repo.

---

## Part 4 — Missing Student-Facing Features

1. **Self-Managed Attendance & 75% Eligibility Tracker:** `attendance_screen.dart` is dead/unrouted (`fetchAttendance()` returns `[]`). Convert it into an Amraust-styled tracker auto-populated from `routineProvider` with 1-tap *Present / Absent / Cancelled*, live %, *"Safe to miss X classes"* / *"Attend next Y for 75%"*, and estimated attendance marks out of 10.
2. **Routine Personalization:** Manual **Section & Lab Subgroup (`A1`/`A2`, `B1`/`B2`)** override, **Major/Track & Elective filter** (for BBA 4.1/4.2 & 4th-year optionals), **pin carry/retake slots** from `AllRoutinesScreen`, and **tap-to-inspect class sheet on `RoutineScreen`** with a 1-tap *"Add quiz for this course"* shortcut.
3. **Quiz Editing (Postponed CT Rescheduling):** Add Edit date/time/room/topic in `shared_quiz_actions.dart` (updating Firestore + rescheduling classmates' alarms).
4. **Upgraded CGPA Calculator:** Two modes — *(a) Project Current Semester* (auto-seeded from `routineProvider`) and *(b) Edit/Retake Past Semester* — plus renameable courses and a **Target CGPA Goal Solver**.
5. **PDF Notice Viewer/Downloader & Native Share Sheet:** Add external browser / PDF download handoff (`url_launcher` / Custom Tabs) for `.pdf` notice attachments, plus native **Share** on `NoticeDetailScreen` and `ClubPostDetailScreen`.
6. **Club Registration CTA, Linkified Details & Poster Pinch-to-Zoom:** Optional `registrationUrl` button, selectable/clickable links in `post.details`, and full-screen `InteractiveViewer` poster lightbox.
7. **Empty-Room & Faculty Finder + Calendar Export:** Search `AllRoutinesScreen` by Instructor, Course Code, or *"Free Rooms Right Now"*, plus export quizzes/exams/events to Android Calendar (`.ics` / Intent) and an Android home-screen widget.

---

## Part 5 — UI/UX Design & User-Friendliness Blueprint

### Student App (`amraust`)
1. **Finish Design-System Unification:** Replace legacy M3 `AlertDialog` (`notification_channels.dart:93-111`), bordered `AppCard`/`SectionHeader`/`StatusBanner` (`attendance_screen.dart`), Material `IconData` in `EmptyStateView` (`state_views.dart:20`), and Unicode `'⋮'` (`exam_countdown_card.dart:382`) with `AmraustCard`, `AmraustSheet`, and `more-vertical.svg`.
2. **Calm Home Hierarchy & Motion:** Increase `AmraustMotion.bannerEvery` (`app_tokens.dart:141`) from **2s → 5–6s** with pause-on-touch and a translucent pill behind carousel dots; keep `_TodayHeroCard` at position #1 whenever a class is **Now** or **Soon (`<= 15 min`)** even during urgent payment banners; display **Course Code + Lab Group + Instructor** on `_TodayHeroCard`.
3. **Connect Routine Day View With Quizzes:** Show a `"Quiz today"` card at the top of `RoutineScreen`'s Day View (currently only shown in Week View).
4. **Remove Red Exploration-Dot Fatigue:** Replace the **12 red `semantic.danger` dots** in `MoreScreen` / `AppShell` (`more_screen.dart:567-580`, `app_shell.dart:455`) — reserve `danger` strictly for overdue dues and destructive actions.
5. **Fix Week Grid Overlaps & Medium Tablets:** Side-by-side column splitting (`colWidth / overlapCount`) or `"+N courses"` tap-sheet in `routine_week_grid.dart`; apply `AdaptiveContent` at `600–899dp`.
6. **Fix Contrast & Touch Targets:** Add neutral outline/muted off-track to light-mode `Switch`; enlarge `< 44dp` targets; sanitize raw `err.toString()` via `AppFailure.userMessageOf(err)`.
7. **Frictionless Onboarding & Touch Poster Cropper:** Allow skipping CGPA PIN on first login, add a `"Browse Public Routines & Notices"` guest button on `LoginScreen`, differentiate `"Use the IUMS website"` vs `"Forgot password?"`, and replace the 3-slider cropper in `post_composer_screen.dart:194-281` with direct pinch-and-pan gestures.
8. **Polish `NotificationsScreen` & `PaymentsScreen`:** Add `RefreshIndicator` and proper loading/error states on `NotificationsScreen`; replace redundant full-width `"Show X payments"` buttons on `PaymentsScreen` with a rotating chevron on the semester header row.

### Admin App (`IUMS Admin`)
1. **Adaptive Tablet Layout:** Add `NavigationRail` + master-detail split view for `>= 600dp` tablets/foldables.
2. **Visual Brand Separation:** Shift `AdminTheme` from Student emerald green (`#0A6836`) to the **Admin Cobalt/Indigo** palette already used on `AdminSplashScreen` so both apps are unmistakable side-by-side.
3. **Rich Moderation Cards & Guardrails:** Inline poster thumbnails, `details`, bulk moderation actions, confirmation dialogs on push/delete, and department/semester breakdown + APK adoption bars on `StudentsDashboardScreen`.

---

## Prioritized Implementation Roadmap & Checklist

### Phase 1 — P0 Stability & Data Delivery Hotfixes
- [ ] **[P0-5]** Add cooldown/timestamp guard to `CachedIumsRepository.fetchNotices()` to stop the infinite scraping loop.
- [ ] **[P0-6]** Stop swallowing `NetworkFailure`/`ServerFailure` in `LiveIumsRepository` (`fetchResults`, `fetchPayments`) and add `shouldCache` guards in `CachedIumsRepository`.
- [ ] **[P1-8]** Fix UTC → local date parsing on cached `NoticeItem.publishedAt` and parse calendar dates in `Asia/Dhaka`.
- [ ] **[P0-1/2/3]** Fix `aust-iums-data/schemas/routine.schema.json`, add `.gitattributes` (`eol=lf`), regenerate LF SHA-256 hashes in `manifest.json`, fix `publish.yml` job-level `env:` + add CDN wait/cache-bust.
- [ ] **[P0-4]** Split FCM topics per category (`notices_all`, `app_updates_all`, `sync_updates_all`) and/or move suppressible pushes to data-only messages so background mute toggles, sign-out silence, and creator self-suppression work.
- [ ] **[P1-1]** Align cron User-Agent and update `KV_CACHED_NOTICES` inside `checkAndPushNewNotices`.
- [ ] **[P1-5]** Fix API 28–32 `GET_SIGNATURES` fallback and cold-start `cleanupOldApks()` race in **both** `MainActivity.kt` files; sync `releases/latest.json` and add asset `size` verification to `release.yml`.
- [ ] **[P1-6/7/9/10]** Add single-flight `_recoveryInFlight` in `IumsApiClient`, backoff/cap on `permission-denied` in `SharedQuizRepository`, safe reminder reconciliation in `ClubRemindersNotifier`, and serialized `syncTopics()` + full sign-out cleanup.
- [ ] **[P0-7 / P1-11/12]** Fix `/home?quiz=<id>` deep-linking, shell `router.go`, `/whats-new` clobber race, `maybePop`/`pop` fallbacks, `SystemUiOverlayStyle`, `SafeArea(bottom: true)`, stale club post edit refresh, pull-to-refresh badge wipe, and CGPA calculator `'N/A'` baseline corruption.

### Phase 2 — Admin Full Management System Upgrade
- [ ] **[P0-8]** Fix `watchUsers()` with Firestore `count()` aggregations + legacy device visibility.
- [ ] **[P0-9]** Query reported quizzes using `reportCount DESC` index and filter/paginate `watchQuizzes()`.
- [ ] **[P1-13/14/15]** Preserve dynamic `termId` (never hardcode `'spring2026'`), make `moveQuizSection` and `clearQuizReports` atomic, add push/delete confirmations, persist theme toggle, make `adminAccessProvider` live-streaming.
- [ ] Add **Club Poster Preview/Edit/Global Feed**, **Feedback Inbox**, **Notices & OTA Push Console**, and **Admin Audit Logs**.
- [ ] Implement Phase 8 `/auth/exchange` (or device-attestation/rate-limit hardening) + `quizOwners` cleanup + batched club deletions in Worker.

### Phase 3 — High-Impact Student Features & UI/UX Polish
- [ ] Implement **Payment Due Reminders (7d / 3d / 1d)** + **`quiz_withdrawn` / `app_update` / `sync_nudge`** notifications.
- [ ] Add **Quiz Editing**, **Routine Lab Subgroup / Major Filter + Overlap Splitting**, **Self-Managed Attendance Tracker**, **PDF Notice / External Link Handoff**, and **CGPA Calculator Projection + Goal Solver**.
- [ ] Complete **Amraust Design-System Unification**, slow carousel to 5–6s, remove red exploration dots, fix WCAG contrast & `< 44dp` touch targets, and ship **Admin Tablet Split-View + Cobalt Theme**.
