import 'dart:math' as math;

import '../combat/element_type.dart';
import '../combat/status_effect.dart';

/// Identifiers for all 10 cross-element reactions across the 5 elements.
enum ElementReactionId {
  shrapnelBlast,
  magnetizedRounds,
  fracturePrism,
  slingshotOrbit,
  plasmaOverload,
  solarCollapse,
  meltdown,
  ionizedConduit,
  empSingularity,
  eventHorizon,
}

/// Immutable definition of one cross-element reaction.
class ElementReactionSpec {
  /// Creates an [ElementReactionSpec].
  const ElementReactionSpec({
    required this.id,
    required this.displayName,
    required this.elementA,
    required this.elementB,
    required this.description,
    required this.bonusDamageMultiplier,
    required this.aoeRadius,
    this.knockback = 0.0,
    this.pullStrength = 0.0,
    this.cooldownSeconds = 0.75,
  });

  /// Reaction identifier.
  final ElementReactionId id;

  /// Human-readable callout name.
  final String displayName;

  /// First participating element.
  final ElementType elementA;

  /// Second participating element.
  final ElementType elementB;

  /// Summary of mechanical effect.
  final String description;

  /// Bonus damage added relative to incoming base hit damage.
  final double bonusDamageMultiplier;

  /// Spatial effect radius in logical units.
  final double aoeRadius;

  /// Optional upward knockback applied on trigger.
  final double knockback;

  /// Optional inward vortex pull strength applied to nearby enemies.
  final double pullStrength;

  /// Minimum seconds between triggers of this reaction on the same enemy.
  final double cooldownSeconds;
}

/// Concrete reaction occurrence emitted when two different elements combine.
class ElementReactionTrigger {
  /// Creates an [ElementReactionTrigger].
  const ElementReactionTrigger({
    required this.spec,
    required this.targetEnemyId,
    required this.bonusDamage,
    required this.x,
    required this.y,
  });

  /// Reaction specification that fired.
  final ElementReactionSpec spec;

  /// Primary enemy where the reaction detonated.
  final String targetEnemyId;

  /// Resolved bonus damage from this reaction.
  final double bonusDamage;

  /// World X coordinate of the reaction origin.
  final double x;

  /// World Y coordinate of the reaction origin.
  final double y;
}

/// Master catalog mapping all 10 unordered cross-element pairs.
abstract final class ElementReactionCatalog {
  /// All 10 cross-element reaction specs.
  static const List<ElementReactionSpec> all = <ElementReactionSpec>[
    ElementReactionSpec(
      id: ElementReactionId.shrapnelBlast,
      displayName: 'Shrapnel Blast',
      elementA: ElementType.kinetic,
      elementB: ElementType.thermal,
      description: 'Kinetic impact detonates Burning targets with shrapnel.',
      bonusDamageMultiplier: 0.45,
      aoeRadius: 60.0,
      knockback: 18.0,
    ),
    ElementReactionSpec(
      id: ElementReactionId.magnetizedRounds,
      displayName: 'Magnetized Rounds',
      elementA: ElementType.kinetic,
      elementB: ElementType.electric,
      description:
          'Kinetic + Electric arcs magnetized shards into nearby foes.',
      bonusDamageMultiplier: 0.40,
      aoeRadius: 85.0,
    ),
    ElementReactionSpec(
      id: ElementReactionId.fracturePrism,
      displayName: 'Fracture Prism',
      elementA: ElementType.kinetic,
      elementB: ElementType.energy,
      description: 'Kinetic strikes shatter Marked energy armor in a burst.',
      bonusDamageMultiplier: 0.50,
      aoeRadius: 56.0,
    ),
    ElementReactionSpec(
      id: ElementReactionId.slingshotOrbit,
      displayName: 'Slingshot Orbit',
      elementA: ElementType.kinetic,
      elementB: ElementType.swarmControl,
      description: 'Kinetic force whips Pulled foes back and jolts clusters.',
      bonusDamageMultiplier: 0.38,
      aoeRadius: 68.0,
      knockback: 26.0,
    ),
    ElementReactionSpec(
      id: ElementReactionId.plasmaOverload,
      displayName: 'Plasma Overload',
      elementA: ElementType.thermal,
      elementB: ElementType.electric,
      description:
          'Thermal + Electric triggers a superheated plasma shockwave.',
      bonusDamageMultiplier: 0.55,
      aoeRadius: 72.0,
    ),
    ElementReactionSpec(
      id: ElementReactionId.solarCollapse,
      displayName: 'Solar Collapse',
      elementA: ElementType.thermal,
      elementB: ElementType.energy,
      description: 'Thermal + Energy implodes Marked cores in solar fire.',
      bonusDamageMultiplier: 0.52,
      aoeRadius: 70.0,
      pullStrength: 65.0,
    ),
    ElementReactionSpec(
      id: ElementReactionId.meltdown,
      displayName: 'Meltdown',
      elementA: ElementType.thermal,
      elementB: ElementType.swarmControl,
      description: 'Thermal heat melts Pulled clusters in corrosive splash.',
      bonusDamageMultiplier: 0.48,
      aoeRadius: 76.0,
    ),
    ElementReactionSpec(
      id: ElementReactionId.ionizedConduit,
      displayName: 'Ionized Conduit',
      elementA: ElementType.electric,
      elementB: ElementType.energy,
      description: 'Electric + Energy supercharges a focused ionized surge.',
      bonusDamageMultiplier: 0.48,
      aoeRadius: 90.0,
    ),
    ElementReactionSpec(
      id: ElementReactionId.empSingularity,
      displayName: 'EMP Singularity',
      elementA: ElementType.electric,
      elementB: ElementType.swarmControl,
      description:
          'Electric + Control collapses enemies inward with an EMP ring.',
      bonusDamageMultiplier: 0.42,
      aoeRadius: 82.0,
      pullStrength: 95.0,
    ),
    ElementReactionSpec(
      id: ElementReactionId.eventHorizon,
      displayName: 'Event Horizon',
      elementA: ElementType.energy,
      elementB: ElementType.swarmControl,
      description: 'Energy + Control warps space around Pulled targets.',
      bonusDamageMultiplier: 0.50,
      aoeRadius: 84.0,
      pullStrength: 105.0,
    ),
  ];

  static final Map<String, ElementReactionSpec> _byPairKey =
      Map<String, ElementReactionSpec>.unmodifiable(
        <String, ElementReactionSpec>{
          for (final spec in all) _pairKey(spec.elementA, spec.elementB): spec,
        },
      );

  static final Map<ElementReactionId, ElementReactionSpec> _byId =
      Map<ElementReactionId, ElementReactionSpec>.unmodifiable(
        <ElementReactionId, ElementReactionSpec>{
          for (final spec in all) spec.id: spec,
        },
      );

  /// Looks up the reaction spec for two distinct elements, or `null` if equal.
  static ElementReactionSpec? specForElements(ElementType a, ElementType b) {
    if (a == b) {
      return null;
    }
    return _byPairKey[_pairKey(a, b)];
  }

  /// Looks up an [ElementReactionSpec] by its [id].
  static ElementReactionSpec specForId(ElementReactionId id) => _byId[id]!;

  static String _pairKey(ElementType a, ElementType b) {
    return a.index <= b.index ? '${a.name}__${b.name}' : '${b.name}__${a.name}';
  }
}

/// Evaluates Layer-1 cross-element reactions with per-enemy cooldown guards.
class ElementReactionEngine {
  /// Maximum number of Layer-1 reactions allowed to fire from a single hit.
  static const int maxReactionsPerHit = 2;

  final Map<String, Map<ElementReactionId, double>> _cooldownsByEnemy =
      <String, Map<ElementReactionId, double>>{};
  final Map<ElementReactionId, int> _triggerCounts = <ElementReactionId, int>{};
  int _totalTriggers = 0;

  /// Total Layer-1 cross-element reactions triggered in this run.
  int get totalTriggers => _totalTriggers;

  /// Trigger counts keyed by [ElementReactionId].
  Map<ElementReactionId, int> get triggerCounts =>
      Map<ElementReactionId, int>.unmodifiable(_triggerCounts);

  /// Checks [existingStatuses] against [incomingElement] and returns triggered
  /// reactions that are off cooldown for [enemyId].
  List<ElementReactionTrigger> evaluate({
    required String enemyId,
    required ElementType incomingElement,
    required EnemyStatusContainer existingStatuses,
    required double baseHitDamage,
    required double elapsedTimeSeconds,
    required double x,
    required double y,
    double reactionDamageMultiplier = 1.0,
  }) {
    if (existingStatuses.activeTags.isEmpty ||
        baseHitDamage <= 0 ||
        !baseHitDamage.isFinite) {
      return const <ElementReactionTrigger>[];
    }

    final safeElapsed = elapsedTimeSeconds.isFinite ? elapsedTimeSeconds : 0.0;
    final safeMult =
        reactionDamageMultiplier.isFinite && reactionDamageMultiplier > 0
        ? reactionDamageMultiplier
        : 1.0;
    final enemyCooldowns = _cooldownsByEnemy.putIfAbsent(
      enemyId,
      () => <ElementReactionId, double>{},
    );
    final seenSpecs = <ElementReactionId>{};
    final triggered = <ElementReactionTrigger>[];

    // Sort active tags deterministically so reaction ordering & cap selection
    // are independent of Set iteration or status application order.
    final sortedTags = existingStatuses.activeTags.toList(growable: false)
      ..sort((a, b) => a.index.compareTo(b.index));

    for (final tag in sortedTags) {
      if (triggered.length >= maxReactionsPerHit) {
        break;
      }
      final spec = ElementReactionCatalog.specForElements(
        incomingElement,
        tag.element,
      );
      if (spec == null || !seenSpecs.add(spec.id)) {
        continue;
      }

      final readyAt = enemyCooldowns[spec.id] ?? 0.0;
      if (safeElapsed + 1e-9 < readyAt) {
        continue;
      }

      enemyCooldowns[spec.id] = safeElapsed + spec.cooldownSeconds;
      final rawBonus = baseHitDamage * spec.bonusDamageMultiplier * safeMult;
      final bonusDamage = rawBonus.isFinite ? math.max(4.0, rawBonus) : 0.0;

      _totalTriggers++;
      _triggerCounts[spec.id] = (_triggerCounts[spec.id] ?? 0) + 1;

      triggered.add(
        ElementReactionTrigger(
          spec: spec,
          targetEnemyId: enemyId,
          bonusDamage: bonusDamage,
          x: x,
          y: y,
        ),
      );
    }

    return triggered;
  }

  /// Removes cooldown history for a defeated/despawned enemy.
  void clearEnemy(String enemyId) => _cooldownsByEnemy.remove(enemyId);

  /// Clears all reaction cooldown tracking and activation metrics.
  void reset() {
    _cooldownsByEnemy.clear();
    _triggerCounts.clear();
    _totalTriggers = 0;
  }
}
