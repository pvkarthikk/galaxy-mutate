import '../progression/stage_catalog.dart';
import 'enemy_archetype.dart';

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

  /// Generates all 15 [WaveSpec] entries for [stageNumber] (1-based).
  static List<WaveSpec> buildStageWaves({int stageNumber = 1}) {
    final stage = StageCatalog.stageFor(stageNumber);
    return List<WaveSpec>.unmodifiable(
      List<WaveSpec>.generate(totalWaves, (index) {
        final wave = index + 1;
        final hpMultiplier = (1.0 + (wave - 1) * 0.08) * stage.hpMultiplier;
        return WaveSpec(
          waveNumber: wave,
          hpMultiplier: hpMultiplier,
          damageMultiplier: stage.damageMultiplier,
          groups: _groupsForWave(wave),
        );
      }),
    );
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
