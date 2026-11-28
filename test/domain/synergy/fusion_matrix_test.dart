import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_matrix.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_catalog.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('FusionCatalog & PayloadDispatcher (45 pairs / 90 combos)', () {
    test('generates all 45 unique pairs and 90 unique directional combos', () {
      final allPairs = FusionCatalog.allPairs;
      final allDirectional = FusionCatalog.allDirectionalCombos;

      expect(allPairs, hasLength(45));
      expect(allDirectional, hasLength(90));
      expect(allPairs.map((p) => p.pairKey).toSet(), hasLength(45));
      expect(allPairs.map((p) => p.pairName).toSet(), hasLength(45));
      expect(allDirectional.map((d) => d.name).toSet(), hasLength(90));

      for (final pair in allPairs) {
        expect(pair.summary, isNotEmpty);
        expect(pair.forward.description, isNotEmpty);
        expect(pair.reverse.description, isNotEmpty);
        expect(
          FusionCatalog.pairFor(pair.weaponA, pair.weaponB).pairKey,
          equals(pair.pairKey),
        );
        expect(
          FusionCatalog.pairFor(pair.weaponB, pair.weaponA).pairKey,
          equals(pair.pairKey),
        );
      }
    });

    test('requires distinct weapons both at Lv.2+ for Fusion eligibility', () {
      expect(
        FusionCatalog.isEligiblePair(
          a: WeaponId.aeroShotgun,
          levelA: 2,
          b: WeaponId.teslaCoil,
          levelB: 2,
        ),
        isTrue,
      );
      expect(
        FusionCatalog.isEligiblePair(
          a: WeaponId.aeroShotgun,
          levelA: 1,
          b: WeaponId.teslaCoil,
          levelB: 5,
        ),
        isFalse,
      );
      expect(
        FusionCatalog.isEligiblePair(
          a: WeaponId.aeroShotgun,
          levelA: 3,
          b: WeaponId.aeroShotgun,
          levelB: 3,
        ),
        isFalse,
      );
    });

    test(
      'dispatches valid depth-1 payloads across all 90 combos with maxDepth=1',
      () {
        final discoveries = <ComboDiscoveryEvent>[];
        final tracker = ComboDiscoveryTracker(onDiscovery: discoveries.add);

        for (final combo in FusionCatalog.allDirectionalCombos) {
          final dispatcher = PayloadDispatcher(discoveryTracker: tracker);
          final triggerWeapon = combo.triggerWeapon;
          final payloadWeapon = combo.payloadWeapon;
          final triggerDef = WeaponCatalog.definitionFor(triggerWeapon);
          final payloadDef = WeaponCatalog.definitionFor(payloadWeapon);

          expect(
            dispatcher.activateFusion(triggerWeapon, payloadWeapon),
            isTrue,
          );

          final depth0Hit = HitEvent(
            targetEnemyId: 'enemy_matrix',
            element: triggerDef.element,
            sourceWeaponId: triggerWeapon,
            rawDamage: 30.0,
            finalDamage: 30.0,
            isCrit: false,
            isKill: false,
            appliedTag: triggerDef.statusTag,
            isReactionDamage: false,
            recursionDepth: 0,
            targetX: 225.0,
            targetY: 360.0,
          );

          final commands = dispatcher.onHitEvent(
            depth0Hit,
            elapsedTimeSeconds: 1.0,
          );
          expect(
            commands,
            hasLength(1),
            reason: '${combo.name} should emit exactly 1 mini-payload command',
          );

          final cmd = commands.single;
          expect(cmd.triggerWeapon, equals(triggerWeapon));
          expect(cmd.payloadWeapon, equals(payloadWeapon));
          expect(cmd.payloadType, equals(combo.payloadType));
          expect(cmd.element, equals(payloadDef.element));
          expect(cmd.damage.isFinite, isTrue);
          expect(cmd.damage, greaterThan(0));
          expect(cmd.recursionDepth, equals(1));

          // Rate limiting blocks immediate repeat within cooldownSeconds.
          final throttled = dispatcher.onHitEvent(
            depth0Hit,
            elapsedTimeSeconds: 1.05,
          );
          expect(throttled, isEmpty);

          // Feeding a depth-1 hit back into PayloadDispatcher MUST emit 0 commands.
          final depth1Hit = HitEvent(
            targetEnemyId: 'enemy_matrix',
            element: cmd.element,
            sourceWeaponId: cmd.payloadWeapon,
            rawDamage: cmd.damage,
            finalDamage: cmd.damage,
            isCrit: false,
            isKill: false,
            appliedTag: payloadDef.statusTag,
            isReactionDamage: false,
            recursionDepth: cmd.recursionDepth,
            targetX: 225.0,
            targetY: 360.0,
          );
          final nested = dispatcher.onHitEvent(
            depth1Hit,
            elapsedTimeSeconds: 10.0,
          );
          expect(
            nested,
            isEmpty,
            reason: 'maxDepth = 1 must block recursion for ${combo.name}',
          );
        }

        expect(tracker.discoveryCount, equals(45));
        expect(discoveries, hasLength(45));
      },
    );
  });
}
