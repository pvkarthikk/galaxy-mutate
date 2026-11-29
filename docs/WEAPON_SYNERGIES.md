# Aegis Hive — Weapon Synergy Reference

Aegis Hive uses a **2-Layer "All Combos" Synergy Architecture** across 10 modular turret weapons and 5 elements so any multi-weapon build produces deterministic, bounded, and readable synergies.

---

## 1. Weapons, Elements & Status Tags

| Weapon (`shortCode`) | Element | Applied Tag | Trigger Listener (Layer 2) | Donated Mini-Payload (Layer 2) | Cooldown | Payload Ratio |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Aero-Shotgun** (`SG`) | Kinetic | `Fractured` | Shotgun Pellet Burst | `Shrapnel Burst` (shrapnel mine) | 0.45s | 0.45× |
| **Hyper-Railgun** (`RG`) | Kinetic | `Fractured` | Railgun Wall Ricochet | `Rail Lance` (piercing mini-slug) | 0.55s | 0.55× |
| **Flamewheel** (`FW`) | Thermal | `Burning` | Flamewheel Rebound | `Ember Saw` (bouncing sawblade) | 0.45s | 0.45× |
| **Sky-Barrage** (`SB`) | Thermal | `Burning` | Missile Salvo Impact | `Micro-Missile` (incendiary rocket) | 0.50s | 0.48× |
| **Tesla Coil** (`TC`) | Electric | `Shocked` | Tesla Arc Jump | `Arc Spark` (chain zap) | 0.40s | 0.42× |
| **Storm Spire** (`SS`) | Electric | `Shocked` | Sky-Bolt Strike | `Thunder Spike` (localized sky bolt) | 0.50s | 0.52× |
| **Prism Laser** (`PL`) | Energy | `Marked` | Prism Beam Refraction | `Refract Ray` (split laser ray) | 0.42s | 0.44× |
| **Focus Beam** (`FB`) | Energy | `Marked` | Focus Lock Tick | `Core Pulse` (high-crit pulse wave) | 0.42s | 0.50× |
| **Hive Pod** (`HP`) | Swarm/Control | `Pulled` | Micro-Wasp Strike | `Seeker Wasp` (homing drone) | 0.42s | 0.42× |
| **Gravity Vortex** (`GV`) | Swarm/Control | `Pulled` | Vortex Gravity Pulse | `Gravity Pinch` (compact vortex) | 0.55s | 0.45× |

**Direct Status Modifiers:**
- `Burning` (Thermal): Continuous damage-over-time (`potency * dt`).
- `Shocked` (Electric): `+15%` incoming damage (`1.15×`).
- `Fractured` (Kinetic): `+15%` incoming damage (`1.15×`).
- `Marked` (Energy): `+20%` additive crit chance on hits against marked enemies.
- `Pulled` (Swarm/Control): `0.55×` movement speed multiplier (`-45%` slow).

---

## 2. Layer 1 — Cross-Element Reactions (10 Pairs)

Whenever a non-reaction hit (`isReactionDamage == false`) strikes an enemy that holds at least one status tag of a different element, `ElementReactionEngine` evaluates cross-element reactions deterministically (sorted by `StatusTag.index`).

- **Per-hit cap:** `ElementReactionEngine.maxReactionsPerHit = 2`
- **Per-enemy reaction cooldown:** `0.75s`
- **Minimum reaction bonus floor:** `max(4.0, baseHitDamage * bonusDamageMultiplier * metaMultiplier)`
- **Recursion rule:** Reaction splash hits set `isReactionDamage = true` so reactions never cascade infinitely.

| Reaction | Element Pair | Bonus Multiplier | AoE Radius | Extra Effect |
| :--- | :--- | :--- | :--- | :--- |
| **Shrapnel Blast** | Kinetic × Thermal | 0.45× | 60.0 | Knockback `18.0` |
| **Magnetized Rounds** | Kinetic × Electric | 0.40× | 85.0 | Wide shrapnel arc |
| **Fracture Prism** | Kinetic × Energy | 0.50× | 56.0 | Armor shatter burst |
| **Slingshot Orbit** | Kinetic × Swarm/Control | 0.38× | 68.0 | Knockback `26.0` |
| **Plasma Overload** | Thermal × Electric | 0.55× | 72.0 | High-damage blast |
| **Solar Collapse** | Thermal × Energy | 0.52× | 70.0 | Pull `65.0` |
| **Meltdown** | Thermal × Swarm/Control | 0.48× | 76.0 | Corrosive AoE splash |
| **Ionized Conduit** | Electric × Energy | 0.48× | 90.0 | Longest-radius surge |
| **EMP Singularity** | Electric × Swarm/Control | 0.42× | 82.0 | Pull `95.0` |
| **Event Horizon** | Energy × Swarm/Control | 0.50× | 84.0 | Pull `105.0` |

---

## 3. Layer 2 — Trigger × Donated Mini-Payload Matrix (45 Pairs / 90 Combos)

Any two distinct equipped turrets that reach **Lv.2+** unlock their shared **Gold Fusion Card** during level-up drafts. Once activated:

- **Bidirectional / Directional Independence:** Firing `Weapon A` emits `Weapon B`'s donated mini-payload (`A -> B`), and firing `Weapon B` emits `Weapon A`'s donated mini-payload (`B -> A`) under independent per-direction cooldown timers.
- **Recursion Cap:** `PayloadDispatcher.maxDepth = 1`. Donated mini-payload hits carry `recursionDepth = 1` and cannot trigger further Layer-2 payloads.
- **Per-Hit Stacking Cap & Fairness:** `PayloadDispatcher.maxPayloadsPerHit = 3`. Active pairs are sorted deterministically by `(first.index, second.index)`; only emitted directions start their cooldown timer, avoiding starvation when 4 turrets are fused.
- **Minimum Donated Damage:** `max(4.0, triggeringBaseDamage * payload.payloadDamageRatio)`.
