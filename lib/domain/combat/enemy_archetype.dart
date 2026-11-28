/// Base enemy archetypes spawned across the 15-wave stage loop.
enum EnemyArchetype { swarmer, bruiser, flanker, miniBoss, stageBoss }

/// Immutable baseline stats for an [EnemyArchetype].
class EnemyArchetypeStats {
  /// Creates immutable baseline combat attributes for an enemy archetype.
  const EnemyArchetypeStats({
    required this.archetype,
    required this.displayName,
    required this.baseHp,
    required this.moveSpeed,
    required this.domeDamage,
    required this.radius,
    required this.xpReward,
    required this.scrapReward,
    required this.isBoss,
    this.lateralAmplitude = 0.0,
    this.lateralFrequency = 0.0,
  });

  /// Archetype identifier.
  final EnemyArchetype archetype;

  /// Display name used in telemetry and HUD indicators.
  final String displayName;

  /// Unscaled Wave 1 Stage 1 hit points.
  final double baseHp;

  /// Downward vertical movement speed in logical units per second.
  final double moveSpeed;

  /// Damage inflicted when reaching the Fortress Dome arc.
  final double domeDamage;

  /// Collision and base visual radius in logical units.
  final double radius;

  /// Experience points granted on defeat.
  final int xpReward;

  /// Meta-progression Scrap granted on defeat.
  final int scrapReward;

  /// Whether this archetype counts as a Boss priority target.
  final bool isBoss;

  /// Horizontal sinusoidal weave amplitude in logical units.
  final double lateralAmplitude;

  /// Horizontal weave angular frequency in radians per second.
  final double lateralFrequency;
}

/// Catalog of baseline stats for all Phase 1 enemy archetypes.
abstract final class EnemyArchetypeCatalog {
  static const Map<EnemyArchetype, EnemyArchetypeStats> _stats =
      <EnemyArchetype, EnemyArchetypeStats>{
        EnemyArchetype.swarmer: EnemyArchetypeStats(
          archetype: EnemyArchetype.swarmer,
          displayName: 'Swarmer',
          baseHp: 24.0,
          moveSpeed: 74.0,
          domeDamage: 8.0,
          radius: 13.0,
          xpReward: 5,
          scrapReward: 2,
          isBoss: false,
        ),
        EnemyArchetype.flanker: EnemyArchetypeStats(
          archetype: EnemyArchetype.flanker,
          displayName: 'Flanker',
          baseHp: 30.0,
          moveSpeed: 92.0,
          domeDamage: 10.0,
          radius: 14.0,
          xpReward: 7,
          scrapReward: 3,
          isBoss: false,
          lateralAmplitude: 46.0,
          lateralFrequency: 2.6,
        ),
        EnemyArchetype.bruiser: EnemyArchetypeStats(
          archetype: EnemyArchetype.bruiser,
          displayName: 'Bruiser',
          baseHp: 78.0,
          moveSpeed: 44.0,
          domeDamage: 18.0,
          radius: 20.0,
          xpReward: 12,
          scrapReward: 5,
          isBoss: false,
        ),
        EnemyArchetype.miniBoss: EnemyArchetypeStats(
          archetype: EnemyArchetype.miniBoss,
          displayName: 'Mini-Boss',
          baseHp: 260.0,
          moveSpeed: 32.0,
          domeDamage: 35.0,
          radius: 28.0,
          xpReward: 40,
          scrapReward: 18,
          isBoss: true,
        ),
        EnemyArchetype.stageBoss: EnemyArchetypeStats(
          archetype: EnemyArchetype.stageBoss,
          displayName: 'Hive Overlord',
          baseHp: 560.0,
          moveSpeed: 24.0,
          domeDamage: 60.0,
          radius: 38.0,
          xpReward: 100,
          scrapReward: 50,
          isBoss: true,
        ),
      };

  /// Returns baseline [EnemyArchetypeStats] for [archetype].
  static EnemyArchetypeStats statsFor(EnemyArchetype archetype) =>
      _stats[archetype]!;
}
