import 'package:material_ui/material_ui.dart';

import '../data/app_update_controller.dart';
import '../data/session_controller.dart';
import '../domain/hive/hive_config.dart';
import '../domain/weapons/weapon_id.dart';
import '../engine/aegis_hive_game.dart';
import 'combat_hud_overlay.dart';
import 'command_hub_screen.dart';

/// Top-level Flutter application hosting either the complete 5-screen flow
/// (with [sessionController]) or direct combat showcase mode in unit tests.
class AegisHiveApp extends StatelessWidget {
  /// Creates [AegisHiveApp], optionally accepting [sessionController],
  /// [updateController], and/or a [gameFactory] override for widget tests.
  const AegisHiveApp({
    super.key,
    this.sessionController,
    this.updateController,
    this.gameFactory,
  });

  /// Coordinates persistent offline saves and ephemeral God Mode sessions.
  final SessionController? sessionController;

  /// Optional controller managing GitHub Releases in-app APK self-updates.
  final AppUpdateController? updateController;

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
              updateController: updateController,
              combatGameFactory: gameFactory,
            )
          : _ShowcaseCombatScreen(
              gameFactory: gameFactory ?? _defaultShowcaseGame,
            ),
    );
  }
}

class _ShowcaseCombatScreen extends StatefulWidget {
  const _ShowcaseCombatScreen({required this.gameFactory});

  final AegisHiveGame Function() gameFactory;

  @override
  State<_ShowcaseCombatScreen> createState() => _ShowcaseCombatScreenState();
}

class _ShowcaseCombatScreenState extends State<_ShowcaseCombatScreen> {
  late final AegisHiveGame _game;

  @override
  void initState() {
    super.initState();
    _game = widget.gameFactory();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AegisHiveGame.spaceBackgroundColor,
      body: CombatArenaScaffold(game: _game),
    );
  }
}
