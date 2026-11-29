import 'dart:math' as math;

import 'enemy_archetype.dart';
import 'wave_spec.dart';

/// Pure spawn event emitted by [StageDirector] for the Flame world to realize.
class SpawnInstruction {
  /// Creates a [SpawnInstruction].
  const SpawnInstruction({
    required this.archetype,
    required this.waveNumber,
    required this.hpMultiplier,
    this.damageMultiplier = 1.0,
    required this.normalizedX,
  });

  /// Archetype to instantiate.
  final EnemyArchetype archetype;

  /// Wave number that produced this enemy.
  final int waveNumber;

  /// HP multiplier to scale the archetype's base HP.
  final double hpMultiplier;

  /// Dome-damage multiplier to scale enemy attacks.
  final double damageMultiplier;

  /// Normalized horizontal lane position in `[0.0, 1.0]`.
  final double normalizedX;
}

/// Stateful pure-Dart 15-wave director pacing enemy spawns and wave progression.
class StageDirector {
  /// Creates a [StageDirector] driving the given non-empty [waves] list.
  StageDirector({required List<WaveSpec> waves, int? seed})
    : _waves = List<WaveSpec>.unmodifiable(waves),
      _random = math.Random(seed) {
    if (_waves.isEmpty) {
      throw ArgumentError.value(waves, 'waves', 'Must not be empty');
    }
    _spawnedPerGroup = List<int>.filled(_waves.first.groups.length, 0);
  }

  final List<WaveSpec> _waves;
  final math.Random _random;

  int _waveIndex = 0;
  double _waveElapsed = 0.0;
  double _interWaveElapsed = 0.0;
  bool _isStageCompleted = false;
  late List<int> _spawnedPerGroup;

  /// 1-based number of the active wave.
  int get currentWaveNumber => currentWave.waveNumber;

  /// Total waves scheduled for this stage.
  int get totalWaves => _waves.length;

  /// Specification of the currently active wave.
  WaveSpec get currentWave => _waves[_waveIndex];

  /// Whether all enemies in [currentWave] have been emitted.
  bool get isWaveSpawningComplete {
    final groups = currentWave.groups;
    for (var i = 0; i < groups.length; i++) {
      if (_spawnedPerGroup[i] < groups[i].count) {
        return false;
      }
    }
    return true;
  }

  /// Whether all waves have finished spawning and been cleared.
  bool get isStageCompleted => _isStageCompleted;

  /// Advances wave timers by [dt] seconds and returns any due spawn instructions.
  List<SpawnInstruction> update(double dt, {required int activeEnemyCount}) {
    if (_isStageCompleted || dt <= 0) {
      return const <SpawnInstruction>[];
    }

    _waveElapsed += dt;
    final instructions = <SpawnInstruction>[];
    final wave = currentWave;

    for (var i = 0; i < wave.groups.length; i++) {
      final group = wave.groups[i];
      while (_spawnedPerGroup[i] < group.count) {
        final scheduledAt =
            group.initialDelaySeconds +
            _spawnedPerGroup[i] * group.spawnIntervalSeconds;
        if (_waveElapsed + 1e-9 >= scheduledAt) {
          instructions.add(
            SpawnInstruction(
              archetype: group.archetype,
              waveNumber: wave.waveNumber,
              hpMultiplier: wave.hpMultiplier,
              damageMultiplier: wave.damageMultiplier,
              normalizedX: _pickNormalizedX(group.archetype),
            ),
          );
          _spawnedPerGroup[i]++;
        } else {
          break;
        }
      }
    }

    if (instructions.isEmpty &&
        isWaveSpawningComplete &&
        activeEnemyCount == 0) {
      if (_waveIndex == _waves.length - 1) {
        _isStageCompleted = true;
      } else {
        _interWaveElapsed += dt;
        if (_interWaveElapsed + 1e-9 >= wave.interWaveDelaySeconds) {
          _waveIndex++;
          _waveElapsed = 0.0;
          _interWaveElapsed = 0.0;
          _spawnedPerGroup = List<int>.filled(currentWave.groups.length, 0);
        }
      }
    } else if (activeEnemyCount > 0) {
      _interWaveElapsed = 0.0;
    }

    return instructions;
  }

  double _pickNormalizedX(EnemyArchetype archetype) {
    if (archetype == EnemyArchetype.miniBoss ||
        archetype == EnemyArchetype.stageBoss) {
      return 0.5;
    }
    if (archetype == EnemyArchetype.flanker) {
      final isLeftLane = _random.nextBool();
      return isLeftLane
          ? 0.12 + _random.nextDouble() * 0.16
          : 0.72 + _random.nextDouble() * 0.16;
    }
    return 0.08 + _random.nextDouble() * 0.84;
  }
}
