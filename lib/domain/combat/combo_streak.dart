import 'dart:math' as math;

/// Immutable Kill-Streak & Tactical Overclock combo state for an active run.
///
/// Escalates through 4 momentum tiers as the commander chains rapid kills,
/// cross-element reactions, and early wave calls without taking dome hull hits.
class ComboStreakState {
  /// Creates a [ComboStreakState].
  const ComboStreakState({
    required this.count,
    required this.peakCount,
    required this.remainingWindowSeconds,
    this.maxWindowSeconds = defaultWindowSeconds,
  });

  /// Starting empty streak state at Wave 1.
  const ComboStreakState.initial({this.maxWindowSeconds = defaultWindowSeconds})
    : count = 0,
      peakCount = 0,
      remainingWindowSeconds = 0.0;

  /// Default decay timer in seconds between kills before the streak expires.
  static const double defaultWindowSeconds = 4.2;

  /// Current active consecutive kill-streak count.
  final int count;

  /// Highest streak achieved during this run.
  final int peakCount;

  /// Seconds remaining before [count] decays back to zero.
  final double remainingWindowSeconds;

  /// Maximum duration of the streak decay window.
  final double maxWindowSeconds;

  /// Current momentum tier (`0..4`).
  int get tier {
    if (count >= 50) return 4;
    if (count >= 30) return 3;
    if (count >= 15) return 2;
    if (count >= 5) return 1;
    return 0;
  }

  /// Short uppercase tier callout badge.
  String get tierLabel {
    return switch (tier) {
      4 => 'APEX',
      3 => 'OVERCLOCK',
      2 => 'SURGE',
      1 => 'STREAK',
      _ => '',
    };
  }

  /// Scrap reward multiplier granted by the active streak tier.
  double get scrapMultiplier {
    return switch (tier) {
      4 => 2.00,
      3 => 1.60,
      2 => 1.35,
      1 => 1.15,
      _ => 1.00,
    };
  }

  /// Additive critical strike chance bonus granted by the active streak tier.
  double get critChanceBonus {
    return switch (tier) {
      4 => 0.20,
      3 => 0.15,
      2 => 0.10,
      1 => 0.05,
      _ => 0.0,
    };
  }

  /// Ultimate cooldown recharge speed multiplier granted by the active tier.
  double get ultimateChargeMultiplier {
    return switch (tier) {
      4 => 1.30,
      3 => 1.20,
      2 => 1.10,
      _ => 1.00,
    };
  }

  /// Normalized remaining decay window in `[0.0, 1.0]`.
  double get windowProgress {
    if (count <= 0 || maxWindowSeconds <= 0) {
      return 0.0;
    }
    return (remainingWindowSeconds / maxWindowSeconds).clamp(0.0, 1.0);
  }

  /// Registers [amount] kill(s), incrementing [count] and refreshing the timer.
  ComboStreakState registerKill({int amount = 1}) {
    final safeAmount = math.max(1, amount);
    final nextCount = count + safeAmount;
    return ComboStreakState(
      count: nextCount,
      peakCount: math.max(peakCount, nextCount),
      remainingWindowSeconds: maxWindowSeconds,
      maxWindowSeconds: maxWindowSeconds,
    );
  }

  /// Refreshes or extends the active streak timer (e.g. on reaction or `+W`).
  ComboStreakState extendWindow([double? seconds]) {
    if (count <= 0) {
      return this;
    }
    final target = seconds == null
        ? maxWindowSeconds
        : math.min(maxWindowSeconds, remainingWindowSeconds + seconds);
    return ComboStreakState(
      count: count,
      peakCount: peakCount,
      remainingWindowSeconds: math.max(remainingWindowSeconds, target),
      maxWindowSeconds: maxWindowSeconds,
    );
  }

  /// Advances the decay timer by [dt] seconds, resetting [count] at zero.
  ComboStreakState tick(double dt) {
    if (count <= 0 || !dt.isFinite || dt <= 0) {
      return this;
    }
    final nextRemaining = remainingWindowSeconds - dt;
    if (nextRemaining <= 0.0) {
      return ComboStreakState(
        count: 0,
        peakCount: peakCount,
        remainingWindowSeconds: 0.0,
        maxWindowSeconds: maxWindowSeconds,
      );
    }
    return ComboStreakState(
      count: count,
      peakCount: peakCount,
      remainingWindowSeconds: nextRemaining,
      maxWindowSeconds: maxWindowSeconds,
    );
  }

  /// Drops the streak down by one tier on dome hull damage unless
  /// [protectedByPerk] (Dome Armor Lv.10 Fortress Bastion) is unlocked.
  ComboStreakState onHullDamage({bool protectedByPerk = false}) {
    if (protectedByPerk || count <= 0) {
      return this;
    }
    final downgraded = switch (tier) {
      4 => 30,
      3 => 15,
      2 => 5,
      _ => 0,
    };
    return ComboStreakState(
      count: downgraded,
      peakCount: peakCount,
      remainingWindowSeconds: downgraded > 0
          ? math.min(remainingWindowSeconds, maxWindowSeconds * 0.75)
          : 0.0,
      maxWindowSeconds: maxWindowSeconds,
    );
  }
}
