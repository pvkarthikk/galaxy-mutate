import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/combat/status_effect.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/engine/vfx/beam_vfx_component.dart';
import 'package:galaxy_mutate/engine/vfx/hazard_zone_component.dart';
import 'package:galaxy_mutate/engine/vfx/pooled_projectile_component.dart';
import 'package:galaxy_mutate/engine/vfx/weapon_art_renderer.dart';

void main() {
  group('Procedural Canvas Art Smoke Tests', () {
    test('WeaponArtRenderer renders all 10 weapons in idle, recoil/flash, and jammed states', () {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);

      for (final weaponId in WeaponId.values) {
        canvas.save();
        canvas.translate(50, 50);
        WeaponArtRenderer.drawTurretWeapon(
          canvas,
          weaponId: weaponId,
          accentColor: const Color(0xFF38BDF8),
          radius: 16.0,
          timeSeconds: 1.25,
        );
        WeaponArtRenderer.drawTurretWeapon(
          canvas,
          weaponId: weaponId,
          accentColor: const Color(0xFFFF7B54),
          radius: 16.0,
          timeSeconds: 2.5,
          recoilOffset: 3.5,
          muzzleFlash: 0.9,
        );
        WeaponArtRenderer.drawTurretWeapon(
          canvas,
          weaponId: weaponId,
          accentColor: const Color(0xFFA78BFA),
          radius: 16.0,
          timeSeconds: 3.1,
          isJammed: true,
        );
        canvas.restore();
      }

      final picture = recorder.endRecording();
      expect(picture, isNotNull);
      picture.dispose();
    });

    testWithGame<AegisHiveGame>(
      'renders all 5 enemy archetypes, mutations, turrets, projectiles, beams, and hazards cleanly',
      () => AegisHiveGame(
        autoStartWaves: false,
        randomSeed: 7,
        initialLoadout: const <int, ({WeaponId weaponId, int level})>{
          0: (weaponId: WeaponId.aeroShotgun, level: 2),
          1: (weaponId: WeaponId.hyperRailgun, level: 2),
          2: (weaponId: WeaponId.flamewheel, level: 2),
          3: (weaponId: WeaponId.gravityVortex, level: 2),
        },
      ),
      (game) async {
        await game.ready();
        game.activateAllEligibleFusions();

        // Apply mutations across enemies and arena.
        game.hiveEngine.applyDamageMutation(DamageMutationId.carapaceArmor);
        game.hiveEngine.applyDamageMutation(DamageMutationId.ablativeFrost);
        game.hiveScanNotifier.value = game.hiveEngine.scanState;

        // Spawn all 5 enemy archetypes with diverse behavioral mutations & tags.
        final swarmer = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 90,
          y: 120,
          behavioralMutation: BehavioralMutationId.voidBlinkers,
        );
        final flanker = game.spawnEnemy(
          archetype: EnemyArchetype.flanker,
          x: 160,
          y: 180,
          behavioralMutation: BehavioralMutationId.empDisruptors,
        );
        final bruiser = game.spawnEnemy(
          archetype: EnemyArchetype.bruiser,
          x: 240,
          y: 220,
          behavioralMutation: BehavioralMutationId.cloakedStalkers,
        );
        final miniBoss = game.spawnEnemy(
          archetype: EnemyArchetype.miniBoss,
          x: 320,
          y: 260,
          behavioralMutation: BehavioralMutationId.acidSpitters,
        );
        final stageBoss = game.spawnEnemy(
          archetype: EnemyArchetype.stageBoss,
          x: 225,
          y: 340,
        );
        await game.ready();

        // Focus target & apply all 5 elemental status tags + damage flash.
        game.toggleForceFocus(stageBoss.enemyId);
        swarmer.applyHit(
          DamageRequest(
            targetEnemyId: swarmer.enemyId,
            baseDamage: 1.0,
            element: ElementType.thermal,
            appliedStatusTag: StatusTag.burning,
            statusDurationSeconds: 3.0,
          ),
        );
        flanker.statuses.apply(
          const ActiveStatusEffect(
            tag: StatusTag.shocked,
            remainingSeconds: 3.0,
          ),
        );
        bruiser.statuses.apply(
          const ActiveStatusEffect(
            tag: StatusTag.pulled,
            remainingSeconds: 3.0,
          ),
        );
        miniBoss.statuses.apply(
          const ActiveStatusEffect(
            tag: StatusTag.marked,
            remainingSeconds: 3.0,
          ),
        );
        stageBoss.statuses.apply(
          const ActiveStatusEffect(
            tag: StatusTag.fractured,
            remainingSeconds: 3.0,
          ),
        );

        // Add all 3 hazard zone kinds & jagged/smooth beams + projectiles.
        game.world.add(
          HazardZoneComponent(
            kind: HazardZoneKind.shrapnelMine,
            center: Vector2(110, 440),
            element: ElementType.kinetic,
            sourceWeaponId: WeaponId.aeroShotgun,
            radius: 36,
            damage: 10,
            durationSeconds: 2.0,
          ),
        );
        game.world.add(
          HazardZoneComponent(
            kind: HazardZoneKind.napalmZone,
            center: Vector2(225, 440),
            element: ElementType.thermal,
            sourceWeaponId: WeaponId.flamewheel,
            radius: 42,
            damage: 10,
            durationSeconds: 2.0,
          ),
        );
        game.world.add(
          HazardZoneComponent(
            kind: HazardZoneKind.gravityWell,
            center: Vector2(340, 440),
            element: ElementType.swarmControl,
            sourceWeaponId: WeaponId.gravityVortex,
            radius: 46,
            damage: 10,
            durationSeconds: 2.0,
          ),
        );
        game.world.add(
          BeamPolylineVfxComponent(
            points: <Vector2>[Vector2(100, 650), Vector2(225, 340)],
            color: const Color(0xFF38BDF8),
            strokeWidth: 3.0,
            durationSeconds: 0.4,
            jagged: true,
          ),
        );
        for (final kind in ProjectileKind.values) {
          final proj = game.projectilePool.acquire()
            ..configure(
              pool: game.projectilePool,
              kind: kind,
              element: ElementType.thermal,
              sourceWeaponId: WeaponId.flamewheel,
              statusTag: StatusTag.burning,
              startPosition: Vector2(225, 550),
              velocity: Vector2(0, -180),
              speed: 180,
              damage: 10,
              critChance: 0.0,
              critMultiplier: 1.5,
              statusDuration: 2.0,
              statusPotency: 5.0,
              hitRadius: 11.0,
            );
          game.world.add(proj);
        }

        for (var i = 0; i < 6; i++) {
          game.update(0.016);
        }
        await game.ready();

        // Cycle remaining weapons onto slots and swap remaining damage mutations
        // so all 10 weapon chassis and all 5 damage mutations render live.
        game.equipTurret(0, WeaponId.skyBarrage, level: 3);
        game.equipTurret(1, WeaponId.teslaCoil, level: 3);
        game.equipTurret(2, WeaponId.stormSpire, level: 3);
        game.equipTurret(3, WeaponId.prismLaser, level: 3);
        game.hiveEngine.applyDamageMutation(DamageMutationId.groundedShell);
        game.hiveEngine.applyDamageMutation(DamageMutationId.refractiveAura);
        game.hiveEngine.applyDamageMutation(DamageMutationId.phaseMass);

        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        game.render(canvas);

        game.equipTurret(0, WeaponId.focusBeam, level: 4);
        game.equipTurret(1, WeaponId.hivePod, level: 4);
        game.triggerOverdrivePulse();
        game.update(0.016);
        game.render(canvas);

        final picture = recorder.endRecording();
        expect(picture, isNotNull);
        picture.dispose();
      },
    );
  });
}
