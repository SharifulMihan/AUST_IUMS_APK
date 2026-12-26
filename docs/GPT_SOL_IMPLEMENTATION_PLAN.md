# GPT Sol implementation plan

Implement all three changes in the existing Flutter app. Preserve unrelated working-tree changes, especially in providers, Worker code and Firestore rules. Work in three reviewable changes. Run the baseline tests first and distinguish existing failures from regressions.

## 1. Keep the same four-digit CGPA PIN after reinstall

**Acceptance scenario** — Student A sets 0427, uninstalls, reinstalls and signs back into IUMS. Home opens without PIN setup. Results stay hidden until A enters 0427 or uses an explicitly enabled local biometric. Student B on the same device has independent settings and a separate PIN.

### Backend and identity

1. Trace the verified IUMS student check in `backend/worker/src/clubs.ts`. Extract reusable identity verification without club membership requirements. Confirm it works for ordinary students. Bind each request to a server-verified student identity. Reject anonymous Firebase identity alone, client-supplied IDs, cached last student IDs and the shared default key. If verification requires new credential handling, review that design before rollout. Never persist IUMS credentials in the Worker.
2. Add a dedicated PIN module under `backend/worker/src/` and register it in `index.ts`. Provide authenticated status, create-if-absent, verify, change and recovery operations. Status returns existence and revision only. Require the current PIN for changes and fresh IUMS identity proof for forgotten-PIN reset. Use atomic writes to prevent concurrent setup from replacing an existing PIN.
3. Store only a salted verifier protected by a separate server secret, revision and attempt metadata in a private Firestore collection. Follow [OWASP password storage guidance](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html) and test the chosen algorithm under Worker limits. Deny all direct client reads and writes in `backend/firestore.rules`. Never return verifiers or log PINs, credentials or request bodies. Use HTTPS. Enforce the existing five-failure lockout server-side across installs and rate-limit recovery.

### Flutter integration and migration

1. Add an account-scoped PIN repository around `lib/core/storage/cgpa_pin_store.dart` and the Worker client. Use one status resolver for login in `lib/app/providers.dart` and startup in `lib/features/splash/presentation/splash_screen.dart`. Ignore stale responses after logout or account switch. Keep demo mode local.
2. Route confirmed existing accounts to Home with CGPA locked. Show mandatory setup only after confirmed absence and no local PIN. On timeout, offline startup or unresolved identity, allow authenticated Home with grades hidden and a retry action. Distinguish service errors from wrong PINs. Never let an error trigger replacement setup.
3. For local-only users, verify the existing PIN locally on the next successful PIN entry, then enroll that same PIN online if absent. Prompt biometric-only users once for their current PIN to complete migration. Never upload the local hash or assign ambiguous legacy records to another student. Show pending sync until acknowledged. A PIN lost before first sync cannot be recovered.
4. Update `cgpa_pin_setup_screen.dart`, `cgpa_pin_dialog.dart`, `results_screen.dart` and `settings_screen.dart` together. Confirm server success before reporting setup or changes saved. Keep biometric consent device-local and require PIN verification before enabling it after reinstall. Invalidate stale local unlocks on revision change. For synced accounts require online verification of the current revision before unlocking protected data. Document this offline limitation and update device-only privacy copy.
5. Test rejected cross-account access, direct Firestore denial, simultaneous creates, wrong PINs, lockout across reinstalls, expired sessions, interrupted migration, offline retry, change and reset. Verify the old PIN fails on a second device after a change. Deploy and smoke-test the backend and rules in staging before enabling the client. Keep Android backup exclusions intact.

## 2. Show the splash logo for two seconds

1. In `lib/features/splash/presentation/splash_screen.dart`, replace the 700 ms timer with a two-second minimum starting on the first rendered Flutter splash frame. Include the existing 350 ms fade in those two seconds. Start session and PIN checks concurrently. Avoid a second delay from native splash or network checks.
2. At two seconds, read the latest session and navigate once. Returning authenticated students and demo users go to Home. Preserve login for signed-out users and setup for confirmed new students. Use the locked Home state for pending PIN checks and handle late results safely. Keep pending deep links queued until permitted, then consume once. Check `lib/app/router.dart` and `lib/app/app.dart` for competing redirects. Preserve disposal checks, timer cancellation and test overrides.
3. In a widget test, assert splash at 1,999 ms and navigation begins at 2,000 ms with a ready session. Cover slow checks, disposal, deep links and each route. Verify a cold launch on Android and ensure resume does not replay the splash.

## 3. Deepen green widget fills by 20%

Interpret deeper as blending solid green fills 20% toward black in sRGB, rounding each channel. For pale green backgrounds increase the existing tint strength by 20% relative to white to preserve the light surface. Use these targets from `lib/design/tokens/app_tokens.dart`.

| Widget use | Current | Target |
| --- | --- | --- |
| Solid fill, light | #0F7039 | #0C5A2E |
| Solid fill, dark | #127A41 | #0E6234 |
| Quiet card, light | #F0F8F3 | #EDF7F1 |
| Tinted tile, light | #E1F3E7 | #DBF1E2 |
| Progress track, light | #BDE3CA | #B0DDBF |

Trace usage through `app_semantic_colors.dart` and `app_theme.dart`. Scope changes to in-app cards, tiles, buttons, chips, switches and progress widgets. Split shared tokens where needed to preserve splash branding, page backgrounds, neutral dark surfaces, text, icons and warning colors. Check hardcoded overrides. Compare light and dark screenshots of Home, Results and Settings, including selected, pressed and disabled states. Check text and control contrast before accepting snapshots.

## Completion checklist

- Run Dart formatting on touched files, `flutter analyze`, `flutter test`, Worker `npm run typecheck` from `backend/worker`, and backend tests including Firestore emulator rules tests. Extend `test/phase4_auth_pin_results_test.dart`, `test/widget_test.dart` and `test/home_screen_test.dart` as appropriate.
- Run the uninstall and reinstall scenario with two test accounts against staging. Also test upgrade from a local-only install before uninstalling. Record observed splash timing and before/after screenshots.
- Report changed files, tests and any unverified cases, deployment prerequisites, privacy changes and offline behavior. Keep secrets out of the repository and test evidence.
