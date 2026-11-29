import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/local_json_save_repository.dart';
import 'package:galaxy_mutate/data/noop_save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/hive/hive_config.dart';
import 'package:galaxy_mutate/domain/progression/meta_upgrades.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/progression/run_outcome.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('God Mode Ephemeral Session Isolation', () {
    late Directory tempDir;
    late LocalJsonSaveRepository diskRepo;
    late File saveFile;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('aegis_god_mode_test_');
      diskRepo = LocalJsonSaveRepository(
        directoryProvider: () async => tempDir,
      );
      saveFile = await diskRepo.resolveSaveFile();
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('entering God Mode, mutating all progression state, and exiting restores disk file byte-for-byte', () async {
      final seedPair = WeaponPairKey(WeaponId.aeroShotgun, WeaponId.flamewheel);
      final realProfile = PlayerProfile.initial()
          .copyWith(scrap: 120, blueprints: 1, selectedStage: 1)
          .mergeDiscoveredFusions(<WeaponPairKey>[seedPair]);
      await diskRepo.saveProfile(realProfile);
      final beforeBytes = await saveFile.readAsBytes();

      final session = SessionController(diskRepository: diskRepo);
      await session.initialize();
      expect(session.isGodMode, isFalse);
      expect(session.activeRepository.persistsToDisk, isTrue);
      expect(session.profile.scrap, equals(120));

      await session.enterGodMode();
      expect(session.isGodMode, isTrue);
      expect(session.activeRepository.persistsToDisk, isFalse);
      expect(session.profile.unlockedWeapons, hasLength(10));
      expect(session.profile.unlockedChips, hasLength(ChipId.values.length));
      expect(session.profile.highestStageUnlocked, equals(15));
      expect(session.currentRunModifiers.infiniteRerolls, isTrue);

      // Mutate everything heavily inside God Mode.
      await session.selectStage(15);
      await session.updateHiveConfig(const HiveConfig.ruthless());
      await session.recordComboDiscovery(
        WeaponPairKey(WeaponId.teslaCoil, WeaponId.gravityVortex),
      );
      await session.recordRunOutcome(
        ProgressionEconomy.buildRunOutcome(
          stageNumber: 15,
          isVictory: true,
          waveReached: 15,
          enemiesDefeated: 250,
          runScrapEarned: 900,
          runBlueprintsEarned: 5,
          runDiscoveredFusions: <WeaponPairKey>{
            seedPair,
            WeaponPairKey(WeaponId.hyperRailgun, WeaponId.prismLaser),
          },
        ),
      );

      expect(session.profile.discoveredFusions, hasLength(3));
      expect(session.profile.clearedStages, contains(15));

      // Verify ZERO disk changes while inside God Mode.
      expect(await saveFile.readAsBytes(), equals(beforeBytes));

      // Exit God Mode and verify complete restoration & byte-for-byte intact file.
      await session.exitGodMode();
      expect(session.isGodMode, isFalse);
      expect(session.activeRepository.persistsToDisk, isTrue);
      expect(session.profile.scrap, equals(120));
      expect(session.profile.blueprints, equals(1));
      expect(session.profile.highestStageUnlocked, equals(1));
      expect(session.profile.unlockedWeapons, hasLength(5));
      expect(
        session.profile.discoveredFusions,
        equals(<WeaponPairKey>{seedPair}),
      );
      expect(
        session.profile.hiveConfig.preset,
        equals(HiveDifficultyPreset.standard),
      );
      expect(await saveFile.readAsBytes(), equals(beforeBytes));
    });

    test('simulated app restart while still in God Mode boots cleanly with zero sandbox leakage', () async {
      final baseline = PlayerProfile.initial().copyWith(scrap: 45);
      await diskRepo.saveProfile(baseline);
      final beforeBytes = await saveFile.readAsBytes();

      final activeSession = SessionController(diskRepository: diskRepo);
      await activeSession.initialize();
      await activeSession.enterGodMode();
      await activeSession.selectStage(10);
      await activeSession.recordComboDiscovery(
        WeaponPairKey(WeaponId.focusBeam, WeaponId.hivePod),
      );
      await activeSession.updateHiveConfig(const HiveConfig.off());

      // Simulate abrupt app close/relaunch without calling exitGodMode().
      final restartedSession = SessionController(diskRepository: diskRepo);
      await restartedSession.initialize();

      expect(restartedSession.isGodMode, isFalse);
      expect(restartedSession.activeRepository.persistsToDisk, isTrue);
      expect(restartedSession.profile.scrap, equals(45));
      expect(restartedSession.profile.selectedStage, equals(1));
      expect(restartedSession.profile.discoveredFusions, isEmpty);
      expect(
        restartedSession.profile.hiveConfig.preset,
        equals(HiveDifficultyPreset.standard),
      );
      expect(await saveFile.readAsBytes(), equals(beforeBytes));
    });

    test(
      'NoOpSaveRepository isolates memory clones and intercepts writes',
      () async {
        final real = PlayerProfile.initial().copyWith(scrap: 10);
        final noop = NoOpSaveRepository.fromProfile(real);
        expect(noop.persistsToDisk, isFalse);
        expect(noop.interceptedWriteCount, equals(0));

        final loaded = await noop.loadProfile();
        expect(loaded.unlockedWeapons, hasLength(10));
        expect(loaded.scrap, equals(999999));

        await noop.saveProfile(loaded.copyWith(scrap: 12345));
        expect(noop.interceptedWriteCount, equals(1));
        expect(real.scrap, equals(10));

        final throwingNoop = NoOpSaveRepository.fromProfile(
          real,
          throwOnWrite: true,
        );
        expect(
          () => throwingNoop.saveProfile(real),
          throwsA(isA<UnsupportedError>()),
        );
      },
    );
  });
}
