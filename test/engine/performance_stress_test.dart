import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/arena_constants.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/engine/debug/performance_monitor.dart';

void main() {
  group('Performance & Pooling Stress Tests', () {
    testWithGame<AegisHiveGame>(
      'sustains 60 active enemies + 4 Lv.5 fused turrets with bounded pools and fast ticks',
      () => AegisHiveGame(
        autoStartWaves: false,
        autoOpenDraftOnLevelUp: false,
        randomSeed: 42,
        enablePerformanceMonitor: true,
        isGodModeSession: true,
        initialLoadout: const <int, ({WeaponId weaponId, int level})>{
          0: (weaponId: WeaponId.aeroShotgun, level: 5),
          1: (weaponId: WeaponId.flamewheel, level: 5),
          2: (weaponId: WeaponId.teslaCoil, level: 5),
          3: (weaponId: WeaponId.prismLaser, level: 5),
        },
      ),
      (game) async {
        await game.ready();
        game.toggleGodShield();

        const enemyCount = 60;
        const archetypes = EnemyArchetype.values;
        for (var i = 0; i < enemyCount; i++) {
          final fracX = (i % 10) / 9.0;
          final x =
              ArenaConstants.spawnMinX +
              fracX * (ArenaConstants.spawnMaxX - ArenaConstants.spawnMinX);
          final y = 40.0 + (i ~/ 10) * 48.0;
          game.spawnEnemy(
            archetype: archetypes[i % (archetypes.length - 1)],
            x: x,
            y: y,
            hpMultiplier: 120.0,
          );
        }
        await game.ready();

        final stopwatch = Stopwatch()..start();
        const ticks = 240;
        for (var i = 0; i < ticks; i++) {
          game.update(0.05);
          expect(
            game.projectilePool.activeCount,
            lessThanOrEqualTo(game.maxActiveProjectiles),
          );
        }
        stopwatch.stop();
        await game.ready();

        final avgTickMs = stopwatch.elapsedMilliseconds / ticks;
        for (final enemy in game.activeEnemies) {
          expect(enemy.currentHp.isFinite, isTrue);
          expect(enemy.position.x.isFinite, isTrue);
          expect(enemy.position.y.isFinite, isTrue);
        }

        final snap = game.performanceMonitor.latest;
        expect(game.projectilePool.totalAcquires, greaterThan(0));
        expect(game.projectilePool.hitRate, greaterThan(0.50));
        expect(game.particlePool.hitRate, greaterThan(0.50));
        expect(game.payloadDispatcher.totalActivations, greaterThan(0));
        expect(snap.fps, greaterThan(0.0));
        expect(snap.hitsPerSecond, greaterThan(0.0));
        expect(snap.synergiesPerSecond, greaterThan(0.0));
        expect(avgTickMs, lessThan(25.0));

        // ignore: avoid_print
        print(
          '[STRESS] avgTick=${avgTickMs.toStringAsFixed(2)}ms '
          'remEnemies=${game.activeEnemies.length} '
          'projHitRate=${(game.projectilePool.hitRate * 100).toStringAsFixed(1)}% '
          'fxHitRate=${(game.particlePool.hitRate * 100).toStringAsFixed(1)}% '
          'peakProj=${game.projectilePool.peakActiveCount} '
          'activations=${game.payloadDispatcher.totalActivations}',
        );
      },
    );

    testWithGame<AegisHiveGame>(
      'enforces configurable maxActiveEnemies wave spawn cap',
      () => AegisHiveGame(
        autoStartWaves: true,
        maxActiveEnemies: 6,
        isGodModeSession: true,
        randomSeed: 7,
      ),
      (game) async {
        await game.ready();
        game.toggleGodShield();

        for (var i = 0; i < 200; i++) {
          game.update(0.05);
          expect(game.activeEnemies.length, lessThanOrEqualTo(6));
        }
      },
    );

    test(
      'PerformanceMonitor disabled mode performs zero-allocation no-ops',
      () {
        final monitor = PerformanceMonitor(enabled: false);
        expect(monitor.isEnabled, isFalse);
        expect(monitor.notifier, isNull);

        monitor.recordHit();
        monitor.recordSynergyActivation(5);
        monitor.sampleFrame(
          dt: 0.5,
          activeEnemies: 10,
          activeProjectiles: 20,
          activeParticles: 30,
          activeCallouts: 5,
          projectilePoolHitRate: 0.9,
          particlePoolHitRate: 0.85,
          recentChains: const <String>['AS->FW'],
          mutationSummary: 'none',
        );
        monitor.reset();
        monitor.dispose();

        expect(identical(monitor.latest, PerformanceSnapshot.empty), isTrue);
      },
    );
  });
}
