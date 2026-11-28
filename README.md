# Aegis Hive

An offline-first, portrait-mode Android Fortress Defense game built with **Flutter** and the **Flame** 2D game engine (`450 × 800` fixed logical resolution, 100% procedural Canvas rendering).

## Architecture

Strict 4-layer separation:

- `lib/domain/` — Pure Dart models, arena constants, weapon/fusion matrices, mutation engine, progression math, and telemetry (**zero Flutter or Flame imports**).
- `lib/data/` — Persistence contracts (`SaveRepository`), atomic local JSON persistence, and ephemeral `NoOpSaveRepository` for God Mode.
- `lib/engine/` — Flame `FlameGame`, `World`, components, systems, and procedural Canvas renderers.
- `lib/ui/` — Flutter overlays, screens, and app shell (`AegisHiveApp`).

Implementation roadmap and progress live under [`docs/implementation_plan.md`](docs/implementation_plan.md) and [`docs/PROGRESS.md`](docs/PROGRESS.md).

## Tech Stack

- **Flutter** `3.50.1` (Dart `3.14.0`)
- **Flame** `^1.38.2` & **flame_test** `^2.3.1`
- **path_provider** `^2.1.6`
- **Target Platform**: Android (`portraitUp`, `450 × 800` fixed logical world)

## Local Verification

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
dart analyze
flutter analyze --fatal-infos --fatal-warnings
flutter test
flutter build apk --debug
```
