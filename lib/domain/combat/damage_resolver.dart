import 'dart:math' as math;

import 'hit_event.dart';
import 'status_effect.dart';

/// Centralized damage calculation and elemental status-tag pipeline.
class DamageResolver {
  /// Creates a [DamageResolver] with optional deterministic [random].
  DamageResolver({math.Random? random}) : _random = random ?? math.Random();

  /// Bonus crit probability granted by [StatusTag.marked].
  static const double markedCritBonus = 0.20;

  /// Damage multiplier applied when [StatusTag.shocked] is active.
  static const double shockedDamageMultiplier = 1.15;

  /// Damage multiplier applied when [StatusTag.fractured] is active.
  static const double fracturedDamageMultiplier = 1.15;

  final math.Random _random;

  /// Resolves [request] against [targetCurrentHp] and [targetStatuses],
  /// updating [targetStatuses] and returning a structured [HitEvent].
  HitEvent resolve({
    required DamageRequest request,
    required double targetCurrentHp,
    required EnemyStatusContainer targetStatuses,
    required double elapsedTimeSeconds,
  }) {
    final rawDamage = request.baseDamage.isFinite && request.baseDamage > 0
        ? request.baseDamage
        : 0.0;

    var damage = rawDamage;

    final markedBonus = targetStatuses.hasTag(StatusTag.marked)
        ? markedCritBonus
        : 0.0;
    final effectiveCritChance = (request.critChance + markedBonus).clamp(
      0.0,
      1.0,
    );
    final isCrit =
        damage > 0 &&
        effectiveCritChance > 0 &&
        _random.nextDouble() < effectiveCritChance;
    if (isCrit && request.critMultiplier > 1.0) {
      damage *= request.critMultiplier;
    }

    if (targetStatuses.hasTag(StatusTag.shocked)) {
      damage *= shockedDamageMultiplier;
    }
    if (targetStatuses.hasTag(StatusTag.fractured)) {
      damage *= fracturedDamageMultiplier;
    }

    StatusTag? appliedTag;
    if (request.applyElementStatus && !request.isReactionDamage) {
      appliedTag =
          request.appliedStatusTag ?? defaultStatusTagFor(request.element);
      targetStatuses.apply(
        ActiveStatusEffect(
          tag: appliedTag,
          remainingSeconds: request.statusDurationSeconds,
          potency: request.statusPotency,
          sourceWeaponId: request.sourceWeaponId?.name,
        ),
      );
    }

    final finalDamage = damage.isFinite && damage > 0 ? damage : 0.0;
    final isKill = (targetCurrentHp - finalDamage) <= 0.0;

    return HitEvent(
      targetEnemyId: request.targetEnemyId,
      element: request.element,
      sourceWeaponId: request.sourceWeaponId,
      rawDamage: rawDamage,
      finalDamage: finalDamage,
      isCrit: isCrit,
      isKill: isKill,
      appliedTag: appliedTag,
      isReactionDamage: request.isReactionDamage,
      recursionDepth: request.recursionDepth,
      targetX: request.targetX,
      targetY: request.targetY,
    );
  }
}
