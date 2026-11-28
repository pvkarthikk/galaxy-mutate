import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/arena_constants.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/run_state.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';

void main() {
  group('Combat Arena (Flame)', () {
    testWithGame<AegisHiveGame>(
      'spawns enemy and moves smoothly downward toward dome',
      () => AegisHiveGame(autoStartWaves: false),
      (game) async {
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 225,
          y: 120,
          hpMultiplier: 100.0,
        );
        await game.ready();

        final startY = enemy.position.y;
        game.update(0.5);

        expect(enemy.position.y, greaterThan(startY));
        expect(
          enemy.position.y - startY,
          closeTo(enemy.stats.moveSpeed * 0.5, 1e-4),
        );
      },
    );

    testWithGame<AegisHiveGame>(
      'Guardian auto-fires, damages, and defeats incoming enemy',
      () => AegisHiveGame(autoStartWaves: false),
      (game) async {
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: ArenaConstants.guardianX,
          y: 520,
        );
        await game.ready();

        for (var i = 0; i < 60 && !enemy.isDead; i++) {
          game.update(0.05);
        }
        await game.ready();

        expect(enemy.isDead, isTrue);
        expect(game.activeEnemies, isEmpty);
        expect(game.runState.enemiesDefeated, equals(1));
        expect(game.runState.scrapEarned, equals(enemy.stats.scrapReward));
      },
    );

    testWithGame<AegisHiveGame>(
      'enemy reaching dome depletes shield and triggers defeat at 0 HP',
      () => AegisHiveGame(autoStartWaves: false),
      (game) async {
        // Place tanky stage boss just above the dome apex so it impacts quickly.
        game.spawnEnemy(
          archetype: EnemyArchetype.stageBoss,
          x: ArenaConstants.centerX,
          y: ArenaConstants.domeTopY - 30,
          hpMultiplier: 100.0,
        );
        await game.ready();

        for (var i = 0; i < 40 && game.activeEnemies.isNotEmpty; i++) {
          game.update(0.05);
        }
        await game.ready();

        // 60 domeDamage hits 50 shield -> 0 shield, 90 HP.
        expect(game.runState.domeShield, equals(0));
        expect(game.runState.domeHp, equals(90));
        expect(game.runState.status, equals(RunStatus.active));

        // Two more stage bosses (120 damage) bring 90 HP to 0 -> defeat.
        for (var k = 0; k < 2; k++) {
          game.spawnEnemy(
            archetype: EnemyArchetype.stageBoss,
            x: ArenaConstants.centerX,
            y: ArenaConstants.domeTopY - 30,
            hpMultiplier: 100.0,
          );
          await game.ready();
          for (var i = 0; i < 40 && game.activeEnemies.isNotEmpty; i++) {
            game.update(0.05);
          }
          await game.ready();
        }

        expect(game.runState.domeHp, equals(0));
        expect(game.runState.status, equals(RunStatus.defeat));
      },
    );

    testWithGame<AegisHiveGame>(
      'Force Focus overrides nearest enemy until focused enemy dies',
      () => AegisHiveGame(autoStartWaves: false),
      (game) async {
        final farEnemy = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 160,
          y: 120,
        );
        final nearEnemy = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 280,
          y: 520,
        );
        await game.ready();

        expect(game.selectCurrentTarget()?.enemyId, equals(nearEnemy.enemyId));

        game.toggleForceFocus(farEnemy.enemyId);
        expect(game.runState.forcedTargetEnemyId, equals(farEnemy.enemyId));
        expect(game.selectCurrentTarget()?.enemyId, equals(farEnemy.enemyId));

        farEnemy.takeDamage(farEnemy.maxHp);
        await game.ready();

        expect(game.runState.forcedTargetEnemyId, isNull);
        expect(game.selectCurrentTarget()?.enemyId, equals(nearEnemy.enemyId));
      },
    );

    testWithGame<AegisHiveGame>(
      '15-wave StageDirector automatically spawns Wave 1 enemies',
      () => AegisHiveGame(randomSeed: 42),
      (game) async {
        await game.ready();
        expect(game.activeEnemies, isEmpty);

        game.update(0.35);
        await game.ready();

        expect(game.activeEnemies, isNotEmpty);
        expect(game.runState.currentWave, equals(1));
      },
    );
  });
}
