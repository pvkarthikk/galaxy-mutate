import 'dart:math' as math;

import '../draft/draft_card.dart';
import 'combo_streak.dart';
import 'element_type.dart';
import 'target_priority.dart';
import 'ultimate_skill.dart';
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
    this.shieldGateRemainingSeconds = 0.0,
    this.emergencyAegisUsed = false,
    required this.currentWave,
    required this.totalWaves,
    required this.targetPriority,
    required this.forcedTargetEnemyId,
    required this.enemiesDefeated,
    required this.scrapEarned,
    this.blueprintsEarned = 0,
    required this.xpEarned,
    required this.playerLevel,
    required this.currentLevelXp,
    required this.xpToNextLevel,
    required this.rerollsRemaining,
    this.infiniteRerolls = false,
    this.godShieldEnabled = false,
    required this.guardianElement,
    required this.guardianDamageMultiplier,
    required this.gameSpeedMultiplier,
    required this.isPaused,
    required this.overdriveUlt,
    required this.orbitalUlt,
    this.comboStreak = const ComboStreakState.initial(),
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
    int startingRerolls = 2,
    bool infiniteRerolls = false,
    bool godShieldEnabled = false,
    double baseGuardianDamageMultiplier = 1.0,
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
      shieldGateRemainingSeconds: 0.0,
      emergencyAegisUsed: false,
      currentWave: 1,
      totalWaves: totalWaves,
      targetPriority: targetPriority,
      forcedTargetEnemyId: null,
      enemiesDefeated: 0,
      scrapEarned: 0,
      blueprintsEarned: 0,
      xpEarned: 0,
      playerLevel: 1,
      currentLevelXp: 0,
      xpToNextLevel: XpProgression.xpRequiredForLevel(1),
      rerollsRemaining: startingRerolls,
      infiniteRerolls: infiniteRerolls,
      godShieldEnabled: godShieldEnabled,
      guardianElement: ElementType.kinetic,
      guardianDamageMultiplier: baseGuardianDamageMultiplier,
      gameSpeedMultiplier: 1.0,
      isPaused: false,
      overdriveUlt: const UltimateState.overdrivePulse(),
      orbitalUlt: const UltimateState.orbitalRepair(),
      comboStreak: const ComboStreakState.initial(),
      status: RunStatus.active,
    );
  }

  /// Duration of brief post-shield-break grace invulnerability (seconds).
  static const double shieldGateDurationSeconds = 0.35;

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

  /// Remaining Shield-Gate invulnerability grace seconds after shield break.
  final double shieldGateRemainingSeconds;

  /// Whether the Lv.6 Dome Armor Emergency Aegis perk has already triggered.
  final bool emergencyAegisUsed;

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

  /// Weapon Blueprints collected during this run.
  final int blueprintsEarned;

  /// Total experience points collected during this run.
  final int xpEarned;

  /// Current in-run draft level (`1+`).
  final int playerLevel;

  /// XP accumulated toward the next level-up card draft.
  final int currentLevelXp;

  /// XP threshold required to trigger the next card draft.
  final int xpToNextLevel;

  /// Free card draft rerolls remaining in this run.
  final int rerollsRemaining;

  /// Whether free card draft rerolls are unlimited (God Mode).
  final bool infiniteRerolls;

  /// Whether Fortress Dome damage immunity is enabled (God Mode).
  final bool godShieldEnabled;

  /// Active elemental affinity of the central Guardian weapon.
  final ElementType guardianElement;

  /// Cumulative multiplier applied to Guardian weapon damage.
  final double guardianDamageMultiplier;

  /// Simulation speed multiplier (`1.0` or `2.0`).
  final double gameSpeedMultiplier;

  /// Whether the combat loop is explicitly paused by the player.
  final bool isPaused;

  /// Ult 1: Overdrive Pulse state.
  final UltimateState overdriveUlt;

  /// Ult 2: Orbital Shield Repair & EMP Sweep state.
  final UltimateState orbitalUlt;

  /// Live Kill-Streak & Tactical Overclock combo state.
  final ComboStreakState comboStreak;

  /// Current run outcome state.
  final RunStatus status;

  /// Normalized HP ratio in `[0.0, 1.0]`.
  double get hpRatio => domeMaxHp <= 0 ? 0.0 : (domeHp / domeMaxHp).clamp(0, 1);

  /// Normalized Shield ratio in `[0.0, 1.0]`.
  double get shieldRatio =>
      domeMaxShield <= 0 ? 0.0 : (domeShield / domeMaxShield).clamp(0, 1);

  /// Whether the Fortress Shield-Gate grace barrier is currently active.
  bool get isShieldGateActive => shieldGateRemainingSeconds > 0.0;

  /// Normalized XP progress toward [xpToNextLevel] in `[0.0, 1.0]`.
  double get xpProgress => xpToNextLevel <= 0
      ? 1.0
      : (currentLevelXp / xpToNextLevel).clamp(0.0, 1.0);

  /// Whether [currentLevelXp] has reached [xpToNextLevel].
  bool get canLevelUp => currentLevelXp >= xpToNextLevel;

  /// Applies [amount] damage to shield first, overflowing into dome HP.
  ///
  /// When [allowShieldGate] is `true`, follow-up hits during an active
  /// [shieldGateRemainingSeconds] window are absorbed cleanly, and shattering
  /// the shield grants [shieldGateDurationSeconds] of grace against pile-ons.
  RunState applyDomeDamage(
    double amount, {
    bool allowShieldGate = false,
    bool protectStreakOnHullHit = false,
  }) {
    if (status != RunStatus.active ||
        !amount.isFinite ||
        amount <= 0 ||
        godShieldEnabled) {
      return this;
    }
    if (allowShieldGate && shieldGateRemainingSeconds > 0.0) {
      return this;
    }

    final absorbedByShield = math.min(domeShield, amount);
    final nextShield = domeShield - absorbedByShield;
    final overflow = amount - absorbedByShield;
    final nextHp = math.max(0.0, domeHp - overflow);
    final nextStatus = nextHp <= 0.0 ? RunStatus.defeat : RunStatus.active;
    final shieldBroke =
        domeShield > 0.0 && nextShield <= 0.0 && overflow < domeMaxShield;
    final nextGate = (allowShieldGate && shieldBroke && nextHp > 0.0)
        ? shieldGateDurationSeconds
        : shieldGateRemainingSeconds;
    final nextStreak = nextHp < domeHp
        ? comboStreak.onHullDamage(protectedByPerk: protectStreakOnHullHit)
        : comboStreak;

    return copyWith(
      domeShield: nextShield,
      domeHp: nextHp,
      timeSinceLastHitSeconds: 0.0,
      shieldGateRemainingSeconds: nextGate,
      comboStreak: nextStreak,
      status: nextStatus,
    );
  }

  /// Suppresses Fortress Dome shield regeneration for [seconds].
  RunState suppressShieldRegen(double seconds) {
    if (status != RunStatus.active || !seconds.isFinite || seconds <= 0) {
      return this;
    }
    return copyWith(
      shieldRegenSuppressedSeconds: math.max(
        shieldRegenSuppressedSeconds,
        seconds,
      ),
    );
  }

  /// Advances shield regeneration delay, shield-gate grace, and restores shield.
  RunState tickShieldRegen(double dt) {
    if (status != RunStatus.active || !dt.isFinite || dt <= 0) {
      return this;
    }

    final nextGate = math.max(0.0, shieldGateRemainingSeconds - dt);
    final nextElapsed = timeSinceLastHitSeconds + dt;
    if (shieldRegenSuppressedSeconds > 0) {
      final remainingSuppression = math.max(
        0.0,
        shieldRegenSuppressedSeconds - dt,
      );
      return copyWith(
        timeSinceLastHitSeconds: nextElapsed,
        shieldRegenSuppressedSeconds: remainingSuppression,
        shieldGateRemainingSeconds: nextGate,
      );
    }

    if (nextElapsed <= shieldRegenDelaySeconds || domeShield >= domeMaxShield) {
      return copyWith(
        timeSinceLastHitSeconds: nextElapsed,
        shieldGateRemainingSeconds: nextGate,
      );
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
      shieldGateRemainingSeconds: nextGate,
    );
  }

  /// Advances the Kill-Streak decay timer by [dt] seconds.
  RunState tickComboStreak(double dt) {
    if (status != RunStatus.active || !dt.isFinite || dt <= 0) {
      return this;
    }
    final nextStreak = comboStreak.tick(dt);
    if (identical(nextStreak, comboStreak)) {
      return this;
    }
    return copyWith(comboStreak: nextStreak);
  }

  /// Extends the active Kill-Streak decay window (e.g. on reaction or `+W`).
  RunState extendComboStreak([double? seconds]) {
    final nextStreak = comboStreak.extendWindow(seconds);
    return identical(nextStreak, comboStreak)
        ? this
        : copyWith(comboStreak: nextStreak);
  }

  /// Records a defeated enemy's rewards, increments Kill-Streak, grants +1 reroll
  /// on mini-boss kill, optionally heals on boss kill, and clears Force Focus.
  RunState recordEnemyKill({
    required String enemyId,
    required int xp,
    required int scrap,
    int blueprints = 0,
    bool isMiniBoss = false,
    bool isStageBoss = false,
    bool healOnBossKill = false,
  }) {
    final shouldClearFocus = forcedTargetEnemyId == enemyId;
    var nextHp = domeHp;
    var nextShield = domeShield;
    if (healOnBossKill && (isMiniBoss || isStageBoss)) {
      nextHp = math.min(domeMaxHp, domeHp + domeMaxHp * 0.25);
      nextShield = domeMaxShield;
    }
    return copyWith(
      domeHp: nextHp,
      domeShield: nextShield,
      enemiesDefeated: enemiesDefeated + 1,
      xpEarned: xpEarned + xp,
      currentLevelXp: currentLevelXp + xp,
      scrapEarned: scrapEarned + scrap,
      blueprintsEarned: blueprintsEarned + blueprints,
      rerollsRemaining: rerollsRemaining + (isMiniBoss ? 1 : 0),
      forcedTargetEnemyId: shouldClearFocus ? null : _unset,
      comboStreak: comboStreak.registerKill(),
    );
  }

  /// Credits bonus Scrap (Vanguard Bounty or Golden Salvage Drone).
  RunState grantBonusScrap(int amount) {
    if (amount <= 0) {
      return this;
    }
    return copyWith(scrapEarned: scrapEarned + amount);
  }

  /// Grants [count] extra free Card Draft reroll(s).
  RunState grantReroll([int count = 1]) {
    if (count <= 0) {
      return this;
    }
    return copyWith(rerollsRemaining: rerollsRemaining + count);
  }

  /// Restores [amount] Fortress Dome Shield (capped at [domeMaxShield]).
  RunState restoreShield(double amount) {
    if (status != RunStatus.active || !amount.isFinite || amount <= 0) {
      return this;
    }
    return copyWith(
      domeShield: math.min(domeMaxShield, domeShield + amount),
      shieldRegenSuppressedSeconds: 0.0,
    );
  }

  /// Activates the once-per-run Lv.6 Emergency Aegis shield restoration.
  RunState triggerEmergencyAegis() {
    if (emergencyAegisUsed || status != RunStatus.active) {
      return this;
    }
    return copyWith(
      domeShield: domeMaxShield,
      shieldRegenSuppressedSeconds: 0.0,
      shieldGateRemainingSeconds: shieldGateDurationSeconds,
      emergencyAegisUsed: true,
    );
  }

  /// Shaves [seconds] off both Ultimate cooldowns (e.g. Vanguard Bounty or Adaptive Core).
  RunState reduceUltimateCooldowns(double seconds) {
    if (status != RunStatus.active || !seconds.isFinite || seconds <= 0) {
      return this;
    }
    return copyWith(
      overdriveUlt: overdriveUlt.copyWith(
        remainingCooldownSeconds: math.max(
          0.0,
          overdriveUlt.remainingCooldownSeconds - seconds,
        ),
      ),
      orbitalUlt: orbitalUlt.copyWith(
        remainingCooldownSeconds: math.max(
          0.0,
          orbitalUlt.remainingCooldownSeconds - seconds,
        ),
      ),
    );
  }

  /// Immediately resets both Ultimates to ready (Golden Salvage Overcharge drop).
  RunState rechargeAllUltimates() {
    return copyWith(
      overdriveUlt: overdriveUlt.copyWith(remainingCooldownSeconds: 0.0),
      orbitalUlt: orbitalUlt.copyWith(remainingCooldownSeconds: 0.0),
    );
  }

  /// Consumes XP for one level-up and raises [xpToNextLevel].
  RunState consumeLevelUp() {
    if (!canLevelUp) {
      return this;
    }
    final nextLevel = playerLevel + 1;
    final leftoverXp = math.max(0, currentLevelXp - xpToNextLevel);
    return copyWith(
      playerLevel: nextLevel,
      currentLevelXp: leftoverXp,
      xpToNextLevel: XpProgression.xpRequiredForLevel(nextLevel),
    );
  }

  /// Spends one free reroll if available and not in [infiniteRerolls] mode.
  RunState decrementReroll() {
    if (infiniteRerolls || rerollsRemaining <= 0) {
      return this;
    }
    return copyWith(rerollsRemaining: rerollsRemaining - 1);
  }

  /// Enables or disables Fortress Dome invulnerability in God Mode.
  RunState setGodShieldEnabled(bool enabled) {
    return copyWith(godShieldEnabled: enabled);
  }

  /// Applies a Guardian Elemental Ammo draft upgrade.
  RunState applyGuardianAmmo(ElementType element) {
    return copyWith(
      guardianElement: element,
      guardianDamageMultiplier: guardianDamageMultiplier + 0.15,
    );
  }

  /// Toggles simulation speed between `1.0x` and `2.0x`.
  RunState toggleGameSpeed() {
    return copyWith(gameSpeedMultiplier: gameSpeedMultiplier > 1.5 ? 1.0 : 2.0);
  }

  /// Sets the explicit pause flag.
  RunState setPaused(bool paused) => copyWith(isPaused: paused);

  /// Activates Ult 1 (Overdrive Pulse) if ready.
  RunState triggerOverdriveUlt() {
    if (status != RunStatus.active || !overdriveUlt.isReady) {
      return this;
    }
    return copyWith(overdriveUlt: overdriveUlt.trigger());
  }

  /// Activates Ult 2 (Orbital Shield Repair & EMP Sweep) if ready.
  RunState triggerOrbitalUlt() {
    if (status != RunStatus.active || !orbitalUlt.isReady) {
      return this;
    }
    return copyWith(
      domeShield: math.min(domeMaxShield, domeShield + 35.0),
      shieldRegenSuppressedSeconds: 0.0,
      orbitalUlt: orbitalUlt.trigger(),
    );
  }

  /// Advances both Ultimate cooldown/active timers by [dt] seconds.
  RunState tickUltimates(double dt) {
    if (status != RunStatus.active || !dt.isFinite || dt <= 0) {
      return this;
    }
    final nextOverdrive = overdriveUlt.tick(dt);
    final nextOrbital = orbitalUlt.tick(dt);
    if (identical(nextOverdrive, overdriveUlt) &&
        identical(nextOrbital, orbitalUlt)) {
      return this;
    }
    return copyWith(overdriveUlt: nextOverdrive, orbitalUlt: nextOrbital);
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
    double? shieldGateRemainingSeconds,
    bool? emergencyAegisUsed,
    int? currentWave,
    int? totalWaves,
    TargetPriority? targetPriority,
    Object? forcedTargetEnemyId = _unset,
    int? enemiesDefeated,
    int? scrapEarned,
    int? blueprintsEarned,
    int? xpEarned,
    int? playerLevel,
    int? currentLevelXp,
    int? xpToNextLevel,
    int? rerollsRemaining,
    bool? infiniteRerolls,
    bool? godShieldEnabled,
    ElementType? guardianElement,
    double? guardianDamageMultiplier,
    double? gameSpeedMultiplier,
    bool? isPaused,
    UltimateState? overdriveUlt,
    UltimateState? orbitalUlt,
    ComboStreakState? comboStreak,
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
      shieldGateRemainingSeconds:
          shieldGateRemainingSeconds ?? this.shieldGateRemainingSeconds,
      emergencyAegisUsed: emergencyAegisUsed ?? this.emergencyAegisUsed,
      currentWave: currentWave ?? this.currentWave,
      totalWaves: totalWaves ?? this.totalWaves,
      targetPriority: targetPriority ?? this.targetPriority,
      forcedTargetEnemyId: identical(forcedTargetEnemyId, _unset)
          ? this.forcedTargetEnemyId
          : forcedTargetEnemyId as String?,
      enemiesDefeated: enemiesDefeated ?? this.enemiesDefeated,
      scrapEarned: scrapEarned ?? this.scrapEarned,
      blueprintsEarned: blueprintsEarned ?? this.blueprintsEarned,
      xpEarned: xpEarned ?? this.xpEarned,
      playerLevel: playerLevel ?? this.playerLevel,
      currentLevelXp: currentLevelXp ?? this.currentLevelXp,
      xpToNextLevel: xpToNextLevel ?? this.xpToNextLevel,
      rerollsRemaining: rerollsRemaining ?? this.rerollsRemaining,
      infiniteRerolls: infiniteRerolls ?? this.infiniteRerolls,
      godShieldEnabled: godShieldEnabled ?? this.godShieldEnabled,
      guardianElement: guardianElement ?? this.guardianElement,
      guardianDamageMultiplier:
          guardianDamageMultiplier ?? this.guardianDamageMultiplier,
      gameSpeedMultiplier: gameSpeedMultiplier ?? this.gameSpeedMultiplier,
      isPaused: isPaused ?? this.isPaused,
      overdriveUlt: overdriveUlt ?? this.overdriveUlt,
      orbitalUlt: orbitalUlt ?? this.orbitalUlt,
      comboStreak: comboStreak ?? this.comboStreak,
      status: status ?? this.status,
    );
  }
}
