import '../combat/element_type.dart';
import '../combat/status_effect.dart';
import 'weapon_id.dart';

/// Immutable per-level weapon combat parameters (Lv.1–Lv.5).
class WeaponLevelStats {
  /// Creates immutable [WeaponLevelStats].
  const WeaponLevelStats({
    required this.level,
    required this.damage,
    required this.fireIntervalSeconds,
    required this.range,
    required this.critChance,
    required this.critMultiplier,
    required this.statusDurationSeconds,
    required this.statusPotency,
    required this.projectileCount,
    required this.areaRadius,
    required this.specialPower,
  });

  /// Upgrade level (`1..5`).
  final int level;

  /// Base hit damage before elemental modifiers and crits.
  final double damage;

  /// Cooldown between shots in seconds.
  final double fireIntervalSeconds;

  /// Effective engagement range in logical units.
  final double range;

  /// Critical strike probability in `[0.0, 1.0]`.
  final double critChance;

  /// Critical damage multiplier (`>= 1.0`).
  final double critMultiplier;

  /// Duration in seconds of applied elemental [StatusTag].
  final double statusDurationSeconds;

  /// Intensity of applied status (e.g., Burning DPS).
  final double statusPotency;

  /// Count parameter (pellets, bounces, chains, splits, missiles, or wasps).
  final int projectileCount;

  /// Spatial effect radius (explosion, shockwave lane, chain jump, or well).
  final double areaRadius;

  /// Weapon-specific scalar (knockback, ricochet bonus, ramp cap, or pull).
  final double specialPower;
}

/// Complete catalog entry for one of the 10 modular turret weapons.
class WeaponDefinition {
  /// Creates a [WeaponDefinition] with 5 level entries (Lv.1–Lv.5).
  const WeaponDefinition({
    required this.id,
    required this.displayName,
    required this.shortCode,
    required this.element,
    required this.statusTag,
    required this.deliveryKind,
    required this.description,
    required this.levels,
  });

  /// Weapon identifier.
  final WeaponId id;

  /// Full display name.
  final String displayName;

  /// Compact 2-character code shown on turret mounts and HUD slots.
  final String shortCode;

  /// Elemental family.
  final ElementType element;

  /// Elemental status tag applied on direct weapon hit.
  final StatusTag statusTag;

  /// Mechanical delivery pattern.
  final WeaponDeliveryKind deliveryKind;

  /// Concise tactical summary.
  final String description;

  /// Level curve entries for levels 1 through 5.
  final List<WeaponLevelStats> levels;

  /// Returns stats for [level], clamped safely within `1..5`.
  WeaponLevelStats statsForLevel(int level) {
    final index = level.clamp(1, levels.length) - 1;
    return levels[index];
  }
}

/// Master catalog of all 10 modular weapons across the 5 elements.
abstract final class WeaponCatalog {
  /// All 10 weapon definitions in canonical order.
  static const List<WeaponDefinition> all = <WeaponDefinition>[
    _aeroShotgun,
    _hyperRailgun,
    _flamewheel,
    _skyBarrage,
    _teslaCoil,
    _stormSpire,
    _prismLaser,
    _focusBeam,
    _hivePod,
    _gravityVortex,
  ];

  static final Map<WeaponId, WeaponDefinition> _byId =
      Map<WeaponId, WeaponDefinition>.unmodifiable(<WeaponId, WeaponDefinition>{
        for (final weapon in all) weapon.id: weapon,
      });

  /// Looks up the [WeaponDefinition] for [id].
  static WeaponDefinition definitionFor(WeaponId id) => _byId[id]!;

  /// Returns all weapons belonging to [element].
  static List<WeaponDefinition> byElement(ElementType element) {
    return List<WeaponDefinition>.unmodifiable(
      all.where((weapon) => weapon.element == element),
    );
  }

  static const WeaponDefinition _aeroShotgun = WeaponDefinition(
    id: WeaponId.aeroShotgun,
    displayName: 'Aero-Shotgun',
    shortCode: 'SG',
    element: ElementType.kinetic,
    statusTag: StatusTag.fractured,
    deliveryKind: WeaponDeliveryKind.coneProjectiles,
    description:
        'Fires a knockback pellet cone and drops proximity shrapnel mines.',
    levels: <WeaponLevelStats>[
      WeaponLevelStats(
        level: 1,
        damage: 13.0,
        fireIntervalSeconds: 1.05,
        range: 420.0,
        critChance: 0.12,
        critMultiplier: 1.65,
        statusDurationSeconds: 3.0,
        statusPotency: 1.0,
        projectileCount: 4,
        areaRadius: 44.0,
        specialPower: 22.0,
      ),
      WeaponLevelStats(
        level: 2,
        damage: 16.0,
        fireIntervalSeconds: 0.96,
        range: 450.0,
        critChance: 0.14,
        critMultiplier: 1.70,
        statusDurationSeconds: 3.2,
        statusPotency: 1.1,
        projectileCount: 4,
        areaRadius: 48.0,
        specialPower: 26.0,
      ),
      WeaponLevelStats(
        level: 3,
        damage: 20.0,
        fireIntervalSeconds: 0.88,
        range: 480.0,
        critChance: 0.16,
        critMultiplier: 1.75,
        statusDurationSeconds: 3.5,
        statusPotency: 1.2,
        projectileCount: 5,
        areaRadius: 52.0,
        specialPower: 30.0,
      ),
      WeaponLevelStats(
        level: 4,
        damage: 25.0,
        fireIntervalSeconds: 0.82,
        range: 510.0,
        critChance: 0.18,
        critMultiplier: 1.80,
        statusDurationSeconds: 3.8,
        statusPotency: 1.3,
        projectileCount: 5,
        areaRadius: 56.0,
        specialPower: 34.0,
      ),
      WeaponLevelStats(
        level: 5,
        damage: 31.0,
        fireIntervalSeconds: 0.75,
        range: 540.0,
        critChance: 0.22,
        critMultiplier: 1.90,
        statusDurationSeconds: 4.0,
        statusPotency: 1.4,
        projectileCount: 6,
        areaRadius: 60.0,
        specialPower: 38.0,
      ),
    ],
  );

  static const WeaponDefinition _hyperRailgun = WeaponDefinition(
    id: WeaponId.hyperRailgun,
    displayName: 'Hyper-Railgun',
    shortCode: 'RG',
    element: ElementType.kinetic,
    statusTag: StatusTag.fractured,
    deliveryKind: WeaponDeliveryKind.piercingRail,
    description:
        'Fires a full-screen piercing slug that ricochets off arena walls.',
    levels: <WeaponLevelStats>[
      WeaponLevelStats(
        level: 1,
        damage: 42.0,
        fireIntervalSeconds: 1.65,
        range: 960.0,
        critChance: 0.20,
        critMultiplier: 1.85,
        statusDurationSeconds: 3.5,
        statusPotency: 1.0,
        projectileCount: 1,
        areaRadius: 16.0,
        specialPower: 14.0,
      ),
      WeaponLevelStats(
        level: 2,
        damage: 54.0,
        fireIntervalSeconds: 1.50,
        range: 960.0,
        critChance: 0.22,
        critMultiplier: 1.90,
        statusDurationSeconds: 3.8,
        statusPotency: 1.1,
        projectileCount: 1,
        areaRadius: 18.0,
        specialPower: 16.0,
      ),
      WeaponLevelStats(
        level: 3,
        damage: 68.0,
        fireIntervalSeconds: 1.38,
        range: 960.0,
        critChance: 0.25,
        critMultiplier: 2.00,
        statusDurationSeconds: 4.0,
        statusPotency: 1.2,
        projectileCount: 2,
        areaRadius: 20.0,
        specialPower: 18.0,
      ),
      WeaponLevelStats(
        level: 4,
        damage: 85.0,
        fireIntervalSeconds: 1.26,
        range: 960.0,
        critChance: 0.28,
        critMultiplier: 2.10,
        statusDurationSeconds: 4.2,
        statusPotency: 1.3,
        projectileCount: 2,
        areaRadius: 22.0,
        specialPower: 20.0,
      ),
      WeaponLevelStats(
        level: 5,
        damage: 105.0,
        fireIntervalSeconds: 1.14,
        range: 960.0,
        critChance: 0.32,
        critMultiplier: 2.25,
        statusDurationSeconds: 4.5,
        statusPotency: 1.4,
        projectileCount: 3,
        areaRadius: 24.0,
        specialPower: 22.0,
      ),
    ],
  );

  static const WeaponDefinition _flamewheel = WeaponDefinition(
    id: WeaponId.flamewheel,
    displayName: 'Flamewheel',
    shortCode: 'FW',
    element: ElementType.thermal,
    statusTag: StatusTag.burning,
    deliveryKind: WeaponDeliveryKind.bouncingSawblade,
    description:
        'Launches bouncing incendiary sawblades leaving a burning ember trail.',
    levels: <WeaponLevelStats>[
      WeaponLevelStats(
        level: 1,
        damage: 20.0,
        fireIntervalSeconds: 1.25,
        range: 720.0,
        critChance: 0.10,
        critMultiplier: 1.60,
        statusDurationSeconds: 3.5,
        statusPotency: 8.0,
        projectileCount: 1,
        areaRadius: 30.0,
        specialPower: 3.0,
      ),
      WeaponLevelStats(
        level: 2,
        damage: 25.0,
        fireIntervalSeconds: 1.15,
        range: 740.0,
        critChance: 0.12,
        critMultiplier: 1.65,
        statusDurationSeconds: 3.8,
        statusPotency: 11.0,
        projectileCount: 1,
        areaRadius: 34.0,
        specialPower: 4.0,
      ),
      WeaponLevelStats(
        level: 3,
        damage: 31.0,
        fireIntervalSeconds: 1.05,
        range: 760.0,
        critChance: 0.14,
        critMultiplier: 1.70,
        statusDurationSeconds: 4.0,
        statusPotency: 14.0,
        projectileCount: 2,
        areaRadius: 38.0,
        specialPower: 5.0,
      ),
      WeaponLevelStats(
        level: 4,
        damage: 38.0,
        fireIntervalSeconds: 0.96,
        range: 780.0,
        critChance: 0.16,
        critMultiplier: 1.75,
        statusDurationSeconds: 4.2,
        statusPotency: 17.0,
        projectileCount: 2,
        areaRadius: 42.0,
        specialPower: 6.0,
      ),
      WeaponLevelStats(
        level: 5,
        damage: 46.0,
        fireIntervalSeconds: 0.88,
        range: 800.0,
        critChance: 0.18,
        critMultiplier: 1.85,
        statusDurationSeconds: 4.5,
        statusPotency: 20.0,
        projectileCount: 3,
        areaRadius: 46.0,
        specialPower: 7.0,
      ),
    ],
  );

  static const WeaponDefinition _skyBarrage = WeaponDefinition(
    id: WeaponId.skyBarrage,
    displayName: 'Sky-Barrage',
    shortCode: 'SB',
    element: ElementType.thermal,
    statusTag: StatusTag.burning,
    deliveryKind: WeaponDeliveryKind.missileSalvo,
    description:
        'Unleashes an AoE missile salvo that ignites napalm zones on impact.',
    levels: <WeaponLevelStats>[
      WeaponLevelStats(
        level: 1,
        damage: 18.0,
        fireIntervalSeconds: 1.45,
        range: 760.0,
        critChance: 0.10,
        critMultiplier: 1.60,
        statusDurationSeconds: 3.5,
        statusPotency: 9.0,
        projectileCount: 3,
        areaRadius: 46.0,
        specialPower: 2.5,
      ),
      WeaponLevelStats(
        level: 2,
        damage: 22.0,
        fireIntervalSeconds: 1.35,
        range: 780.0,
        critChance: 0.12,
        critMultiplier: 1.65,
        statusDurationSeconds: 3.8,
        statusPotency: 12.0,
        projectileCount: 4,
        areaRadius: 52.0,
        specialPower: 2.8,
      ),
      WeaponLevelStats(
        level: 3,
        damage: 27.0,
        fireIntervalSeconds: 1.25,
        range: 800.0,
        critChance: 0.14,
        critMultiplier: 1.70,
        statusDurationSeconds: 4.0,
        statusPotency: 15.0,
        projectileCount: 4,
        areaRadius: 58.0,
        specialPower: 3.1,
      ),
      WeaponLevelStats(
        level: 4,
        damage: 33.0,
        fireIntervalSeconds: 1.15,
        range: 820.0,
        critChance: 0.16,
        critMultiplier: 1.75,
        statusDurationSeconds: 4.3,
        statusPotency: 18.0,
        projectileCount: 5,
        areaRadius: 62.0,
        specialPower: 3.4,
      ),
      WeaponLevelStats(
        level: 5,
        damage: 40.0,
        fireIntervalSeconds: 1.05,
        range: 840.0,
        critChance: 0.18,
        critMultiplier: 1.85,
        statusDurationSeconds: 4.6,
        statusPotency: 21.0,
        projectileCount: 6,
        areaRadius: 68.0,
        specialPower: 3.8,
      ),
    ],
  );

  static const WeaponDefinition _teslaCoil = WeaponDefinition(
    id: WeaponId.teslaCoil,
    displayName: 'Tesla Coil',
    shortCode: 'TC',
    element: ElementType.electric,
    statusTag: StatusTag.shocked,
    deliveryKind: WeaponDeliveryKind.chainLightning,
    description:
        'Discharges instant chain-lightning arcs across clustered enemies.',
    levels: <WeaponLevelStats>[
      WeaponLevelStats(
        level: 1,
        damage: 19.0,
        fireIntervalSeconds: 0.95,
        range: 640.0,
        critChance: 0.14,
        critMultiplier: 1.70,
        statusDurationSeconds: 3.0,
        statusPotency: 1.15,
        projectileCount: 3,
        areaRadius: 125.0,
        specialPower: 0.85,
      ),
      WeaponLevelStats(
        level: 2,
        damage: 24.0,
        fireIntervalSeconds: 0.88,
        range: 660.0,
        critChance: 0.16,
        critMultiplier: 1.75,
        statusDurationSeconds: 3.2,
        statusPotency: 1.15,
        projectileCount: 4,
        areaRadius: 135.0,
        specialPower: 0.88,
      ),
      WeaponLevelStats(
        level: 3,
        damage: 30.0,
        fireIntervalSeconds: 0.80,
        range: 680.0,
        critChance: 0.18,
        critMultiplier: 1.80,
        statusDurationSeconds: 3.5,
        statusPotency: 1.15,
        projectileCount: 5,
        areaRadius: 145.0,
        specialPower: 0.90,
      ),
      WeaponLevelStats(
        level: 4,
        damage: 36.0,
        fireIntervalSeconds: 0.74,
        range: 700.0,
        critChance: 0.20,
        critMultiplier: 1.85,
        statusDurationSeconds: 3.8,
        statusPotency: 1.15,
        projectileCount: 6,
        areaRadius: 155.0,
        specialPower: 0.92,
      ),
      WeaponLevelStats(
        level: 5,
        damage: 44.0,
        fireIntervalSeconds: 0.68,
        range: 720.0,
        critChance: 0.24,
        critMultiplier: 1.95,
        statusDurationSeconds: 4.0,
        statusPotency: 1.15,
        projectileCount: 7,
        areaRadius: 165.0,
        specialPower: 0.95,
      ),
    ],
  );

  static const WeaponDefinition _stormSpire = WeaponDefinition(
    id: WeaponId.stormSpire,
    displayName: 'Storm Spire',
    shortCode: 'SS',
    element: ElementType.electric,
    statusTag: StatusTag.shocked,
    deliveryKind: WeaponDeliveryKind.skyBolt,
    description:
        'Calls down vertical sky bolts that send shockwaves down enemy lanes.',
    levels: <WeaponLevelStats>[
      WeaponLevelStats(
        level: 1,
        damage: 34.0,
        fireIntervalSeconds: 1.40,
        range: 820.0,
        critChance: 0.15,
        critMultiplier: 1.75,
        statusDurationSeconds: 3.2,
        statusPotency: 1.15,
        projectileCount: 1,
        areaRadius: 34.0,
        specialPower: 0.65,
      ),
      WeaponLevelStats(
        level: 2,
        damage: 42.0,
        fireIntervalSeconds: 1.30,
        range: 820.0,
        critChance: 0.17,
        critMultiplier: 1.80,
        statusDurationSeconds: 3.4,
        statusPotency: 1.15,
        projectileCount: 1,
        areaRadius: 38.0,
        specialPower: 0.70,
      ),
      WeaponLevelStats(
        level: 3,
        damage: 51.0,
        fireIntervalSeconds: 1.20,
        range: 820.0,
        critChance: 0.19,
        critMultiplier: 1.85,
        statusDurationSeconds: 3.6,
        statusPotency: 1.15,
        projectileCount: 2,
        areaRadius: 42.0,
        specialPower: 0.75,
      ),
      WeaponLevelStats(
        level: 4,
        damage: 62.0,
        fireIntervalSeconds: 1.10,
        range: 820.0,
        critChance: 0.21,
        critMultiplier: 1.90,
        statusDurationSeconds: 3.9,
        statusPotency: 1.15,
        projectileCount: 2,
        areaRadius: 46.0,
        specialPower: 0.80,
      ),
      WeaponLevelStats(
        level: 5,
        damage: 76.0,
        fireIntervalSeconds: 1.00,
        range: 820.0,
        critChance: 0.25,
        critMultiplier: 2.00,
        statusDurationSeconds: 4.2,
        statusPotency: 1.15,
        projectileCount: 3,
        areaRadius: 50.0,
        specialPower: 0.85,
      ),
    ],
  );

  static const WeaponDefinition _prismLaser = WeaponDefinition(
    id: WeaponId.prismLaser,
    displayName: 'Prism Laser',
    shortCode: 'PL',
    element: ElementType.energy,
    statusTag: StatusTag.marked,
    deliveryKind: WeaponDeliveryKind.sweepingBeam,
    description:
        'Sweeps a radiant beam that refracts into split rays on first hit.',
    levels: <WeaponLevelStats>[
      WeaponLevelStats(
        level: 1,
        damage: 21.0,
        fireIntervalSeconds: 0.85,
        range: 760.0,
        critChance: 0.18,
        critMultiplier: 1.75,
        statusDurationSeconds: 3.5,
        statusPotency: 1.20,
        projectileCount: 2,
        areaRadius: 120.0,
        specialPower: 0.60,
      ),
      WeaponLevelStats(
        level: 2,
        damage: 26.0,
        fireIntervalSeconds: 0.78,
        range: 780.0,
        critChance: 0.20,
        critMultiplier: 1.80,
        statusDurationSeconds: 3.8,
        statusPotency: 1.20,
        projectileCount: 2,
        areaRadius: 130.0,
        specialPower: 0.65,
      ),
      WeaponLevelStats(
        level: 3,
        damage: 32.0,
        fireIntervalSeconds: 0.72,
        range: 800.0,
        critChance: 0.22,
        critMultiplier: 1.85,
        statusDurationSeconds: 4.0,
        statusPotency: 1.20,
        projectileCount: 3,
        areaRadius: 140.0,
        specialPower: 0.70,
      ),
      WeaponLevelStats(
        level: 4,
        damage: 39.0,
        fireIntervalSeconds: 0.66,
        range: 820.0,
        critChance: 0.25,
        critMultiplier: 1.90,
        statusDurationSeconds: 4.3,
        statusPotency: 1.20,
        projectileCount: 3,
        areaRadius: 150.0,
        specialPower: 0.75,
      ),
      WeaponLevelStats(
        level: 5,
        damage: 48.0,
        fireIntervalSeconds: 0.60,
        range: 840.0,
        critChance: 0.28,
        critMultiplier: 2.00,
        statusDurationSeconds: 4.6,
        statusPotency: 1.20,
        projectileCount: 4,
        areaRadius: 160.0,
        specialPower: 0.80,
      ),
    ],
  );

  static const WeaponDefinition _focusBeam = WeaponDefinition(
    id: WeaponId.focusBeam,
    displayName: 'Focus Beam',
    shortCode: 'FB',
    element: ElementType.energy,
    statusTag: StatusTag.marked,
    deliveryKind: WeaponDeliveryKind.lockOnBeam,
    description:
        'Locks onto a single target and ramps beam intensity continuously.',
    levels: <WeaponLevelStats>[
      WeaponLevelStats(
        level: 1,
        damage: 9.0,
        fireIntervalSeconds: 0.22,
        range: 740.0,
        critChance: 0.16,
        critMultiplier: 1.70,
        statusDurationSeconds: 3.0,
        statusPotency: 1.20,
        projectileCount: 1,
        areaRadius: 16.0,
        specialPower: 2.0,
      ),
      WeaponLevelStats(
        level: 2,
        damage: 11.5,
        fireIntervalSeconds: 0.20,
        range: 760.0,
        critChance: 0.18,
        critMultiplier: 1.75,
        statusDurationSeconds: 3.2,
        statusPotency: 1.20,
        projectileCount: 1,
        areaRadius: 18.0,
        specialPower: 2.35,
      ),
      WeaponLevelStats(
        level: 3,
        damage: 14.5,
        fireIntervalSeconds: 0.19,
        range: 780.0,
        critChance: 0.20,
        critMultiplier: 1.80,
        statusDurationSeconds: 3.5,
        statusPotency: 1.20,
        projectileCount: 1,
        areaRadius: 20.0,
        specialPower: 2.70,
      ),
      WeaponLevelStats(
        level: 4,
        damage: 18.0,
        fireIntervalSeconds: 0.17,
        range: 800.0,
        critChance: 0.22,
        critMultiplier: 1.85,
        statusDurationSeconds: 3.8,
        statusPotency: 1.20,
        projectileCount: 1,
        areaRadius: 22.0,
        specialPower: 3.05,
      ),
      WeaponLevelStats(
        level: 5,
        damage: 22.5,
        fireIntervalSeconds: 0.16,
        range: 820.0,
        critChance: 0.25,
        critMultiplier: 1.95,
        statusDurationSeconds: 4.0,
        statusPotency: 1.20,
        projectileCount: 1,
        areaRadius: 24.0,
        specialPower: 3.40,
      ),
    ],
  );

  static const WeaponDefinition _hivePod = WeaponDefinition(
    id: WeaponId.hivePod,
    displayName: 'Hive Pod',
    shortCode: 'HP',
    element: ElementType.swarmControl,
    statusTag: StatusTag.pulled,
    deliveryKind: WeaponDeliveryKind.homingSwarm,
    description:
        'Deploys autonomous homing micro-wasps that split on enemy kill.',
    levels: <WeaponLevelStats>[
      WeaponLevelStats(
        level: 1,
        damage: 13.0,
        fireIntervalSeconds: 1.15,
        range: 820.0,
        critChance: 0.10,
        critMultiplier: 1.60,
        statusDurationSeconds: 2.4,
        statusPotency: 1.0,
        projectileCount: 2,
        areaRadius: 20.0,
        specialPower: 2.0,
      ),
      WeaponLevelStats(
        level: 2,
        damage: 16.0,
        fireIntervalSeconds: 1.06,
        range: 840.0,
        critChance: 0.12,
        critMultiplier: 1.65,
        statusDurationSeconds: 2.6,
        statusPotency: 1.0,
        projectileCount: 3,
        areaRadius: 22.0,
        specialPower: 2.0,
      ),
      WeaponLevelStats(
        level: 3,
        damage: 20.0,
        fireIntervalSeconds: 0.98,
        range: 860.0,
        critChance: 0.14,
        critMultiplier: 1.70,
        statusDurationSeconds: 2.8,
        statusPotency: 1.0,
        projectileCount: 3,
        areaRadius: 24.0,
        specialPower: 2.0,
      ),
      WeaponLevelStats(
        level: 4,
        damage: 25.0,
        fireIntervalSeconds: 0.90,
        range: 880.0,
        critChance: 0.16,
        critMultiplier: 1.75,
        statusDurationSeconds: 3.0,
        statusPotency: 1.0,
        projectileCount: 4,
        areaRadius: 26.0,
        specialPower: 2.0,
      ),
      WeaponLevelStats(
        level: 5,
        damage: 31.0,
        fireIntervalSeconds: 0.82,
        range: 900.0,
        critChance: 0.18,
        critMultiplier: 1.85,
        statusDurationSeconds: 3.2,
        statusPotency: 1.0,
        projectileCount: 5,
        areaRadius: 28.0,
        specialPower: 2.0,
      ),
    ],
  );

  static const WeaponDefinition _gravityVortex = WeaponDefinition(
    id: WeaponId.gravityVortex,
    displayName: 'Gravity Vortex',
    shortCode: 'GV',
    element: ElementType.swarmControl,
    statusTag: StatusTag.pulled,
    deliveryKind: WeaponDeliveryKind.gravityWell,
    description:
        'Spawns black-hole wells that pull and slow enemies in clusters.',
    levels: <WeaponLevelStats>[
      WeaponLevelStats(
        level: 1,
        damage: 11.0,
        fireIntervalSeconds: 2.30,
        range: 720.0,
        critChance: 0.08,
        critMultiplier: 1.50,
        statusDurationSeconds: 3.0,
        statusPotency: 1.0,
        projectileCount: 1,
        areaRadius: 68.0,
        specialPower: 95.0,
      ),
      WeaponLevelStats(
        level: 2,
        damage: 14.0,
        fireIntervalSeconds: 2.15,
        range: 740.0,
        critChance: 0.10,
        critMultiplier: 1.55,
        statusDurationSeconds: 3.2,
        statusPotency: 1.0,
        projectileCount: 1,
        areaRadius: 75.0,
        specialPower: 110.0,
      ),
      WeaponLevelStats(
        level: 3,
        damage: 17.5,
        fireIntervalSeconds: 2.00,
        range: 760.0,
        critChance: 0.12,
        critMultiplier: 1.60,
        statusDurationSeconds: 3.5,
        statusPotency: 1.0,
        projectileCount: 1,
        areaRadius: 82.0,
        specialPower: 125.0,
      ),
      WeaponLevelStats(
        level: 4,
        damage: 21.5,
        fireIntervalSeconds: 1.85,
        range: 780.0,
        critChance: 0.14,
        critMultiplier: 1.65,
        statusDurationSeconds: 3.8,
        statusPotency: 1.0,
        projectileCount: 1,
        areaRadius: 89.0,
        specialPower: 140.0,
      ),
      WeaponLevelStats(
        level: 5,
        damage: 26.5,
        fireIntervalSeconds: 1.70,
        range: 800.0,
        critChance: 0.16,
        critMultiplier: 1.75,
        statusDurationSeconds: 4.0,
        statusPotency: 1.0,
        projectileCount: 1,
        areaRadius: 96.0,
        specialPower: 155.0,
      ),
    ],
  );
}
