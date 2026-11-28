import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/damage_resolver.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/combat/status_effect.dart';
import 'package:galaxy_mutate/domain/synergy/element_reaction.dart';

void main() {
  group('ElementReactionCatalog & ElementReactionEngine', () {
    test('defines all 10 distinct unordered cross-element reactions', () {
      expect(ElementReactionCatalog.all, hasLength(10));
      expect(
        ElementReactionCatalog.all.map((r) => r.id).toSet(),
        hasLength(10),
      );
      expect(
        ElementReactionCatalog.all.map((r) => r.displayName).toSet(),
        hasLength(10),
      );

      for (final a in ElementType.values) {
        expect(ElementReactionCatalog.specForElements(a, a), isNull);
      }

      var pairCount = 0;
      const elements = ElementType.values;
      for (var i = 0; i < elements.length; i++) {
        for (var j = i + 1; j < elements.length; j++) {
          pairCount++;
          final ab = ElementReactionCatalog.specForElements(
            elements[i],
            elements[j],
          );
          final ba = ElementReactionCatalog.specForElements(
            elements[j],
            elements[i],
          );
          expect(ab, isNotNull);
          expect(ba?.id, equals(ab?.id));
        }
      }
      expect(pairCount, equals(10));
    });

    test('triggers all 10 reactions through DamageResolver with cooldown', () {
      const elements = ElementType.values;
      final triggeredIds = <ElementReactionId>{};

      for (var i = 0; i < elements.length; i++) {
        for (var j = i + 1; j < elements.length; j++) {
          final engine = ElementReactionEngine();
          final resolver = DamageResolver(
            random: math.Random(10),
            reactionEngine: engine,
          );
          final statuses = EnemyStatusContainer()
            ..apply(
              ActiveStatusEffect(
                tag: defaultStatusTagFor(elements[i]),
                remainingSeconds: 4.0,
                potency: 5.0,
              ),
            );

          final hit1 = resolver.resolve(
            request: DamageRequest(
              targetEnemyId: 'enemy_1',
              baseDamage: 40.0,
              element: elements[j],
              targetX: 200,
              targetY: 300,
            ),
            targetCurrentHp: 500.0,
            targetStatuses: statuses,
            elapsedTimeSeconds: 1.0,
          );

          expect(hit1.triggeredReactions, hasLength(1));
          triggeredIds.add(hit1.triggeredReactions.single.spec.id);
          expect(hit1.finalDamage, greaterThan(40.0));

          // Second hit within cooldown window (0.75s) must not re-trigger.
          final hit2 = resolver.resolve(
            request: DamageRequest(
              targetEnemyId: 'enemy_1',
              baseDamage: 40.0,
              element: elements[j],
            ),
            targetCurrentHp: 400.0,
            targetStatuses: statuses,
            elapsedTimeSeconds: 1.2,
          );
          expect(hit2.triggeredReactions, isEmpty);

          // Hit after cooldown expires re-triggers cleanly.
          final hit3 = resolver.resolve(
            request: DamageRequest(
              targetEnemyId: 'enemy_1',
              baseDamage: 40.0,
              element: elements[j],
            ),
            targetCurrentHp: 350.0,
            targetStatuses: statuses,
            elapsedTimeSeconds: 2.0,
          );
          expect(hit3.triggeredReactions, hasLength(1));
        }
      }

      expect(triggeredIds, hasLength(10));
    });

    test('isReactionDamage true prevents nested reaction cascades', () {
      final engine = ElementReactionEngine();
      final resolver = DamageResolver(
        random: math.Random(5),
        reactionEngine: engine,
      );
      final statuses = EnemyStatusContainer()
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.burning,
            remainingSeconds: 4.0,
            potency: 8.0,
          ),
        );

      final reactionHit = resolver.resolve(
        request: const DamageRequest(
          targetEnemyId: 'enemy_1',
          baseDamage: 30.0,
          element: ElementType.electric,
          isReactionDamage: true,
        ),
        targetCurrentHp: 200.0,
        targetStatuses: statuses,
        elapsedTimeSeconds: 1.0,
      );

      expect(reactionHit.triggeredReactions, isEmpty);
      expect(reactionHit.appliedTag, isNull);
    });
  });
}
