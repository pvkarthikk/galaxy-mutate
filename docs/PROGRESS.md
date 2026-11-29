# Aegis Hive — Implementation Progress

Tracking implementation phases from [`docs/implementation_plan.md`](implementation_plan.md).

## Phase Checklist

- [x] **Phase 0: Project Bootstrap, Architecture Skeleton & Tooling**
  - Portrait-locked Android config (`DeviceOrientation.portraitUp`, `android:screenOrientation="portrait"`, label `Aegis Hive`)
  - Dependencies: `flame: ^1.38.2`, `path_provider: ^2.1.6`, dev dependency `flame_test: ^2.3.1`
  - Strict 4-layer architecture scaffold:
    - `lib/domain/` (`arena_constants.dart` — pure Dart, zero Flutter/Flame imports)
    - `lib/data/` (`save_repository.dart` — offline persistence contract)
    - `lib/engine/` (`aegis_hive_game.dart`, `aegis_hive_world.dart`, `components/space_grid_background_component.dart`)
    - `lib/ui/` (`aegis_hive_app.dart` hosting `GameWidget<AegisHiveGame>`)
  - Fixed logical resolution `450 × 800` via `CameraComponent.withFixedResolution` (`Anchor.topLeft`)
  - Verification Gate: `dart analyze`, `flutter analyze --fatal-infos --fatal-warnings`, `flutter test`, `flutter build apk --debug`
- [x] **Phase 1: Core Combat Arena, Fortress Dome & Wave Loop**
  - `lib/domain/combat/`: Immutable models for `ElementType`, `TargetPriority`, `EnemyArchetype` (`Swarmer`, `Flanker`, `Bruiser`, `Mini-Boss`, `Stage Boss`), `WaveSpec` / `StageWaveCatalog`, `RunState`, `TargetSelector`, and `StageDirector` (15 waves with Mini-Bosses on Waves 5 & 10 and Stage Boss on Wave 15)
  - `lib/engine/arena/fortress_dome_component.dart`: Procedural Fortress Dome arc (`bottom ~16%`), curved Shield/HP gauges, central Guardian hub, 4 turret mounts (`T1..T4`), and pulsing Danger Line
  - `lib/engine/entities/`: `EnemyComponent` (distinct geometric silhouettes, hit flash, HP bar, tap-to-focus ring), `GuardianWeaponComponent`, and `GuardianProjectileComponent`
  - `lib/ui/combat_phase1_overlay.dart`: Wave/vitals top bar, `TARGET` priority cycler, Force Focus badge, and Victory/Defeat restart modal
  - Verification Gate: Pure Dart tests for targeting, dome geometry, `RunState`, and 15-wave progression; `flame_test` combat arena suite; UI HUD widget test; `dart analyze`, `flutter analyze --fatal-infos --fatal-warnings`, `flutter test`, and `flutter build apk --debug`
- [x] **Phase 2: 10-Weapon Arsenal & Elemental Tagging Pipeline**
  - `lib/domain/weapons/`: `WeaponId`, `WeaponDeliveryKind`, and `WeaponCatalog` with Lv.1–Lv.5 stat curves across all 10 weapons (2 per element across Kinetic, Thermal, Electric, Energy, Swarm/Control)
  - `lib/domain/combat/`: `StatusTag` (`Burning`, `Shocked`, `Pulled`, `Marked`, `Fractured`), `EnemyStatusContainer`, `DamageRequest`, `HitEvent`, and centralized `DamageResolver`
  - `lib/engine/`: `ObjectPool`, `ProjectilePool` (`WeaponProjectileComponent`), `ParticlePool` (`SparkParticleComponent`), `BeamPolylineVfxComponent`, `ShockwaveRingComponent`, `HazardZoneComponent` (`shrapnelMine`, `napalmZone`, `gravityWell`), and `TurretComponent` supporting all 10 weapons on dome sockets `T1..T4`
  - Verification Gate: `WeaponCatalog` & `DamageResolver` unit tests plus 10-weapon `flame_test` suite verifying every weapon mounts, fires, deals damage, and applies its elemental tag
- [x] **Phase 3: 2-Layer "All Combos" Synergy Engine (10 Reactions + 45 Pairwise Fusions)**
  - Layer 1 (`lib/domain/synergy/element_reaction.dart`): `ElementReactionCatalog` & `ElementReactionEngine` covering all 10 cross-element reactions (`Shrapnel Blast`, `Magnetized Rounds`, `Fracture Prism`, `Slingshot Orbit`, `Plasma Overload`, `Solar Collapse`, `Meltdown`, `Ionized Conduit`, `EMP Singularity`, `Event Horizon`) with per-enemy cooldowns and reaction-damage recursion guard
  - Layer 2 (`lib/domain/synergy/fusion_models.dart`, `fusion_matrix.dart`): `FusionCatalog` with 10 declarative `TriggerEventType`s × 10 `MiniPayloadType`s across all 45 pairs / 90 directional combos, `PayloadDispatcher` (`maxDepth = 1`, rate-limited), and `ComboDiscoveryTracker`
  - Visual & Interactive Wiring (`lib/engine/`, `lib/ui/`): Triple-rail glowing `===` energy tethers along dome arc in `FortressDomeComponent`, live donated mini-payload realization in `AegisHiveGame`, synergy callout pill, and 4-slot turret picker/upgrader in `CombatPhase1Overlay`
  - Verification Gate: Exhaustive unit tests across all 10 reactions & all 45 pairs / 90 directional combos, `flame_test` live reaction/fusion/tether tests, UI slot selector tests, `dart analyze`, `flutter analyze --fatal-infos --fatal-warnings`, `flutter test`, and `flutter build apk --debug`
- [x] **Phase 4: Configurable 2-Axis Hive Evolution Engine (Damage + Behavioral Mutations)**
  - `lib/domain/hive/hive_config.dart`: `HiveConfig` presets (`Off`, `Mild`, `Standard`, `Ruthless`) plus clamped custom slider parameters & JSON serialization
  - `lib/domain/hive/telemetry_tracker.dart`: Silent rolling damage share by `ElementType` and playstyle ratios (`top40KillRatio`, `singleWeaponCardRatio`, `focusTargetUsage`, `controlCoverage`, `domeDamageTaken`)
  - `lib/domain/hive/mutations.dart` & `hive_evolution_engine.dart`: 5 Damage Mutations (`Carapace Armor`, `Ablative Frost`, `Grounded Shell`, `Refractive Aura`, `Phase Mass`) with built-in weaknesses & physical trade-offs (FIFO cap of 2) + 4 Behavioral Mutations (`Void Blinkers`, `EMP Disruptors`, `Cloaked Stalkers`, `Acid Spitters`) at Wave 8+
  - Engine & visual integration: `DamageResolver` resistance/weakness multipliers, `RunState` shield regen suppression, `EnemyComponent` behavioral adaptation + procedural mutation overlays, and stealth reveal in `Gravity Vortex` / `Flamewheel` / `Prism Laser`
  - Verification Gate: Unit tests for all 4 presets, custom bounds, FIFO cap, all 5 Damage Mutations, all 4 Behavioral triggers, and `flame_test` behavioral verification
- [x] **Phase 5: Roguelike Card Draft, Anti-RNG Counter Slot & Combat HUD**
  - `lib/domain/draft/draft_card.dart` & `card_draft_engine.dart`: 3-card level-up generator (`New Turret` up to 4 slots, `Weapon Upgrade`, `Guardian Elemental Ammo`, `Gold Fusion Card` at Lv.2+ pairs), Slot-1 Anti-RNG Counter Guarantee across all 5 Damage and 4 Behavioral mutations, and `XpProgression`
  - `lib/domain/combat/ultimate_skill.dart` & `run_state.dart`: `Overdrive Pulse` (`+100%` fire rate for 5s) and `Orbital EMP Repair` (`+35` shield + reveal + EMP sweep), mini-boss `+1` reroll reward, `1x/2x` speed, and pause state
  - `lib/engine/`: Auto-draft pause/resume loop, Overdrive fire-rate scaling, Orbital EMP execution, and `2x` speed scaling across all Flame components
  - `lib/ui/`: Full 9:16 `CombatHudOverlay` (Top bar with Pause/Wave/`1x-2x`/Vitals, Hive Scan bar + tappable Mutation Resistance/Weakness chips, XP/Fusion Ready bar, bottom thumb zone Ultimates + Target Priority) and `CardDraftModal` with `REROLL`
  - Verification Gate: Domain tests for Counter Slot guarantee across all 9 mutations, Gold Fusion unlock, rerolls & Ultimates; `flame_test` pause/resume/speed/Ultimates tests; full Combat HUD & Draft widget tests; `flutter build apk --debug`
- [x] **Phase 6: Local Persistence, 0–2 Run Progression & Combo Codex**
  - `lib/data/save_repository.dart` & `local_json_save_repository.dart`: Offline atomic JSON save/load (`.tmp` write + atomic rename) with schema validation & `.corrupt` quarantine fallback
  - `lib/domain/progression/`: 15 scaled `StageCatalog` stages, permanent Scrap upgrades (`domeMaxHp`, `shieldRegen`, `guardianDamage`, `startingRerolls`), 6 equippable `ChipId`s (max 3 equipped), 5 starter + Blueprint-unlockable weapons, `RunOutcomeSummary` (100% Scrap & Blueprint retention on defeat), and `ComboCodexView`
  - Engine & combat integration: Stage HP/damage/scrap scaling, boss Blueprint drops & boss-kill heal Chip, Scrap Magnet / Catalyst / Overcharge / Adaptive Core modifiers, and end-of-run summary emission
  - `lib/ui/combo_codex_screen.dart`: Interactive 10×10 Combo Codex grid (`X / 45`) displaying Trigger × Payload combo details on tap
  - Verification Gate: Economy & Codex unit tests, `LocalJsonSaveRepository` atomic round-trip & corruption recovery tests, `ComboCodexScreen` widget test, `dart analyze`, `flutter analyze --fatal-infos --fatal-warnings`, and `flutter test`
- [x] **Phase 7: Ephemeral Session-Only God Mode ("Combo Lab")**
  - `lib/data/noop_save_repository.dart`: Strict memory-only `SaveRepository` (`persistsToDisk == false`) initialized from a deep clone with all 10 weapons, maxed upgrades, all Chips, infinite rerolls, and zero disk references
  - `lib/data/session_controller.dart`: Manages normal disk saves vs ephemeral God Mode sandbox with runtime invariant guard preventing any disk write in God Mode and clean restoration on exit or restart
  - Engine & UI Combo Lab: Persistent gold HUD border, `[LAB*]` badge, collapsible `GodModeLabBar` (`+FUSION`, `+MUTATE`, `GOD-SHIELD: ON/OFF`), unlimited `(∞)` draft rerolls, and Pause Menu Combo Codex / God Mode controls
  - Verification Gate: Isolation tests proving byte-for-byte disk immutability through full God Mode mutations & simulated restarts, `GodModeLabBar` live interaction tests, `dart analyze`, `flutter analyze --fatal-infos --fatal-warnings`, `flutter test`, and `flutter build apk --debug`
- [ ] **Phase 8: Complete 5-Screen Flow, Post-Run Debrief & Game Feel Polish**
- [ ] **Phase 9: Headless Balance Simulation, Full Regression & Release APK**
