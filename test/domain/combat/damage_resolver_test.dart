import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/damage_resolver.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/combat/status_effect.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('DamageResolver & EnemyStatusContainer', () {
    test('applies all 5 elemental status tags and emits HitEvent', () {
      final resolver = DamageResolver(random: math.Random(1));

      for (final element in ElementType.values) {
        final statuses = EnemyStatusContainer();
        final hit = resolver.resolve(
          request: DamageRequest(
            targetEnemyId: 'enemy_1',
            baseDamage: 20.0,
            element: element,
            sourceWeaponId: WeaponId.aeroShotgun,
            statusDurationSeconds: 3.0,
            statusPotency: 10.0,
          ),
          targetCurrentHp: 100.0,
          targetStatuses: statuses,
          elapsedTimeSeconds: 1.0,
        );

        final expectedTag = defaultStatusTagFor(element);
        expect(hit.appliedTag, equals(expectedTag));
        expect(statuses.hasTag(expectedTag), isTrue);
        expect(hit.finalDamage, closeTo(20.0, 1e-6));
        expect(hit.isKill, isFalse);
      }
    });

    test('applies Shocked and Fractured damage multipliers', () {
      final resolver = DamageResolver(random: math.Random(2));
      final statuses = EnemyStatusContainer()
        ..apply(
          const ActiveStatusEffect(tag: StatusTag.shocked, remainingSeconds: 3),
        )
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.fractured,
            remainingSeconds: 3,
          ),
        );

      final hit = resolver.resolve(
        request: const DamageRequest(
          targetEnemyId: 'enemy_1',
          baseDamage: 100.0,
          element: ElementType.kinetic,
          critChance: 0.0,
          applyElementStatus: false,
        ),
        targetCurrentHp: 500.0,
        targetStatuses: statuses,
        elapsedTimeSeconds: 2.0,
      );

      expect(hit.finalDamage, closeTo(100.0 * 1.15 * 1.15, 1e-6));
    });

    test('applies Marked +20% crit bonus and critical multiplier', () {
      final resolver = DamageResolver(random: math.Random(3));
      final statuses = EnemyStatusContainer()
        ..apply(
          const ActiveStatusEffect(tag: StatusTag.marked, remainingSeconds: 3),
        );

      // Base crit 0.80 + Marked 0.20 = 1.00 guaranteed crit.
      final hit = resolver.resolve(
        request: const DamageRequest(
          targetEnemyId: 'enemy_1',
          baseDamage: 50.0,
          element: ElementType.energy,
          critChance: 0.80,
          critMultiplier: 2.0,
        ),
        targetCurrentHp: 80.0,
        targetStatuses: statuses,
        elapsedTimeSeconds: 2.0,
      );

      expect(hit.isCrit, isTrue);
      expect(hit.finalDamage, closeTo(100.0, 1e-6));
      expect(hit.isKill, isTrue);
    });

    test('ticks Burning DoT, applies Pulled slow, and expires statuses', () {
      final statuses = EnemyStatusContainer()
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.burning,
            remainingSeconds: 1.5,
            potency: 10.0,
          ),
        )
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.pulled,
            remainingSeconds: 1.0,
          ),
        );

      expect(statuses.movementSpeedMultiplier, closeTo(0.55, 1e-6));

      final dmg1 = statuses.tick(1.0);
      expect(dmg1, closeTo(10.0, 1e-6));
      expect(statuses.hasTag(StatusTag.pulled), isFalse);
      expect(statuses.movementSpeedMultiplier, equals(1.0));
      expect(statuses.hasTag(StatusTag.burning), isTrue);

      final dmg2 = statuses.tick(1.0);
      expect(dmg2, closeTo(5.0, 1e-6));
      expect(statuses.hasTag(StatusTag.burning), isFalse);
    });

    test('guards non-finite or negative base damage safely', () {
      final resolver = DamageResolver(random: math.Random(4));
      final statuses = EnemyStatusContainer();

      final hit = resolver.resolve(
        request: const DamageRequest(
          targetEnemyId: 'enemy_1',
          baseDamage: double.nan,
          element: ElementType.kinetic,
        ),
        targetCurrentHp: 50.0,
        targetStatuses: statuses,
        elapsedTimeSeconds: 0.0,
      );

      expect(hit.finalDamage, equals(0.0));
      expect(hit.finalDamage.isFinite, isTrue);
    });
  });
}
