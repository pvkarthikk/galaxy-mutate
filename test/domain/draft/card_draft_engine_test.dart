import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/run_state.dart';
import 'package:galaxy_mutate/domain/draft/card_draft_engine.dart';
import 'package:galaxy_mutate/domain/draft/draft_card.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_catalog.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('CardDraftEngine & Anti-RNG Counter Slot', () {
    test('always produces 3 distinct cards even on empty loadout', () {
      final engine = CardDraftEngine(random: math.Random(1));
      const context = DraftContext(
        equippedSlots: <int, ({WeaponId weaponId, int level})>{},
        activeFusions: <WeaponPairKey>{},
        guardianElement: ElementType.kinetic,
        activeDamageMutations: <DamageMutationId>[],
        activeBehavioralMutation: null,
        remainingRerolls: 2,
      );

      final offer = engine.generateOffer(context);
      expect(offer, hasLength(3));
      expect(offer.map((c) => c.id).toSet(), hasLength(3));
    });

    test('Slot 1 guarantees weakness counter for all 5 Damage Mutations', () {
      final engine = CardDraftEngine(random: math.Random(2));

      for (final mutation in MutationCatalog.allDamageMutations) {
        final context = DraftContext(
          equippedSlots: const <int, ({WeaponId weaponId, int level})>{
            1: (weaponId: WeaponId.aeroShotgun, level: 2),
          },
          activeFusions: const <WeaponPairKey>{},
          guardianElement: ElementType.kinetic,
          activeDamageMutations: <DamageMutationId>[mutation.id],
          activeBehavioralMutation: null,
          remainingRerolls: 2,
        );

        final offer = engine.generateOffer(context);
        expect(offer, hasLength(3));
        expect(offer.first.isCounterSlot, isTrue);
        expect(offer.first.counterReason, contains(mutation.displayName));
        expect(offer.first.element, equals(mutation.weaknessElement));
      }
    });

    test('Slot 1 guarantees counter for all 4 Behavioral Mutations and maxed slots', () {
      final engine = CardDraftEngine(random: math.Random(3));
      final fullMaxLoadout = <int, ({WeaponId weaponId, int level})>{
        0: (weaponId: WeaponId.aeroShotgun, level: 5),
        1: (weaponId: WeaponId.flamewheel, level: 5),
        2: (weaponId: WeaponId.teslaCoil, level: 5),
        3: (weaponId: WeaponId.prismLaser, level: 5),
      };

      for (final behavior in MutationCatalog.allBehavioralMutations) {
        final context = DraftContext(
          equippedSlots: fullMaxLoadout,
          activeFusions: const <WeaponPairKey>{},
          guardianElement: ElementType.kinetic,
          activeDamageMutations: const <DamageMutationId>[],
          activeBehavioralMutation: behavior.id,
          remainingRerolls: 2,
        );

        final offer = engine.generateOffer(context);
        expect(offer, hasLength(3));
        expect(offer.first.isCounterSlot, isTrue);
        expect(offer.first.counterReason, contains(behavior.displayName));
      }

      // Even with 4 maxed slots and all fusions already active, Guardian Ammo
      // still guarantees a valid Slot-1 counter card.
      final maxedContext = DraftContext(
        equippedSlots: fullMaxLoadout,
        activeFusions: <WeaponPairKey>{
          WeaponPairKey(WeaponId.aeroShotgun, WeaponId.flamewheel),
          WeaponPairKey(WeaponId.aeroShotgun, WeaponId.teslaCoil),
          WeaponPairKey(WeaponId.aeroShotgun, WeaponId.prismLaser),
          WeaponPairKey(WeaponId.flamewheel, WeaponId.teslaCoil),
          WeaponPairKey(WeaponId.flamewheel, WeaponId.prismLaser),
          WeaponPairKey(WeaponId.teslaCoil, WeaponId.prismLaser),
        },
        guardianElement: ElementType.kinetic,
        activeDamageMutations: const <DamageMutationId>[
          DamageMutationId.carapaceArmor,
        ],
        activeBehavioralMutation: null,
        remainingRerolls: 2,
      );

      final fallbackOffer = engine.generateOffer(maxedContext);
      expect(fallbackOffer.first.isCounterSlot, isTrue);
      expect(fallbackOffer.first.kind, equals(DraftCardKind.guardianAmmo));
      expect(fallbackOffer.first.element, equals(ElementType.thermal));
    });

    test(
      'unlocks Gold Fusion Card only when >=2 distinct turrets are Lv.2+',
      () {
        final engine = CardDraftEngine(random: math.Random(4));

        const lv1Context = DraftContext(
          equippedSlots: <int, ({WeaponId weaponId, int level})>{
            1: (weaponId: WeaponId.aeroShotgun, level: 1),
            2: (weaponId: WeaponId.teslaCoil, level: 2),
          },
          activeFusions: <WeaponPairKey>{},
          guardianElement: ElementType.kinetic,
          activeDamageMutations: <DamageMutationId>[],
          activeBehavioralMutation: null,
          remainingRerolls: 2,
        );
        expect(engine.eligibleUnfusedPairs(lv1Context), isEmpty);

        const lv2Context = DraftContext(
          equippedSlots: <int, ({WeaponId weaponId, int level})>{
            1: (weaponId: WeaponId.aeroShotgun, level: 2),
            2: (weaponId: WeaponId.teslaCoil, level: 2),
          },
          activeFusions: <WeaponPairKey>{},
          guardianElement: ElementType.kinetic,
          activeDamageMutations: <DamageMutationId>[],
          activeBehavioralMutation: null,
          remainingRerolls: 2,
        );
        expect(
          engine.eligibleUnfusedPairs(lv2Context),
          equals(<WeaponPairKey>[
            WeaponPairKey(WeaponId.aeroShotgun, WeaponId.teslaCoil),
          ]),
        );

        final offer = engine.generateOffer(lv2Context);
        expect(offer.any((card) => card.isGoldFusion), isTrue);
      },
    );

    test(
      'RunState grants +1 reroll on mini-boss kill and decrements cleanly',
      () {
        var state = RunState.initial(startingRerolls: 2);
        expect(state.rerollsRemaining, equals(2));

        state = state.recordEnemyKill(
          enemyId: 'mini_1',
          xp: 40,
          scrap: 18,
          isMiniBoss: true,
        );
        expect(state.rerollsRemaining, equals(3));
        expect(state.canLevelUp, isTrue);

        state = state.consumeLevelUp();
        expect(state.playerLevel, equals(2));
        expect(state.currentLevelXp, equals(15));
        expect(
          state.xpToNextLevel,
          equals(XpProgression.xpRequiredForLevel(2)),
        );

        state = state.decrementReroll().decrementReroll().decrementReroll();
        expect(state.rerollsRemaining, equals(0));
        expect(state.decrementReroll().rerollsRemaining, equals(0));
      },
    );

    test('WeaponCatalog counter element lookup covers all 5 elements', () {
      for (final element in ElementType.values) {
        expect(WeaponCatalog.byElement(element), isNotEmpty);
      }
    });
  });
}
