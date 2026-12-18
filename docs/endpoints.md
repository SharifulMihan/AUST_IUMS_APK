# AUST IUMS Endpoint Mapping Guide

This app ships with:
1. **Interactive Demo Mode** (`DemoIumsRepository`) so you can use and refine the full mobile UI/UX right away.
2. **Official HTTPS Portal** (`IumsPortalScreen`) opening `https://iums.aust.edu/ums-web/iums/#/userHome` safely inside the app.
3. **Live JSON Sync Skeleton** (`IumsEndpoints` + `IumsApiClient` + `LiveIumsRepository`), ready for AUST's internal AngularJS XHR routes.

## How to capture the real endpoints from Chrome

1. Open `https://iums.aust.edu/ums-web/iums/` in desktop Chrome.
2. Press **F12** -> **Network** tab -> select **Fetch/XHR** filter -> check **Preserve log**.
3. Sign in with your student account and note:
   - Login request URL & HTTP method
   - Request payload / headers
   - Auth cookie name (for example `JSESSIONID`) or token header (for example `Authorization` / `X-Auth-Token`)
4. Visit Profile, Results, Routine, Attendance, Payments, and Notices.
5. For each XHR call, record the URL path, HTTP method, query parameters, and a sanitized JSON sample (with your personal ID/name/grades removed) in the table below.

| Feature | Method | Path | Auth Header / Cookie | Notes |
|---|---|---|---|---|
| Login | `POST` | `TODO` | Cookie / Token | Replace `IumsEndpoints.login` |
| Profile | `GET` | `TODO` | Session Cookie | Replace `IumsEndpoints.profile` |
| Results | `GET` | `TODO` | Session Cookie | Replace `IumsEndpoints.results` |
| Routine | `GET` | `TODO` | Session Cookie | Replace `IumsEndpoints.routine` |
| Payments | `GET` | `TODO` | Session Cookie | Replace `IumsEndpoints.payments` |
| Attendance | `GET` | `TODO` | Session Cookie | Replace `IumsEndpoints.attendance` |
| Notices | `GET` | `TODO` | Session Cookie | Replace `IumsEndpoints.notices` |

Once filled in, update `lib/core/network/iums_endpoints.dart` (and set `isConfigured = true`) and adjust JSON keys in the model `fromJson` factories if AUST uses different field names.
