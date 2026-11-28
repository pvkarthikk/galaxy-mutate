import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_catalog.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/engine/pooling/object_pool.dart';

void main() {
  group('10-Weapon Arsenal & Pooling (Flame)', () {
    for (final weaponId in WeaponId.values) {
      final definition = WeaponCatalog.definitionFor(weaponId);

      testWithGame<AegisHiveGame>(
        '${definition.displayName} mounts, fires, hits, and tags ${definition.statusTag.displayName}',
        () => AegisHiveGame(autoStartWaves: false, randomSeed: 42),
        (game) async {
          game.equipTurret(1, weaponId, level: 2);
          final enemy = game.spawnEnemy(
            archetype: EnemyArchetype.bruiser,
            x: 225,
            y: 360,
            hpMultiplier: 25.0,
          );
          // Add an escort enemy so multi-target split/chain weapons also fan out.
          game.spawnEnemy(
            archetype: EnemyArchetype.bruiser,
            x: 270,
            y: 360,
            hpMultiplier: 25.0,
          );
          await game.ready();

          expect(game.equippedTurrets[1]?.definition.id, equals(weaponId));

          for (var i = 0; i < 60; i++) {
            game.update(0.05);
          }
          await game.ready();

          expect(
            enemy.currentHp,
            lessThan(enemy.maxHp),
            reason: '${definition.displayName} should damage target enemy',
          );
          expect(
            enemy.statuses.hasTag(definition.statusTag),
            isTrue,
            reason:
                '${definition.displayName} should apply ${definition.statusTag}',
          );
        },
      );
    }

    test('ObjectPool acquires, releases, and bounds capacity cleanly', () {
      var created = 0;
      final pool = ObjectPool<int>(factory: () => ++created, maxCapacity: 2);

      final a = pool.acquire();
      final b = pool.acquire();
      final c = pool.acquire();
      expect(created, equals(3));

      pool.release(a);
      pool.release(b);
      pool.release(c);
      expect(pool.pooledCount, equals(2));

      final reused = pool.acquire();
      expect(reused, equals(b));
      expect(created, equals(3));
    });
  });
}
