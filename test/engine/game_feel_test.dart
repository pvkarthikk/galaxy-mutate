import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/combat/hit_event.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/engine/feedback/feedback_service.dart';
import 'package:galaxy_mutate/engine/vfx/beam_vfx_component.dart';
import 'package:galaxy_mutate/engine/vfx/floating_callout_component.dart';

class _RecordingFeedbackService implements GameFeedbackService {
  @override
  bool soundEnabled = true;

  @override
  bool hapticsEnabled = true;

  final List<GameSfxKind> sfxLog = <GameSfxKind>[];
  final List<GameHapticKind> hapticLog = <GameHapticKind>[];

  @override
  void playSfx(
    GameSfxKind kind, {
    double pitchScale = 1.0,
    double volume = 1.0,
  }) {
    if (soundEnabled) {
      sfxLog.add(kind);
    }
  }

  @override
  void playHaptic(GameHapticKind kind) {
    if (hapticsEnabled) {
      hapticLog.add(kind);
    }
  }

  @override
  void dispose() {}
}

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
      'hit-stop pauses world motion briefly while decaying shake/flash and respects reducedVfx',
      () => AegisHiveGame(autoStartWaves: false, randomSeed: 41),
      (game) async {
        await game.ready();
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.swarmer,
          x: 225.0,
          y: 200.0,
        );
        await game.ready();
        final startY = enemy.position.y;

        game.triggerHitStop(0.05, ignoreCooldown: true);
        game.triggerCameraShake(intensity: 5.0, durationSeconds: 0.12);
        game.triggerScreenFlash(
          const Color(0xFF38BDF8),
          intensity: 0.30,
          durationSeconds: 0.20,
        );
        expect(game.isInHitStop, isTrue);
        expect(game.world.screenFlash.isActive, isTrue);

        // First 0.03s tick stays frozen in hit-stop; enemy does not advance while shake vibrates.
        game.update(0.03);
        expect(enemy.position.y, equals(startY));
        expect(game.isInHitStop, isTrue);
        expect(game.camera.viewfinder.position.length, greaterThan(0.0));

        // Next 0.03s tick completes hit-stop and carries over the remaining 0.01s cleanly.
        game.update(0.03);
        expect(game.isInHitStop, isFalse);
        expect(enemy.position.y, greaterThan(startY));

        // Reduced VFX disables hit-stop and screen flash immediately.
        game.setReducedVfx(true);
        game.triggerHitStop(0.05, ignoreCooldown: true);
        game.triggerScreenFlash(const Color(0xFFFFD166));
        expect(game.isInHitStop, isFalse);
        expect(game.world.screenFlash.isActive, isFalse);
      },
    );

    testWithGame<AegisHiveGame>(
      'enemy applies directional squash-and-stretch on hit/knockback and spawns death burst + boss feedback',
      () {
        final recorder = _RecordingFeedbackService();
        return AegisHiveGame(
          autoStartWaves: false,
          autoOpenDraftOnLevelUp: false,
          randomSeed: 53,
          feedbackService: recorder,
        );
      },
      (game) async {
        await game.ready();
        final recorder = game.feedbackService as _RecordingFeedbackService;
        final boss = game.spawnEnemy(
          archetype: EnemyArchetype.miniBoss,
          x: 225.0,
          y: 260.0,
        );
        await game.ready();

        // Hit compresses vertically and widens horizontally.
        boss.applyRawDamage(20.0);
        expect(boss.currentScaleX, greaterThan(1.05));
        expect(boss.currentScaleY, lessThan(0.95));

        // Knockback elongates vertically.
        boss.applyKnockback(12.0);
        expect(boss.currentScaleX, lessThan(0.95));
        expect(boss.currentScaleY, greaterThan(1.05));

        // Decay returns smoothly to (1.0, 1.0).
        for (var i = 0; i < 10; i++) {
          game.update(0.02);
        }
        expect(boss.currentScaleX, closeTo(1.0, 1e-6));
        expect(boss.currentScaleY, closeTo(1.0, 1e-6));

        // Defeating the Mini-Boss spawns shockwave rings, particles, hit-stop, flash, and heavy SFX/haptic.
        boss.applyRawDamage(9999.0);
        await game.ready();
        expect(
          game.world.children.whereType<ShockwaveRingComponent>(),
          isNotEmpty,
        );
        expect(game.particlePool.activeCount, greaterThan(0));
        expect(game.isInHitStop, isTrue);
        expect(game.world.screenFlash.isActive, isTrue);
        expect(recorder.sfxLog, contains(GameSfxKind.bossKill));
        expect(recorder.hapticLog, contains(GameHapticKind.heavy));
      },
    );

    testWithGame<AegisHiveGame>(
      'emits weakness/resisted HitEvent semantics and distinct SFX triggers',
      () {
        final recorder = _RecordingFeedbackService();
        return AegisHiveGame(
          autoStartWaves: false,
          randomSeed: 67,
          feedbackService: recorder,
        );
      },
      (game) async {
        await game.ready();
        final recorder = game.feedbackService as _RecordingFeedbackService;
        // Carapace Armor resists Kinetic and is weak to Thermal.
        game.hiveEngine.applyDamageMutation(DamageMutationId.carapaceArmor);
        final enemy = game.spawnEnemy(
          archetype: EnemyArchetype.bruiser,
          x: 225.0,
          y: 260.0,
          hpMultiplier: 10.0,
        );
        await game.ready();

        final resistedHit = enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: 30.0,
            element: ElementType.kinetic,
            critChance: 0.0,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
        expect(resistedHit.isResistedHit, isTrue);
        expect(resistedHit.isWeaknessHit, isFalse);
        expect(recorder.sfxLog, contains(GameSfxKind.resistedHit));

        final weaknessHit = enemy.applyHit(
          DamageRequest(
            targetEnemyId: enemy.enemyId,
            baseDamage: 30.0,
            element: ElementType.thermal,
            critChance: 0.0,
            targetX: enemy.position.x,
            targetY: enemy.position.y,
          ),
        );
        expect(weaknessHit.isWeaknessHit, isTrue);
        expect(weaknessHit.isResistedHit, isFalse);
        expect(recorder.sfxLog, contains(GameSfxKind.weaknessHit));

        // Toggling sound/haptics off suppresses further triggers cleanly.
        recorder.sfxLog.clear();
        recorder.hapticLog.clear();
        game.setSoundEnabled(false);
        game.setHapticsEnabled(false);
        game.triggerOverdrivePulse();
        expect(recorder.sfxLog, isEmpty);
        expect(recorder.hapticLog, isEmpty);
      },
    );

    test('PlayerProfile preserves soundEnabled/hapticsEnabled with backwards-compatible defaults', () {
      final legacyJson = <String, Object?>{'schemaVersion': 3, 'scrap': 100};
      final migrated = PlayerProfile.fromJson(legacyJson);
      expect(migrated.soundEnabled, isTrue);
      expect(migrated.hapticsEnabled, isTrue);

      final muted = migrated.copyWith(
        soundEnabled: false,
        hapticsEnabled: false,
      );
      final roundTrip = PlayerProfile.fromJson(muted.toJson());
      expect(roundTrip.soundEnabled, isFalse);
      expect(roundTrip.hapticsEnabled, isFalse);
    });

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
