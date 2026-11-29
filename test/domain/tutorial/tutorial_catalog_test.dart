import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/local_json_save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/combat/enemy_archetype.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/tutorial/tutorial_catalog.dart';

void main() {
  group('Commander Academy & Field Guide Catalog', () {
    test('defines all 3 training stages with waves, coach tips, and 5 enemy guide profiles', () {
      final lessons = TutorialCatalog.all;
      expect(lessons, hasLength(3));
      expect(
        lessons.map((l) => l.id).toSet(),
        equals(TutorialLessonId.values.toSet()),
      );
      expect(lessons.map((l) => l.code).toSet(), hasLength(3));

      for (final spec in lessons) {
        expect(spec.waves, hasLength(3));
        expect(spec.starterLoadout, isNotEmpty);
        expect(spec.coachTips, hasLength(3));
        expect(spec.completionScrapReward, equals(30));
        for (final tip in spec.coachTips) {
          expect(tip.badge, isNotEmpty);
          expect(tip.title, isNotEmpty);
          expect(tip.body, isNotEmpty);
          expect(tip.actionHint, isNotEmpty);
        }
      }

      final t3 = TutorialCatalog.specFor(TutorialLessonId.enemiesAndMutations);
      expect(
        t3.preAppliedDamageMutation,
        equals(DamageMutationId.carapaceArmor),
      );

      final enemyEntries = TutorialCatalog.enemyGuideEntries;
      expect(enemyEntries, hasLength(EnemyArchetype.values.length));
      expect(
        enemyEntries.map((e) => e.archetype).toSet(),
        equals(EnemyArchetype.values.toSet()),
      );
    });

    test('SessionController records tutorial completion once per lesson, persists to disk, and isolates God Mode', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'aegis_tutorial_test_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final repo = LocalJsonSaveRepository(
        directoryProvider: () async => tempDir,
      );

      final session = SessionController(diskRepository: repo);
      await session.initialize();
      expect(session.profile.shouldHighlightTutorial, isTrue);

      // First completion awards +30 Scrap; replay does not duplicate bonus.
      await session.markTutorialCompleted(
        TutorialLessonId.weaponsAndTargeting,
        bonusScrap: 30,
      );
      expect(session.profile.scrap, equals(30));
      expect(
        session.profile.completedTutorials,
        equals(<TutorialLessonId>{TutorialLessonId.weaponsAndTargeting}),
      );

      await session.markTutorialCompleted(
        TutorialLessonId.weaponsAndTargeting,
        bonusScrap: 30,
      );
      expect(session.profile.scrap, equals(30));

      // God Mode completion must not leak to production profile.
      await session.enterGodMode();
      await session.markTutorialCompleted(
        TutorialLessonId.reactionsAndFusions,
        bonusScrap: 30,
      );
      await session.dismissTutorialBanner();
      await session.exitGodMode();
      expect(session.profile.completedTutorials, hasLength(1));
      expect(session.profile.shouldHighlightTutorial, isTrue);

      // Completing remaining lessons marks shouldHighlightTutorial == false & persists.
      await session.markTutorialCompleted(
        TutorialLessonId.reactionsAndFusions,
        bonusScrap: 30,
      );
      await session.markTutorialCompleted(
        TutorialLessonId.enemiesAndMutations,
        bonusScrap: 30,
      );
      expect(session.profile.scrap, equals(90));
      expect(session.profile.shouldHighlightTutorial, isFalse);

      final reloaded = SessionController(diskRepository: repo);
      await reloaded.initialize();
      expect(reloaded.profile.scrap, equals(90));
      expect(reloaded.profile.completedTutorials, hasLength(3));
      expect(reloaded.profile.shouldHighlightTutorial, isFalse);

      final returningSave = PlayerProfile.fromJson(<String, Object?>{
        'schemaVersion': PlayerProfile.currentSchemaVersion,
        'totalRunsPlayed': 4,
      });
      expect(returningSave.shouldHighlightTutorial, isFalse);
    });
  });
}
