import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/damage_resolver.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/combat/run_state.dart';
import 'package:galaxy_mutate/domain/combat/status_effect.dart';
import 'package:galaxy_mutate/domain/draft/card_draft_engine.dart';
import 'package:galaxy_mutate/domain/draft/draft_card.dart';
import 'package:galaxy_mutate/domain/hive/hive_config.dart';
import 'package:galaxy_mutate/domain/hive/hive_evolution_engine.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/hive/telemetry_tracker.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/progression/stage_catalog.dart';
import 'package:galaxy_mutate/domain/synergy/element_reaction.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_matrix.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('Property-Based & Edge-Case Tests', () {
    test(
      'guards extreme, zero, negative, NaN, and infinite damage values safely',
      () {
        final resolver = DamageResolver(
          random: math.Random(1),
          reactionEngine: ElementReactionEngine(),
          hiveEngine: HiveEvolutionEngine(),
        );

        for (final badDamage in const <double>[
          0.0,
          -50.0,
          double.nan,
          double.infinity,
          double.negativeInfinity,
        ]) {
          final hit = resolver.resolve(
            request: DamageRequest(
              targetEnemyId: 'edge_1',
              baseDamage: badDamage,
              element: ElementType.kinetic,
              critChance: double.nan,
              critMultiplier: double.infinity,
            ),
            targetCurrentHp: 200.0,
            targetStatuses: EnemyStatusContainer(),
            elapsedTimeSeconds: double.nan,
          );
          expect(hit.finalDamage.isFinite, isTrue);
          expect(hit.finalDamage, equals(0.0));
        }

        final hugeHit = resolver.resolve(
          request: const DamageRequest(
            targetEnemyId: 'edge_huge',
            baseDamage: 1e12,
            element: ElementType.energy,
            critChance: 5.0,
            critMultiplier: 1e6,
          ),
          targetCurrentHp: 500.0,
          targetStatuses: EnemyStatusContainer(),
          elapsedTimeSeconds: 2.5,
        );
        expect(hugeHit.finalDamage.isFinite, isTrue);
        expect(hugeHit.finalDamage, greaterThan(0.0));
        expect(hugeHit.isKill, isTrue);

        var runState = RunState.initial();
        for (final dmg in const <double>[
          0.0,
          -25.0,
          double.nan,
          double.infinity,
        ]) {
          final next = runState.applyDomeDamage(dmg);
          expect(next.domeHp, equals(runState.domeHp));
          expect(next.domeShield, equals(runState.domeShield));
        }
        runState = runState.applyDomeDamage(1e12);
        expect(runState.domeShield, equals(0.0));
        expect(runState.domeHp, equals(0.0));
        expect(runState.status, equals(RunStatus.defeat));
      },
    );

    test('clamps malformed or negative HiveConfig.custom values safely without zero-damage lockout', () {
      final badConfig = HiveConfig.custom(
        triggerIntervalWaves: -5,
        resistancePercent: double.nan,
        weaknessBonusPercent: 99.0,
        maxDamageMutations: -3,
        behavioralMutationEnabled: true,
      );
      expect(badConfig.triggerIntervalWaves, equals(1));
      expect(badConfig.resistancePercent, closeTo(0.40, 1e-9));
      expect(badConfig.weaknessBonusPercent, closeTo(0.80, 1e-9));
      expect(badConfig.maxDamageMutations, equals(0));

      final negativeConfig = HiveConfig.custom(
        triggerIntervalWaves: 42,
        resistancePercent: -0.5,
        weaknessBonusPercent: double.nan,
        maxDamageMutations: 99,
        behavioralMutationEnabled: false,
      );
      expect(negativeConfig.triggerIntervalWaves, equals(10));
      expect(negativeConfig.resistancePercent, equals(0.0));
      expect(negativeConfig.weaknessBonusPercent, closeTo(0.35, 1e-9));
      expect(negativeConfig.maxDamageMutations, equals(2));

      final engine = HiveEvolutionEngine(config: negativeConfig)
        ..applyDamageMutation(DamageMutationId.carapaceArmor);
      final mult = engine.damageMultiplierFor(ElementType.kinetic);
      expect(mult.isFinite, isTrue);
      expect(
        mult,
        greaterThanOrEqualTo(HiveEvolutionEngine.minResistedDamageMultiplier),
      );
    });

    test('enforces deterministic reaction & payload caps under single-frame saturation without starvation', () {
      final statusesForward = EnemyStatusContainer()
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.burning,
            remainingSeconds: 5.0,
          ),
        )
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.shocked,
            remainingSeconds: 5.0,
          ),
        )
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.marked,
            remainingSeconds: 5.0,
          ),
        )
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.pulled,
            remainingSeconds: 5.0,
          ),
        )
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.fractured,
            remainingSeconds: 5.0,
          ),
        );
      final statusesReversed = EnemyStatusContainer()
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.fractured,
            remainingSeconds: 5.0,
          ),
        )
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.pulled,
            remainingSeconds: 5.0,
          ),
        )
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.marked,
            remainingSeconds: 5.0,
          ),
        )
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.shocked,
            remainingSeconds: 5.0,
          ),
        )
        ..apply(
          const ActiveStatusEffect(
            tag: StatusTag.burning,
            remainingSeconds: 5.0,
          ),
        );

      final hitA =
          DamageResolver(
            random: math.Random(7),
            reactionEngine: ElementReactionEngine(),
          ).resolve(
            request: const DamageRequest(
              targetEnemyId: 'sat_enemy',
              baseDamage: 50.0,
              element: ElementType.kinetic,
            ),
            targetCurrentHp: 1000.0,
            targetStatuses: statusesForward,
            elapsedTimeSeconds: 1.0,
          );
      final hitB =
          DamageResolver(
            random: math.Random(7),
            reactionEngine: ElementReactionEngine(),
          ).resolve(
            request: const DamageRequest(
              targetEnemyId: 'sat_enemy',
              baseDamage: 50.0,
              element: ElementType.kinetic,
            ),
            targetCurrentHp: 1000.0,
            targetStatuses: statusesReversed,
            elapsedTimeSeconds: 1.0,
          );

      expect(
        hitA.triggeredReactions,
        hasLength(ElementReactionEngine.maxReactionsPerHit),
      );
      expect(
        hitA.triggeredReactions.map((r) => r.spec.id).toSet(),
        hasLength(ElementReactionEngine.maxReactionsPerHit),
      );
      expect(
        hitA.triggeredReactions.map((r) => r.spec.id).toList(),
        equals(hitB.triggeredReactions.map((r) => r.spec.id).toList()),
      );

      // 4 fusions sharing WeaponId.aeroShotgun -> first hit emits 3,
      // next hit 0.1s later emits the 4th unfired link without starvation.
      final dispatcher = PayloadDispatcher()
        ..activateFusion(WeaponId.aeroShotgun, WeaponId.flamewheel)
        ..activateFusion(WeaponId.aeroShotgun, WeaponId.teslaCoil)
        ..activateFusion(WeaponId.aeroShotgun, WeaponId.prismLaser)
        ..activateFusion(WeaponId.aeroShotgun, WeaponId.hivePod);

      const triggerHit = HitEvent(
        targetEnemyId: 'sat_enemy',
        element: ElementType.kinetic,
        sourceWeaponId: WeaponId.aeroShotgun,
        rawDamage: 50.0,
        finalDamage: 50.0,
        isCrit: false,
        isKill: false,
        appliedTag: StatusTag.fractured,
        isReactionDamage: false,
        recursionDepth: 0,
        targetX: 225.0,
        targetY: 320.0,
      );

      final firstWave = dispatcher.onHitEvent(
        triggerHit,
        elapsedTimeSeconds: 1.0,
      );
      expect(firstWave, hasLength(PayloadDispatcher.maxPayloadsPerHit));
      expect(
        firstWave.map((c) => c.payloadWeapon).toSet(),
        hasLength(PayloadDispatcher.maxPayloadsPerHit),
      );

      final secondWave = dispatcher.onHitEvent(
        triggerHit,
        elapsedTimeSeconds: 1.1,
      );
      expect(secondWave, hasLength(1));
      expect(
        firstWave.map((c) => c.payloadWeapon).toSet()
          ..addAll(secondWave.map((c) => c.payloadWeapon)),
        hasLength(4),
      );
    });

    test('handles empty weapon loadouts, empty fusions, and zero telemetry cleanly', () {
      final draft = CardDraftEngine(random: math.Random(1)).generateOffer(
        const DraftContext(
          equippedSlots: <int, ({WeaponId weaponId, int level})>{},
          activeFusions: <WeaponPairKey>{},
          guardianElement: ElementType.kinetic,
          activeDamageMutations: <DamageMutationId>[],
          activeBehavioralMutation: null,
          remainingRerolls: 1,
        ),
      );
      expect(draft, hasLength(3));

      final dispatcher = PayloadDispatcher();
      final emitted = dispatcher.onHitEvent(
        const HitEvent(
          targetEnemyId: 'e0',
          element: ElementType.kinetic,
          sourceWeaponId: WeaponId.aeroShotgun,
          rawDamage: 25.0,
          finalDamage: 25.0,
          isCrit: false,
          isKill: false,
          appliedTag: StatusTag.fractured,
          isReactionDamage: false,
          recursionDepth: 0,
          targetX: 100.0,
          targetY: 200.0,
        ),
        elapsedTimeSeconds: 1.0,
      );
      expect(emitted, isEmpty);

      final telemetry = TelemetryTracker();
      expect(telemetry.top40KillRatio, equals(0.0));
      expect(telemetry.singleWeaponCardRatio, equals(0.0));
      expect(telemetry.focusTargetUsage, equals(0.0));
      expect(telemetry.controlCoverage, equals(0.0));
      expect(telemetry.dominantElement(), isNull);
    });

    test('sanitizes malformed PlayerProfile.fromJson payloads and rejects unsupported future versions', () {
      expect(
        () => PlayerProfile.fromJson(const <String, Object?>{
          'schemaVersion': 999,
        }),
        throwsFormatException,
      );

      final profile = PlayerProfile.fromJson(<String, Object?>{
        'schemaVersion': PlayerProfile.currentSchemaVersion,
        'scrap': -500,
        'blueprints': -20,
        'highestStageUnlocked': -9,
        'selectedStage': 999,
        'clearedStages': <Object?>['oops', 0, 999, 2],
        'upgradeLevels': <String, Object?>{
          'unknownUpgrade': 5,
          'domeMaxHp': -2,
        },
        'unlockedChips': <Object?>['bogusChip', 42, 'turretStart'],
        'equippedChips': <Object?>['bogusChip', 'turretStart'],
        'unlockedWeapons': <Object?>['notAWeapon'],
        'discoveredFusions': <Object?>[
          'badPairFormat',
          'aeroShotgun__flamewheel',
        ],
        'hiveConfig': 'invalid_type',
        'showFloatingCallouts': 'wrong_bool',
        'totalRunsPlayed': -4,
        'totalVictories': 99,
      });

      expect(profile.scrap, equals(0));
      expect(profile.blueprints, equals(0));
      expect(
        profile.highestStageUnlocked,
        inInclusiveRange(1, StageCatalog.totalStages),
      );
      expect(
        profile.selectedStage,
        inInclusiveRange(1, profile.highestStageUnlocked),
      );
      expect(profile.unlockedWeapons, isNotEmpty);
      expect(profile.discoveredFusions, hasLength(1));
      expect(
        profile.totalRunsPlayed,
        greaterThanOrEqualTo(profile.totalVictories),
      );
    });
  });
}
