import 'dart:math' as math;

import 'element_type.dart';

/// Five elemental status tags applied by weapons across the arsenal.
enum StatusTag {
  burning('Burning', ElementType.thermal),
  shocked('Shocked', ElementType.electric),
  pulled('Pulled', ElementType.swarmControl),
  marked('Marked', ElementType.energy),
  fractured('Fractured', ElementType.kinetic);

  const StatusTag(this.displayName, this.element);

  /// Human-readable status label.
  final String displayName;

  /// Primary element associated with this tag.
  final ElementType element;
}

/// Returns the default [StatusTag] associated with [element].
StatusTag defaultStatusTagFor(ElementType element) {
  return switch (element) {
    ElementType.kinetic => StatusTag.fractured,
    ElementType.thermal => StatusTag.burning,
    ElementType.electric => StatusTag.shocked,
    ElementType.energy => StatusTag.marked,
    ElementType.swarmControl => StatusTag.pulled,
  };
}

/// Active timed status tag attached to a single enemy.
class ActiveStatusEffect {
  /// Creates an [ActiveStatusEffect].
  const ActiveStatusEffect({
    required this.tag,
    required this.remainingSeconds,
    this.potency = 1.0,
    this.sourceWeaponId,
  });

  /// Status tag identifier.
  final StatusTag tag;

  /// Remaining active duration in seconds.
  final double remainingSeconds;

  /// Tag intensity (e.g. DPS for [StatusTag.burning]).
  final double potency;

  /// Optional weapon identifier that applied this tag.
  final String? sourceWeaponId;

  /// Returns a copy with updated duration or potency.
  ActiveStatusEffect copyWith({
    double? remainingSeconds,
    double? potency,
    String? sourceWeaponId,
  }) {
    return ActiveStatusEffect(
      tag: tag,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      potency: potency ?? this.potency,
      sourceWeaponId: sourceWeaponId ?? this.sourceWeaponId,
    );
  }
}

/// Mutable per-enemy container tracking active elemental [StatusTag]s.
class EnemyStatusContainer {
  final Map<StatusTag, ActiveStatusEffect> _effects =
      <StatusTag, ActiveStatusEffect>{};

  /// Whether [tag] is currently active on the enemy.
  bool hasTag(StatusTag tag) => _effects.containsKey(tag);

  /// Read-only set of currently active [StatusTag]s.
  Set<StatusTag> get activeTags => Set<StatusTag>.unmodifiable(_effects.keys);

  /// Returns active effect details for [tag], or `null` if absent.
  ActiveStatusEffect? get(StatusTag tag) => _effects[tag];

  /// Movement speed multiplier applied when [StatusTag.pulled] is active.
  double get movementSpeedMultiplier => hasTag(StatusTag.pulled) ? 0.55 : 1.0;

  /// Applies or refreshes [effect], preserving the stronger duration/potency.
  void apply(ActiveStatusEffect effect) {
    if (effect.remainingSeconds <= 0 || !effect.remainingSeconds.isFinite) {
      return;
    }

    final existing = _effects[effect.tag];
    if (existing == null) {
      _effects[effect.tag] = effect;
      return;
    }

    _effects[effect.tag] = ActiveStatusEffect(
      tag: effect.tag,
      remainingSeconds: math.max(
        existing.remainingSeconds,
        effect.remainingSeconds,
      ),
      potency: math.max(existing.potency, effect.potency),
      sourceWeaponId: effect.sourceWeaponId ?? existing.sourceWeaponId,
    );
  }

  /// Advances status durations by [dt] seconds and returns Burning DoT damage.
  double tick(double dt) {
    if (dt <= 0 || !dt.isFinite || _effects.isEmpty) {
      return 0.0;
    }

    var burnDamage = 0.0;
    final burning = _effects[StatusTag.burning];
    if (burning != null && burning.potency > 0) {
      final activeDt = math.min(dt, burning.remainingSeconds);
      burnDamage = burning.potency * activeDt;
    }

    final expired = <StatusTag>[];
    for (final entry in _effects.entries.toList()) {
      final remaining = entry.value.remainingSeconds - dt;
      if (remaining <= 0) {
        expired.add(entry.key);
      } else {
        _effects[entry.key] = entry.value.copyWith(remainingSeconds: remaining);
      }
    }

    for (final tag in expired) {
      _effects.remove(tag);
    }

    return burnDamage.isFinite && burnDamage > 0 ? burnDamage : 0.0;
  }

  /// Clears all active status effects.
  void clear() => _effects.clear();
}
