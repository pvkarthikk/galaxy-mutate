import '../synergy/element_reaction.dart';
import '../weapons/weapon_id.dart';
import 'element_type.dart';
import 'status_effect.dart';

/// Input payload routed through [DamageResolver] when an attack strikes.
class DamageRequest {
  /// Creates an immutable [DamageRequest].
  const DamageRequest({
    required this.targetEnemyId,
    required this.baseDamage,
    required this.element,
    this.sourceWeaponId,
    this.critChance = 0.0,
    this.critMultiplier = 1.5,
    this.appliedStatusTag,
    this.statusDurationSeconds = 3.0,
    this.statusPotency = 1.0,
    this.applyElementStatus = true,
    this.isReactionDamage = false,
    this.recursionDepth = 0,
    this.targetX = 0.0,
    this.targetY = 0.0,
  });

  /// Identifier of the enemy struck.
  final String targetEnemyId;

  /// Unmodified incoming hit damage.
  final double baseDamage;

  /// Element of the incoming hit.
  final ElementType element;

  /// Originating turret [WeaponId], or `null` for Guardian baseline shots.
  final WeaponId? sourceWeaponId;

  /// Crit probability in `[0.0, 1.0]`.
  final double critChance;

  /// Crit damage multiplier (`>= 1.0`).
  final double critMultiplier;

  /// Optional explicit status tag override; defaults to [element]'s tag.
  final StatusTag? appliedStatusTag;

  /// Duration in seconds when applying [appliedStatusTag].
  final double statusDurationSeconds;

  /// Intensity of the applied tag (e.g. Burning DPS).
  final double statusPotency;

  /// Whether this hit applies an elemental status tag.
  final bool applyElementStatus;

  /// Whether this hit originated from an Element Reaction (never cascades).
  final bool isReactionDamage;

  /// Fusion recursion depth (`0` = primary hit, `1` = donated mini-payload).
  final int recursionDepth;

  /// World X coordinate of the impact.
  final double targetX;

  /// World Y coordinate of the impact.
  final double targetY;
}

/// Structured combat hit result emitted by [DamageResolver].
class HitEvent {
  /// Creates a [HitEvent].
  const HitEvent({
    required this.targetEnemyId,
    required this.element,
    required this.sourceWeaponId,
    required this.rawDamage,
    required this.finalDamage,
    required this.isCrit,
    required this.isKill,
    required this.appliedTag,
    required this.isReactionDamage,
    required this.recursionDepth,
    required this.targetX,
    required this.targetY,
    this.isWeaknessHit = false,
    this.isResistedHit = false,
    this.isSuperCrit = false,
    this.triggeredReactions = const <ElementReactionTrigger>[],
  });

  /// Identifier of the enemy struck.
  final String targetEnemyId;

  /// Element of the hit.
  final ElementType element;

  /// Originating weapon, or `null` for Guardian rounds.
  final WeaponId? sourceWeaponId;

  /// Base incoming damage before modifiers.
  final double rawDamage;

  /// Final resolved damage after crits, status modifiers, and reactions.
  final double finalDamage;

  /// Whether the hit rolled a critical strike.
  final bool isCrit;

  /// Whether this hit reduced the target to `<= 0` HP.
  final bool isKill;

  /// Status tag applied by this hit, if any.
  final StatusTag? appliedTag;

  /// Whether this event came from an Element Reaction.
  final bool isReactionDamage;

  /// Fusion recursion depth (`0` = primary, `1` = donated mini-payload).
  final int recursionDepth;

  /// World X coordinate of the impact.
  final double targetX;

  /// World Y coordinate of the impact.
  final double targetY;

  /// Whether this hit exploited an active Hive mutation weakness.
  final bool isWeaknessHit;

  /// Whether this hit was mitigated by an active Hive resistance.
  final bool isResistedHit;

  /// Whether this hit escalated into a high-impact Super-Crit.
  final bool isSuperCrit;

  /// Layer-1 Element Reactions triggered by this hit.
  final List<ElementReactionTrigger> triggeredReactions;
}
