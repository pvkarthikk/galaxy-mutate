import 'dart:convert';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/combat/element_type.dart';
import 'package:galaxy_mutate/domain/draft/draft_card.dart';
import 'package:galaxy_mutate/domain/hive/mutations.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/progression/run_outcome.dart';
import 'package:galaxy_mutate/domain/synergy/fusion_models.dart';
import 'package:galaxy_mutate/domain/weapons/weapon_id.dart';
import 'package:galaxy_mutate/engine/aegis_hive_game.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';
import 'package:galaxy_mutate/ui/card_draft_modal.dart';
import 'package:galaxy_mutate/ui/combat_hud_overlay.dart';
import 'package:galaxy_mutate/ui/post_run_debrief_screen.dart';
import 'package:galaxy_mutate/ui/widgets/element_badge.dart';
import 'package:material_ui/material_ui.dart';

class _InMemorySaveRepo implements SaveRepository {
  String? _raw;

  @override
  bool get persistsToDisk => true;

  @override
  Future<PlayerProfile> loadProfile() async {
    if (_raw == null) {
      return PlayerProfile.initial();
    }
    return PlayerProfile.fromJson(jsonDecode(_raw!) as Map<String, Object?>);
  }

  @override
  Future<void> saveProfile(PlayerProfile profile) async {
    _raw = jsonEncode(profile.toJson());
  }

  @override
  Future<void> resetProfile() async {
    _raw = null;
  }
}

void main() {
  group('Responsive UI, Accessibility & UX Verification', () {
    const scenarios =
        <({String name, Size size, FakeViewPadding padding, double textScale})>[
          (
            name: 'small phone 360x640',
            size: Size(360, 640),
            padding: FakeViewPadding.zero,
            textScale: 1.0,
          ),
          (
            name: 'standard portrait 450x800',
            size: Size(450, 800),
            padding: FakeViewPadding.zero,
            textScale: 1.0,
          ),
          (
            name: 'tall cutout display 412x915',
            size: Size(412, 915),
            padding: FakeViewPadding(top: 44.0, bottom: 34.0),
            textScale: 1.0,
          ),
          (
            name: 'tablet 768x1024',
            size: Size(768, 1024),
            padding: FakeViewPadding.zero,
            textScale: 1.0,
          ),
          (
            name: 'scaled text 1.3x at 390x844',
            size: Size(390, 844),
            padding: FakeViewPadding.zero,
            textScale: 1.3,
          ),
        ];

    for (final scenario in scenarios) {
      testWidgets(
        'renders CombatArenaScaffold and PostRunDebriefScreen cleanly on ${scenario.name}',
        (WidgetTester tester) async {
          tester.view.physicalSize = scenario.size;
          tester.view.devicePixelRatio = 1.0;
          tester.view.padding = scenario.padding;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPadding);

          final session = SessionController(
            diskRepository: _InMemorySaveRepo(),
          );
          await session.initialize();

          late AegisHiveGame game;
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scenario.textScale)),
                  child: Scaffold(
                    backgroundColor: AegisHiveGame.spaceBackgroundColor,
                    body: CombatArenaScaffold(
                      game: game = AegisHiveGame(
                        autoStartWaves: false,
                        initialLoadout:
                            const <int, ({WeaponId weaponId, int level})>{
                              0: (weaponId: WeaponId.aeroShotgun, level: 2),
                              1: (weaponId: WeaponId.flamewheel, level: 2),
                              2: (weaponId: WeaponId.teslaCoil, level: 2),
                              3: (weaponId: WeaponId.prismLaser, level: 2),
                            },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 24));
          game.hiveEngine.applyDamageMutation(DamageMutationId.carapaceArmor);
          game.hiveEngine.applyDamageMutation(DamageMutationId.ablativeFrost);
          game.hiveEngine.setBehavioralMutation(
            BehavioralMutationId.voidBlinkers,
          );
          game.hiveScanNotifier.value = game.hiveEngine.scanState;
          await tester.pump(const Duration(milliseconds: 24));

          expect(tester.takeException(), isNull);
          expect(
            find.byKey(const Key('combat_arena_viewport')),
            findsOneWidget,
          );

          const outcome = RunOutcomeSummary(
            stageNumber: 1,
            isVictory: true,
            waveReached: 15,
            enemiesDefeated: 148,
            runScrapEarned: 210,
            clearBonusScrap: 120,
            runBlueprintsEarned: 1,
            clearBonusBlueprints: 2,
            allRunDiscoveredFusions: <WeaponPairKey>{},
            newlyDiscoveredFusions: <WeaponPairKey>{},
            damageByElement: <ElementType, double>{
              ElementType.kinetic: 1400.0,
              ElementType.thermal: 1200.0,
              ElementType.electric: 900.0,
              ElementType.energy: 650.0,
              ElementType.swarmControl: 400.0,
            },
            totalDamageDealt: 4550.0,
            triggeredDamageMutations: <DamageMutationId>[
              DamageMutationId.carapaceArmor,
            ],
            triggeredBehavioralMutation: BehavioralMutationId.voidBlinkers,
            runDurationSeconds: 95.0,
            reactionTriggers: 18,
            fusionActivations: 12,
            damageMitigatedByMutations: 320.0,
            weaknessBonusDamage: 480.0,
          );

          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scenario.textScale)),
                  child: PostRunDebriefScreen(
                    sessionController: session,
                    outcome: outcome,
                    isGodMode: false,
                    onRetryStage: () {},
                    onReturnToHub: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('debrief_run_stats')), findsOneWidget);
          expect(find.text('1m 35s'), findsOneWidget);
          expect(find.byType(ElementBadge), findsNWidgets(5));
        },
      );
    }

    testWidgets(
      'displays distinct non-color ElementBadge icons and labels in CardDraftModal and Debrief',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(450, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final cards = <DraftCard>[
          for (var i = 0; i < 3; i++)
            DraftCard(
              id: 'card_$i',
              kind: DraftCardKind.newTurret,
              title: 'Option $i',
              subtitle: 'Adds elemental coverage.',
              element: ElementType.values[i],
              weaponId: WeaponId.values[i * 2],
              targetSlotIndex: i,
              nextLevel: 1,
            ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CardDraftModal(
                cards: cards,
                playerLevel: 2,
                rerollsRemaining: 1,
                onSelectCard: (_) {},
                onReroll: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(ElementBadge), findsNWidgets(3));
        for (var i = 0; i < 3; i++) {
          final el = ElementType.values[i];
          expect(find.byIcon(iconForElement(el)), findsOneWidget);
          expect(find.text(el.displayName.toUpperCase()), findsOneWidget);
        }
      },
    );

    testWidgets(
      'pause Reduced VFX toggle persists to SessionController and suppresses camera shake',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(450, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final session = SessionController(diskRepository: _InMemorySaveRepo());
        await session.initialize();

        late AegisHiveGame game;
        await tester.pumpWidget(
          AegisHiveApp(
            sessionController: session,
            gameFactory: () => game = AegisHiveGame(
              autoStartWaves: false,
              reducedVfx: session.profile.reducedVfx,
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('hub_deploy_btn')));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }

        await tester.tap(find.byTooltip('Pause'));
        await tester.pump();
        expect(find.byKey(const Key('pause_btn_reduced_vfx')), findsOneWidget);
        expect(find.text('REDUCED VFX: OFF'), findsOneWidget);

        await tester.tap(find.byKey(const Key('pause_btn_reduced_vfx')));
        await tester.pump();

        expect(find.text('REDUCED VFX: ON'), findsOneWidget);
        expect(game.reducedVfxEnabled.value, isTrue);
        expect(session.profile.reducedVfx, isTrue);

        // Unpause and verify triggerCameraShake leaves camera centered.
        await tester.tap(find.text('RESUME'));
        await tester.pump();
        game.triggerCameraShake(intensity: 8.0, durationSeconds: 0.30);
        game.update(0.05);
        expect(game.camera.viewfinder.position, equals(Vector2.zero()));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
