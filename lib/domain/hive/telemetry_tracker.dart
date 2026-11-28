import 'dart:math' as math;

import '../arena_constants.dart';
import '../combat/element_type.dart';
import '../weapons/weapon_id.dart';

/// Immutable snapshot of run telemetry used by Hive evolution and post-run debrief.
class TelemetrySnapshot {
  /// Creates a [TelemetrySnapshot].
  const TelemetrySnapshot({
    required this.damageByElement,
    required this.totalDamage,
    required this.totalKills,
    required this.top40KillRatio,
    required this.singleWeaponCardRatio,
    required this.focusTargetUsage,
    required this.controlCoverage,
    required this.domeDamageTaken,
  });

  /// Total damage dealt per [ElementType].
  final Map<ElementType, double> damageByElement;

  /// Total damage dealt across all elements.
  final double totalDamage;

  /// Total enemy kills observed.
  final int totalKills;

  /// Share of kills occurring in the top 40% of the battlefield.
  final double top40KillRatio;

  /// Share of draft weapon picks concentrated in a single weapon.
  final double singleWeaponCardRatio;

  /// Share of kills scored while Force Focus was active.
  final double focusTargetUsage;

  /// Share of kills on enemies affected by control/AoE tags.
  final double controlCoverage;

  /// Total dome shield + hull damage absorbed.
  final double domeDamageTaken;
}

/// Silently records live combat telemetry to drive 2-axis Hive adaptation.
class TelemetryTracker {
  final Map<ElementType, double> _damageByElement = <ElementType, double>{
    for (final element in ElementType.values) element: 0.0,
  };
  final Map<WeaponId, int> _weaponCardPicks = <WeaponId, int>{};

  double _totalDamage = 0.0;
  int _totalKills = 0;
  int _top40Kills = 0;
  int _focusedKills = 0;
  int _controlKills = 0;
  int _totalCardPicks = 0;
  double _domeDamageTaken = 0.0;

  /// Total damage dealt across all elements.
  double get totalDamage => _totalDamage;

  /// Total kills recorded in this run.
  int get totalKills => _totalKills;

  /// Total dome damage absorbed in this run.
  double get domeDamageTaken => _domeDamageTaken;

  /// Fraction of kills happening in the top 40% (`y <= 320`) of the arena.
  double get top40KillRatio =>
      _totalKills == 0 ? 0.0 : (_top40Kills / _totalKills).clamp(0.0, 1.0);

  /// Fraction of weapon card picks focused on the most-picked weapon.
  double get singleWeaponCardRatio {
    if (_totalCardPicks == 0 || _weaponCardPicks.isEmpty) {
      return 0.0;
    }
    var maxPicks = 0;
    for (final picks in _weaponCardPicks.values) {
      if (picks > maxPicks) {
        maxPicks = picks;
      }
    }
    return (maxPicks / _totalCardPicks).clamp(0.0, 1.0);
  }

  /// Fraction of kills scored with Force Focus active.
  double get focusTargetUsage =>
      _totalKills == 0 ? 0.0 : (_focusedKills / _totalKills).clamp(0.0, 1.0);

  /// Fraction of kills scored while control/AoE tags were active on the target.
  double get controlCoverage =>
      _totalKills == 0 ? 0.0 : (_controlKills / _totalKills).clamp(0.0, 1.0);

  /// Share of total damage dealt by [element] in `[0.0, 1.0]`.
  double elementDamageShare(ElementType element) {
    if (_totalDamage <= 0) {
      return 0.0;
    }
    return ((_damageByElement[element] ?? 0.0) / _totalDamage).clamp(0.0, 1.0);
  }

  /// Returns the highest-damage [ElementType], optionally excluding [exclude].
  ElementType? dominantElement({
    Set<ElementType> exclude = const <ElementType>{},
  }) {
    ElementType? best;
    var bestDamage = 0.0;
    for (final element in ElementType.values) {
      if (exclude.contains(element)) {
        continue;
      }
      final dmg = _damageByElement[element] ?? 0.0;
      if (dmg > bestDamage) {
        bestDamage = dmg;
        best = element;
      }
    }
    return best;
  }

  /// Records [amount] damage dealt by [element].
  void recordDamage(ElementType element, double amount) {
    if (amount <= 0 || !amount.isFinite) {
      return;
    }
    _damageByElement[element] = (_damageByElement[element] ?? 0.0) + amount;
    _totalDamage += amount;
  }

  /// Records an enemy kill at vertical position [y].
  void recordKill({
    required double y,
    required bool wasFocused,
    required bool hadControlTag,
  }) {
    _totalKills++;
    if (y <= ArenaConstants.worldHeight * 0.40) {
      _top40Kills++;
    }
    if (wasFocused) {
      _focusedKills++;
    }
    if (hadControlTag) {
      _controlKills++;
    }
  }

  /// Records a weapon card pick from the roguelike draft.
  void recordCardPick(WeaponId weaponId) {
    _totalCardPicks++;
    _weaponCardPicks[weaponId] = (_weaponCardPicks[weaponId] ?? 0) + 1;
  }

  /// Records damage inflicted onto the Fortress Dome.
  void recordDomeDamage(double amount) {
    if (amount <= 0 || !amount.isFinite) {
      return;
    }
    _domeDamageTaken += math.max(0.0, amount);
  }

  /// Returns an immutable [TelemetrySnapshot] for HUD/debrief consumption.
  TelemetrySnapshot snapshot() {
    return TelemetrySnapshot(
      damageByElement: Map<ElementType, double>.unmodifiable(_damageByElement),
      totalDamage: _totalDamage,
      totalKills: _totalKills,
      top40KillRatio: top40KillRatio,
      singleWeaponCardRatio: singleWeaponCardRatio,
      focusTargetUsage: focusTargetUsage,
      controlCoverage: controlCoverage,
      domeDamageTaken: _domeDamageTaken,
    );
  }

  /// Resets all counters for a fresh run.
  void reset() {
    for (final element in ElementType.values) {
      _damageByElement[element] = 0.0;
    }
    _weaponCardPicks.clear();
    _totalDamage = 0.0;
    _totalKills = 0;
    _top40Kills = 0;
    _focusedKills = 0;
    _controlKills = 0;
    _totalCardPicks = 0;
    _domeDamageTaken = 0.0;
  }
}
