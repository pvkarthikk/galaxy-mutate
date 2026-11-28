import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/hive/hive_config.dart';
import '../domain/weapons/weapon_id.dart';
import '../engine/aegis_hive_game.dart';
import 'combat_hud_overlay.dart';

/// Top-level Flutter application hosting the Aegis Hive [GameWidget].
class AegisHiveApp extends StatelessWidget {
  /// Creates [AegisHiveApp], optionally accepting a [gameFactory] for tests.
  const AegisHiveApp({super.key, this.gameFactory});

  /// Factory used to create the hosted [AegisHiveGame] instance.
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
    return MaterialApp(
      title: 'Aegis Hive',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(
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
