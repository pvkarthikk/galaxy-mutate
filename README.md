# Galaxy Mutate

An Android game built with **Flutter** and the **Flame** 2D game engine.

## Tech Stack

- **Flutter** `3.50.1` (Dart `3.14.0`)
- **Flame** `^1.38.2`
- **flame_test** `^2.3.1`
- **Target Platform**: Android (`minSdk 24`+, debug-signed release APK for initial builds)

## Local Development

```bash
# Install packages
flutter pub get

# Check formatting
dart format --output=none --set-exit-if-changed .

# Run static analysis
flutter analyze --fatal-infos --fatal-warnings

# Run unit & widget tests
flutter test --coverage

# Build release Android APK
flutter build apk --release
```

The built APK is output to `build/app/outputs/flutter-apk/app-release.apk`.

## CI/CD (GitHub Actions)

Configured in [`.github/workflows/ci.yml`](.github/workflows/ci.yml):

- **Every commit / PR**: Runs `flutter pub get`, `dart format` verification, `flutter analyze --fatal-infos --fatal-warnings`, and `flutter test --coverage`.
- **Every tag push** (and manual `workflow_dispatch`): Runs all Flutter checks first, then builds the release APK, uploads it as a workflow artifact, and publishes a GitHub Release with the APK attached (e.g. `galaxy-mutate-0.1.0.apk`).
