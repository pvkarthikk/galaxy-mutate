import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';

void main() {
  group('2-Layer Synergy Engine (Flame)', () {
    testWithGame<AegisHiveGame>(
      'auto-links initial Lv.2+ turrets and triggers reactions + fusions live',
      () => AegisHiveGame(
        autoStartWaves: false,
        randomSeed: 7,
        initialLoadout: const <int, ({WeaponId weaponId, int level})>{
          1: (weaponId: WeaponId.aeroShotgun, level: 2),
          2: (weaponId: WeaponId.teslaCoil, level: 2),
        },
      ),
      (game) async {
        await game.ready();

        final pairKey = WeaponPairKey(WeaponId.aeroShotgun, WeaponId.teslaCoil);
        expect(game.activeFusions, contains(pairKey));
        expect(game.activeFusionSlotLinks, hasLength(1));
        expect(game.activeFusionSlotLinks.single.slotA, equals(1));
        expect(game.activeFusionSlotLinks.single.slotB, equals(2));

        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.stageBoss,
          x: 225,
          y: 350,
          hpMultiplier: 10.0,
        );
        game.spawnEnemy(
          archetype: EnemyArchetype.bruiser,
          x: 265,
          y: 350,
          hpMultiplier: 10.0,
        );
        await game.ready();

        for (var i = 0; i < 60; i++) {
          game.update(0.05);
        }
        await game.ready();

        expect(enemy.currentHp, lessThan(enemy.maxHp));
        expect(game.discoveredFusions, contains(pairKey));
      },
    );

    testWithGame<AegisHiveGame>(
      'activateAllEligibleFusions links Lv.2+ pairs and ignores Lv.1 turrets',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 11),
      (game) async {
        game.equipTurret(0, WeaponId.flamewheel, level: 1);
        game.equipTurret(3, WeaponId.prismLaser, level: 2);
        await game.ready();

        expect(game.activateAllEligibleFusions(), equals(0));
        expect(game.activeFusionSlotLinks, isEmpty);

        game.upgradeTurret(0);
        expect(game.activateAllEligibleFusions(), equals(1));
        expect(game.activeFusionSlotLinks, hasLength(1));
      },
    );
  });
}
