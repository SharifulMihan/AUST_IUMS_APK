# AUST IUMS Companion — Remote Data Repository (`aust-iums-data`)

Static JSON datasets served over HTTPS via GitHub Pages at:
`https://sharifulmihan.github.io/aust-iums-data/`

Students' apps fetch `manifest.json` (at most once every 6 hours, or immediately upon receiving a silent `data_updated` push) and verify each updated file's SHA-256 digest and schema before caching it locally.

---

## First-Time GitHub Setup (Owner)

1. Create a public GitHub repo named **`SharifulMihan/aust-iums-data`**.
2. Push the contents of this `aust-iums-data/` folder to `main`:
   ```bash
   cd aust-iums-data
   git init -b main
   git add .
   git commit -m "Initial AUST IUMS remote datasets (Spring 2026 + 2027 holidays)"
   git remote add origin https://github.com/SharifulMihan/aust-iums-data.git
   git push -u origin main
   ```
3. In GitHub → **Settings → Pages**:
   - **Source:** GitHub Actions. The publish workflow deploys the validated datasets directly.
4. After Phase 4.3 (Cloudflare Worker deployment), add two repo secrets under **Settings → Secrets and variables → Actions**:
   - `WORKER_URL` — e.g. `https://aust-iums-worker.<your-subdomain>.workers.dev`
   - `ADMIN_PUSH_KEY` — the same 32-byte random secret configured on the Cloudflare Worker.

---

## New Semester Checklist (Every ~6 Months)

1. **Routine:**
   - Generate the new semester routine JSON (e.g. `routines/fall2026.json`) using `tool/convert_routines.dart` from the app repo.
   - Update `manifest.json` → `files.routine.path` to `"routines/fall2026.json"`.
2. **Academic Calendar:**
   - Create `calendar/fall2026.json` (either edit JSON directly or export your Google Sheet CSV and run `python tools/sheet_to_json.py --type calendar ...`).
   - Include Midterm Break, Midterm Examinations (`isMajorExam: true`), Preparatory Leave, Semester Final Examinations (`isMajorExam: true`), Final Result Publication, and Next Semester Start.
   - Update `manifest.json` → `files.calendar.path` to `"calendar/fall2026.json"`.
3. **Term ID & Sync Windows:**
   - Update `manifest.json` → `currentTermId` (e.g. `"fall2026"`).
   - Update `manifest.json` → `syncWindows` with the upcoming result-publication and semester-start date ranges (`YYYY-MM-DD`) so students' apps refresh CGPA and dues automatically during those periods.
4. **Validate & Push:**
   - Optional local check: `node tools/update_manifest.mjs`
   - Commit and push to `main`. GitHub Actions (`publish.yml`) validates every JSON file against `schemas/`, recomputes SHA-256 digests, bumps `version`, commits `manifest.json`, deploys Pages, verifies the published bytes, and pings the Cloudflare Worker to trigger silent `data_updated` refreshes on devices.

---

## New Year Checklist (Yearly)

1. Export the new official AUST Holiday List (Office Order) into `holidays/<year>.json` (or convert from Google Sheet CSV with `python tools/sheet_to_json.py --type holidays --input holidays.csv --output holidays/2028.json --year 2028 --ref "Ref: AUST/..."`).
2. Update `manifest.json` → `files.holidays.path` to `"holidays/<year>.json"`.
3. Commit and push to `main` — GitHub Actions validates, updates checksums/version, and notifies apps with no APK release required.

---

## Local Validation

```bash
node tools/update_manifest.mjs
npx ajv-cli validate -s schemas/manifest.schema.json -d manifest.json
npx ajv-cli validate -s schemas/routine.schema.json -d routines/spring2026.json
npx ajv-cli validate -s schemas/calendar.schema.json -d calendar/spring2026.json
npx ajv-cli validate -s schemas/holidays.schema.json -d holidays/2027.json
```
