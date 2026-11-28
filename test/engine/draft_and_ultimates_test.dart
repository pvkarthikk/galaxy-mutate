import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';

void main() {
  group('Card Draft, Ultimates & Pause/Speed (Flame)', () {
    testWithGame<AegisHiveGame>(
      'auto-opens 3-card draft on level-up, pauses loop, rerolls, and resumes',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 12),
      (game) async {
        game.hiveEngine.applyDamageMutation(DamageMutationId.carapaceArmor);
        final boss = game.spawnEnemy(
          archetype: EnemyArchetype.miniBoss,
          x: 225,
          y: 300,
        );
        await game.ready();

        // Killing mini-boss (40 XP) crosses Lv.1 threshold (25 XP) & +1 reroll.
        boss.takeDamage(boss.maxHp);
        await game.ready();

        expect(game.activeDraftOffer.value, isNotNull);
        expect(game.activeDraftOffer.value, hasLength(3));
        expect(game.activeDraftOffer.value!.first.isCounterSlot, isTrue);
        expect(game.isSimulationPaused, isTrue);
        expect(game.runState.rerollsRemaining, equals(3));

        // While draft modal is open, update() must not advance combat time.
        final pausedElapsed = game.combatElapsedSeconds;
        game.update(1.0);
        expect(game.combatElapsedSeconds, equals(pausedElapsed));

        expect(game.rerollDraftOffer(), isTrue);
        expect(game.runState.rerollsRemaining, equals(2));

        game.selectDraftCard(0);
        await game.ready();

        expect(game.activeDraftOffer.value, isNull);
        expect(game.isSimulationPaused, isFalse);
        game.update(0.5);
        expect(game.combatElapsedSeconds, greaterThan(pausedElapsed));
      },
    );

    testWithGame<AegisHiveGame>(
      '1x/2x speed and both Ultimates operate cleanly in Flame',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 9),
      (game) async {
        game.equipTurret(1, WeaponId.aeroShotgun, level: 2);
        final stalker = game.spawnEnemy(
          archetype: EnemyArchetype.flanker,
          x: 225,
          y: 300,
          hpMultiplier: 10.0,
          behavioralMutation: BehavioralMutationId.cloakedStalkers,
        );
        await game.ready();

        expect(stalker.isCloaked, isTrue);
        expect(game.fireRateMultiplier, equals(1.0));

        expect(game.triggerOverdrivePulse(), isTrue);
        expect(game.fireRateMultiplier, equals(2.0));

        expect(game.triggerOrbitalSweep(), isTrue);
        expect(stalker.isCloaked, isFalse);
        expect(stalker.currentHp, lessThan(stalker.maxHp));

        game.toggleGameSpeed();
        expect(game.runState.gameSpeedMultiplier, equals(2.0));
        final before = game.combatElapsedSeconds;
        game.update(0.5);
        expect(game.combatElapsedSeconds - before, closeTo(1.0, 1e-6));
      },
    );
  });
}
