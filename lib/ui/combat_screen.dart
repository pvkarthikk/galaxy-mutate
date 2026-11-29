import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/session_controller.dart';
import '../domain/combat/run_state.dart';
import '../domain/progression/daily_challenge.dart';
import '../domain/progression/run_outcome.dart';
import '../domain/progression/stage_catalog.dart';
import '../domain/weapons/weapon_id.dart';
import '../engine/aegis_hive_game.dart';
import 'combat_hud_overlay.dart';
import 'combo_codex_screen.dart';
import 'post_run_debrief_screen.dart';

/// Screen 4: Full-screen Combat Arena host handling lifecycle auto-pause,
/// Android back confirmation, and transition to Post-Run Debrief.
class CombatScreen extends StatefulWidget {
  /// Creates a [CombatScreen] bound to [sessionController].
  const CombatScreen({
    super.key,
    required this.sessionController,
    this.dailyChallenge,
    this.gameFactory,
  });

  /// Active session controller managing save state or ephemeral God Mode.
  final SessionController sessionController;

  /// Optional Daily Seeded Challenge configuration overriding stage, seed,
  /// Hive rules, and starting loadout.
  final DailyChallengeSpec? dailyChallenge;

  /// Optional custom game factory used by deterministic widget tests.
  final AegisHiveGame Function()? gameFactory;

  @override
  State<CombatScreen> createState() => _CombatScreenState();
}

class _CombatScreenState extends State<CombatScreen>
    with WidgetsBindingObserver {
  late AegisHiveGame _game;
  late ValueKey<String> _widgetKey;
  bool _navigatedToDebrief = false;
  int _recreateCounter = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _createAndBindGame();
  }

  void _createAndBindGame() {
    _navigatedToDebrief = false;
    final session = widget.sessionController;
    final profile = session.profile;
    final challenge = widget.dailyChallenge;
    final effectiveStage = challenge?.stageNumber ?? profile.selectedStage;

    _game =
        widget.gameFactory?.call() ??
        AegisHiveGame(
          stageNumber: effectiveStage,
          randomSeed: challenge?.seed,
          hiveConfig: challenge?.hiveConfig ?? profile.hiveConfig,
          runModifiers: challenge != null
              ? challenge.applyTo(session.currentRunModifiers)
              : session.currentRunModifiers,
          initialDiscoveredFusions: profile.discoveredFusions,
          isGodModeSession: session.isGodMode,
          showFloatingCallouts: profile.showFloatingCallouts,
          reducedVfx: profile.reducedVfx,
          dailyChallengeDateKey: challenge?.dateKey,
          initialLoadout: challenge != null
              ? challenge.starterLoadout
              : (session.isGodMode
                    ? const <int, ({WeaponId weaponId, int level})>{
                        1: (weaponId: WeaponId.aeroShotgun, level: 2),
                        2: (weaponId: WeaponId.flamewheel, level: 2),
                      }
                    : const <int, ({WeaponId weaponId, int level})>{}),
          onComboDiscovered: (event) =>
              unawaited(session.recordComboDiscovery(event.pairKey)),
        );

    _game.latestRunOutcome.addListener(_onOutcomeChanged);
    _widgetKey = ValueKey<String>(
      'combat_${session.isGodMode}_${challenge?.dateKey ?? 'campaign'}_${effectiveStage}_${_recreateCounter++}',
    );
  }

  void _unbindGame() {
    _game.latestRunOutcome.removeListener(_onOutcomeChanged);
  }

  void _onOutcomeChanged() {
    final outcome = _game.latestRunOutcome.value;
    if (outcome == null || _navigatedToDebrief) {
      return;
    }
    _navigatedToDebrief = true;
    unawaited(widget.sessionController.recordRunOutcome(outcome));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _openDebrief(outcome);
    });
  }

  void _openDebrief(RunOutcomeSummary outcome) {
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(
        builder: (debriefContext) => PostRunDebriefScreen(
          sessionController: widget.sessionController,
          outcome: outcome,
          isGodMode: _game.isGodModeSession,
          onRetryStage: () {
            Navigator.of(debriefContext).pushReplacement<void, void>(
              MaterialPageRoute<void>(
                builder: (_) => CombatScreen(
                  sessionController: widget.sessionController,
                  dailyChallenge: widget.dailyChallenge,
                  gameFactory: widget.gameFactory,
                ),
              ),
            );
          },
          onNextStage:
              widget.dailyChallenge == null &&
                  outcome.isVictory &&
                  outcome.stageNumber < StageCatalog.totalStages
              ? () async {
                  await widget.sessionController.selectStage(
                    outcome.stageNumber + 1,
                  );
                  if (!debriefContext.mounted) {
                    return;
                  }
                  unawaited(
                    Navigator.of(debriefContext).pushReplacement<void, void>(
                      MaterialPageRoute<void>(
                        builder: (_) => CombatScreen(
                          sessionController: widget.sessionController,
                          gameFactory: widget.gameFactory,
                        ),
                      ),
                    ),
                  );
                }
              : null,
          onReturnToHub: () => Navigator.of(debriefContext).pop(),
        ),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      if (_game.runState.status == RunStatus.active &&
          !_game.runState.isPaused) {
        _game.setPaused(true);
      }
    }
  }

  Future<void> _toggleGodModeInsideCombat() async {
    await widget.sessionController.toggleGodMode();
    if (!mounted) {
      return;
    }
    _unbindGame();
    setState(_createAndBindGame);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _unbindGame();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          return;
        }
        if (_game.runState.status == RunStatus.active &&
            !_game.runState.isPaused) {
          _game.setPaused(true);
          return;
        }
        Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: AegisHiveGame.spaceBackgroundColor,
        body: CombatArenaScaffold(
          game: _game,
          gameWidgetKey: _widgetKey,
          onOpenCodex: () {
            if (_game.runState.status == RunStatus.active &&
                !_game.runState.isPaused) {
              _game.setPaused(true);
            }
            Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => ComboCodexScreen(
                  discoveredFusions:
                      widget.sessionController.profile.discoveredFusions,
                  isGodMode: widget.sessionController.isGodMode,
                ),
              ),
            );
          },
          onToggleGodMode: _toggleGodModeInsideCombat,
          onToggleFloatingCallouts: () {
            _game.toggleFloatingCallouts();
            unawaited(
              widget.sessionController.setShowFloatingCallouts(
                _game.floatingCalloutsEnabled.value,
              ),
            );
          },
          onToggleReducedVfx: () {
            _game.toggleReducedVfx();
            unawaited(
              widget.sessionController.setReducedVfx(
                _game.reducedVfxEnabled.value,
              ),
            );
          },
          onExitToHub: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}
