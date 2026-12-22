# Pacify

Pacify is a mobile app that estimates your walking or running pace in steps per
minute (SPM) from your phone's accelerometer and connects to Spotify to match
playback to your pace.

[![CI](https://github.com/jakob1379/pacify/actions/workflows/ci.yml/badge.svg)](https://github.com/jakob1379/pacify/actions/workflows/ci.yml)

<p align="center">
  <img src=".github/assets/cadence-hero.svg" width="100%"
       alt="A running accelerometer trace is compared with a copy of itself shifted by 11 to 26 samples. Each shift gets a bar for the average difference. The shortest bar, at about 17 samples, is the stride period, shown as 173 steps per minute with 28% confidence. A strip shows the cycle: about 5 seconds of measuring, then a 15 second pause.">
</p>

## Quick start

The `justfile` recipes require a POSIX shell through the Nix development
environment (Linux, macOS, or WSL); native Windows shells are not supported.

```bash
# Build and install a debug build (Pacify Dev) on the attached Android device
just install

# Or install a local release-mode build
just install --release
```

Build, emulator and per-platform setup are in [DEVELOPMENT.md](DEVELOPMENT.md).

## How it works

The animation above shows the idea on a simulated running signal. Each
measurement goes through these steps:

1. **Sample.** Pacify reads the accelerometer at about 50 Hz and keeps the magnitude
   of each reading.
2. **Compare.** After 256 samples (about 5 seconds) it smooths the window
   lightly and compares it with shifted copies of itself, one per shift that
   maps to 90 to 240 SPM. The average difference for each shift is the AMDF
   (Average Magnitude Difference Function).
3. **Pick the step.** The first clear valley in that curve is the time between
   two steps, measured over two steps when possible because left and right
   differ. It converts to SPM. Valleys that are too shallow (below 10%
   confidence), and walking paces with impacts as hard as running, are treated
   as no pace.
4. **Smooth.** A time-aware Kalman filter combines the new reading with earlier
   ones.
5. **Pause.** The app waits 15 seconds, keeps the last pace on screen, then
   starts a fresh window. A window without a pace is retried at once.

Walking slower than about 90 SPM normally shows no pace. A phone in a swinging hand is the
hardest case and leaves more gaps than a pocket.

## Spotify setup

On Android, Pacify connects through the installed Spotify app using Spotify
App Remote. If native connection is unavailable, it falls back to Spotify's
Authorization Code flow with PKCE in the browser. The mobile app uses only the
public client ID and never embeds a client secret.

In the [Spotify Developer Dashboard](https://developer.spotify.com/dashboard),
add an Android app with package `com.jgalabs.pacify.dev` (the dev flavor) or
`com.jgalabs.pacify` (prod) and its SHA-1 signing fingerprint, then add this
redirect URI:

```text
http://127.0.0.1:8888/callback
```

The current Nix dev-build fingerprint is
`2C:05:BC:04:1F:A1:D4:1B:5A:8E:F9:95:59:3C:D2:D1:CA:99:FA:2A`.
Use `cd android && ./gradlew signingReport` to verify the fingerprint for
another signing key. Prod releases use a separate upload key, see
[Release](DEVELOPMENT.md#release).

To use another Spotify app, override the bundled development client ID:

```bash
flutter run --flavor dev --dart-define=SPOTIFY_CLIENT_ID=your_client_id
```

Spotify Premium is required for playback control.

## Features

- Real-time pace estimation using AMDF and Kalman filtering
- Start/stop tracking controls with Android foreground service support
- Optional Spotify app connection with secure OAuth PKCE fallback
- Run recorder that saves raw motion data to a CSV file you can share
- Diagnostics page with the motion trace, the AMDF similarity across BPM, raw
  and filtered BPM, confidence and uncertainty
- Simulated sensor mode for testing without hardware
- Sampling and pause cycle: one 256-sample window (about 5 s), then a 15 s pause
  once a pace is found

## Platforms

| Platform | Sensor                               |
| -------- | ------------------------------------ |
| Android  | Needs a device with an accelerometer |
| iOS      | Needs a device with an accelerometer |
| Linux    | Simulated mode only                  |

To use simulated data, set `_useSimulation = true` in
`lib/features/cadence_detector/presentation/pages/cadence_page.dart`.

## Development

See [DEVELOPMENT.md](DEVELOPMENT.md) for prerequisites, the Nix dev shell,
justfile targets, tests and troubleshooting.

## License

[MIT](LICENSE)
