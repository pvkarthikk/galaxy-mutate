import 'dart:math' as math;

import 'target_priority.dart';
import 'wave_spec.dart';

/// Lifecycle status of a combat run.
enum RunStatus { active, victory, defeat }

const Object _unset = Object();

/// Immutable snapshot of the active Fortress Dome combat run.
class RunState {
  /// Creates a [RunState] snapshot.
  const RunState({
    required this.stageNumber,
    required this.domeMaxHp,
    required this.domeHp,
    required this.domeMaxShield,
    required this.domeShield,
    required this.shieldRegenPerSecond,
    required this.shieldRegenDelaySeconds,
    required this.timeSinceLastHitSeconds,
    required this.shieldRegenSuppressedSeconds,
    required this.currentWave,
    required this.totalWaves,
    required this.targetPriority,
    required this.forcedTargetEnemyId,
    required this.enemiesDefeated,
    required this.scrapEarned,
    required this.xpEarned,
    required this.status,
  });

  /// Creates the initial [RunState] for [stageNumber].
  factory RunState.initial({
    int stageNumber = 1,
    double domeMaxHp = 100.0,
    double domeMaxShield = 50.0,
    double shieldRegenPerSecond = 6.0,
    double shieldRegenDelaySeconds = 3.0,
    int totalWaves = StageWaveCatalog.totalWaves,
    TargetPriority targetPriority = TargetPriority.nearest,
  }) {
    return RunState(
      stageNumber: stageNumber,
      domeMaxHp: domeMaxHp,
      domeHp: domeMaxHp,
      domeMaxShield: domeMaxShield,
      domeShield: domeMaxShield,
      shieldRegenPerSecond: shieldRegenPerSecond,
      shieldRegenDelaySeconds: shieldRegenDelaySeconds,
      timeSinceLastHitSeconds: shieldRegenDelaySeconds,
      shieldRegenSuppressedSeconds: 0.0,
      currentWave: 1,
      totalWaves: totalWaves,
      targetPriority: targetPriority,
      forcedTargetEnemyId: null,
      enemiesDefeated: 0,
      scrapEarned: 0,
      xpEarned: 0,
      status: RunStatus.active,
    );
  }

  /// Active stage index (1-based).
  final int stageNumber;

  /// Maximum Fortress Dome hull HP.
  final double domeMaxHp;

  /// Current Fortress Dome hull HP.
  final double domeHp;

  /// Maximum Fortress Dome energy shield capacity.
  final double domeMaxShield;

  /// Current Fortress Dome energy shield value.
  final double domeShield;

  /// Shield points restored per second after [shieldRegenDelaySeconds].
  final double shieldRegenPerSecond;

  /// Delay in seconds without taking dome damage before shield regen resumes.
  final double shieldRegenDelaySeconds;

  /// Elapsed time in seconds since the dome last took damage.
  final double timeSinceLastHitSeconds;

  /// Remaining seconds during which Acid Spitters suppress shield regen.
  final double shieldRegenSuppressedSeconds;

  /// Active wave number (`1..totalWaves`).
  final int currentWave;

  /// Total waves in this stage.
  final int totalWaves;

  /// Current auto-targeting priority mode.
  final TargetPriority targetPriority;

  /// Explicit enemy ID locked by tap-to-focus, or `null` when unlocked.
  final String? forcedTargetEnemyId;

  /// Number of enemies destroyed in this run.
  final int enemiesDefeated;

  /// Scrap collected during this run.
  final int scrapEarned;

  /// Experience points collected during this run.
  final int xpEarned;

  /// Current run outcome state.
  final RunStatus status;

  /// Normalized HP ratio in `[0.0, 1.0]`.
  double get hpRatio => domeMaxHp <= 0 ? 0.0 : (domeHp / domeMaxHp).clamp(0, 1);

  /// Normalized Shield ratio in `[0.0, 1.0]`.
  double get shieldRatio =>
      domeMaxShield <= 0 ? 0.0 : (domeShield / domeMaxShield).clamp(0, 1);

  /// Applies [amount] damage to shield first, overflowing into dome HP.
  RunState applyDomeDamage(double amount) {
    if (status != RunStatus.active || amount <= 0) {
      return this;
    }

    final absorbedByShield = math.min(domeShield, amount);
    final nextShield = domeShield - absorbedByShield;
    final overflow = amount - absorbedByShield;
    final nextHp = math.max(0.0, domeHp - overflow);
    final nextStatus = nextHp <= 0.0 ? RunStatus.defeat : RunStatus.active;

    return copyWith(
      domeShield: nextShield,
      domeHp: nextHp,
      timeSinceLastHitSeconds: 0.0,
      status: nextStatus,
    );
  }

  /// Suppresses Fortress Dome shield regeneration for [seconds].
  RunState suppressShieldRegen(double seconds) {
    if (status != RunStatus.active || seconds <= 0) {
      return this;
    }
    return copyWith(
      shieldRegenSuppressedSeconds: math.max(
        shieldRegenSuppressedSeconds,
        seconds,
      ),
    );
  }

  /// Advances shield regeneration delay timer and restores shield when eligible.
  RunState tickShieldRegen(double dt) {
    if (status != RunStatus.active || dt <= 0) {
      return this;
    }

    final nextElapsed = timeSinceLastHitSeconds + dt;
    if (shieldRegenSuppressedSeconds > 0) {
      final remainingSuppression = math.max(
        0.0,
        shieldRegenSuppressedSeconds - dt,
      );
      return copyWith(
        timeSinceLastHitSeconds: nextElapsed,
        shieldRegenSuppressedSeconds: remainingSuppression,
      );
    }

    if (nextElapsed <= shieldRegenDelaySeconds || domeShield >= domeMaxShield) {
      return copyWith(timeSinceLastHitSeconds: nextElapsed);
    }

    final regenTime = timeSinceLastHitSeconds >= shieldRegenDelaySeconds
        ? dt
        : nextElapsed - shieldRegenDelaySeconds;
    final nextShield = math.min(
      domeMaxShield,
      domeShield + shieldRegenPerSecond * regenTime,
    );
    return copyWith(
      domeShield: nextShield,
      timeSinceLastHitSeconds: nextElapsed,
    );
  }

  /// Records a defeated enemy's rewards and clears Force Focus if it matched.
  RunState recordEnemyKill({
    required String enemyId,
    required int xp,
    required int scrap,
  }) {
    final shouldClearFocus = forcedTargetEnemyId == enemyId;
    return copyWith(
      enemiesDefeated: enemiesDefeated + 1,
      xpEarned: xpEarned + xp,
      scrapEarned: scrapEarned + scrap,
      forcedTargetEnemyId: shouldClearFocus ? null : _unset,
    );
  }

  /// Updates the active [TargetPriority].
  RunState setTargetPriority(TargetPriority priority) {
    return copyWith(targetPriority: priority);
  }

  /// Sets or clears (`null`) the Force Focus enemy ID.
  RunState setForcedTarget(String? enemyId) {
    return copyWith(forcedTargetEnemyId: enemyId);
  }

  /// Advances to [nextWave] clamped within `[1, totalWaves]`.
  RunState advanceWave(int nextWave) {
    final clampedWave = nextWave.clamp(1, totalWaves);
    if (clampedWave == currentWave) {
      return this;
    }
    return copyWith(currentWave: clampedWave);
  }

  /// Transitions an active run to [RunStatus.victory].
  RunState markVictory() {
    if (status != RunStatus.active) {
      return this;
    }
    return copyWith(status: RunStatus.victory);
  }

  /// Returns a modified copy of this [RunState].
  RunState copyWith({
    int? stageNumber,
    double? domeMaxHp,
    double? domeHp,
    double? domeMaxShield,
    double? domeShield,
    double? shieldRegenPerSecond,
    double? shieldRegenDelaySeconds,
    double? timeSinceLastHitSeconds,
    double? shieldRegenSuppressedSeconds,
    int? currentWave,
    int? totalWaves,
    TargetPriority? targetPriority,
    Object? forcedTargetEnemyId = _unset,
    int? enemiesDefeated,
    int? scrapEarned,
    int? xpEarned,
    RunStatus? status,
  }) {
    return RunState(
      stageNumber: stageNumber ?? this.stageNumber,
      domeMaxHp: domeMaxHp ?? this.domeMaxHp,
      domeHp: domeHp ?? this.domeHp,
      domeMaxShield: domeMaxShield ?? this.domeMaxShield,
      domeShield: domeShield ?? this.domeShield,
      shieldRegenPerSecond: shieldRegenPerSecond ?? this.shieldRegenPerSecond,
      shieldRegenDelaySeconds:
          shieldRegenDelaySeconds ?? this.shieldRegenDelaySeconds,
      timeSinceLastHitSeconds:
          timeSinceLastHitSeconds ?? this.timeSinceLastHitSeconds,
      shieldRegenSuppressedSeconds:
          shieldRegenSuppressedSeconds ?? this.shieldRegenSuppressedSeconds,
      currentWave: currentWave ?? this.currentWave,
      totalWaves: totalWaves ?? this.totalWaves,
      targetPriority: targetPriority ?? this.targetPriority,
      forcedTargetEnemyId: identical(forcedTargetEnemyId, _unset)
          ? this.forcedTargetEnemyId
          : forcedTargetEnemyId as String?,
      enemiesDefeated: enemiesDefeated ?? this.enemiesDefeated,
      scrapEarned: scrapEarned ?? this.scrapEarned,
      xpEarned: xpEarned ?? this.xpEarned,
      status: status ?? this.status,
    );
  }
}
