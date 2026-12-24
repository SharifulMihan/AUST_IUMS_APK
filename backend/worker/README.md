# AUST IUMS Companion — Cloudflare Worker (`backend/worker`)

Free-tier Cloudflare Worker powering:
- **6-hour notice scraping (`0 */6 * * *`)** from `https://aust.edu/notice` → FCM topic `all_users` (first run seeds KV without a push storm).
- **Shared quiz notifications (`POST /quiz/notify`)** → verifies Firebase ID token via Google JWKs, validates quiz in Firestore REST API, de-duplicates + rate-limits (10/day/uid), sends to `sec_<sectionKey>`.
- **Student feedback relay (`POST /feedback`)** → verifies Firebase ID token, rate-limits (5/day/uid), sanitizes headers, and forwards to the private `ntfy.sh` topic stored only in Worker secrets.
- **Remote data updates (`POST /admin/data-updated`)** → called by `aust-iums-data` GitHub Actions to trigger silent `data_updated` refreshes.
- **Test notice endpoint (`POST /admin/test-notice`)** → protected by `ADMIN_PUSH_KEY` to verify push delivery on closed/logged-out devices.
- **Daily cleanup (`0 3 * * *`)** → deletes Firestore quizzes older than 2 days.

## Deployment Steps (Owner)

```bash
cd backend/worker
npm install
npx wrangler login

# 1. Create the KV namespace and copy the returned id into wrangler.toml
npx wrangler kv namespace create STATE

# 2. Configure Worker secrets (NEVER commit these values)
npx wrangler secret put FIREBASE_PROJECT_ID        # aust-iums-companion
npx wrangler secret put ADMIN_PUSH_KEY             # your 32-byte random secret
npx wrangler secret put FCM_SERVICE_ACCOUNT_JSON   # paste full service account JSON
npx wrangler secret put NTFY_FEEDBACK_TOPIC        # rotated private ntfy.sh topic
# Optional if your ntfy server/topic uses access tokens:
# npx wrangler secret put NTFY_AUTH_TOKEN

# 3. Deploy
npx wrangler deploy
```

## Verify Push Delivery on a Closed / Logged-Out Phone

```bash
curl -X POST https://aust-iums-worker.<your-subdomain>.workers.dev/admin/test-notice \
  -H "Authorization: Bearer <ADMIN_PUSH_KEY>" \
  -H "Content-Type: application/json" \
  -d '{"title":"AUST Notice Test","body":"Delivered even while logged out!"}'
```
