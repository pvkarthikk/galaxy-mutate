import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../data/session_controller.dart';
import '../domain/hive/hive_config.dart';
import '../domain/weapons/weapon_id.dart';
import '../engine/aegis_hive_game.dart';
import 'combat_hud_overlay.dart';
import 'command_hub_screen.dart';

/// Top-level Flutter application hosting either the complete 5-screen flow
/// (with [sessionController]) or direct combat showcase mode in unit tests.
class AegisHiveApp extends StatelessWidget {
  /// Creates [AegisHiveApp], optionally accepting [sessionController] and/or
  /// a [gameFactory] override for deterministic widget tests.
  const AegisHiveApp({super.key, this.sessionController, this.gameFactory});

  /// Coordinates persistent offline saves and ephemeral God Mode sessions.
  final SessionController? sessionController;

  /// Factory used to create the hosted [AegisHiveGame] instance in tests.
  final AegisHiveGame Function()? gameFactory;

  static AegisHiveGame _defaultShowcaseGame() {
    return AegisHiveGame(
      hiveConfig: const HiveConfig.standard(),
      initialLoadout: const <int, ({WeaponId weaponId, int level})>{
        1: (weaponId: WeaponId.aeroShotgun, level: 1),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = sessionController;
    return MaterialApp(
      title: 'Aegis Hive',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: session != null
          ? CommandHubScreen(
              sessionController: session,
              combatGameFactory: gameFactory,
            )
          : Scaffold(
              backgroundColor: AegisHiveGame.spaceBackgroundColor,
              body: GameWidget<AegisHiveGame>.controlled(
                gameFactory: gameFactory ?? _defaultShowcaseGame,
                overlayBuilderMap:
                    <String, Widget Function(BuildContext, AegisHiveGame)>{
                      'hud': (context, game) => CombatHudOverlay(game: game),
                    },
                initialActiveOverlays: const <String>['hud'],
              ),
            ),
    );
  }
}
