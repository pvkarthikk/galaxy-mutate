import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../data/session_controller.dart';
import '../domain/hive/hive_config.dart';
import '../domain/weapons/weapon_id.dart';
import '../engine/aegis_hive_game.dart';
import 'combat_hud_overlay.dart';
import 'combo_codex_screen.dart';

/// Top-level Flutter application hosting the Aegis Hive [GameWidget].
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

  AegisHiveGame _buildGameForSession(SessionController session) {
    final profile = session.profile;
    return AegisHiveGame(
      stageNumber: profile.selectedStage,
      hiveConfig: profile.hiveConfig,
      runModifiers: session.currentRunModifiers,
      initialDiscoveredFusions: profile.discoveredFusions,
      isGodModeSession: session.isGodMode,
      initialLoadout: session.isGodMode
          ? const <int, ({WeaponId weaponId, int level})>{
              1: (weaponId: WeaponId.aeroShotgun, level: 2),
              2: (weaponId: WeaponId.flamewheel, level: 2),
            }
          : const <int, ({WeaponId weaponId, int level})>{},
      onRunFinished: session.recordRunOutcome,
      onComboDiscovered: (event) => session.recordComboDiscovery(event.pairKey),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aegis Hive',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: Builder(
        builder: (navContext) {
          final session = sessionController;
          if (session == null) {
            return Scaffold(
              backgroundColor: AegisHiveGame.spaceBackgroundColor,
              body: GameWidget<AegisHiveGame>.controlled(
                gameFactory: gameFactory ?? _defaultShowcaseGame,
                overlayBuilderMap:
                    <String, Widget Function(BuildContext, AegisHiveGame)>{
                      'hud': (context, game) => CombatHudOverlay(game: game),
                    },
                initialActiveOverlays: const <String>['hud'],
              ),
            );
          }

          return AnimatedBuilder(
            animation: session,
            builder: (context, _) {
              return Scaffold(
                backgroundColor: AegisHiveGame.spaceBackgroundColor,
                body: GameWidget<AegisHiveGame>.controlled(
                  key: ValueKey<String>(
                    '${session.isGodMode}_${session.profile.selectedStage}',
                  ),
                  gameFactory:
                      gameFactory ?? () => _buildGameForSession(session),
                  overlayBuilderMap:
                      <String, Widget Function(BuildContext, AegisHiveGame)>{
                        'hud': (context, game) => CombatHudOverlay(
                          game: game,
                          onOpenCodex: () {
                            Navigator.of(navContext).push<void>(
                              MaterialPageRoute<void>(
                                builder: (_) => ComboCodexScreen(
                                  discoveredFusions:
                                      session.profile.discoveredFusions,
                                  isGodMode: session.isGodMode,
                                ),
                              ),
                            );
                          },
                          onToggleGodMode: session.toggleGodMode,
                        ),
                      },
                  initialActiveOverlays: const <String>['hud'],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
