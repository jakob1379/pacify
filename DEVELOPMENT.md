# Development Guide

This guide covers how to set up, build, and run the Pacify app on Android and iOS.

## Prerequisites

### Flutter SDK
- Flutter 3.38.3 or later (check with `flutter --version`)
- Dart SDK included with Flutter
- Just command runner (included in the Nix development environment)

### Android Development
- **Android Studio** (recommended) or VS Code with Flutter/Dart plugins
- **Android SDK** (API 36 minimum)
- **Java JDK 17** (required by Gradle)
- Optional: Android emulator or physical device with USB debugging enabled

### iOS Development (macOS only)
- **Xcode 15+** (from Mac App Store)
- **CocoaPods** (`sudo gem install cocoapods`)
- Optional: iOS simulator or physical device with developer mode enabled

### Nix Development Environment (Optional)
The project includes a Nix flake for reproducible development environments:
```bash
nix develop
```

The dev shell also installs the Git hooks from `flake.nix`: formatting, workflow
linting, a secret scan and a conventional commit check. They run in every clone
and worktree where you entered the dev shell once; other worktrees commit
without them. CI runs the same hooks with
`nix build --no-link .#checks.x86_64-linux.pre-commit`.

The flake includes:
- Android SDK with API 36 and 35
- Android NDK 28.2.13676358
- Android emulator (version 35.3.11) and system images (Google APIs Playstore)
- Flutter, Java JDK 17, Android Studio, Gradle, and Just
- All necessary dependencies for Android development

To customize the environment (e.g., change platform versions, add NDK), modify `flake.nix`:
- Update `platformVersions` array
- Adjust `emulatorVersion` if needed
- Update `ndkVersions` when Flutter changes its required NDK

## Setting Up

1. **Clone the repository**
   ```bash
   git clone <repository-url>
   cd pacify
   ```

2. **Install dependencies**
   ```bash
   just setup
   ```

3. **Verify setup**
   ```bash
   flutter doctor
   ```
   Ensure all required components (Flutter, Android toolchain, Xcode) are marked as available.

## Android Development

### Running on Android Emulator

1. **Start an Android emulator**
   - Open Android Studio → AVD Manager
   - Create a virtual device (recommended: Pixel 6, API 36)
   - Start the emulator

2. **Run the app**
   ```bash
   # Using Flutter CLI
   flutter run -d android --flavor dev

   # Using Just
   just run-android
   ```

### Running on Physical Android Device

1. **Enable Developer Options**
   - Go to Settings → About Phone → Tap "Build Number" 7 times
   - Go to Settings → Developer Options → Enable "USB Debugging"

2. **Connect device**
   ```bash
   # Check device is recognized
   flutter devices

   # Run the app
   flutter run -d <device-id> --flavor dev

   # Or build and install a debug build of the dev flavor
   just install

   # Use a local release-mode build instead
   just install --release
   ```

### Building for Android

There are two flavors that install next to each other. Android builds always
need one: the `just` recipes use `dev`, and `flutter` commands need `--flavor`.

**Never use `flutter run` or `flutter install` with `prod` or without a flavor on
a phone with recordings you want to keep.** They can uninstall the app, which
deletes its data. `just install --release prod` never uninstalls: it updates the
app, or fails if the signing key differs.

| Flavor | Package                  | Launcher name | Release signing |
| ------ | ------------------------ | ------------- | --------------- |
| `dev`  | `com.jgalabs.pacify.dev` | Pacify Dev    | debug key       |
| `prod` | `com.jgalabs.pacify`     | Pacify        | upload key      |

```bash
# Release-mode APK of the dev flavor (local testing)
just build-android

# Signed prod APK and app bundle (need the upload key, see Release)
just build-android prod
flutter build appbundle --release --flavor prod
```

### Android-Specific Notes

- **Foreground Service**: The app uses a foreground service for continuous sensor reading on Android. This requires the `FOREGROUND_SERVICE` permission and shows a persistent notification while active.
- **Background use**: Onboarding asks for an exemption from battery optimization (`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`). Without it, some phones (seen on OnePlus) kill the app about five minutes after the screen goes off, foreground service included.
- **Sensor Access**: The app uses accelerometer data (normal permission, no runtime request needed).
- **Simulated Mode**: The app uses the real accelerometer by default. To use simulated sensor data, change `_useSimulation = true` in `cadence_page.dart`.

## iOS Development

### Running on iOS Simulator (macOS only)

1. **Start iOS Simulator**
   ```bash
   open -a Simulator
   ```

2. **Run the app**
   ```bash
   # Using Flutter CLI
   flutter run -d ios

   # Using Just
   flutter devices
   just run-ios <simulator-id>
   ```

### Running on Physical iOS Device (macOS only)

1. **Configure Xcode**
   - Open `ios/Runner.xcworkspace` in Xcode
   - Select your development team in Signing & Capabilities
   - Connect your iPhone via USB

2. **Run the app**
   ```bash
   flutter run -d <device-id>
   just run-ios <device-id>
   ```

### Building for iOS

```bash
# Debug build
flutter build ios --debug

# Release build (requires macOS and Xcode)
flutter build ios --release

# Using Just
just build-ios
```

### iOS-Specific Notes

- **Background Modes**: iOS requires background modes configuration for continuous sensor reading.
- **Privacy Permissions**: The app requires motion & fitness permissions in Info.plist.
- **Simulator Limitations**: iOS simulators don't have real accelerometers; use simulated mode.

## Linux Development

The app can run on Linux desktop with simulated sensor data only (real accelerometer not available).

### Running on Linux
```bash
# Enable Linux desktop support
flutter create --platforms=linux .

# Run the app
flutter run -d linux
```

### Linux-Specific Notes
- **Simulated Mode Only**: Linux uses simulated sensor data (no real accelerometer access)
- **Platform Support**: Requires Flutter with Linux desktop enabled
- **Dependencies**: Ensure GLFW and GTK development libraries are installed

## Development Workflow

### Using Justfile Commands

The project includes a `justfile` with common tasks:

```bash
# Install dependencies and generate code
just setup

# Run static analysis
just analyze

# Format code
just format

# Run tests
just test

# Clean build artifacts
just clean

# See all available commands
just
```

### Code Structure

- **`lib/features/cadence_detector/`** - Pace estimation feature
  - `data/services/` - Sensor services (real and simulated)
  - `presentation/bloc/` - State management
  - `presentation/pages/` - UI screens
- **`lib/main.dart`** - App entry point

### Switching Sensor Modes

The app supports two sensor modes:

1. **Simulated Mode**: Generates synthetic accelerometer data for testing
   ```dart
   // In cadence_page.dart
   static const bool _useSimulation = true;
   ```

2. **Real Sensor Mode** (default): Uses device accelerometer (requires physical device)
   ```dart
   static const bool _useSimulation = false;
   ```

**State Machine**: The app implements a sampling/pause cycle (5 seconds sampling, 15 seconds pause) matching the original Python simulation. During pause, visualizations are cleared and the last BPM is displayed.

## Platform-Specific Configuration

### Android (`android/app/build.gradle.kts` & `AndroidManifest.xml`)
- Minimum SDK: 24
- Target SDK: 36
- Foreground service permission
- Accelerometer permission

### iOS (`ios/Runner/Info.plist`)
- Minimum iOS: 12.0
- Motion & fitness privacy descriptions
- Background modes for location updates

## Testing

### Unit Tests
```bash
flutter test
```

### Integration Tests
```bash
flutter test integration_test/ --flavor dev
```

### Running on Multiple Devices
```bash
# Run on all connected devices. Only for Android: iOS has no dev flavor.
flutter run -d all --flavor dev
```

## Troubleshooting

### Common Android Issues

**"Gradle build failed"**
```bash
# Clean Gradle project build outputs
just clean-gradle

# Accept Android licenses
flutter doctor --android-licenses
```

**"Device not recognized"**
```bash
# Restart ADB server
adb kill-server && adb start-server
```

### Common iOS Issues

**"No development team selected"**
- Open `ios/Runner.xcworkspace` in Xcode
- Select your team in Signing & Capabilities

**"CocoaPods not installed"**
```bash
sudo gem install cocoapods
cd ios && pod install
```

### Flutter Issues

**"Packages out of date"**
```bash
flutter clean
flutter pub get
```

**"Build runner conflicts"**
```bash
just gen-clean
```

## Release

Every push to `main` runs [release.yml](.github/workflows/release.yml):

1. Commitizen reads the commits since the last tag. `feat` and breaking changes
   raise the minor version while Pacify is pre-1.0; `fix`, `perf` and `refactor`
   raise the patch version. Anything else releases nothing. PRs are squash-merged,
   so the PR title decides, and CI checks it. Body lines count too: one that
   starts with `fix:` or `BREAKING CHANGE:` also releases.
2. The workflow creates the tag and a GitHub Release with generated notes. Git
   tags are the only source of the version: `version` in `pubspec.yaml` is a
   placeholder for local builds.
3. It builds the prod bundle, with the number of commits as the version code,
   attaches it to the run and uploads it to the `internal` testing track.

Without the secrets below, the release still succeeds and the deploy shows a
notice. Promote a build to production by hand in Play Console. To deploy an
existing tag again:

```bash
gh workflow run release.yml -f tag=v0.2.0
```

Google Play accepts each version code once, so this fails for a tag that was
already uploaded. After a failed deploy, use this or "Re-run failed jobs";
"Re-run all jobs" skips the deploy because the tag already exists.

Undo a bad release with a PR titled `fix: ...`. `Revert "..."` releases nothing.

### One-time owner setup

1. Create the upload key outside the repo and back it up:

   ```bash
   keytool -genkeypair -v -storetype PKCS12 -keystore ~/pacify-upload.jks \
     -alias upload -keyalg RSA -keysize 4096 -validity 10000
   ```

   To sign prod builds locally, add `android/key.properties` (git-ignored) with
   `storeFile` (absolute path), `storePassword`, `keyAlias` and `keyPassword`. A
   PKCS12 keystore uses one password for both.

2. Create the GitHub environment, allow only `main` to use it, and set its secrets
   (`gh secret set` asks for each value):

   ```bash
   gh api -X PUT repos/jakob1379/pacify/environments/google-play \
     -F 'deployment_branch_policy[protected_branches]=false' \
     -F 'deployment_branch_policy[custom_branch_policies]=true'
   gh api -X POST repos/jakob1379/pacify/environments/google-play/deployment-branch-policies \
     -f name=main

   base64 -w0 ~/pacify-upload.jks | gh secret set ANDROID_KEYSTORE_BASE64 --env google-play
   gh secret set ANDROID_KEYSTORE_PASSWORD --env google-play
   gh secret set ANDROID_KEY_ALIAS --env google-play --body upload
   gh secret set ANDROID_KEY_PASSWORD --env google-play
   ```

   Keep the keystore and its password, with a backup outside this machine: every
   upload must be signed with this key.

3. Deploy the latest tag again with the command above. Without
   `PLAY_SERVICE_ACCOUNT_JSON` it only builds. Download the signed bundle from
   the run.

4. In Play Console, create the app, accept Play App Signing and upload that bundle
   to internal testing by hand. The API
   [only works after a first manual upload](https://developers.google.com/android-publisher/edits).

   **Before the first install from Play, save your recordings.** The old
   debug-signed app must be uninstalled first, and that deletes them. Open the old
   app, go to Record a run, tap Share all, and check that the files arrived. Only
   then uninstall it.

5. Fill in the app content forms: the
   [`health` foreground service](https://support.google.com/googleplay/android-developer/answer/13392821)
   (with a video of a user starting tracking), the
   [health apps declaration](https://support.google.com/googleplay/android-developer/answer/14738291),
   the privacy policy, data safety and content rating.

6. Create a Google Cloud service account with a JSON key, enable the
   [Google Play Android Developer API](https://developers.google.com/android-publisher/getting_started),
   invite the account in Play Console with permission to release to testing tracks.
   Save the key outside the repo, set the secret, then delete the file:

   ```bash
   gh secret set PLAY_SERVICE_ACCOUNT_JSON --env google-play < ~/pacify-play.json \
     && rm ~/pacify-play.json
   ```

   Google rejects finished releases while the app still has the Draft status. Until
   it has left Draft, upload drafts and roll them out in Play Console:

   ```bash
   gh variable set PLAY_RELEASE_STATUS --env google-play --body draft
   # later
   gh variable delete PLAY_RELEASE_STATUS --env google-play
   ```

7. In the [Spotify dashboard](https://developer.spotify.com/dashboard), register
   both packages with their SHA-1 fingerprints, because Spotify App Remote checks
   them:

   | Package                  | Fingerprint                                                    |
   | ------------------------ | -------------------------------------------------------------- |
   | `com.jgalabs.pacify.dev` | Debug key: `cd android && ./gradlew signingReport`             |
   | `com.jgalabs.pacify`     | App signing key: Play Console, App integrity, Play App Signing |
   | `com.jgalabs.pacify`     | Upload key, for prod builds installed without Play             |

New personal developer accounts also need
[12 testers in a closed test for 14 days](https://support.google.com/googleplay/android-developer/answer/14151465)
before production.

## Deployment

### Android

See [Release](#release).

### iOS
1. Update version in `ios/Runner/Info.plist`
2. Create provisioning profiles in Apple Developer Portal
3. Archive and upload via Xcode or Fastlane

## Additional Resources

- [Flutter Documentation](https://flutter.dev/docs)
- [Android Developer Guide](https://developer.android.com/guide)
- [iOS Developer Guide](https://developer.apple.com/ios/)
- [BLoC State Management](https://bloclibrary.dev/)

---
*Last updated: 2026-01-03*
