import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/progression/combo_codex.dart';
import 'package:galaxy_mutate/domain/progression/meta_upgrades.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/progression/run_outcome.dart';
import 'package:galaxy_mutate/domain/progression/stage_catalog.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_matrix.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';

void main() {
  group('StageCatalog & 0-2 Run Scrap Economy', () {
    test(
      'defines 15 stages with strictly increasing HP/damage/scrap scaling',
      () {
        expect(StageCatalog.all, hasLength(15));
        for (var i = 0; i < StageCatalog.all.length; i++) {
          final stage = StageCatalog.all[i];
          expect(stage.stageNumber, equals(i + 1));
          expect(
            stage.sectorTag,
            equals('S-${(i + 1).toString().padLeft(2, '0')}'),
          );
          if (i > 0) {
            final prev = StageCatalog.all[i - 1];
            expect(stage.hpMultiplier, greaterThan(prev.hpMultiplier));
            expect(stage.damageMultiplier, greaterThan(prev.damageMultiplier));
            expect(stage.scrapMultiplier, greaterThan(prev.scrapMultiplier));
          }
        }
      },
    );

    test('1-2 failed partial runs afford meaningful permanent upgrades or Chips', () {
      final run1Scrap = ProgressionEconomy.estimateScrapThroughWave(
        stageNumber: 1,
        waveReached: 5,
      );
      expect(run1Scrap, greaterThanOrEqualTo(60));

      var profile = PlayerProfile.initial();
      final defeatRun1 = ProgressionEconomy.buildRunOutcome(
        stageNumber: 1,
        isVictory: false,
        waveReached: 5,
        enemiesDefeated: 33,
        runScrapEarned: run1Scrap,
        runBlueprintsEarned: 1,
        runDiscoveredFusions: <WeaponPairKey>{
          WeaponPairKey(WeaponId.aeroShotgun, WeaponId.flamewheel),
        },
      );

      // 100% of dropped Scrap & Blueprints kept on defeat; clear bonus stays 0.
      expect(defeatRun1.totalScrapAwarded, equals(run1Scrap));
      expect(defeatRun1.totalBlueprintsAwarded, equals(1));
      expect(defeatRun1.clearBonusScrap, equals(0));

      profile = profile.applyRunOutcome(defeatRun1);
      expect(profile.highestStageUnlocked, equals(1));
      expect(profile.discoveredFusions, hasLength(1));

      // Run 1 alone affords at least 1 permanent upgrade immediately.
      expect(profile.canAffordUpgrade(PermanentUpgradeId.domeMaxHp), isTrue);

      // Run 2 partial run reaches Wave 5 again -> unlocks a Chip or multi-upgrades.
      profile = profile.applyRunOutcome(defeatRun1);
      expect(profile.canAffordChip(ChipId.turretStart), isTrue);
      profile = profile.unlockChip(ChipId.turretStart);
      expect(profile.unlockedChips, contains(ChipId.turretStart));
      expect(profile.equippedChips, contains(ChipId.turretStart));
      expect(profile.canAffordUpgrade(PermanentUpgradeId.domeMaxHp), isTrue);
    });

    test('victory unlocks next stage and credits clear bonuses', () {
      var profile = PlayerProfile.initial();
      final winRun = ProgressionEconomy.buildRunOutcome(
        stageNumber: 1,
        isVictory: true,
        waveReached: 15,
        enemiesDefeated: 180,
        runScrapEarned: 240,
        runBlueprintsEarned: 4,
        runDiscoveredFusions: const <WeaponPairKey>{},
      );

      profile = profile.applyRunOutcome(winRun);
      expect(profile.highestStageUnlocked, equals(2));
      expect(profile.clearedStages, contains(1));
      expect(
        profile.scrap,
        equals(240 + StageCatalog.stageFor(1).clearBonusScrap),
      );
      expect(
        profile.blueprints,
        equals(4 + StageCatalog.stageFor(1).clearBonusBlueprints),
      );
    });

    test('enforces upgrade max caps, max 3 equipped Chips, and Blueprint unlocks', () {
      var profile = PlayerProfile.initial().copyWith(
        scrap: 10000,
        blueprints: 4,
      );

      final rerollSpec = MetaProgressionCatalog.upgradeSpec(
        PermanentUpgradeId.startingRerolls,
      );
      for (var i = 0; i < rerollSpec.maxLevel + 2; i++) {
        profile = profile.purchaseUpgrade(PermanentUpgradeId.startingRerolls);
      }
      expect(
        profile.upgradeLevel(PermanentUpgradeId.startingRerolls),
        equals(rerollSpec.maxLevel),
      );
      expect(
        profile.canAffordUpgrade(PermanentUpgradeId.startingRerolls),
        isFalse,
      );

      profile = profile
          .unlockChip(ChipId.turretStart)
          .unlockChip(ChipId.bossKillHeal)
          .unlockChip(ChipId.reactionAmplifier)
          .unlockChip(ChipId.scrapMagnet);
      expect(profile.unlockedChips, hasLength(4));
      expect(
        profile.equippedChips,
        hasLength(MetaProgressionCatalog.maxEquippedChips),
      );

      // Cannot equip a 4th without unequipping one first.
      profile = profile.toggleEquipChip(ChipId.scrapMagnet);
      expect(profile.equippedChips, isNot(contains(ChipId.scrapMagnet)));
      profile = profile
          .toggleEquipChip(ChipId.turretStart)
          .toggleEquipChip(ChipId.scrapMagnet);
      expect(profile.equippedChips, contains(ChipId.scrapMagnet));
      expect(profile.equippedChips, hasLength(3));

      // Weapon Blueprint unlock (5 starters -> unlock Hyper-Railgun for 2 BP).
      expect(profile.unlockedWeapons, hasLength(5));
      expect(profile.canUnlockWeapon(WeaponId.hyperRailgun), isTrue);
      profile = profile.unlockWeapon(WeaponId.hyperRailgun);
      expect(profile.unlockedWeapons, contains(WeaponId.hyperRailgun));
      expect(profile.blueprints, equals(2));

      final modifiers = RunModifiers.fromProfile(profile);
      expect(modifiers.startingRerolls, equals(2 + rerollSpec.maxLevel));
      expect(modifiers.hasBossKillHealChip, isTrue);
      expect(modifiers.reactionDamageMultiplier, equals(1.15));
      expect(modifiers.scrapEarnedMultiplier, equals(1.25));
    });

    test(
      'ComboCodexView generates symmetric 10x10 grid covering all 45 pairs',
      () {
        final pair = WeaponPairKey(WeaponId.aeroShotgun, WeaponId.flamewheel);
        final view = ComboCodexView(discoveredPairs: <WeaponPairKey>{pair});
        expect(view.discoveredCount, equals(1));
        final grid = view.buildGrid();
        expect(grid, hasLength(10));
        for (final row in grid) {
          expect(row, hasLength(10));
        }

        final forwardCell = view.cellAt(
          WeaponId.aeroShotgun.index,
          WeaponId.flamewheel.index,
        );
        final reverseCell = view.cellAt(
          WeaponId.flamewheel.index,
          WeaponId.aeroShotgun.index,
        );
        final diagonalCell = view.cellAt(
          WeaponId.aeroShotgun.index,
          WeaponId.aeroShotgun.index,
        );

        expect(forwardCell.isDiscovered, isTrue);
        expect(reverseCell.isDiscovered, isTrue);
        expect(diagonalCell.isDiagonal, isTrue);
        expect(
          forwardCell.directionalSpec!.name,
          equals(
            FusionCatalog.directionalFor(
              WeaponId.aeroShotgun,
              WeaponId.flamewheel,
            ).name,
          ),
        );
        expect(
          reverseCell.directionalSpec!.name,
          equals(
            FusionCatalog.directionalFor(
              WeaponId.flamewheel,
              WeaponId.aeroShotgun,
            ).name,
          ),
        );
      },
    );
  });
}
