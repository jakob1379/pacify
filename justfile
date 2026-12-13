# List available recipes.
default:
    @just --list

# Install project dependencies.
setup: get

# Install Dart and Flutter dependencies.
get:
    flutter pub get

# Run static analysis.
analyze: get
    flutter analyze

# Format Dart sources.
format: get
    dart format .

# Sort Dart imports.
sort-imports: get
    dart run import_sorter:main --no-comments --no-emojis

# Run tests.
test: get
    flutter test

# Generate native splash assets.
splash: get
    dart run flutter_native_splash:create

# Remove Flutter and Dart build artifacts.
clean:
    flutter clean
    rm -rf build .dart_tool

# Remove all build artifacts and stop Gradle.
clean-all: clean clean-gradle stop-gradle

# Clean Gradle project build outputs.
clean-gradle:
    cd android && ./gradlew --no-daemon clean

# Stop Gradle daemons.
stop-gradle:
    cd android && ./gradlew --stop

# Run on the automatically selected device.
run: setup
    flutter run

# Run on iOS.
run-ios device_id: setup
    flutter run -d "{{ device_id }}"

# Run on Android.
run-android: setup
    #!/usr/bin/env bash
    set -euo pipefail
    device="$(adb devices | awk 'NR > 1 && $2 == "device" {print $1; exit}')"
    if [[ -z "$device" ]]; then echo "No attached Android device." >&2; exit 1; fi
    flutter run -d "$device"

# Build and update an attached Android device (debug by default).
install mode="--debug": get
    #!/usr/bin/env bash
    set -euo pipefail
    device="$(adb devices | awk 'NR > 1 && $2 == "device" {print $1; exit}')"
    if [[ -z "$device" ]]; then echo "No attached Android device." >&2; exit 1; fi
    case "{{ mode }}" in
      --debug) variant=debug ;;
      --release) variant=release ;;
      *) echo "usage: just install [--debug|--release]" >&2; exit 2 ;;
    esac
    flutter build apk "--$variant"
    adb -s "$device" install -r "build/app/outputs/flutter-apk/app-$variant.apk"

# Build a release Android APK.
build-android: setup
    flutter build apk --release

# Build a release iOS app.
build-ios: setup
    flutter build ios --release
