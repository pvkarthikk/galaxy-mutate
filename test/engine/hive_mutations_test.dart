import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';

void main() {
  group('Behavioral Hive Mutations (Flame)', () {
    testWithGame<AegisHiveGame>(
      'Void Blinkers blink forward past the top 40% zone',
      () => AegisHiveGame(autoStartWaves: false),
      (game) async {
        final blinker = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 225,
          y: 30,
          hpMultiplier: 30.0,
          behavioralMutation: BehavioralMutationId.voidBlinkers,
        );
        await game.ready();

        for (var i = 0; i < 16; i++) {
          game.update(0.05);
        }

        expect(blinker.position.y, greaterThanOrEqualTo(332.0));
      },
    );

    testWithGame<AegisHiveGame>(
      'EMP Disruptors jam the highest-level turret for 4s',
      () => AegisHiveGame(autoStartWaves: false),
      (game) async {
        final lowTurret = game.equipTurret(0, WeaponId.aeroShotgun, level: 1);
        final highTurret = game.equipTurret(1, WeaponId.teslaCoil, level: 4);
        game.spawnEnemy(
          archetype: EnemyArchetype.bruiser,
          x: 225,
          y: 160,
          hpMultiplier: 30.0,
          behavioralMutation: BehavioralMutationId.empDisruptors,
        );
        await game.ready();

        for (var i = 0; i < 20; i++) {
          game.update(0.05);
        }

        expect(highTurret.isJammed, isTrue);
        expect(lowTurret.isJammed, isFalse);

        for (var i = 0; i < 82; i++) {
          game.update(0.05);
        }
        expect(highTurret.isJammed, isFalse);
      },
    );

    testWithGame<AegisHiveGame>(
      'Cloaked Stalkers stay untargetable until revealed by Prism Laser',
      () => AegisHiveGame(autoStartWaves: false),
      (game) async {
        game.equipTurret(1, WeaponId.prismLaser, level: 2);
        final stalker = game.spawnEnemy(
          archetype: EnemyArchetype.flanker,
          x: 225,
          y: 300,
          hpMultiplier: 20.0,
          behavioralMutation: BehavioralMutationId.cloakedStalkers,
        );
        await game.ready();

        expect(stalker.isCloaked, isTrue);
        expect(game.selectCurrentTarget(), isNull);

        game.update(0.05);
        await game.ready();

        expect(stalker.isCloaked, isFalse);
        expect(game.selectCurrentTarget()?.enemyId, equals(stalker.enemyId));
      },
    );

    testWithGame<AegisHiveGame>(
      'Acid Spitters halt outside close range and suppress shield regen',
      () => AegisHiveGame(autoStartWaves: false),
      (game) async {
        // Damage dome shield slightly so regen eligibility can be tested.
        game.applyDirectDomeDamage(20.0);
        final spitter = game.spawnEnemy(
          archetype: EnemyArchetype.bruiser,
          x: 225,
          y: 500,
          hpMultiplier: 30.0,
          behavioralMutation: BehavioralMutationId.acidSpitters,
        );
        await game.ready();

        for (var i = 0; i < 24; i++) {
          game.update(0.05);
        }

        expect(spitter.position.y, closeTo(505.0, 1.0));
        expect(game.runState.shieldRegenSuppressedSeconds, greaterThan(0));
        expect(game.runState.domeShield, lessThan(30.0));
      },
    );
  });
}
