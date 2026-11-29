import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/combat/wave_spec.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';
import 'package:galaxy_mutate/ui/field_guide_screen.dart';
import 'package:galaxy_mutate/ui/hive_config_screen.dart';
import 'package:material_ui/material_ui.dart';

class _MemorySaveRepo implements SaveRepository {
  _MemorySaveRepo([PlayerProfile? initial])
    : _raw = initial == null ? null : jsonEncode(initial.toJson());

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
  group('Tutorial Academy, Field Guide & Swarm Control UI', () {
    testWidgets(
      'CommandHub surfaces Academy banner, updates Swarm density chips, and dismisses cleanly',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(450, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final session = SessionController(diskRepository: _MemorySaveRepo());
        await session.initialize();

        await tester.pumpWidget(AegisHiveApp(sessionController: session));
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('hub_tutorial_banner')), findsOneWidget);

        await tester.scrollUntilVisible(
          find.byKey(const Key('hub_field_guide_btn')),
          200.0,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const Key('hub_field_guide_btn')), findsOneWidget);

        await tester.scrollUntilVisible(
          find.byKey(const Key('hub_swarm_control_card')),
          200.0,
          scrollable: find.byType(Scrollable).first,
        );
        final chip200 = find.byKey(const Key('hub_swarm_chip_200'));
        await tester.scrollUntilVisible(
          chip200,
          200.0,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(chip200);
        await tester.pumpAndSettle();
        expect(chip200, findsOneWidget);

        await tester.tap(chip200);
        await tester.pumpAndSettle();
        expect(session.profile.swarmConfig.swarmDensityMultiplier, equals(2.0));

        final dismissBtn = find.byKey(const Key('hub_dismiss_tutorial_btn'));
        await tester.scrollUntilVisible(
          dismissBtn,
          -200.0,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(dismissBtn);
        await tester.pumpAndSettle();
        await tester.tap(dismissBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('hub_tutorial_banner')), findsNothing);
        expect(session.profile.tutorialDismissed, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FieldGuideScreen renders all 4 tabs (Training, Weapons, Fusions, Enemies) with zero overflows at 360x640 1.3x scale',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final session = SessionController(diskRepository: _MemorySaveRepo());
        await session.initialize();

        await tester.pumpWidget(
          MaterialApp(home: FieldGuideScreen(sessionController: session)),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('field_guide_screen')), findsOneWidget);
        expect(find.text('Weapons, Sockets & Wave Control'), findsOneWidget);

        final weaponsTab = find.byKey(const Key('guide_tab_weapons'));
        await tester.ensureVisible(weaponsTab);
        await tester.pumpAndSettle();
        await tester.tap(weaponsTab);
        await tester.pumpAndSettle();
        expect(find.textContaining('Aero-Shotgun'), findsWidgets);

        final fusionsTab = find.byKey(const Key('guide_tab_fusions'));
        await tester.ensureVisible(fusionsTab);
        await tester.pumpAndSettle();
        await tester.tap(fusionsTab);
        await tester.pumpAndSettle();
        expect(find.text('Shrapnel Blast'), findsOneWidget);

        final enemiesTab = find.byKey(const Key('guide_tab_enemies'));
        await tester.ensureVisible(enemiesTab);
        await tester.pumpAndSettle();
        await tester.tap(enemiesTab);
        await tester.pumpAndSettle();
        expect(find.text('Swarmer'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'launches T-1 training drill with TutorialCoachBanner and triggers next wave early via +W',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(450, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final session = SessionController(diskRepository: _MemorySaveRepo());
        await session.initialize();

        await tester.pumpWidget(AegisHiveApp(sessionController: session));
        await tester.pump();

        final startT1 = find.byKey(const Key('hub_start_tutorial_btn'));
        await tester.scrollUntilVisible(
          startT1,
          200.0,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(startT1);

        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }

        expect(find.byKey(const Key('combat_arena_viewport')), findsOneWidget);
        expect(find.byKey(const Key('tutorial_coach_banner')), findsOneWidget);
        expect(find.text('1/3'), findsOneWidget);

        await tester.tap(find.byKey(const Key('tutorial_btn_next_tip')));
        await tester.pump();
        expect(find.text('2/3'), findsOneWidget);

        await tester.tap(find.byKey(const Key('tutorial_btn_toggle_collapse')));
        await tester.pump();
        expect(find.text('SHOW TIPS'), findsOneWidget);

        // Summon Wave 2 early via top HUD +W button.
        expect(find.text('WAVE 1 / 3'), findsOneWidget);
        expect(find.byKey(const Key('hud_btn_next_wave')), findsOneWidget);
        await tester.tap(find.byKey(const Key('hud_btn_next_wave')));
        await tester.pump();
        expect(find.text('WAVE 2 / 3'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'HiveConfigScreen Swarm & Wave preset buttons update session swarmConfig',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(450, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final session = SessionController(diskRepository: _MemorySaveRepo());
        await session.initialize();

        await tester.pumpWidget(
          MaterialApp(home: HiveConfigScreen(sessionController: session)),
        );
        await tester.pump();

        final chaosBtn = find.byKey(const Key('swarm_preset_chaos'));
        await tester.scrollUntilVisible(
          chaosBtn,
          250.0,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(chaosBtn);
        await tester.pumpAndSettle();
        await tester.tap(chaosBtn);
        await tester.pumpAndSettle();

        expect(
          session.profile.swarmConfig,
          equals(const SwarmWaveConfig.chaos()),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
