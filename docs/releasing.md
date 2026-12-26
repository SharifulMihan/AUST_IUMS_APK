# Publishing AUST IUMS In-App Updates

AUST IUMS includes a built-in **GitHub Releases In-App Updater** for Android. Once users have a build containing the updater, every new release published on GitHub is detected automatically inside the app and installed in-place with zero browser downloads.

## 1. One-Time Keystore Setup (Required for In-Place Updates)

Android only allows in-place updates (preserving user sessions, CGPA PIN, and quiz reminders) when every release APK is signed with the **exact same keystore**.

1. Create a private release keystore outside the repo (back it up securely — never commit it to Git):
   ```bash
   keytool -genkeypair -v \
     -keystore /path/to/aust-iums-release.jks \
     -keyalg RSA -keysize 2048 -validity 10000 \
     -alias aust-iums
   ```
2. Copy `android/key.properties.example` to `android/key.properties` and fill in your keystore path and passwords.

## 2. Bump Version & Build Split APKs

Every release **must** increase both the semantic version and the build number after `+` in `pubspec.yaml`:

```yaml
version: 1.0.1+2
```

Run checks and build the 3 ABI APKs:

```bash
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

## 3. Generate CDN Update Manifest & Publish GitHub Release

Copy the split APKs into `releases/` using the existing filenames, commit them on `main`, and push the matching version tag. The tag workflow checks the APK versions, publishes the assets, and updates `releases/latest.json` on `main` once the release is available.

To supply release notes and precompute the asset metadata before tagging, generate the manifest alongside the APKs:

```bash
dart run tool/generate_release_manifest.dart --notes "Short summary of improvements and bug fixes."
```

Push the release tag after its commit is on `main`:

```bash
git tag v1.0.1
git push origin v1.0.1
```

> **SHA-256 verification:** GitHub automatically attaches a `sha256:...` digest to each release asset, and `tool/generate_release_manifest.dart` embeds the exact same SHA-256 digests into `releases/latest.json`.

## Notes

- Existing users on builds created before the updater was added must install the first updater-enabled APK once manually.
- Keep APK filenames containing `arm64-v8a`, `armeabi-v7a`, or `x86_64` so the app automatically picks the smallest matching binary for each phone.
- Do **not** mark public releases as **Draft** or **Pre-release**, because the updater only queries `/releases/latest`.
