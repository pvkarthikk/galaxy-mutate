import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/session_controller.dart';
import '../domain/combat/run_state.dart';
import '../domain/combat/wave_spec.dart';
import '../domain/progression/daily_challenge.dart';
import '../domain/progression/run_outcome.dart';
import '../domain/progression/stage_catalog.dart';
import '../domain/tutorial/tutorial_catalog.dart';
import '../domain/weapons/weapon_id.dart';
import '../engine/aegis_hive_game.dart';
import 'combat_hud_overlay.dart';
import 'combo_codex_screen.dart';
import 'field_guide_screen.dart';
import 'post_run_debrief_screen.dart';

/// Screen 4: Full-screen Combat Arena host handling lifecycle auto-pause,
/// Android back confirmation, and transition to Post-Run Debrief.
class CombatScreen extends StatefulWidget {
  /// Creates a [CombatScreen] bound to [sessionController].
  const CombatScreen({
    super.key,
    required this.sessionController,
    this.dailyChallenge,
    this.tutorialStage,
    this.gameFactory,
  });

  /// Active session controller managing save state or ephemeral God Mode.
  final SessionController sessionController;

  /// Optional Daily Seeded Challenge configuration overriding stage, seed,
  /// Hive rules, and starting loadout.
  final DailyChallengeSpec? dailyChallenge;

  /// Optional Commander Academy training lesson overriding waves & tips.
  final TutorialStageSpec? tutorialStage;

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
    final tutorial = widget.tutorialStage;
    final effectiveStage = tutorial != null
        ? 1
        : (challenge?.stageNumber ?? profile.selectedStage);

    _game =
        widget.gameFactory?.call() ??
        AegisHiveGame(
          stageNumber: effectiveStage,
          randomSeed: challenge?.seed ?? (tutorial != null ? 101 : null),
          hiveConfig:
              tutorial?.hiveConfig ??
              challenge?.hiveConfig ??
              profile.hiveConfig,
          swarmConfig: profile.swarmConfig,
          customWaves: tutorial?.waves,
          initialDamageMutation: tutorial?.preAppliedDamageMutation,
          tutorialLessonId: tutorial?.id,
          runModifiers: challenge != null
              ? challenge.applyTo(session.currentRunModifiers)
              : session.currentRunModifiers,
          initialDiscoveredFusions: profile.discoveredFusions,
          isGodModeSession: session.isGodMode,
          showFloatingCallouts: profile.showFloatingCallouts,
          reducedVfx: profile.reducedVfx,
          soundEnabled: profile.soundEnabled,
          hapticsEnabled: profile.hapticsEnabled,
          dailyChallengeDateKey: challenge?.dateKey,
          initialLoadout: tutorial != null
              ? tutorial.starterLoadout
              : (challenge != null
                    ? challenge.starterLoadout
                    : (session.isGodMode
                          ? const <int, ({WeaponId weaponId, int level})>{
                              1: (weaponId: WeaponId.aeroShotgun, level: 2),
                              2: (weaponId: WeaponId.flamewheel, level: 2),
                            }
                          : const <int, ({WeaponId weaponId, int level})>{})),
          onComboDiscovered: (event) =>
              unawaited(session.recordComboDiscovery(event.pairKey)),
        );

    _game.latestRunOutcome.addListener(_onOutcomeChanged);
    _widgetKey = ValueKey<String>(
      'combat_${session.isGodMode}_${tutorial?.code ?? challenge?.dateKey ?? 'campaign'}_${effectiveStage}_${_recreateCounter++}',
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
    final tutorial = widget.tutorialStage;
    if (tutorial != null && outcome.isVictory) {
      unawaited(
        widget.sessionController.markTutorialCompleted(
          tutorial.id,
          bonusScrap: tutorial.completionScrapReward,
        ),
      );
    }
    unawaited(widget.sessionController.recordRunOutcome(outcome));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _openDebrief(outcome);
    });
  }

  PageRoute<void> _instantRoute(WidgetBuilder builder) {
    return PageRouteBuilder<void>(
      pageBuilder: (context, _, _) => builder(context),
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
    );
  }

  void _openDebrief(RunOutcomeSummary outcome) {
    Navigator.of(context).pushReplacement<void, void>(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 120),
        reverseTransitionDuration: const Duration(milliseconds: 100),
        pageBuilder: (debriefContext, _, _) => PostRunDebriefScreen(
          sessionController: widget.sessionController,
          outcome: outcome,
          isGodMode: _game.isGodModeSession,
          onRetryStage: () {
            Navigator.of(debriefContext).pushReplacement<void, void>(
              _instantRoute(
                (_) => CombatScreen(
                  sessionController: widget.sessionController,
                  dailyChallenge: widget.dailyChallenge,
                  tutorialStage: widget.tutorialStage,
                  gameFactory: widget.gameFactory,
                ),
              ),
            );
          },
          onNextStage:
              widget.tutorialStage != null &&
                  outcome.isVictory &&
                  widget.tutorialStage!.lessonNumber <
                      TutorialCatalog.all.length
              ? () {
                  final nextLesson =
                      TutorialCatalog.all[widget.tutorialStage!.lessonNumber];
                  Navigator.of(debriefContext).pushReplacement<void, void>(
                    _instantRoute(
                      (_) => CombatScreen(
                        sessionController: widget.sessionController,
                        tutorialStage: nextLesson,
                        gameFactory: widget.gameFactory,
                      ),
                    ),
                  );
                }
              : (widget.tutorialStage == null &&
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
                          Navigator.of(debriefContext)
                              .pushReplacement<void, void>(
                                _instantRoute(
                                  (_) => CombatScreen(
                                    sessionController: widget.sessionController,
                                    gameFactory: widget.gameFactory,
                                  ),
                                ),
                              ),
                        );
                      }
                    : null),
          onReturnToHub: () => Navigator.of(debriefContext).pop(),
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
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
          tutorialStage: widget.tutorialStage,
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
          onOpenFieldGuide: () {
            if (_game.runState.status == RunStatus.active &&
                !_game.runState.isPaused) {
              _game.setPaused(true);
            }
            Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => FieldGuideScreen(
                  sessionController: widget.sessionController,
                  combatGameFactory: widget.gameFactory,
                ),
              ),
            );
          },
          onUpdateSwarmConfig: (SwarmWaveConfig next) {
            _game.updateLiveSwarmConfig(next);
            unawaited(widget.sessionController.updateSwarmConfig(next));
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
          onToggleSound: () {
            _game.toggleSound();
            unawaited(
              widget.sessionController.setSoundEnabled(
                _game.soundEnabledNotifier.value,
              ),
            );
          },
          onToggleHaptics: () {
            _game.toggleHaptics();
            unawaited(
              widget.sessionController.setHapticsEnabled(
                _game.hapticsEnabledNotifier.value,
              ),
            );
          },
          onExitToHub: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}
