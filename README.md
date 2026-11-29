# Aegis Hive

An offline-first, portrait-mode Android Fortress Defense game built with **Flutter** and **Flame** (`450 × 800` fixed logical resolution, 100% procedural Canvas & geometric vector rendering — zero external image assets required).

## Features

- **10-Weapon Modular Arsenal (5 Elements × 2 Archetypes):** Kinetic (`Aero-Shotgun`, `Hyper-Railgun`), Thermal (`Flamewheel`, `Sky-Barrage`), Electric (`Tesla Coil`, `Storm Spire`), Energy (`Prism Laser`, `Focus Beam`), and Swarm/Control (`Hive Pod`, `Gravity Vortex`), complete with pooled projectiles, beams, sparks, and floating callouts.
- **2-Layer "All Combos" Synergy Engine:**
  - **Layer 1:** Automatic cross-element reactions across all 10 elemental pairs (`Shrapnel Blast`, `Magnetized Rounds`, `Fracture Prism`, `Slingshot Orbit`, `Plasma Overload`, `Solar Collapse`, `Meltdown`, `Ionized Conduit`, `EMP Singularity`, `Event Horizon`).
  - **Layer 2:** Declarative `Trigger × Donated Mini-Payload` fusion registry unlocking all **45 weapon pairs / 90 directional combos** whenever equipped weapons reach Lv.2+.
- **Configurable 2-Axis Hive Evolution Engine:**
  - **Axis 1 (Damage Mutations):** Tracks element damage share and adapts with built-in counter weaknesses (FIFO cap of 2) using presets (`Off`, `Mild`, `Standard`, `Ruthless`) or custom sliders.
  - **Axis 2 (Behavioral Mutations):** Mid-run adaptations (`Void Blinkers`, `EMP Disruptors`, `Cloaked Stalkers`, `Acid Spitters`) responding to live combat telemetry.
- **Anti-RNG Card Draft & Active Ultimates:** Slot-1 guaranteed mutation counter cards, free & earned rerolls, `Overdrive Pulse` (`+100%` fire rate), `Orbital EMP Repair`, and Force Focus targeting.
- **5-Screen Offline Loop & Ephemeral God Mode ("Combo Lab"):** Command Hub (15 scaled stages, permanent upgrades, Chips, Blueprint unlocks), Hive Config, 10×10 interactive Combo Codex, lifecycle-aware Combat Arena, Post-Run Debrief with damage/mutation breakdown, and strict memory-only God Mode sandbox (`NoOpSaveRepository` — zero disk writes).

## Architecture

Strict 4-layer separation:

- `lib/domain/` — Pure Dart models, arena constants, weapon/fusion matrices, mutation engine, progression math, and telemetry (**zero Flutter or Flame imports**).
- `lib/data/` — Offline persistence contracts (`SaveRepository`), atomic `LocalJsonSaveRepository`, ephemeral `NoOpSaveRepository`, and `SessionController`.
- `lib/engine/` — Flame `FlameGame`, `World`, Fortress Dome, turret/enemy components, object pools, and procedural Canvas renderers.
- `lib/ui/` — Flutter screens & overlays (`CommandHubScreen`, `HiveConfigScreen`, `ComboCodexScreen`, `CombatScreen`, `PostRunDebriefScreen`, `CombatHudOverlay`, `GodModeLabBar`).

Implementation specs and completed checklist live under [`docs/implementation_plan.md`](docs/implementation_plan.md) and [`docs/PROGRESS.md`](docs/PROGRESS.md).

## Tech Stack

- **Flutter** `3.50.1` (Dart `3.14.0`)
- **Flame** `^1.38.2` & **flame_test** `^2.3.1`
- **path_provider** `^2.1.6`
- **Target Platform:** Android (`portraitUp`, adaptive vector launcher icon, R8 minification & resource shrinking, `450 × 800` fixed logical world)

## Local Verification & Release Build

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
dart analyze
flutter analyze --fatal-infos --fatal-warnings
flutter test
flutter test test/simulation/balance_sim_test.dart
flutter build apk --release
```
