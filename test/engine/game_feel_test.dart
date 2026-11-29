import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/engine/vfx/floating_callout_component.dart';

void main() {
  group('Game Feel Polish (Flame)', () {
    testWithGame<AegisHiveGame>(
      'spawns pooled floating callouts on crits/reactions when enabled and skips when toggled off',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 11),
      (game) async {
        await game.ready();
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.bruiser,
          x: 225.0,
          y: 260.0,
          hpMultiplier: 10.0,
        );
        await game.ready();

        // Crit hit while floatingCalloutsEnabled == true spawns callout + sparks.
        enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: 40.0,
            element: ElementType.kinetic,
            sourceWeaponId: WeaponId.aeroShotgun,
            critChance: 1.0,
            critMultiplier: 1.8,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
        game.update(0.016);
        await game.ready();
        expect(
          game.world.children.whereType<FloatingCalloutComponent>(),
          isNotEmpty,
        );

        // Let callouts expire and verify pool reuse returns them cleanly.
        for (var i = 0; i < 45; i++) {
          game.update(0.02);
        }
        await game.ready();
        expect(
          game.world.children.whereType<FloatingCalloutComponent>(),
          isEmpty,
        );
        expect(game.floatingCalloutPool.pooledCount, greaterThan(0));

        // Disable floating callouts and verify zero new callouts spawn.
        game.setFloatingCalloutsEnabled(false);
        enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: 40.0,
            element: ElementType.thermal,
            sourceWeaponId: WeaponId.flamewheel,
            critChance: 1.0,
            critMultiplier: 1.8,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
        game.update(0.016);
        await game.ready();
        expect(
          game.world.children.whereType<FloatingCalloutComponent>(),
          isEmpty,
        );
      },
    );

    testWithGame<AegisHiveGame>(
      'camera shake offsets viewfinder on impact and resets to zero after decay',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 29),
      (game) async {
        await game.ready();
        expect(game.camera.viewfinder.position, equals(Vector2.zero()));

        game.triggerCameraShake(intensity: 6.0, durationSeconds: 0.16);
        game.update(0.03);
        expect(game.camera.viewfinder.position.length, greaterThan(0.0));

        for (var i = 0; i < 12; i++) {
          game.update(0.03);
        }
        expect(game.camera.viewfinder.position, equals(Vector2.zero()));
      },
    );

    testWithGame<AegisHiveGame>(
      'RunOutcomeSummary captures element damage breakdown and active mutations on run end',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 7),
      (game) async {
        await game.ready();
        final target = game.spawnEnemy(
          archetype: EnemyArchetype.miniBoss,
          x: 225.0,
          y: 220.0,
        );
        game.hiveEngine.applyDamageMutation(DamageMutationId.carapaceArmor);
        game.hiveEngine.setBehavioralMutation(
          BehavioralMutationId.voidBlinkers,
        );
        await game.ready();

        target.applyHit(
          DamageRequest(
            targetEnemyId: target.enemyId,
            baseDamage: 50.0,
            element: ElementType.thermal,
            sourceWeaponId: WeaponId.flamewheel,
            targetX: target.position.x,
            targetY: target.position.y,
          ),
        );
        game.applyDirectDomeDamage(500.0);

        final outcome = game.latestRunOutcome.value;
        expect(outcome, isNotNull);
        expect(outcome!.isVictory, isFalse);
        expect(outcome.totalDamageDealt, greaterThan(0.0));
        expect(outcome.damageShareFor(ElementType.thermal), closeTo(1.0, 1e-6));
        expect(
          outcome.triggeredDamageMutations,
          contains(DamageMutationId.carapaceArmor),
        );
        expect(
          outcome.triggeredBehavioralMutation,
          equals(BehavioralMutationId.voidBlinkers),
        );
      },
    );
  });
}
