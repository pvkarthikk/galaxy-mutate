import 'dart:math' as math;

/// Active bottom-thumb-zone Fortress Ultimate skill identifiers.
enum UltimateId { overdrivePulse, orbitalRepair }

/// Immutable cooldown and active-buff state for one Fortress Ultimate.
class UltimateState {
  /// Creates an [UltimateState].
  const UltimateState({
    required this.id,
    required this.displayName,
    required this.shortLabel,
    required this.cooldownSeconds,
    required this.remainingCooldownSeconds,
    required this.activeDurationSeconds,
    required this.activeRemainingSeconds,
  });

  /// Creates the default Overdrive Pulse ultimate (+100% fire rate for 5s).
  const UltimateState.overdrivePulse()
    : this(
        id: UltimateId.overdrivePulse,
        displayName: 'Overdrive Pulse',
        shortLabel: 'OVERDRIVE',
        cooldownSeconds: 18.0,
        remainingCooldownSeconds: 0.0,
        activeDurationSeconds: 5.0,
        activeRemainingSeconds: 0.0,
      );

  /// Creates the default Orbital Shield Repair + EMP Sweep ultimate.
  const UltimateState.orbitalRepair()
    : this(
        id: UltimateId.orbitalRepair,
        displayName: 'Orbital EMP Repair',
        shortLabel: 'EMP REPAIR',
        cooldownSeconds: 24.0,
        remainingCooldownSeconds: 0.0,
        activeDurationSeconds: 0.0,
        activeRemainingSeconds: 0.0,
      );

  /// Skill identifier.
  final UltimateId id;

  /// Full display name.
  final String displayName;

  /// Compact thumb-button label.
  final String shortLabel;

  /// Total cooldown length in seconds.
  final double cooldownSeconds;

  /// Seconds remaining before next activation (`0` when ready).
  final double remainingCooldownSeconds;

  /// Duration of active buff effect (`0` for instant skills).
  final double activeDurationSeconds;

  /// Remaining active buff time in seconds.
  final double activeRemainingSeconds;

  /// Whether the ultimate can currently be activated.
  bool get isReady => remainingCooldownSeconds <= 0.0;

  /// Whether a timed active buff is currently running.
  bool get isActive => activeRemainingSeconds > 0.0;

  /// Normalized cooldown readiness in `[0.0, 1.0]` (`1.0` = ready).
  double get cooldownProgress {
    if (cooldownSeconds <= 0) {
      return 1.0;
    }
    return (1.0 - (remainingCooldownSeconds / cooldownSeconds)).clamp(0.0, 1.0);
  }

  /// Activates the ultimate if [isReady], entering cooldown.
  UltimateState trigger() {
    if (!isReady) {
      return this;
    }
    return copyWith(
      remainingCooldownSeconds: cooldownSeconds,
      activeRemainingSeconds: activeDurationSeconds,
    );
  }

  /// Advances cooldown and active duration timers by [dt] seconds.
  UltimateState tick(double dt) {
    if (dt <= 0) {
      return this;
    }
    final nextCd = math.max(0.0, remainingCooldownSeconds - dt);
    final nextActive = math.max(0.0, activeRemainingSeconds - dt);
    if (nextCd == remainingCooldownSeconds &&
        nextActive == activeRemainingSeconds) {
      return this;
    }
    return copyWith(
      remainingCooldownSeconds: nextCd,
      activeRemainingSeconds: nextActive,
    );
  }

  /// Returns a modified copy of this [UltimateState].
  UltimateState copyWith({
    double? remainingCooldownSeconds,
    double? activeRemainingSeconds,
  }) {
    return UltimateState(
      id: id,
      displayName: displayName,
      shortLabel: shortLabel,
      cooldownSeconds: cooldownSeconds,
      remainingCooldownSeconds:
          remainingCooldownSeconds ?? this.remainingCooldownSeconds,
      activeDurationSeconds: activeDurationSeconds,
      activeRemainingSeconds:
          activeRemainingSeconds ?? this.activeRemainingSeconds,
    );
  }
}
