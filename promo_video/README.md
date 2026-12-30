# Amraust · One tap. A whole section.

[90s landscape](previews/community-review.mp4) · [90s vertical](previews/community-vertical.mp4) · [Main film cue sheet](BEAT_SHEET.md) · [62 full-resolution stills](previews/index.html)

[App feature map](FEATURES.md)

The 90-second film opens with a surprise lab quiz, an overdue tuition payment and a missed AUST exam notice. One classmate shares the lab quiz with Section B. A second classmate adds a theory quiz. Ten stock portrait photos surround the Flutter quiz tile. The featured student's portrait also appears on the demo Profile card. [Portrait credits](public/assets/portraits/CREDITS.md)

The film then shows payment reminders, a running class, a club meeting that overlaps a lab, the club feed and Home carousel. Separate scenes cover club notifications and AUST notices. The final feature shows the locked CGPA card, the PIN screen and Results. Fingerprint access is optional on supported devices after PIN setup. The closing frame holds on the Amraust wordmark, three phones and the Android download prompt.

The two silent review movies are half-size at 60 fps and run for 1 minute 30 seconds each. Master dimensions are 1920 × 1080 or 1080 × 1920. The primary composition IDs end in `-90s`. The original IDs are available for the optional 54-second edit. [Short cut cue sheet](BEAT_SHEET_54s.md)

The [earlier overview](previews/overview/index.html) remains available via `npm run studio -- --props=overview.json` using the original 54-second IDs. It includes sign-in, offline access, tablet, holidays and services. Its [timing sheet](previews/overview/BEAT_SHEET.md) is separate.

## Run locally

Run these commands inside `promo_video/`. The current workspace already has dependencies installed. For a clean checkout run `npm ci` first. Remotion may fetch its headless browser on first use.

| Command | Result |
| --- | --- |
| `npm run studio` | Open all four compositions in Remotion Studio |
| `npx tsc --noEmit` | Strict TypeScript check |
| `npm run stills` | Rebuild all 62 full-size preview PNGs using the local Remotion CLI |
| `npm run stills -- 04b 06d` | Refresh selected beats in both layouts |
| `npx remotion still src/index.ts AustIumsPromo-16x9-90s out/home.png --frame=3798` | Inspect a single frame |
| `npm run render:wide` | Render 1920 × 1080 H.264 to `out/aust-iums-wide.mp4` |
| `npm run render:tall` | Render 1080 × 1920 H.264 to `out/aust-iums-tall.mp4` |
| `npm run render:short:wide` | Render the 54-second cut to `out/short-wide.mp4` |
| `npm run render:short:tall` | Render the 54-second cut to `out/short-tall.mp4` |

## Source and production notes

- `src/AustIumsPromo.tsx` uses transition handles so cuts stay on the editorial frames. Each scene reads a local frame. Change the scene lengths and preview index together when re-editing.
- `src/theme.ts` keeps the supplied campaign tokens alongside the current app palette. Plus Jakarta Sans and Roboto use the local Latin variable files from the pinned Remotion Google Fonts metadata. Licenses are in `public/fonts`. The captured UI uses the app’s own Anek Bangla typeface.
- The pencil and lettering come from this checkout’s `remotion-intro` and Flutter splash artwork. The promo adapts the entrance spring values, spacing and subtitle. The gradient is used for the sharing sequence and finale.
- The images under `public/assets/current/` are Flutter widget captures with demo data, including 975 × 2110 phone and 2560 × 1600 tablet views. The app logo and six older screenshots directly in `public/assets/` are archived as requested and never used as current screens. The results close-up uses a crop of the actual CGPA card.
- The Flutter captures use demo data. The quiz countdown adds illustrative seconds beneath the native days and hours. Payment scenes advance the demo clock across three days in December, then show tuition and transport with two separate due dates. Sunday’s class is in progress at 12:25. The Monday meeting conflict uses the bundled Spring 2026 timetable.
- The club logos and posters in `public/assets/clubs/` come from the supplied Photos-1-001.zip. Local demo posts populate the app’s actual follow screen, feed and Home carousel. Remotion animates a separate poster layer on Home and enlarges the same artwork in sync. Each 27-frame slide matches the app’s 450 ms duration.
- Alert banners, touch markers, device hardware and expanded timers are editorial illustrations. No real students were contacted, signed in or billed. No posts were published. Scheduled alarms and live push delivery were not tested on a connected device.
- Optional recapture on Windows requires the surrounding Flutter checkout, its resolved dependencies and Flutter SDK. From this folder run `pwsh -File scripts/capture.ps1` for the base captures and `pwsh -File scripts/capture.ps1 -Community` for the new scenes. The script creates a private copy under `.capture/`, adapts the repository screenshot test to the current routes, loads Anek Bangla and adds Noto Math as a test-only fallback for the menu glyph. It delays demo PIN verification to photograph the fourth dot. Only the temporary copy receives that fallback. Displayed dates and quiz hours can vary on recapture. Compare the close-up timers and form fields against the new screenshots before rendering again. The standalone edit and export need no Flutter installation.
