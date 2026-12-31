# Student messages

[Preview Home and Notifications](screenshots/student_messages.png)

Use the [publishing guide](../aust-iums-data/README.md) to manage three tabs for student messages.

1. **`Scheduled` tab** (`A:J`) — custom announcements targeted to specific dates, date ranges, or weekdays (all evaluated in **Asia/Dhaka** time), with per-row delivery control (`Notification`, `Home Card`, or `Both`).
2. **`Message Rules` tab** (`A:H`) — one clean control row per evergreen category (`After class`, `Thursday`, `Friday`, `Saturday`, `Exam Thursday`, `Exam Friday`, `Exam Saturday`, `Holidays`) to turn categories on/off, pick **When** (including `First day` vs `All days` for holidays), **Time** (Dhaka), **Delivery**, **Style**, and **Open** screen.
3. **`Messages` tab** (`A:H`) — evergreen rotating messages separated into 8 color-coded sections with checkboxes, `Holidays` grouped cleanly by holiday name, and optional per-row overrides (`Time`, `Delivery`, `Style`, `Open`). Served at both `/messages.json` (`schema: 1`, legacy APKs) and inside `/messages-v2.json` (`schema: 2`, with backwards-compatible `evergreen.rules` and `evergreen.overrides`).

| Column | Header | How to fill (`Scheduled` tab) |
| --- | --- | --- |
| A | `Active` | Checkbox (`✓` on / unchecked paused) |
| B | `Title` | Plain text (1–100 chars) |
| C | `Message` | Plain text (1–300 chars) |
| D | `Delivery` | Dropdown: `Notification` / `Home Card` / `Both` |
| E | `Start Date` | Calendar date picker (or `YYYY-MM-DD`) |
| F | `End Date` | Optional calendar date picker for multi-day ranges (up to 60 days) |
| G | `Days` | Dropdown/list when repeating instead of dates: `Daily`, `Weekdays` (Sun–Thu), `Weekend` (Fri–Sat), or e.g. `Sun, Tue` |
| H | `Time` | Dhaka time (`8:30 PM`, `8 PM`, `20:30`, or `All day` for Home Card only) |
| I | `Style` | Dropdown: `Normal` / `Important` / `Celebration` |
| J | `Open` | Dropdown: `None`, `Notices`, `Exams`, `Payments`, `Bus`, `Clubs`, `Routine`, `Holidays`, `Quizzes`, `Results`, etc. |

Paste [`aust-iums-data/tools/setup_scheduled_sheet.gs`](../aust-iums-data/tools/setup_scheduled_sheet.gs) into **Extensions → Apps Script** and run `organizeMessagesTabs` once to build `Message Rules` and organize `Messages` without losing any rows. The **Amraust** menu provides **`+ New Scheduled Message`**, **`Manage Scheduled Messages`**, **`+ Add Evergreen Message`**, **`Manage Evergreen Messages`**, **`Edit Category Rules`**, **`Organize & Style Messages Tabs`**, and **`Fix Time Validation`**. *(Legacy `Messages A:C` and `Scheduled ID | Active | Schedule | When | ...` layouts remain supported.)*

Cloudflare watches saved changes (with a 1-minute cron backup), blocks formulas (`=`) in all rows, serves `GET /messages-v2.json` with `ETag`/`304`, and sends a silent `messages_updated` FCM refresh whenever message content changes so closed devices reschedule promptly. Offline the app uses the last valid cached feed, then the [bundled JSON fallback](../assets/data/student_messages_fallback.json).

Illustrated weekend tips and holiday greetings with Home delivery appear above Today from their scheduled time until midnight. Scheduled announcements appear in Today when there are no active or upcoming classes, or during holidays. Scheduled notifications stay in the Notifications Hub until Dhaka midnight with unread dot tracking. When a student signs in or reopens the Android app, it can deliver missed alerts before they expire.

Students can control the two categories separately in Settings.
- **Weekend tips and holidays** (`student_messages_v2` silent channel)
- **Campus announcements** (`student_announcements` standard alert channel)

On Android, **Test student notification** schedules a sample alert 10 seconds later so students can check lock-screen delivery.

From the repository root, run `flutter test test/student_messages_test.dart`.
