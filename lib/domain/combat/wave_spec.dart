import 'dart:math' as math;

import '../progression/save_schema_migrator.dart';
import '../progression/stage_catalog.dart';
import 'enemy_archetype.dart';

/// User-controlled rules governing enemy swarm size, wave cap, and spawn pace.
class SwarmWaveConfig {
  const SwarmWaveConfig._({
    required this.swarmDensityMultiplier,
    required this.maxSimultaneousEnemies,
    required this.spawnPaceMultiplier,
  });

  /// Reduced swarm count and slower spawn cadence for relaxed learning.
  const SwarmWaveConfig.light()
    : this._(
        swarmDensityMultiplier: 0.5,
        maxSimultaneousEnemies: 30,
        spawnPaceMultiplier: 0.85,
      );

  /// Default balanced 15-wave enemy density and cadence.
  const SwarmWaveConfig.standard()
    : this._(
        swarmDensityMultiplier: 1.0,
        maxSimultaneousEnemies: 60,
        spawnPaceMultiplier: 1.0,
      );

  /// Elevated enemy swarm count and faster arrivals.
  const SwarmWaveConfig.heavy()
    : this._(
        swarmDensityMultiplier: 1.5,
        maxSimultaneousEnemies: 80,
        spawnPaceMultiplier: 1.25,
      );

  /// High-intensity chaos swarm pushing arena enemy caps.
  const SwarmWaveConfig.chaos()
    : this._(
        swarmDensityMultiplier: 2.5,
        maxSimultaneousEnemies: 120,
        spawnPaceMultiplier: 1.5,
      );

  /// Builds a safely clamped [SwarmWaveConfig] from arbitrary inputs.
  factory SwarmWaveConfig.clamped({
    required double swarmDensityMultiplier,
    required int maxSimultaneousEnemies,
    required double spawnPaceMultiplier,
  }) {
    final safeDensity = swarmDensityMultiplier.isFinite
        ? swarmDensityMultiplier.clamp(0.5, 3.0)
        : 1.0;
    final safePace = spawnPaceMultiplier.isFinite
        ? spawnPaceMultiplier.clamp(0.5, 2.0)
        : 1.0;
    return SwarmWaveConfig._(
      swarmDensityMultiplier: safeDensity,
      maxSimultaneousEnemies: maxSimultaneousEnemies.clamp(10, 120),
      spawnPaceMultiplier: safePace,
    );
  }

  /// Parses a saved [SwarmWaveConfig] safely, falling back on malformed JSON.
  factory SwarmWaveConfig.fromJson(Map<String, Object?>? json) {
    if (json == null) {
      return const SwarmWaveConfig.standard();
    }
    return SwarmWaveConfig.clamped(
      swarmDensityMultiplier: SaveSchemaMigrator.safeDouble(
        json['swarmDensityMultiplier'],
        fallback: 1.0,
      ),
      maxSimultaneousEnemies: SaveSchemaMigrator.safeInt(
        json['maxSimultaneousEnemies'],
        fallback: 60,
      ),
      spawnPaceMultiplier: SaveSchemaMigrator.safeDouble(
        json['spawnPaceMultiplier'],
        fallback: 1.0,
      ),
    );
  }

  /// Multiplier applied to non-boss enemy counts per wave (`0.5..3.0`).
  final double swarmDensityMultiplier;

  /// Hard cap on simultaneous enemies spawned into the arena (`10..120`).
  final int maxSimultaneousEnemies;

  /// Spawn interval and inter-wave acceleration multiplier (`0.5..2.0`).
  final double spawnPaceMultiplier;

  /// Returns a safely clamped copy with updated parameters.
  SwarmWaveConfig copyWith({
    double? swarmDensityMultiplier,
    int? maxSimultaneousEnemies,
    double? spawnPaceMultiplier,
  }) {
    return SwarmWaveConfig.clamped(
      swarmDensityMultiplier:
          swarmDensityMultiplier ?? this.swarmDensityMultiplier,
      maxSimultaneousEnemies:
          maxSimultaneousEnemies ?? this.maxSimultaneousEnemies,
      spawnPaceMultiplier: spawnPaceMultiplier ?? this.spawnPaceMultiplier,
    );
  }

  /// Serializes this configuration to JSON.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'swarmDensityMultiplier': swarmDensityMultiplier,
      'maxSimultaneousEnemies': maxSimultaneousEnemies,
      'spawnPaceMultiplier': spawnPaceMultiplier,
    };
  }

  @override
  bool operator ==(Object other) {
    return other is SwarmWaveConfig &&
        other.swarmDensityMultiplier == swarmDensityMultiplier &&
        other.maxSimultaneousEnemies == maxSimultaneousEnemies &&
        other.spawnPaceMultiplier == spawnPaceMultiplier;
  }

  @override
  int get hashCode => Object.hash(
    swarmDensityMultiplier,
    maxSimultaneousEnemies,
    spawnPaceMultiplier,
  );
}

/// Scheduled batch of enemies of a single archetype within a wave.
class SpawnGroup {
  /// Creates a spawn batch definition.
  const SpawnGroup({
    required this.archetype,
    required this.count,
    required this.spawnIntervalSeconds,
    this.initialDelaySeconds = 0.0,
  });

  /// Enemy archetype produced by this group.
  final EnemyArchetype archetype;

  /// Total enemies to spawn from this group.
  final int count;

  /// Delay in seconds between consecutive spawns.
  final double spawnIntervalSeconds;

  /// Delay from wave start in seconds before the first enemy spawns.
  final double initialDelaySeconds;
}

/// Immutable specification for a single combat wave.
class WaveSpec {
  /// Creates a [WaveSpec] for [waveNumber].
  const WaveSpec({
    required this.waveNumber,
    required this.groups,
    required this.hpMultiplier,
    this.damageMultiplier = 1.0,
    this.interWaveDelaySeconds = 2.0,
  });

  /// 1-based wave index within the stage (`1..15`).
  final int waveNumber;

  /// Spawn groups belonging to this wave.
  final List<SpawnGroup> groups;

  /// Multiplicative HP scaling factor applied to all enemies in this wave.
  final double hpMultiplier;

  /// Multiplicative dome-damage scaling factor applied to enemies in this stage.
  final double damageMultiplier;

  /// Pause in seconds after clearing the wave before starting the next.
  final double interWaveDelaySeconds;

  /// Total number of enemies spawned across all groups in this wave.
  int get totalEnemyCount =>
      groups.fold<int>(0, (sum, group) => sum + group.count);

  /// Whether this wave includes a Mini-Boss.
  bool get hasMiniBoss =>
      groups.any((group) => group.archetype == EnemyArchetype.miniBoss);

  /// Whether this wave includes the Stage Boss.
  bool get hasStageBoss =>
      groups.any((group) => group.archetype == EnemyArchetype.stageBoss);
}

/// Builds the canonical 15-wave stage schedule with bosses on Waves 5, 10, 15.
abstract final class StageWaveCatalog {
  /// Number of waves per stage.
  static const int totalWaves = 15;

  /// Generates all 15 [WaveSpec] entries for [stageNumber] (1-based),
  /// scaled by optional user [swarmConfig].
  static List<WaveSpec> buildStageWaves({
    int stageNumber = 1,
    SwarmWaveConfig swarmConfig = const SwarmWaveConfig.standard(),
  }) {
    final stage = StageCatalog.stageFor(stageNumber);
    final isBaseline =
        swarmConfig.swarmDensityMultiplier == 1.0 &&
        swarmConfig.spawnPaceMultiplier == 1.0;
    final paceSqrt = math.sqrt(swarmConfig.swarmDensityMultiplier);
    final interWaveDelay = isBaseline
        ? 2.0
        : (2.0 / swarmConfig.spawnPaceMultiplier).clamp(0.6, 4.0);

    return List<WaveSpec>.unmodifiable(
      List<WaveSpec>.generate(totalWaves, (index) {
        final wave = index + 1;
        final hpMultiplier = (1.0 + (wave - 1) * 0.08) * stage.hpMultiplier;
        final baseGroups = _groupsForWave(wave);
        final groups = isBaseline
            ? baseGroups
            : List<SpawnGroup>.unmodifiable(
                baseGroups.map((group) {
                  final isBoss =
                      group.archetype == EnemyArchetype.miniBoss ||
                      group.archetype == EnemyArchetype.stageBoss;
                  final scaledCount = isBoss
                      ? group.count
                      : math.max(
                          1,
                          (group.count * swarmConfig.swarmDensityMultiplier)
                              .round(),
                        );
                  final scaledInterval = math.max(
                    0.15,
                    group.spawnIntervalSeconds /
                        (paceSqrt * swarmConfig.spawnPaceMultiplier),
                  );
                  return SpawnGroup(
                    archetype: group.archetype,
                    count: scaledCount,
                    spawnIntervalSeconds: scaledInterval,
                    initialDelaySeconds: group.initialDelaySeconds,
                  );
                }),
              );
        return WaveSpec(
          waveNumber: wave,
          hpMultiplier: hpMultiplier,
          damageMultiplier: stage.damageMultiplier,
          interWaveDelaySeconds: interWaveDelay,
          groups: groups,
        );
      }),
    );
  }

  /// Returns estimated total enemy count across all 15 waves of [stageNumber]
  /// under [swarmConfig].
  static int estimateTotalEnemies({
    int stageNumber = 1,
    SwarmWaveConfig swarmConfig = const SwarmWaveConfig.standard(),
  }) {
    final waves = buildStageWaves(
      stageNumber: stageNumber,
      swarmConfig: swarmConfig,
    );
    return waves.fold<int>(0, (sum, w) => sum + w.totalEnemyCount);
  }

  static List<SpawnGroup> _groupsForWave(int wave) {
    return switch (wave) {
      1 => const <SpawnGroup>[
        SpawnGroup(
          archetype: EnemyArchetype.swarmer,
          count: 5,
          spawnIntervalSeconds: 0.95,
          initialDelaySeconds: 0.25,
        ),
      ],
      2 => const <SpawnGroup>[
        SpawnGroup(
          archetype: EnemyArchetype.swarmer,
          count: 5,
          spawnIntervalSeconds: 0.85,
          initialDelaySeconds: 0.2,
        ),
        SpawnGroup(
          archetype: EnemyArchetype.flanker,
          count: 2,
          spawnIntervalSeconds: 1.4,
          initialDelaySeconds: 1.8,
        ),
      ],
      3 => const <SpawnGroup>[
        SpawnGroup(
          archetype: EnemyArchetype.swarmer,
          count: 6,
          spawnIntervalSeconds: 0.8,
          initialDelaySeconds: 0.2,
        ),
        SpawnGroup(
          archetype: EnemyArchetype.bruiser,
          count: 2,
          spawnIntervalSeconds: 2.0,
          initialDelaySeconds: 1.6,
        ),
      ],
      4 => const <SpawnGroup>[
        SpawnGroup(
          archetype: EnemyArchetype.swarmer,
          count: 6,
          spawnIntervalSeconds: 0.75,
          initialDelaySeconds: 0.2,
        ),
        SpawnGroup(
          archetype: EnemyArchetype.flanker,
          count: 3,
          spawnIntervalSeconds: 1.2,
          initialDelaySeconds: 1.2,
        ),
        SpawnGroup(
          archetype: EnemyArchetype.bruiser,
          count: 2,
          spawnIntervalSeconds: 2.1,
          initialDelaySeconds: 2.4,
        ),
      ],
      5 => const <SpawnGroup>[
        SpawnGroup(
          archetype: EnemyArchetype.swarmer,
          count: 5,
          spawnIntervalSeconds: 0.8,
          initialDelaySeconds: 0.2,
        ),
        SpawnGroup(
          archetype: EnemyArchetype.flanker,
          count: 2,
          spawnIntervalSeconds: 1.3,
          initialDelaySeconds: 1.4,
        ),
        SpawnGroup(
          archetype: EnemyArchetype.miniBoss,
          count: 1,
          spawnIntervalSeconds: 1.0,
          initialDelaySeconds: 2.0,
        ),
      ],
      10 => const <SpawnGroup>[
        SpawnGroup(
          archetype: EnemyArchetype.flanker,
          count: 4,
          spawnIntervalSeconds: 1.0,
          initialDelaySeconds: 0.2,
        ),
        SpawnGroup(
          archetype: EnemyArchetype.bruiser,
          count: 3,
          spawnIntervalSeconds: 1.6,
          initialDelaySeconds: 1.2,
        ),
        SpawnGroup(
          archetype: EnemyArchetype.miniBoss,
          count: 1,
          spawnIntervalSeconds: 1.0,
          initialDelaySeconds: 2.2,
        ),
      ],
      15 => const <SpawnGroup>[
        SpawnGroup(
          archetype: EnemyArchetype.swarmer,
          count: 8,
          spawnIntervalSeconds: 0.75,
          initialDelaySeconds: 0.2,
        ),
        SpawnGroup(
          archetype: EnemyArchetype.bruiser,
          count: 3,
          spawnIntervalSeconds: 1.8,
          initialDelaySeconds: 1.5,
        ),
        SpawnGroup(
          archetype: EnemyArchetype.stageBoss,
          count: 1,
          spawnIntervalSeconds: 1.0,
          initialDelaySeconds: 2.5,
        ),
      ],
      _ => _mixedWaveGroups(wave),
    };
  }

  static List<SpawnGroup> _mixedWaveGroups(int wave) {
    final swarmerCount = 6 + (wave ~/ 2);
    final flankerCount = 2 + (wave ~/ 3);
    final bruiserCount = 2 + (wave >= 8 ? (wave - 6) ~/ 2 : 0);
    return List<SpawnGroup>.unmodifiable(<SpawnGroup>[
      SpawnGroup(
        archetype: EnemyArchetype.swarmer,
        count: swarmerCount,
        spawnIntervalSeconds: 0.68,
        initialDelaySeconds: 0.2,
      ),
      SpawnGroup(
        archetype: EnemyArchetype.flanker,
        count: flankerCount,
        spawnIntervalSeconds: 1.05,
        initialDelaySeconds: 1.0,
      ),
      SpawnGroup(
        archetype: EnemyArchetype.bruiser,
        count: bruiserCount,
        spawnIntervalSeconds: 1.65,
        initialDelaySeconds: 1.8,
      ),
    ]);
  }
}
