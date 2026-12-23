# AUST IUMS Authentication & Token Capabilities (Step 2.1)

> Audited directly from AUST's public live frontend assets on `2026-12-23`:
> - `https://iums.aust.edu/ums-web/login/`
> - `https://iums.aust.edu/ums-web/resources/js/endpoint.js`
> - `https://iums.aust.edu/ums-web/resources/js/reCaptcha.js`
> - `https://iums.aust.edu/ums-web/resources/js/login.js?v=2`
> - `https://iums.aust.edu/ums-web/iums/js/main.js?v=2`

---

## 1. Login Endpoint & Request Format

### Pre-login failed-attempt check
- **Method & URL:** `GET https://iums.aust.edu/ums-webservice-academic/loginAttemptCount?username=<studentId>`
- **Response:** JSON integer (count of recent failed login attempts for `username`).
- **reCAPTCHA gating rule (in `login.js?v=2`):**
  - `#loginCaptcha` is hidden (`display: none`) by default.
  - When `loginAttemptCount <= 3`, `captchaResponse` is sent as an **empty string `""`** and no reCAPTCHA challenge is required.
  - When `loginAttemptCount > 3`, the web UI reveals Google reCAPTCHA v2 (`sitekey: 6LdDBocUAAAAAGwKto7l0gLIdciNhQ5pGHA9hX0N`) and requires a non-empty `g-recaptcha-response`.

### Primary login request
- **Method & URL:** `GET https://iums.aust.edu/ums-webservice-academic/login`
- **Query parameters:**
  - `userId=<studentId>`
  - `captchaResponse=<reCaptchaTokenOrEmpty>` (`""` when failed attempts ≤ 3)
- **Headers:**
  - `Authorization: Basic <base64(studentId:password)>`
  - `Accept: application/json`
- **Cookies:** `withCredentials: true`
- **Success response (`200 OK`, JSON):**
  ```json
  {
    "access_token": "Bearer <token>",
    "expires_in": 1800
  }
  ```
  - Saved verbatim to `sessionStorage["ums.token"]` via `JSON.stringify(tokens)`.
  - Every subsequent `/ums-webservice-academic/*` request attaches `Authorization: <tokens.access_token>` (verbatim, already prefixed with `Bearer `).
- **Error responses:**
  - `401 Unauthorized`: invalid credentials / expired token / temporary account lock (response text may include lock timer markup `#minSpan` / `#secSpan`), and increments `loginAttemptCount`.
  - `403 Forbidden`: password change required (`"Please change your password first"`).
  - `406` / `412`: student profile incomplete.
  - `503 Service Unavailable`: backend temporarily unavailable.

---

## 2. Token Structure & `refreshToken` Behavior

From `ums.ExpireToken` and `ums.UnauthorizedInterceptor` in `main.js?v=2`:

- **Captured `ums.token` JSON fields:**
  - `access_token`: string (`"Bearer <token>"`).
  - `expires_in`: numeric lifetime (server-issued ~30 min / 1800 s).
  - **No `refresh_token` field exists.** The AngularJS portal stores only `{ access_token, expires_in }`.
- **How `refreshToken` works (`ExpireToken`):**
  - The AngularJS app runs a periodic `$interval` (`ExpireToken.PERIOD = 30`) that decrements `token.expires_in` by `PERIOD * 2`.
  - When `token.expires_in <= 0` (proactively *before* server-side expiration), it calls:
    ```
    GET https://iums.aust.edu/ums-webservice-academic/refreshToken
    Authorization: <current access_token>
    Accept: application/json
    ```
  - On `200 OK`, it overwrites `sessionStorage["ums.token"]` with the new `{ access_token, expires_in }` JSON and resets `Authorization`.
- **After the ~30-minute window has elapsed:**
  - Because `refreshToken` authenticates using the current `access_token` (no separate long-lived refresh token), once the token expires server-side, API calls return `401` (`expired_token`) and `GET refreshToken` can no longer renew the session.
  - Therefore, a **cold app launch more than ~30 minutes after the last token** cannot rely on `refreshToken` alone — it requires either:
    1. Cached offline-first display (`AuthMode.cachedSession`, Step 2.2–2.3) so routine/notices/quizzes/holidays/cached CGPA & payments remain immediately usable, **plus**
    2. Re-authentication on demand (or silently when opted in) to obtain a fresh `access_token`.

---

## 3. Decision for Step 2.4 — Option A vs Option B

**Conclusion: Option A (direct API login IS possible), with mandatory anti-lockout guardrails and WebView fallback.**

### Why Option A works
- `GET https://iums.aust.edu/ums-webservice-academic/login` uses standard HTTPS Basic Auth (`Authorization: Basic <base64(id:pass)>`) and returns the exact `{ access_token, expires_in }` JSON directly.
- reCAPTCHA is **not required** under normal conditions (`loginAttemptCount <= 3`).

### Mandatory safety guardrails for `IumsApiClient.silentLogin()` (Step 2.4)
1. **Strictly opt-in & biometric-gated:** Only enabled when the student turns on **"Stay signed in (auto-sync)"** in *More → Security* and verifies with device biometrics (`BiometricAuthService`). Credentials stay in Android Keystore (`SecureCredentialStore`) and are never logged or sent to any host other than `https://iums.aust.edu`.
2. **Pre-flight attempt-count check:** Call `GET loginAttemptCount?username=<studentId>` first. If `count >= 2` (or unreachable/unparseable), **skip silent login** and surface the manual WebView re-login chip so the app never triggers reCAPTCHA or account lockout.
3. **Single attempt, zero retry loop:** On `401` (e.g., student changed password) or `403` (forced password change), do **not** retry; pause/disable auto-sync, clear the invalid cached password (or mark re-auth required), and prompt one-tap WebView sign-in.
4. **Universal WebView fallback:** Students who do not opt in (or whose account requires CAPTCHA / password reset) use the smooth bottom-sheet/modal `IumsPortalScreen(captureSessionMode: true)` with their Student ID pre-filled, returning straight to the current screen without resetting navigation to `/login`.

> **Owner confirmation needed:** Confirm **Option A** (direct API silent login with the guardrails above + WebView modal fallback) or **Option B** (WebView modal re-login only, no silent login) before implementing Step 2.4.
