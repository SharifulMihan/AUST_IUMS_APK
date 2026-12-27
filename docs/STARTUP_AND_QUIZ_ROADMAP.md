# Faster Android launch and scheduled quizzes

Implementation handoff for GPT Sol 6.2 · Amraust Flutter app · reviewed at `fc6911e`

**Goal** — Make Login or the permitted dashboard usable as soon as local session data is ready. Show saved quizzes on the first eligible screen and shorten the first live section sync after reinstall. Implement in the order below, with a separate reviewable change for each step. Preserve unrelated edits.

## What the code tells us

| Path | Finding | Consequence |
| --- | --- | --- |
| `lib/main.dart` | Firebase, App Check, preferences, secure token and notification initialization run in sequence before `runApp`. Reminder JSON is decoded immediately afterward. | The first frame waits for unrelated services. Measure individual costs. |
| `lib/features/splash/presentation/splash_screen.dart` | The normal path waits for assets and a frame, then 180 ms plus 2,500 ms. Reduced motion still waits 2,500 ms. | Even fast devices pay a fixed delay. The separate four-second timer in `app.dart` only triggers background work. |
| `lib/features/home/presentation/home_screen.dart` | `profileAsync.when` wraps the whole dashboard, including the quiz card. | A slow or failing profile can hide quizzes that are already available. |
| `lib/app/providers.dart` | Interactive login can await PIN status for up to 12 seconds before publishing the session. With no saved identity, the section key then depends on the profile. | Reinstall can serialize PIN, profile and quiz work. Measure how much of the timeout is actually used. |
| `lib/features/quizzes/data/shared_quiz_repository.dart` and `lib/app/providers.dart` | The repository drops Firestore snapshot metadata. The provider requires a repository before reading saved section data and persists every emitted list. | An empty local snapshot can replace good data before the server responds. The UI treats unresolved data as empty. |

**Scope** — Private schedules, pins and hidden IDs live in local preferences. A clean reinstall has no such data to display. Shared section quizzes can return after sign-in and a network sync. The existing ownership lookup restores creator actions separately. Restoring private schedules after deletion would require a separate backup or sync feature.

## 0. Capture a baseline

Use the same low-end and high-end physical Android phones, account fixtures, build configuration and network for each comparison. Use profile builds for traces and release builds for user-visible timings. Record the commit, device, OS and network. Keep identifiers, credentials and quiz contents out of logs.

1. Mark native launch, Dart entry, each awaited initializer, first Flutter frame, usable destination, login success, PIN decision, profile ready, section ready, anonymous auth, section confirmation, listener attachment, first cached quiz paint, server snapshot and first live quiz paint. Use one monotonic trace per run. Record retries and listener counts. A spinner or splash does not count as usable.
2. For repeatable cold starts with data intact, use `adb shell am start -S -W -n edu.aust.unofficial.aust_iums/.MainActivity`. Pair Android launch timings with frame and interaction markers. Measure resume separately. Use a disposable test install for clean reinstalls.
3. Collect 20 cold starts per phone before and after. Report median and p95. Run at least five clean installs per phone with a known upcoming shared quiz and report each result. Repeat with an empty section, slow network and offline launch. Exclude time typing credentials or choosing a PIN. Report login success to quiz paint and section ready to quiz paint separately.

### Proposed acceptance targets

These are engineering targets pending baseline measurements. Record misses and the slowest trace spans.

| Scenario | Pass condition |
| --- | --- |
| Returning cold start | Median launch to interactive Home improves by at least 30% on each phone. p95 improves too. No mandatory animation wait. |
| Saved upcoming quiz | Visible on the first eligible Home or Quiz frame, including offline with a valid saved account and section. No empty-state flash. |
| Reinstall on stable Wi-Fi | Median login success to first shared quiz improves by at least 25% on each phone under the same PIN conditions. Aim for under 2 seconds from valid section to server-confirmed paint. |
| Slow or unavailable service | Navigation remains usable. Show saved items or a loading state immediately and a retry option within 5 seconds of stalled sync. No false empty result. |

## 1. Remove the fixed launch delay

**Files** — `lib/main.dart`, `lib/app/{app,router,providers}.dart`, splash screen, `lib/core/push/push_service.dart` and `lib/core/notifications/exam_notification_service.dart`.

- Start a lightweight branded Flutter bootstrap immediately. Start preferences and secure token reads concurrently with Firebase startup. Construct the session-dependent provider scope once local inputs resolve. Avoid briefly routing returning users to Login. Preserve live, cached, demo and signed-out paths.
- Keep the logo visible only while work is pending. Remove navigation dependencies on image precaching, settle timers and animation completion, including reduced motion. Keep the full artwork available. This recommendation supersedes the older fixed splash duration in `docs/GPT_SOL_IMPLEMENTATION_PLAN.md`.
- Give Firebase one observable readiness state with retry. Preserve initialization order for Firestore settings, background messaging registration and App Check before protected operations. Re-evaluate Firebase-dependent providers on readiness, including clubs. A temporary null repository must recover without reopening the app.
- Initialize notifications once on demand or after the first frame. Capture launch taps independently of FCM token fetching and topic sync. Queue destinations through login and PIN setup, then consume once. Keep deferred services working even if splash is skipped.
- Replace the splash's unawaited PIN boolean with an account-scoped pending, existing, missing or unavailable result. Keep grades locked while unresolved. Preserve mandatory setup on confirmed absence and the existing offline policy. Ignore late results for an obsolete session. Test slow PIN resolution before removing the timer.

**Exit check** — With Firebase, notifications or animation assets deliberately stalled, the local destination still responds. Test cold notification launch, reduced motion, setup routing and resume.

## 2. Render saved quizzes independently of the network

**Files** — `lib/app/providers.dart`, `lib/core/storage/app_preferences.dart`, quiz repository and domain merger, Home and Exams screens.

- Create a synchronous provider for the current account's private and pinned items and the matching section's existing preferences cache. Use the saved identity and normalized term when valid. Keep the existing active/upcoming filters, hidden IDs, report rules, ownership and sorting. Never guess the account or section. Reuse `QuizListMerger` and keep the list API for Routine and More.
- Expose sync status alongside the list. Preserve Firestore `isFromCache` and `hasPendingWrites` through the repository. Render appropriate cached or optimistic changes promptly. Only replace the durable snapshot with confirmed server data for the active session and section. A confirmed empty result must clear old shared entries. An empty cache event, timeout or error must not. Avoid marking pins withdrawn just because the feed is pending.
- Move the quiz card and navigation outside Home's full-page profile gate. Use placeholders and inline retry for profile-dependent content. Update both empty branches of `exams_screen.dart` and Home's “Add a quiz” fallback. Keep adding private quizzes available when the account is resolved. Show a small refresh indicator with saved items, or a loading placeholder when there are none. Show a genuine empty state only after confirmation or in local-only mode.

**Exit check** — Test saved data → empty Firestore cache → fresh data, saved data → confirmed empty, pending writes, offline retry, corrupt cache and delayed profile. Assert every rendered state, including the first frame.

## 3. Shorten first sync after reinstall

**Files** — `lib/app/{providers,app,app_shell}.dart`, login and portal sign-in flows, `lib/core/identity/{user_section_coordinator,student_presence_service}.dart`, shared quiz repository and club authentication callers.

1. After successful portal authentication and account-switch cleanup, overlap the profile fetch with PIN lookup. Share that fetch with `profileProvider` across the session transition. The IUMS repository is recreated on session revision changes, so keep the in-flight result scoped to the sign-in attempt and adopt it only for the matching session. Keep navigation and protected content subject to the PIN decision. Avoid duplicate profile requests from Home.
2. Start the quiz subscription as soon as a valid identity, term and Firebase readiness exist. Handle both an already-present key at startup and subsequent key changes. Reuse the same subscription across Home, Quiz, Routine and More. Keep ownership recovery, presence, club feeds and notification prompts off the first-result path.
3. Share one in-flight anonymous sign-in across startup callers. Reuse the coordinator's serialized mutations and confirmed UID/section pair. Avoid queuing duplicate section checks behind unrelated presence writes. Preserve server authorization, quota counters and existing retry limits. Never wait for `/quiz/mine` to display the section list.
4. Trace bundled or cached term versus manifest updates. Avoid writing transient section keys, especially on reinstall. Rules in `backend/firestore.rules` can restrict repeated section changes for 15 minutes. Cancel obsolete listeners and retries, and reject late cache, ownership and UI updates on logout, account, UID or term change. On resume, avoid invalidating a healthy in-progress first sync.
5. Surface stalled progress even while `resilientWatch` retries internally. Retry must replace or reuse the current attempt without accumulating listeners. Preserve backoff on permission errors. If network time still dominates, report the measured operation before proposing backend changes.

**Exit check** — Verify one anonymous sign-in when needed, one active listener per current section, no stale rows after switching students and live updates after reconnect. Test password and portal login, existing and new PINs, late manifest changes and delayed ownership recovery.

## 4. Reduce background contention and protect reminders

- In `app.dart`, `app_shell.dart` and Home, trace eagerly watched club feeds, posters, payments, photo, routine, notices and update checks. Defer expensive nonessential work until the first usable frame or the relevant widget is visible. Include root listeners that start feeds independently. Keep required updates, term resolution and push handling functional.
- Replace the delayed three-second private/pinned restore in `main.dart` and reminder side effects in `homeQuizzesProvider` with one account-scoped listener for merged quizzes, notification settings and major exams. The existing scheduler cancels and recreates alarms on each sync. Coalesce equivalent plans, skip metadata-only changes and prevent an incomplete list from clearing valid alarms. Reconcile after reconnect and cancel obsolete work on sign-out.

**Exit check** — Confirm a newly synced shared alarm survives the old three-second boundary. Check private, pinned, withdrawn, muted and major-exam reminders, including restart and account switch. Compare slow frames and platform calls against baseline.

## 5. Verify and hand back

- Run `flutter analyze` and `flutter test` before and after. Format only changed Dart files. Update fixed-duration expectations in `test/splash_intro_animation_test.dart`, `test/widget_test.dart`, `test/phase4_auth_pin_results_test.dart` and `test/phase9_clubs_notifications_test.dart`. Preserve animation component coverage separately.
- Extend `test/home_screen_test.dart`, `test/phase5_exams_notices_holidays_more_test.dart`, `test/shared_quiz_resilience_test.dart` and `test/shared_quiz_merge_test.dart`. Use controlled futures and streams for delays. Verify real auth and rules behavior with staging test accounts.
- Return a before/after table for both phones, commit IDs, test outcomes, unverified scenarios and remaining bottlenecks. Do not claim device improvements from widget tests alone. Keep changes independently reversible. No Firestore rule relaxation, backend deployment or new private-data sync is planned.
