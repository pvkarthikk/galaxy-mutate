import 'dart:math' as math;

import '../hive/hive_evolution_engine.dart';
import '../synergy/element_reaction.dart';
import 'hit_event.dart';
import 'status_effect.dart';

/// Centralized damage calculation, status-tag, and reaction pipeline.
class DamageResolver {
  /// Creates a [DamageResolver] with optional [random], [reactionEngine], and
  /// [hiveEngine].
  DamageResolver({
    math.Random? random,
    this.reactionEngine,
    this.hiveEngine,
    this.reactionDamageMultiplier = 1.0,
    this.counterWeaknessBonusMultiplier = 1.0,
  }) : _random = random ?? math.Random();

  /// Bonus crit probability granted by [StatusTag.marked].
  static const double markedCritBonus = 0.20;

  /// Damage multiplier applied when [StatusTag.shocked] is active.
  static const double shockedDamageMultiplier = 1.15;

  /// Damage multiplier applied when [StatusTag.fractured] is active.
  static const double fracturedDamageMultiplier = 1.15;

  final math.Random _random;

  /// Optional Layer-1 reaction evaluator invoked for non-reaction hits.
  final ElementReactionEngine? reactionEngine;

  /// Optional 2-axis Hive evolution engine applying resistance/weakness math.
  final HiveEvolutionEngine? hiveEngine;

  /// Meta-progression scalar applied to Layer-1 reaction bonus damage.
  final double reactionDamageMultiplier;

  /// Bonus damage scalar applied when hitting an active mutation weakness.
  final double counterWeaknessBonusMultiplier;

  /// Resolves [request] against [targetCurrentHp] and [targetStatuses],
  /// evaluates cross-element reactions, applies status tags, and emits [HitEvent].
  HitEvent resolve({
    required DamageRequest request,
    required double targetCurrentHp,
    required EnemyStatusContainer targetStatuses,
    required double elapsedTimeSeconds,
    double bonusCritChance = 0.0,
  }) {
    final rawDamage = request.baseDamage.isFinite && request.baseDamage > 0
        ? request.baseDamage
        : 0.0;

    var damage = rawDamage;

    final markedBonus = targetStatuses.hasTag(StatusTag.marked)
        ? markedCritBonus
        : 0.0;
    final rawCritChance =
        request.critChance +
        markedBonus +
        (bonusCritChance.isFinite && bonusCritChance > 0
            ? bonusCritChance
            : 0.0);
    final effectiveCritChance = rawCritChance.clamp(0.0, 1.0);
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
    var isWeaknessHit = false;
    var isResistedHit = false;
    if (hiveEngine != null) {
      final preMutationDamage = damage;
      final hiveMult = hiveEngine!.damageMultiplierFor(request.element);
      damage *= hiveMult;
      if (counterWeaknessBonusMultiplier > 1.0 &&
          hiveEngine!.isWeaknessElement(request.element)) {
        damage *= counterWeaknessBonusMultiplier;
      }
      if (preMutationDamage > 0) {
        if (damage > preMutationDamage + 1e-6 &&
            hiveEngine!.isWeaknessElement(request.element)) {
          isWeaknessHit = true;
        } else if (damage < preMutationDamage - 1e-6) {
          isResistedHit = true;
        }
      }
      hiveEngine!.recordDamageOutcome(
        element: request.element,
        preMutationDamage: preMutationDamage,
        postMutationDamage: damage,
      );
    }

    final isSuperCrit =
        isCrit &&
        !request.isReactionDamage &&
        (rawCritChance > 1.0 || isWeaknessHit);
    if (isSuperCrit) {
      damage *= 1.30;
    }

    var triggeredReactions = const <ElementReactionTrigger>[];
    if (!request.isReactionDamage && reactionEngine != null && damage > 0) {
      triggeredReactions = reactionEngine!.evaluate(
        enemyId: request.targetEnemyId,
        incomingElement: request.element,
        existingStatuses: targetStatuses,
        baseHitDamage: damage,
        elapsedTimeSeconds: elapsedTimeSeconds,
        x: request.targetX,
        y: request.targetY,
        reactionDamageMultiplier: reactionDamageMultiplier,
      );
      for (final reaction in triggeredReactions) {
        damage += reaction.bonusDamage;
      }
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
      isWeaknessHit: isWeaknessHit,
      isResistedHit: isResistedHit,
      isSuperCrit: isSuperCrit,
      triggeredReactions: triggeredReactions,
    );
  }
}
