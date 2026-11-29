import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_matrix.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_catalog.dart';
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

    testWithGame<AegisHiveGame>(
      'realizes all 10 donated MiniPayloadTypes live in Flame without recursion loops',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 19),
      (game) async {
        await game.ready();

        final primary = game.spawnEnemy(
          archetype: EnemyArchetype.stageBoss,
          x: 225,
          y: 340,
          hpMultiplier: 120.0,
        );
        game.spawnEnemy(
          archetype: EnemyArchetype.bruiser,
          x: 260,
          y: 340,
          hpMultiplier: 120.0,
        );
        game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 190,
          y: 340,
          hpMultiplier: 120.0,
        );
        await game.ready();

        final realizedPayloads = <MiniPayloadType>{};
        for (final payloadWeapon in WeaponId.values) {
          final triggerWeapon = payloadWeapon == WeaponId.aeroShotgun
              ? WeaponId.flamewheel
              : WeaponId.aeroShotgun;
          final triggerDef = WeaponCatalog.definitionFor(triggerWeapon);

          game.payloadDispatcher.clearFusions();
          expect(game.activateFusion(triggerWeapon, payloadWeapon), isTrue);

          final commandsBefore = game.payloadDispatcher.totalActivations;
          final hit = game.processEnemyHit(
            primary,
            DamageRequest(
              targetEnemyId: primary.enemyId,
              baseDamage: 40.0,
              element: triggerDef.element,
              sourceWeaponId: triggerWeapon,
              appliedStatusTag: triggerDef.statusTag,
              statusDurationSeconds: 2.0,
              recursionDepth: 0,
              targetX: primary.position.x,
              targetY: primary.position.y,
            ),
          );

          expect(hit.finalDamage.isFinite, isTrue);
          expect(
            game.payloadDispatcher.totalActivations,
            greaterThan(commandsBefore),
          );
          realizedPayloads.add(
            FusionCatalog.profileFor(payloadWeapon).payloadType,
          );
          // Step simulation to verify spawned HazardZones, Beams, and Projectiles
          // update cleanly without recursive amplification or errors.
          for (var i = 0; i < 4; i++) {
            game.update(0.05);
          }
        }

        expect(realizedPayloads, hasLength(MiniPayloadType.values.length));
        expect(primary.currentHp, lessThan(primary.maxHp));
        expect(primary.currentHp.isFinite, isTrue);
      },
    );
  });
}
