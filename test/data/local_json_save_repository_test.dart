import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/local_json_save_repository.dart';
import 'package:galaxy_mutate/domain/hive/hive_config.dart';
import 'package:galaxy_mutate/domain/progression/meta_upgrades.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('LocalJsonSaveRepository', () {
    late Directory tempDir;
    late LocalJsonSaveRepository repository;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('aegis_save_test_');
      repository = LocalJsonSaveRepository(
        directoryProvider: () async => tempDir,
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('returns clean initial profile when no save file exists', () async {
      final profile = await repository.loadProfile();
      expect(profile.schemaVersion, equals(PlayerProfile.currentSchemaVersion));
      expect(profile.scrap, equals(0));
      expect(profile.highestStageUnlocked, equals(1));
      expect(profile.unlockedWeapons, hasLength(5));
      expect(profile.discoveredFusions, isEmpty);
    });

    test('performs atomic JSON round-trip with Codex, Chips, Upgrades & HiveConfig', () async {
      final discoveredPair1 = WeaponPairKey(
        WeaponId.aeroShotgun,
        WeaponId.flamewheel,
      );
      final discoveredPair2 = WeaponPairKey(
        WeaponId.teslaCoil,
        WeaponId.gravityVortex,
      );

      final customHive = HiveConfig.custom(
        triggerIntervalWaves: 4,
        resistancePercent: 0.50,
        weaknessBonusPercent: 0.45,
        maxDamageMutations: 2,
        behavioralMutationEnabled: true,
      );

      final saved = PlayerProfile.initial()
          .copyWith(
            scrap: 500,
            blueprints: 5,
            highestStageUnlocked: 4,
            clearedStages: const <int>{1, 2, 3},
            selectedStage: 3,
            totalRunsPlayed: 7,
            totalVictories: 3,
          )
          .purchaseUpgrade(PermanentUpgradeId.domeMaxHp)
          .purchaseUpgrade(PermanentUpgradeId.shieldRegen)
          .unlockChip(ChipId.turretStart)
          .unlockChip(ChipId.reactionAmplifier)
          .unlockWeapon(WeaponId.hyperRailgun)
          .updateHiveConfig(customHive)
          .mergeDiscoveredFusions(<WeaponPairKey>[
            discoveredPair1,
            discoveredPair2,
          ]);

      await repository.saveProfile(saved);

      final saveFile = await repository.resolveSaveFile();
      final tmpFile = File('${saveFile.path}.tmp');
      expect(await saveFile.exists(), isTrue);
      expect(await tmpFile.exists(), isFalse);

      final reloaded = await repository.loadProfile();
      expect(reloaded.scrap, equals(saved.scrap));
      expect(reloaded.blueprints, equals(saved.blueprints));
      expect(reloaded.highestStageUnlocked, equals(4));
      expect(reloaded.clearedStages, equals(<int>{1, 2, 3}));
      expect(reloaded.selectedStage, equals(3));
      expect(reloaded.upgradeLevel(PermanentUpgradeId.domeMaxHp), equals(1));
      expect(reloaded.upgradeLevel(PermanentUpgradeId.shieldRegen), equals(1));
      expect(
        reloaded.equippedChips,
        containsAll(<ChipId>[ChipId.turretStart, ChipId.reactionAmplifier]),
      );
      expect(reloaded.unlockedWeapons, contains(WeaponId.hyperRailgun));
      expect(
        reloaded.discoveredFusions,
        containsAll(<WeaponPairKey>[discoveredPair1, discoveredPair2]),
      );
      expect(reloaded.hiveConfig.preset, equals(HiveDifficultyPreset.custom));
      expect(reloaded.hiveConfig.triggerIntervalWaves, equals(4));
      expect(reloaded.hiveConfig.resistancePercent, closeTo(0.50, 1e-6));
      expect(reloaded.totalRunsPlayed, equals(7));
      expect(reloaded.totalVictories, equals(3));
    });

    test(
      'recovers safely from truncated, garbage, or bad-schema JSON',
      () async {
        final file = await repository.resolveSaveFile();
        await file.parent.create(recursive: true);

        // 1. Corrupt non-JSON text.
        await file.writeAsString('{broken json ===', flush: true);
        final fromGarbage = await repository.loadProfile();
        expect(fromGarbage.scrap, equals(0));
        expect(fromGarbage.unlockedWeapons, hasLength(5));
        expect(await File('${file.path}.corrupt').exists(), isTrue);

        // 2. Non-object JSON root.
        await file.writeAsString('[1, 2, 3]', flush: true);
        final fromArray = await repository.loadProfile();
        expect(fromArray.highestStageUnlocked, equals(1));

        // 3. Invalid schemaVersion.
        await file.writeAsString(
          '{"schemaVersion": -1, "scrap": 999}',
          flush: true,
        );
        final fromBadSchema = await repository.loadProfile();
        expect(fromBadSchema.scrap, equals(0));
      },
    );

    test(
      'resetProfile replaces disk save with clean initial profile',
      () async {
        final dirty = PlayerProfile.initial().copyWith(
          scrap: 500,
          blueprints: 9,
        );
        await repository.saveProfile(dirty);
        expect((await repository.loadProfile()).scrap, equals(500));

        await repository.resetProfile();
        final clean = await repository.loadProfile();
        expect(clean.scrap, equals(0));
        expect(clean.blueprints, equals(0));
        expect(clean.discoveredFusions, isEmpty);
      },
    );
  });
}
