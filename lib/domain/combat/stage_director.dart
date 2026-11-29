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

/// Stateful pure-Dart multi-wave director pacing enemy spawns and wave controls.
class StageDirector {
  /// Creates a [StageDirector] driving the given non-empty [waves] list.
  ///
  /// When [waveBuilder] is provided, live calls to [updateLiveSwarmConfig] can
  /// rescale current and upcoming waves mid-run.
  StageDirector({required List<WaveSpec> waves, int? seed, this._waveBuilder})
    : _waves = List<WaveSpec>.of(waves),
      _random = math.Random(seed) {
    if (_waves.isEmpty) {
      throw ArgumentError.value(waves, 'waves', 'Must not be empty');
    }
    _spawnedPerGroup = List<int>.filled(_waves.first.groups.length, 0);
  }

  final List<WaveSpec> _waves;
  final math.Random _random;
  final List<WaveSpec> Function(SwarmWaveConfig config)? _waveBuilder;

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

  /// Whether another wave can be triggered immediately via [callNextWaveEarly].
  bool get canCallNextWaveEarly =>
      !_isStageCompleted && _waveIndex < _waves.length - 1;

  /// Immediately advances into the next scheduled wave so players can escalate
  /// enemy density on demand without waiting for current enemies to clear.
  bool callNextWaveEarly() {
    if (!canCallNextWaveEarly) {
      return false;
    }
    _waveIndex++;
    _waveElapsed = 0.0;
    _interWaveElapsed = 0.0;
    _spawnedPerGroup = List<int>.filled(currentWave.groups.length, 0);
    return true;
  }

  /// Rescales the active wave and all upcoming waves using [next] when a
  /// [waveBuilder] is attached.
  void updateLiveSwarmConfig(SwarmWaveConfig next) {
    final builder = _waveBuilder;
    if (builder == null || _isStageCompleted) {
      return;
    }
    final regenerated = builder(next);
    for (var i = _waveIndex; i < _waves.length && i < regenerated.length; i++) {
      _waves[i] = regenerated[i];
    }
    _spawnedPerGroup = List<int>.generate(
      currentWave.groups.length,
      (index) => index < _spawnedPerGroup.length ? _spawnedPerGroup[index] : 0,
    );
  }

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
