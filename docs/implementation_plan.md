Phase 0: Project Bootstrap, Architecture Skeleton & Tooling
Objective: Create a clean, compiling Flutter Android app locked to portrait mode with Flame wired up and CI-ready test tooling.

Deliverables:

Initialize Flutter project targeting Android (minSdk compatible with modern Flutter/Impeller) and lock orientation to DeviceOrientation.portraitUp.

Configure pubspec.yaml with flame: ^1.38.2, path_provider, and dev dependency flame_test: ^2.3.1.

Scaffold directory tree: lib/domain/, lib/data/, lib/engine/, lib/ui/, test/domain/, test/engine/, test/ui/, docs/PROGRESS.md.

Render a minimal dark-space FlameGame with CameraComponent.withFixedResolution(width: 450, height: 800) inside GameWidget.

Verification Gate: dart analyze, flutter test (smoke boot test), flutter build apk --debug.

Commit: feat(phase-0): bootstrap flutter flame project and portrait fixed-resolution arena → git push.

Phase 1: Core Combat Arena, Fortress Dome & Wave Loop
Objective: Build the playable 9:16 battlefield with auto-firing Guardian, 4 turret slots, wave spawner, and target selection.

Deliverables:

lib/domain/combat/: Immutable data models for ElementType, TargetPriority (nearest, boss, mutated, lowestHp), WaveSpec, EnemyArchetype (Swarmer, Bruiser, Flanker, Mini-Boss, Stage Boss), and RunState.

lib/engine/arena/: Procedural Fortress Dome Arc (bottom ~16% height) with curved energy shield bar, central Guardian core, and 4 positional turret mounts (T1/T4 flanks, T2/T3 inner) plus the Danger Line.

lib/engine/entities/: Base EnemyComponent with procedural geometric shapes, HP bars, damage flash, and smooth top-to-dome movement; basic GuardianWeaponComponent auto-firing rounds.

Tap-on-enemy Force Focus Target ring and TargetPriority selector logic.

15-wave Stage Director (spawning waves 1–15 with Mini-Bosses on Waves 5/10 and Stage Boss on Wave 15, win/loss state triggers).

Verification Gate: Pure Dart tests for targeting & wave progression; flame_test verifying enemy spawn, movement, damage, death, and dome HP depletion.

Commit: feat(phase-1): implement core 9:16 combat arena, dome arc, targeting, and 15-wave director → git push.

Phase 2: 10-Weapon Arsenal & Elemental Tagging Pipeline
Objective: Implement all 10 distinct weapons across the 5 elements and a centralized damage/status-tag pipeline.

Deliverables:

lib/domain/weapons/weapon_catalog.dart: Complete stat curves (Lv.1–Lv.5) and metadata for all 10 weapons:

Kinetic: Aero-Shotgun (knockback cone + shrapnel mines), Hyper-Railgun (full-screen piercing + wall ricochet).

Thermal: Flamewheel (bouncing fire sawblade + burn trail), Sky-Barrage (AoE missile salvo + napalm zones).

Electric: Tesla Coil (instant chain-lightning arcs), Storm Spire (vertical sky bolts + shockwave lanes).

Energy: Prism Laser (sweeping beam that refracts/splits on hit), Focus Beam (continuous lock-on ramp-up beam).

Swarm/Control: Hive Pod (autonomous homing micro-wasps splitting on kill), Gravity Vortex (pull/slow black-hole wells).

Centralized DamageResolver in lib/domain/combat/ applying base damage, crits, elemental status tags (Burning, Shocked, Pulled, Marked, Fractured) with durations, and emitting structured HitEvents.

Distinct procedural Flame renderers for projectiles, sweeping beams, lightning polylines, gravity wells, and homing wasps—with basic object pooling for high-frequency projectiles/particles to keep 60 FPS on mid-range Android devices.

Verification Gate: Unit tests for all 10 weapon stat definitions and DamageResolver; flame_test confirming every weapon mounts, fires, hits enemies, and applies its elemental tag cleanly.

Commit: feat(phase-2): add 10-weapon elemental arsenal, procedural VFX, and centralized damage pipeline → git push.

Phase 3: 2-Layer "All Combos" Synergy Engine (10 Reactions + 45 Pairwise Fusions)
Objective: Wire universal Element Reactions and the declarative Trigger × Donated Mini-Payload system so every weapon pair combos automatically.

Deliverables:

Layer 1 (ElementReactionEngine): Implement all 10 cross-element reactions (Solar Collapse, Plasma Overload, Shrapnel Blast, Meltdown, Magnetized Rounds, Ionized Conduit, EMP Singularity, Fracture Prism, Slingshot Orbit, Event Horizon) triggered automatically in DamageResolver with short per-enemy cooldowns to prevent infinite recursion.

Layer 2 (FusionMatrix): Implement the 10 Trigger Listeners and 10 Donated Mini-Payloads (PayloadDispatcher) with recursion depth cap (maxDepth = 1) and rate-limiting so chained payloads stay buttery at 60 FPS.

Fusion Naming & Metadata Generator: Deterministic naming/description generator for all 45 pairs (90 directional fusions) + ComboDiscoveryTracker event emission whenever a fusion triggers.

Visual Link Feedback: Glowing energy tether lines (===) drawn along the dome arc connecting fused turrets.

Verification Gate: Exhaustive unit test matrix iterating over all 10 element reactions and all 45 weapon pairs (90 directional Trigger × Payload combinations) to guarantee zero null references, zero infinite loops, and valid payload spawns.

Commit: feat(phase-3): build 2-layer synergy engine with 10 element reactions and 45-pair fusion matrix → git push.

Phase 4: Configurable 2-Axis Hive Evolution Engine (Damage + Behavioral Mutations)
Objective: Implement live run telemetry, configurable mutation difficulty, Damage Mutations with weaknesses, and Playstyle-Unique Behavioral Mutations.

Deliverables:

lib/domain/hive/hive_config.dart: Presets (Off, Mild, Standard, Ruthless) plus custom config fields (triggerIntervalWaves, resistancePercent, weaknessBonusPercent, maxDamageMutations, behavioralMutationEnabled).

lib/domain/hive/telemetry_tracker.dart: Silently tracks rolling damage by ElementType and playstyle ratios (top40KillRatio, singleWeaponCardRatio, controlCoverage, domeDamageTaken).

5 Damage Mutations (FIFO cap of 2): Carapace Armor, Ablative Frost, Grounded Shell, Refractive Aura, Phase Mass—integrated directly into DamageResolver and enemy movement/clustering logic.

4 Playstyle-Unique Behavioral Mutations (triggered Wave 8+):

Void Blinkers (blink past top 40% zone)

EMP Disruptors (temporarily jam highest-level turret for 4s)

Cloaked Stalkers (untargetable until revealed by Gravity/Flamewheel/Prism Laser)

Acid Spitters (stop outside close range and suppress shield regen)

Visual Cues: Distinct procedural visual overlays on mutated enemies (metallic border, mirror aura, frost shards, stealth shimmer, EMP pulse) + live Hive Scan progress model.

Verification Gate: Unit tests verifying all 4 presets, custom slider bounds, FIFO replacement at max 2 mutations, every Damage Mutation's resistance + weakness math, and each Behavioral Mutation trigger condition.

Commit: feat(phase-4): implement configurable 2-axis hive mutation engine and playstyle telemetry → git push.

Phase 5: Roguelike Card Draft, Anti-RNG Counter Slot & Combat HUD
Objective: Make the game fully playable end-to-end with Level-Up cards, guaranteed Counter Slots, free Rerolls, Ultimates, and the full 9:16 HUD.

Deliverables:

lib/domain/draft/card_draft_engine.dart:

Generates 3 cards per level-up (new turret up to 4 slots, weapon level-up, Guardian Elemental Ammo, or gold Fusion Card when any 2 equipped turrets are Lv.2+).

Counter Slot Guarantee: When ≥1 mutation is active, Slot 1 strictly picks a card countering an active mutation weakness.

Earned free Rerolls (base +1 per mini-boss kill).

Ultimates (Bottom Thumb Zone): 2 active skills (Overdrive Pulse and Orbital Shield Repair / EMP Sweep) with cooldown rings.

Flutter Combat HUD Overlay: Top bar (Pause, Stage/Wave, 1x/2x Speed), Hive Scan warning bar, tappable Active Mutation chips (popup showing resistance & weakness), XP bar (glows when Fusion is eligible), bottom thumb zone (Ult 1, Target Priority toggle, Ult 2), and clean Card Draft Modal that pauses/resumes the Flame loop safely.

Verification Gate: Widget + unit tests for Counter Slot guarantee, Fusion Card unlock rules, reroll decrement, and pause/resume stability; flutter build apk --debug.

Commit: feat(phase-5): add anti-rng card draft, counter slots, ultimates, and 9:16 combat HUD → git push.

Phase 6: Local Persistence, 0–2 Run Progression & Combo Codex
Objective: Add offline save data, Scrap/Chip meta-progression tuned to a 0–2 run clear curve, multi-stage scaling, and the 10×10 Combo Codex.

Deliverables:

lib/data/save_repository.dart: Abstract SaveRepository + LocalJsonSaveRepository (atomic JSON save with schema version & safe fallback on corruption).

Stage & Economy Tables (lib/domain/progression/):

15 handcrafted/scaled Stages with tuned HP/damage curves.

100% Scrap & Blueprint retention on defeat.

Permanent Upgrades (Dome Max HP, Shield Regen, Base Guardian Damage, Starting Rerolls) + equippable Chips (e.g., Guaranteed Turret Start, Boss Kill Heal, +15% Reaction Damage), cost-curved so 1–2 failed runs afford meaningful power spikes.

Combo Codex Data & Screen: Persistent 10×10 interactive grid showing discovered vs. undiscovered fusions out of 45 pairs, tapping a discovered cell shows its Trigger × Payload effect.

Verification Gate: Unit tests for JSON serialization round-trip, corruption recovery, 0–2 run Scrap affordability curve, and Codex discovery persistence.

Commit: feat(phase-6): add local json persistence, 0-2 run meta-progression, and 10x10 combo codex → git push.

Phase 7: Ephemeral Session-Only God Mode ("Combo Lab")
Objective: Implement the sandbox playground mode with an airtight architectural guarantee that nothing ever leaks to disk.

Deliverables:

lib/data/noop_save_repository.dart: Throws/no-ops all disk writes while returning an in-memory deep-cloned PlayerProfile with all 10 weapons unlocked, max upgrades, infinite rerolls, and all chips available.

SessionController: Handles entering/exiting God Mode cleanly; restarting the app always boots into normal mode from real disk storage.

In-Combat God Mode Strip (hidden in normal play, collapsible under Hive bar in God Mode):

[+FUSION] — instant picker to equip any 2 weapons and activate their Fusion Card live.

[+MUTATE] — live spawner to toggle any Damage or Behavioral Mutation on/off immediately.

[GOD-SHIELD: ON/OFF] — invincible dome toggle.

Persistent subtle gold border + [LAB*] badge in Top HUD.

Verification Gate: Dedicated isolation tests proving: (1) entering God Mode, mutating Scrap/Stages/Codex, and exiting restores original disk file byte-for-byte; (2) simulated app restart after God Mode yields zero persisted sandbox changes.

Commit: feat(phase-7): implement strict ephemeral session-only god mode and live combo lab bar → git push.

Phase 8: Complete 5-Screen Flow, Post-Run Debrief & Game Feel Polish
Objective: Connect all 5 screens smoothly and add tactile feedback (game juice) while keeping APK size tiny.

Deliverables:

Command Hub: Stage selector, Upgrades & Chips drawer, Hive Config screen (presets + custom sliders), Combo Codex entry, and God Mode toggle with clear "Session-only — progress not saved" indicator.

Post-Run Debrief Screen: Victory/Defeat banner, Scrap/Chips earned, Damage & Mutation Breakdown horizontal bar chart (visually explaining why the Hive mutated), discovered combos badge, and a 1-tap Upgrade & Retry flow.

Game Feel & Lifecycle Polish: Procedural hit-sparks, subtle camera shake on boss hits/reactions, pooled floating damage & reaction callouts (toggleable), crisp dark-neon typography, Android back-button handling, and auto-pause when the app backgrounds (AppLifecycleState.paused).

Verification Gate: Widget tests covering full navigation across all 5 screens, Hive Config persistence, and Debrief chart rendering; flutter build apk --debug.

Commit: feat(phase-8): complete 5-screen UI flow, damage breakdown debrief, and procedural game feel → git push.

Phase 9: Headless Balance Simulation, Full Regression & Release APK
Objective: Mathematically validate the 0–2 run curve, stress-test performance/edge cases, and produce a clean release build.

Deliverables:

Headless Balance Simulator (test/simulation/balance_sim_test.dart): Runs automated fast-forward simulations across Stages 1–10 under Standard mutations to confirm:

Optimal counter builds can clear in 0 upgrades.

Sub-optimal builds earn enough Scrap in 1–2 attempts to upgrade and clear cleanly.

No NaN/Infinity damage numbers or runaway entity counts across 15 waves.

Android Release Config: Clean app icon placeholder (procedural/adaptive vector), application label, R8/minification check, and README.md with build/run instructions.

Verification Gate: Full dart analyze, full flutter test, and flutter build apk --release succeeding with 0 errors.

Commit: chore(phase-9): add headless balance simulator, release config, and final verification → git push.
