import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/local_json_save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/progression/meta_upgrades.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('Save System Reliability & Migration (P0)', () {
    late Directory tempDir;
    late LocalJsonSaveRepository repository;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('aegis_save_p0_test_');
      repository = LocalJsonSaveRepository(
        directoryProvider: () async => tempDir,
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'migrates schemaVersion 1 saves safely to currentSchemaVersion (v2)',
      () async {
        final file = await repository.resolveSaveFile();
        await file.parent.create(recursive: true);

        // Simulate a legacy v1 save where highestStageUnlocked lagged clearedStages
        // and totalVictories exceeded totalRunsPlayed.
        final legacyV1Json = <String, Object?>{
          'schemaVersion': 1,
          'scrap': 320,
          'blueprints': 2,
          'highestStageUnlocked': 1,
          'clearedStages': <int>[1, 2, 3],
          'selectedStage': 3,
          'upgradeLevels': <String, int>{'domeMaxHp': 2},
          'unlockedChips': <String>['turretStart'],
          'equippedChips': <String>['turretStart'],
          'unlockedWeapons': <String>['aeroShotgun', 'hyperRailgun'],
          'discoveredFusions': <String>['aeroShotgun__flamewheel'],
          'hiveConfig': <String, Object?>{'preset': 'mild'},
          'showFloatingCallouts': false,
          'totalRunsPlayed': 2,
          'totalVictories': 5,
        };
        await file.writeAsString(jsonEncode(legacyV1Json), flush: true);

        final migrated = await repository.loadProfile();
        expect(
          migrated.schemaVersion,
          equals(PlayerProfile.currentSchemaVersion),
        );
        expect(migrated.scrap, equals(320));
        expect(migrated.blueprints, equals(2));
        expect(migrated.highestStageUnlocked, equals(4));
        expect(migrated.clearedStages, equals(<int>{1, 2, 3}));
        expect(migrated.selectedStage, equals(3));
        expect(migrated.upgradeLevel(PermanentUpgradeId.domeMaxHp), equals(2));
        expect(migrated.unlockedWeapons, contains(WeaponId.hyperRailgun));
        expect(
          migrated.discoveredFusions,
          contains(WeaponPairKey(WeaponId.aeroShotgun, WeaponId.flamewheel)),
        );
        expect(migrated.showFloatingCallouts, isFalse);
        expect(migrated.totalRunsPlayed, equals(5));
        expect(migrated.totalVictories, equals(5));
      },
    );

    test('sanitizes wrong JSON field types without throwing TypeError', () {
      final badTyped = <String, Object?>{
        'schemaVersion': 2,
        'scrap': 'not_a_number',
        'blueprints': true,
        'highestStageUnlocked': 'NaN',
        'clearedStages': <Object?>['bad', 99, 2, -5],
        'selectedStage': 500,
        'upgradeLevels': <String, Object?>{
          'domeMaxHp': 'max',
          'shieldRegen': 99,
        },
        'unlockedChips': <Object?>[123, 'unknownChip', 'turretStart'],
        'equippedChips': <Object?>['turretStart', 'turretStart', 'unknown'],
        'unlockedWeapons': <Object?>[42, 'hyperRailgun'],
        'discoveredFusions': <Object?>[
          99,
          'badKey',
          'aeroShotgun__aeroShotgun',
        ],
        'hiveConfig': <String, Object?>{
          'preset': 'custom',
          'triggerIntervalWaves': 'nope',
          'resistancePercent': 'infinity',
          'weaknessBonusPercent': 9.9,
          'maxDamageMutations': 99,
          'behavioralMutationEnabled': 'yes',
        },
        'showFloatingCallouts': 'false',
        'totalRunsPlayed': -10,
        'totalVictories': 'many',
      };

      final parsed = PlayerProfile.fromJson(badTyped);
      expect(parsed.scrap, equals(0));
      expect(parsed.blueprints, equals(0));
      expect(parsed.clearedStages, equals(<int>{2}));
      expect(parsed.highestStageUnlocked, equals(1));
      expect(parsed.upgradeLevel(PermanentUpgradeId.domeMaxHp), equals(0));
      expect(
        parsed.upgradeLevel(PermanentUpgradeId.shieldRegen),
        equals(
          MetaProgressionCatalog.upgradeSpec(PermanentUpgradeId.shieldRegen)
              .maxLevel,
        ),
      );
      expect(parsed.equippedChips, equals(<ChipId>[ChipId.turretStart]));
      expect(parsed.unlockedWeapons, contains(WeaponId.hyperRailgun));
      expect(parsed.hiveConfig.triggerIntervalWaves, equals(3));
      expect(parsed.hiveConfig.maxDamageMutations, equals(2));
      expect(parsed.showFloatingCallouts, isTrue);
      expect(parsed.totalRunsPlayed, equals(0));
    });

    test(
      'recovers last-known-good .bak profile when primary save becomes corrupt',
      () async {
        final profileA = PlayerProfile.initial().copyWith(
          scrap: 150,
          blueprints: 1,
        );
        final profileB = PlayerProfile.initial().copyWith(
          scrap: 420,
          blueprints: 3,
        );

        await repository.saveProfile(profileA);
        // Saving B snapshots A into .bak before replacing primary with B.
        await repository.saveProfile(profileB);

        final file = await repository.resolveSaveFile();
        // Simulate truncated / corrupt primary save write on disk.
        await file.writeAsString('{"schemaVersion": 2, "scrap":', flush: true);

        final recovered = await repository.loadProfile();
        expect(recovered.scrap, equals(150));
        expect(recovered.blueprints, equals(1));
        expect(await File('${file.path}.corrupt').exists(), isTrue);

        // Verify primary file was also healed from .bak.
        final reloaded = await repository.loadProfile();
        expect(reloaded.scrap, equals(150));
      },
    );

    test(
      'quarantines unsupported future schemaVersion and falls back safely',
      () async {
        final file = await repository.resolveSaveFile();
        await file.parent.create(recursive: true);
        await file.writeAsString(
          '{"schemaVersion": 999, "scrap": 12345}',
          flush: true,
        );

        final recovered = await repository.loadProfile();
        expect(recovered.scrap, equals(0));
        expect(
          recovered.schemaVersion,
          equals(PlayerProfile.currentSchemaVersion),
        );
        expect(await File('${file.path}.corrupt').exists(), isTrue);
      },
    );

    test(
      'discards stray .tmp file without losing valid primary save',
      () async {
        final saved = PlayerProfile.initial().copyWith(scrap: 275);
        await repository.saveProfile(saved);

        final file = await repository.resolveSaveFile();
        final strayTmp = File('${file.path}.tmp');
        await strayTmp.writeAsString('{partial interrupted write', flush: true);

        final loaded = await repository.loadProfile();
        expect(loaded.scrap, equals(275));
        expect(await strayTmp.exists(), isFalse);
      },
    );

    test(
      'serializes concurrent save calls cleanly without tmp collisions',
      () async {
        await Future.wait(<Future<void>>[
          for (var i = 1; i <= 12; i++)
            repository.saveProfile(
              PlayerProfile.initial().copyWith(scrap: i * 10),
            ),
        ]);

        final finalProfile = await repository.loadProfile();
        expect(finalProfile.scrap, equals(120));
      },
    );

    test('handles unavailable storage gracefully in repository and SessionController', () async {
      final brokenRepo = LocalJsonSaveRepository(
        directoryProvider: () async =>
            throw const FileSystemException('Storage unavailable'),
      );

      final loaded = await brokenRepo.loadProfile();
      expect(loaded.scrap, equals(0));
      await expectLater(
        brokenRepo.saveProfile(loaded.copyWith(scrap: 50)),
        throwsA(isA<SaveStorageException>()),
      );

      final session = SessionController(diskRepository: brokenRepo);
      await session.initialize();
      expect(session.isInitialized, isTrue);

      await session.selectStage(1); // No-op change doesn't fail
      await session.setShowFloatingCallouts(false);
      expect(session.profile.showFloatingCallouts, isFalse);
      expect(session.lastStorageError, isA<SaveStorageException>());
    });

    test('serialized SessionController prevents God Mode async commit leakage onto disk', () async {
      final real = PlayerProfile.initial().copyWith(scrap: 90);
      await repository.saveProfile(real);
      final file = await repository.resolveSaveFile();
      final beforeBytes = await file.readAsBytes();

      final session = SessionController(diskRepository: repository);
      await session.initialize();

      await Future.wait(<Future<void>>[
        session.enterGodMode(),
        session.updateHiveConfig(
          real.hiveConfig.copyWith(resistancePercent: 0.70),
        ),
        session.selectStage(15),
        session.exitGodMode(),
      ]);

      expect(session.isGodMode, isFalse);
      expect(session.profile.scrap, equals(90));
      expect(session.profile.selectedStage, equals(1));
      expect(await file.readAsBytes(), equals(beforeBytes));
    });
  });
}
