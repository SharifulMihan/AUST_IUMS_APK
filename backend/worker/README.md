# Amraust — Cloudflare Worker (`backend/worker`)

Free-tier Cloudflare Worker powering:
- **6-hour notice scraping (`0 */6 * * *`)** from `https://aust.edu/notice` → FCM topic `all_users` (first run seeds KV without a push storm).
- **Official notice proxy (`GET /notices`)** → edge-cached fallback when students have trouble reaching `aust.edu`.
- **Shared quiz notifications (`POST /quiz/notify`, `POST /admin/quiz/notify`)** → verifies Firebase ID token via Google JWKs, validates quiz in Firestore REST API, de-duplicates + rate-limits (10/day/uid), sends to `sec_<sectionKey>`.
- **Student feedback relay (`POST /feedback`)** → verifies Firebase ID token, rate-limits (5/day/uid), sanitizes headers, and forwards to the private `ntfy.sh` topic stored only in Worker secrets.
- **Clubs coordinator & admin API (`/club/*`, `/admin/club/*`)** → verifies Firebase ID tokens, hashes reusable 6-char club codes with `CLUB_CODE_SECRET` (HMAC-SHA256), enforces transactional wrong-code limits (5/uid/hr and 30/hashed-IP/hr), validates real image magic bytes (JPEG/PNG/WebP ≤ 2 MB), uploads posters to a **separate public** Vercel Blob store, enforces 10 posts/club/day + `requestId` idempotency, and sends `club_post` pushes to `club_<clubId>` on channel `clubs`.
- **Remote data updates (`POST /admin/data-updated`)** → called by `aust-iums-data` GitHub Actions to trigger silent `data_updated` refreshes.
- **Test notice endpoint (`POST /admin/test-notice`)** → protected by `ADMIN_PUSH_KEY` to verify push delivery on closed/logged-out devices.
- **Daily cleanup (`0 3 * * *`)** → deletes Firestore quizzes older than 2 days.

## Clubs Endpoints

All require `Authorization: Bearer <Firebase ID token>`. Admin endpoints also reject anonymous accounts and require `admins/{uid}.active == true`.

| Endpoint | Role | Purpose |
|---|---|---|
| `POST /club/check-code` | Student | Checks a 6-char club code and returns the club (or `triesLeft` / `resetAt`). Does not join. |
| `POST /club/join` | Student | Re-checks the code in a transaction and adds `clubs/{clubId}/coordinators/{uid}`. |
| `POST /club/leave` | Coordinator | Sets own coordinator record to `active: false`. Posts stay active. |
| `GET /club/mine` | Student | Lists clubs coordinated by caller, with newest 30 active posts and `mine: true\|false`. |
| `POST /club/posters/upload` | Coordinator | Uploads JPEG/PNG/WebP (≤ 2 MB, magic-byte checked) to the public club posters Blob store. |
| `POST /club/posts` | Coordinator | Creates a `poster` (via `posterId`) or `announcement` with `requestId` deduplication and optional push. |
| `POST /club/posts/update` | Coordinator | Updates an active post (any active coordinator of that club). Never notifies again. |
| `POST /club/posts/remove` | Coordinator / Admin | Sets `status: "removed"` and preserves the record so old push alerts show "This post was removed". |
| `POST /admin/club/code` | Admin | Generates a new 6-char code (returned once), stores only HMAC-SHA256 hash, turns off previous codes. Existing coordinators stay joined. |
| `POST /admin/club/coordinators/remove` | Admin | Removes one coordinator (`uid`) or all (`all: true`) for a club. |

## Secrets Required

NEVER commit real secrets, tokens, service-account keys, or club codes.

```bash
cd backend/worker
npm install
npx wrangler login

# 1. Existing KV namespace (already bound in wrangler.toml)
# npx wrangler kv namespace create STATE

# 2. Existing secrets
npx wrangler secret put FIREBASE_PROJECT_ID        # aust-iums-companion
npx wrangler secret put ADMIN_PUSH_KEY             # 32-byte random secret
npx wrangler secret put FCM_SERVICE_ACCOUNT_JSON   # full service account JSON
npx wrangler secret put NTFY_FEEDBACK_TOPIC        # private ntfy.sh topic
# Optional:
# npx wrangler secret put NTFY_AUTH_TOKEN

# 3. New Clubs secrets
# Generate a random 32-byte hex secret locally (do NOT reuse ADMIN_PUSH_KEY):
#   openssl rand -hex 32
npx wrangler secret put CLUB_CODE_SECRET

# Create a SEPARATE PUBLIC Vercel Blob store for club posters
# (never reuse the private admin APK store), copy its RW token:
npx wrangler secret put VERCEL_CLUB_POSTERS_BLOB_TOKEN
```

## Deploy Rules, Indexes, Seed Clubs & Worker (Owner)

The CGPA PIN endpoint needs a separate, stable random secret. Set
`CGPA_PIN_SECRET` with Wrangler and deploy the Firestore rules and Worker
before distributing the client. Use an isolated Firebase project and Worker
URL for the staging reinstall test. Set its URL with the client's
`AUST_WORKER_URL` Dart define. The Worker protects verifiers with a dedicated
server secret and PBKDF2. IUMS identity checks and per-account lockouts govern
PIN verification. Check the deployment's CPU budget before release.

Existing account-scoped local PINs sync automatically on the next online sign-in
or PIN check. Students should update and let the app sync before uninstalling.
The server never replaces an existing PIN during migration. A device with a
local PIN can still unlock when the server is unavailable. Restoring a PIN on a
fresh installation needs IUMS sign-in and connectivity. Fingerprint consent belongs to the device and the
current PIN revision. During password-confirmed recovery, the Worker forwards
the IUMS password to IUMS over HTTPS without persisting it.

```bash
# From repo root:
firebase deploy --only firestore:rules,firestore:indexes --project aust-iums-companion

# Seed the 3 clubs (austpic, austidc, austrc) idempotently:
# Set GOOGLE_APPLICATION_CREDENTIALS to your service-account JSON outside the repo
node backend/scripts/seed-clubs.mjs

# Typecheck & deploy Worker:
cd backend/worker
npm run typecheck
npx wrangler deploy
```

## Admin management rollout

The Admin APK uses the Worker for quiz moves, quiz deletion, and clearing
reports. Deploy these routes with the Admin APK and Firestore rules. The updated
rules require an active admins document for every administrator and keep
feedback and audit writes on the server. Claim-only accounts need an active
allowlist document before rollout. Deploy the Firestore indexes before opening
the updated quiz and report views.

Feedback is saved before its optional ntfy notification. The hourly quiz cleanup
removes expired quizzes and their ownership documents, and the maintenance
trigger resumes club deletion batches and sweeps older orphaned ownership
records. The Worker rate limiters cover feedback and quiz-notification requests.

## Local Emulator Tests

From the repo root (requires Java for the Firestore emulator):

```bash
firebase emulators:exec --only firestore --project aust-iums-companion "npm --prefix backend/test test"
```

To seed the local emulator directly:

```bash
FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 node backend/scripts/seed-clubs.mjs
```

## Verify Push Delivery on a Closed / Logged-Out Phone

```bash
curl -X POST https://aust-iums-worker.<your-subdomain>.workers.dev/admin/test-notice \
  -H "Authorization: Bearer <ADMIN_PUSH_KEY>" \
  -H "Content-Type: application/json" \
  -d '{"title":"AUST Notice Test","body":"Delivered even while logged out!"}'
```
