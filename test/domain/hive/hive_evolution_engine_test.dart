import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/damage_resolver.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/combat/status_effect.dart';
import 'package:galaxy_mutate/domain/hive/hive_config.dart';
import 'package:galaxy_mutate/domain/hive/hive_evolution_engine.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/hive/telemetry_tracker.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('HiveEvolutionEngine & TelemetryTracker', () {
    test('enforces FIFO replacement at maxDamageMutations == 2', () {
      final engine = HiveEvolutionEngine(config: const HiveConfig.standard());
      final telemetry = TelemetryTracker();

      // Wave 3 -> Kinetic dominant -> Carapace Armor
      telemetry.recordDamage(ElementType.kinetic, 500);
      engine.onWaveStarted(3, telemetry);
      expect(
        engine.activeDamageMutations,
        equals(<DamageMutationId>[DamageMutationId.carapaceArmor]),
      );

      // Wave 6 -> Thermal dominant -> Ablative Frost
      telemetry.recordDamage(ElementType.thermal, 800);
      engine.onWaveStarted(6, telemetry);
      expect(
        engine.activeDamageMutations,
        equals(<DamageMutationId>[
          DamageMutationId.carapaceArmor,
          DamageMutationId.ablativeFrost,
        ]),
      );

      // Wave 9 -> Electric dominant -> Grounded Shell replaces Carapace Armor (FIFO).
      telemetry.recordDamage(ElementType.electric, 1200);
      engine.onWaveStarted(9, telemetry);
      expect(
        engine.activeDamageMutations,
        equals(<DamageMutationId>[
          DamageMutationId.ablativeFrost,
          DamageMutationId.groundedShell,
        ]),
      );
    });

    test(
      'applies resistance and built-in weakness math for all 5 mutations',
      () {
        for (final spec in MutationCatalog.allDamageMutations) {
          final engine = HiveEvolutionEngine(
            config: const HiveConfig.standard(),
          )..applyDamageMutation(spec.id);
          final resolver = DamageResolver(
            random: math.Random(1),
            hiveEngine: engine,
          );

          final resistedHit = resolver.resolve(
            request: DamageRequest(
              targetEnemyId: 'e1',
              baseDamage: 100.0,
              element: spec.resistsElement,
              critChance: 0.0,
              applyElementStatus: false,
            ),
            targetCurrentHp: 500.0,
            targetStatuses: EnemyStatusContainer(),
            elapsedTimeSeconds: 1.0,
          );
          expect(resistedHit.finalDamage, closeTo(60.0, 1e-6));

          final weaknessHit = resolver.resolve(
            request: DamageRequest(
              targetEnemyId: 'e1',
              baseDamage: 100.0,
              element: spec.weaknessElement,
              critChance: 0.0,
              applyElementStatus: false,
            ),
            targetCurrentHp: 500.0,
            targetStatuses: EnemyStatusContainer(),
            elapsedTimeSeconds: 1.0,
          );
          expect(weaknessHit.finalDamage, closeTo(135.0, 1e-6));
        }
      },
    );

    test('triggers all 4 Behavioral Mutations at Wave 8+ per playstyle', () {
      // 1. High top-40% kills -> Void Blinkers
      final top40Telemetry = TelemetryTracker();
      for (var i = 0; i < 8; i++) {
        top40Telemetry.recordKill(
          y: 180.0,
          wasFocused: false,
          hadControlTag: true,
        );
      }
      final blinkEngine = HiveEvolutionEngine()
        ..onWaveStarted(8, top40Telemetry);
      expect(
        blinkEngine.activeBehavioralMutation,
        equals(BehavioralMutationId.voidBlinkers),
      );

      // 2. High single-weapon card ratio -> EMP Disruptors
      final monoTelemetry = TelemetryTracker();
      for (var i = 0; i < 6; i++) {
        monoTelemetry.recordKill(
          y: 520.0,
          wasFocused: false,
          hadControlTag: true,
        );
      }
      for (var i = 0; i < 4; i++) {
        monoTelemetry.recordCardPick(WeaponId.teslaCoil);
      }
      monoTelemetry.recordCardPick(WeaponId.aeroShotgun);
      final empEngine = HiveEvolutionEngine()..onWaveStarted(8, monoTelemetry);
      expect(
        empEngine.activeBehavioralMutation,
        equals(BehavioralMutationId.empDisruptors),
      );

      // 3. Low control coverage -> Cloaked Stalkers
      final lowCtrlTelemetry = TelemetryTracker();
      for (var i = 0; i < 10; i++) {
        lowCtrlTelemetry.recordKill(
          y: 500.0,
          wasFocused: false,
          hadControlTag: i == 0,
        );
      }
      final cloakEngine = HiveEvolutionEngine()
        ..onWaveStarted(8, lowCtrlTelemetry);
      expect(
        cloakEngine.activeBehavioralMutation,
        equals(BehavioralMutationId.cloakedStalkers),
      );

      // 4. Balanced close-range control turtle play -> Acid Spitters
      final turtleTelemetry = TelemetryTracker();
      for (var i = 0; i < 10; i++) {
        turtleTelemetry.recordKill(
          y: 560.0,
          wasFocused: false,
          hadControlTag: true,
        );
      }
      turtleTelemetry.recordCardPick(WeaponId.aeroShotgun);
      turtleTelemetry.recordCardPick(WeaponId.teslaCoil);
      turtleTelemetry.recordCardPick(WeaponId.flamewheel);
      final acidEngine = HiveEvolutionEngine()
        ..onWaveStarted(8, turtleTelemetry);
      expect(
        acidEngine.activeBehavioralMutation,
        equals(BehavioralMutationId.acidSpitters),
      );
    });

    test('Off preset prevents all Damage and Behavioral mutations', () {
      final engine = HiveEvolutionEngine(config: const HiveConfig.off());
      final telemetry = TelemetryTracker()
        ..recordDamage(ElementType.kinetic, 1000)
        ..recordKill(y: 100.0, wasFocused: true, hadControlTag: false);

      final scan = engine.onWaveStarted(10, telemetry);
      expect(scan.enabled, isFalse);
      expect(engine.activeDamageMutations, isEmpty);
      expect(engine.activeBehavioralMutation, isNull);
    });

    test('enforces minimum damage, element share, kill thresholds, wave cooldowns, and resistance floor', () {
      final engine = HiveEvolutionEngine(config: const HiveConfig.standard());
      final lowTelemetry = TelemetryTracker()
        ..recordDamage(ElementType.kinetic, 100.0);

      // Below minDamageForAdaptation (120.0): no mutation at Wave 3.
      engine.onWaveStarted(3, lowTelemetry);
      expect(engine.activeDamageMutations, isEmpty);

      // Spread damage thinly (<25% share) across all 5 elements: no mutation.
      final flatTelemetry = TelemetryTracker();
      for (final el in ElementType.values) {
        flatTelemetry.recordDamage(el, 100.0);
      }
      engine.onWaveStarted(6, flatTelemetry);
      expect(engine.activeDamageMutations, isEmpty);

      // Cross both thresholds: triggers Carapace Armor at Wave 9, then blocks repeat on Wave 9.
      lowTelemetry.recordDamage(ElementType.kinetic, 80.0);
      engine.onWaveStarted(9, lowTelemetry);
      expect(engine.activeDamageMutations, hasLength(1));
      lowTelemetry.recordDamage(ElementType.thermal, 600.0);
      engine.onWaveStarted(9, lowTelemetry);
      expect(engine.activeDamageMutations, hasLength(1));

      // Behavioral mutation waits for minKillsForBehavioralAdaptation (5).
      for (var i = 0; i < 4; i++) {
        lowTelemetry.recordKill(
          y: 180.0,
          wasFocused: false,
          hadControlTag: false,
        );
      }
      engine.onWaveStarted(9, lowTelemetry);
      expect(engine.activeBehavioralMutation, isNull);

      lowTelemetry.recordKill(
        y: 180.0,
        wasFocused: false,
        hadControlTag: false,
      );
      engine.onWaveStarted(10, lowTelemetry);
      expect(
        engine.activeBehavioralMutation,
        equals(BehavioralMutationId.voidBlinkers),
      );

      // Resistance floor prevents zero-damage lockout even under extreme resistance.
      final extremeEngine = HiveEvolutionEngine(
        config: HiveConfig.custom(
          triggerIntervalWaves: 2,
          maxDamageMutations: 2,
          resistancePercent: 0.90,
          weaknessBonusPercent: 0.45,
          behavioralMutationEnabled: true,
        ),
      )..applyDamageMutation(DamageMutationId.carapaceArmor);
      expect(
        extremeEngine.damageMultiplierFor(ElementType.kinetic),
        equals(HiveEvolutionEngine.minResistedDamageMultiplier),
      );
    });

    test(
      'records MutationEffectivenessMetrics & debugSummary across all presets',
      () {
        for (final config in const <HiveConfig>[
          HiveConfig.off(),
          HiveConfig.mild(),
          HiveConfig.standard(),
          HiveConfig.ruthless(),
        ]) {
          final engine = HiveEvolutionEngine(config: config);
          final telemetry = TelemetryTracker()
            ..recordDamage(ElementType.kinetic, 500.0);
          engine.onWaveStarted(config.triggerIntervalWaves, telemetry);

          final resolver = DamageResolver(
            random: math.Random(13),
            hiveEngine: engine,
          );
          resolver.resolve(
            request: const DamageRequest(
              targetEnemyId: 'm1',
              baseDamage: 100.0,
              element: ElementType.kinetic,
              critChance: 0.0,
              applyElementStatus: false,
            ),
            targetCurrentHp: 500.0,
            targetStatuses: EnemyStatusContainer(),
            elapsedTimeSeconds: 1.0,
          );
          resolver.resolve(
            request: const DamageRequest(
              targetEnemyId: 'm1',
              baseDamage: 100.0,
              element: ElementType.thermal,
              critChance: 0.0,
              applyElementStatus: false,
            ),
            targetCurrentHp: 500.0,
            targetStatuses: EnemyStatusContainer(),
            elapsedTimeSeconds: 1.5,
          );

          final metrics = engine.effectivenessMetrics;
          if (!config.isEnabled) {
            expect(metrics.adaptationCount, equals(0));
            expect(metrics.resistedHits, equals(0));
            expect(metrics.weaknessHits, equals(0));
          } else {
            expect(metrics.adaptationCount, greaterThanOrEqualTo(1));
            expect(metrics.resistedHits, equals(1));
            expect(metrics.weaknessHits, equals(1));
            expect(metrics.damageMitigated, greaterThan(0.0));
            expect(metrics.weaknessBonusDamage, greaterThan(0.0));
          }
          expect(engine.debugSummary(), contains('Adaptations='));
        }
      },
    );
  });
}
