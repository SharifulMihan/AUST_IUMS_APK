# Student app startup verification

## What changed

Flutter can draw the launch screen while Firebase, preferences and the encrypted token initialize. The existing two-second intro starts after Flutter renders its first frame. Its animation controller and painter keep the original sequence. The app restores the account before choosing Login, PIN setup or Home.

On Home, profile delays and errors no longer hide the dashboard. The app reads saved quizzes and the routine during the intro. It loads club images as needed and refreshes schedules in the background with the existing 15-minute cooldown. Manual refresh and update notifications can still force a check.

## Release measurements

The test used an Android 17 x86_64 emulator at 720 × 1560, with host graphics and no signed-in account. Both builds came from this workspace. The baseline used the source before the startup edits. Each run stopped the app process and retained app storage.

| Android measurement in milliseconds | Original release | Updated release |
| --- | --- | --- |
| Seven cold starts, in order | 1362, 1329, 1234, 1040, 886, 846, 849 | 869, 868, 787, 752, 777, 801, 755 |
| Median time to first display | 1040 | 787 |

The median fell by 253 ms, about 24%. The runs were sequential and the emulator warmed up during testing. Android's first display measurement excludes the time required to finish the intro and show an interactive destination. A separate warm reopen took 135 ms. An offline cold launch took 688 ms to first display. Both offline and simulated slow-network launches reached Login.

A separate debug trial was interrupted by emulator instability. The comparison above uses only the complete release runs. A physical phone, a real signed-in student session, fingerprint hardware and delivery of real push messages remain unverified.

## Repeating the checks

Run the automated suite, including the live public schedule download and offline restart test, from the project root.

```bash
dart analyze lib test
flutter test --dart-define=LIVE_SCHEDULES=true
```

For a diagnostic build, enable the optional startup timings. The distributed builds omit these logs. Run the launch command only on a test device where stopping the app is acceptable. It preserves the app's saved data.

```bash
flutter run --profile --dart-define=STARTUP_TRACE=true
adb shell am start -S -W -n edu.aust.unofficial.aust_iums/.MainActivity
adb logcat -d -s flutter:I
```

Filter for AmraustStartup. Each value is elapsed milliseconds from Dart entry. Capture first-frame, intro-start, intro-end and destination-frame separately from Android's TotalTime. For signed-in sessions, compare profile, routine and pin-decision timings too. The timing markers contain no account identifiers or credentials.
