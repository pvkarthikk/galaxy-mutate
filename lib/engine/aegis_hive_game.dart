import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';

import '../domain/arena_constants.dart';
import '../domain/combat/enemy_archetype.dart';
import '../domain/combat/run_state.dart';
import '../domain/combat/stage_director.dart';
import '../domain/combat/target_priority.dart';
import '../domain/combat/target_selector.dart';
import '../domain/combat/wave_spec.dart';
import 'aegis_hive_world.dart';
import 'entities/enemy_component.dart';
import 'entities/guardian_projectile_component.dart';

/// Root Flame game for Aegis Hive running on a fixed 450x800 portrait arena.
class AegisHiveGame extends FlameGame<AegisHiveWorld> {
  /// Creates an [AegisHiveGame] configured for [stageNumber] and optional seed.
  AegisHiveGame({
    this.stageNumber = 1,
    int? randomSeed,
    this.autoStartWaves = true,
  }) : _randomSeed = randomSeed,
       runStateNotifier = ValueNotifier<RunState>(
         RunState.initial(stageNumber: stageNumber),
       ),
       _stageDirector = StageDirector(
         waves: StageWaveCatalog.buildStageWaves(stageNumber: stageNumber),
         seed: randomSeed,
       ),
       super(
         world: AegisHiveWorld(),
         camera: CameraComponent.withFixedResolution(
           width: ArenaConstants.worldWidth,
           height: ArenaConstants.worldHeight,
         ),
       );

  /// Base deep-space background color used behind the viewport and scaffold.
  static const Color spaceBackgroundColor = Color(0xFF050814);

  /// 1-based stage index for wave scaling.
  final int stageNumber;

  final int? _randomSeed;

  /// Whether [update] drives the 15-wave [StageDirector] automatically.
  final bool autoStartWaves;

  /// Reactive combat state listened to by the Flutter HUD overlay.
  final ValueNotifier<RunState> runStateNotifier;

  StageDirector _stageDirector;
  final List<EnemyComponent> _activeEnemies = <EnemyComponent>[];
  int _enemySequence = 0;

  /// Current immutable [RunState] snapshot.
  RunState get runState => runStateNotifier.value;

  /// Read-only view of currently active enemies in the world.
  List<EnemyComponent> get activeEnemies =>
      List<EnemyComponent>.unmodifiable(_activeEnemies);

  /// Active wave director pacing spawns across Waves 1–15.
  StageDirector get stageDirector => _stageDirector;

  @override
  Color backgroundColor() => spaceBackgroundColor;

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    await super.onLoad();
  }

  /// Spawns an enemy of [archetype] into [world] and tracks it in [activeEnemies].
  EnemyComponent spawnEnemy({
    required EnemyArchetype archetype,
    double? x,
    double? y,
    double hpMultiplier = 1.0,
    bool isMutated = false,
  }) {
    final stats = EnemyArchetypeCatalog.statsFor(archetype);
    final spawnX = (x ?? ArenaConstants.centerX).clamp(
      ArenaConstants.spawnMinX,
      ArenaConstants.spawnMaxX,
    );
    final spawnY = y ?? ArenaConstants.spawnY;
    final enemy = EnemyComponent(
      enemyId: 'enemy_${++_enemySequence}',
      stats: stats,
      maxHp: stats.baseHp * hpMultiplier,
      startPosition: Vector2(spawnX, spawnY),
      isMutated: isMutated,
    );
    _activeEnemies.add(enemy);
    world.add(enemy);
    return enemy;
  }

  /// Resolves the best active [EnemyComponent] using Force Focus and priority.
  EnemyComponent? selectCurrentTarget() {
    if (_activeEnemies.isEmpty) {
      return null;
    }
    final candidates = <TargetCandidate>[];
    for (final enemy in _activeEnemies) {
      if (enemy.isMounted && !enemy.isDead) {
        candidates.add(enemy.toTargetCandidate());
      }
    }
    final selected = TargetSelector.selectTarget(
      candidates: candidates,
      priority: runState.targetPriority,
      forcedTargetId: runState.forcedTargetEnemyId,
    );
    if (selected == null) {
      return null;
    }
    for (final enemy in _activeEnemies) {
      if (enemy.enemyId == selected.id) {
        return enemy;
      }
    }
    return null;
  }

  /// Updates the active [TargetPriority].
  void setTargetPriority(TargetPriority priority) {
    runStateNotifier.value = runState.setTargetPriority(priority);
  }

  /// Cycles through [TargetPriority] modes in order.
  void cycleTargetPriority() {
    setTargetPriority(runState.targetPriority.next());
  }

  /// Locks Force Focus onto [enemyId], or unlocks if it was already locked.
  void toggleForceFocus(String enemyId) {
    final nextId = runState.forcedTargetEnemyId == enemyId ? null : enemyId;
    runStateNotifier.value = runState.setForcedTarget(nextId);
  }

  /// Clears any active Force Focus target lock.
  void clearForceFocus() {
    if (runState.forcedTargetEnemyId != null) {
      runStateNotifier.value = runState.setForcedTarget(null);
    }
  }

  /// Handles an enemy killed by Guardian/turret damage.
  void onEnemyDefeated(EnemyComponent enemy) {
    _activeEnemies.remove(enemy);
    runStateNotifier.value = runState.recordEnemyKill(
      enemyId: enemy.enemyId,
      xp: enemy.stats.xpReward,
      scrap: enemy.stats.scrapReward,
    );
  }

  /// Handles an enemy colliding with the Fortress Dome arc.
  void onEnemyReachedDome(EnemyComponent enemy) {
    _activeEnemies.remove(enemy);
    var nextState = runState;
    if (nextState.forcedTargetEnemyId == enemy.enemyId) {
      nextState = nextState.setForcedTarget(null);
    }
    nextState = nextState.applyDomeDamage(enemy.stats.domeDamage);
    runStateNotifier.value = nextState;

    if (world.isLoaded) {
      world.dome.triggerDamagePulse();
    }
  }

  /// Resets the current run back to Wave 1 with full dome HP and Shield.
  void restartRun() {
    for (final enemy in List<EnemyComponent>.of(_activeEnemies)) {
      enemy.removeFromParent();
    }
    _activeEnemies.clear();

    for (final projectile
        in world.children.whereType<GuardianProjectileComponent>().toList()) {
      projectile.removeFromParent();
    }

    _enemySequence = 0;
    _stageDirector = StageDirector(
      waves: StageWaveCatalog.buildStageWaves(stageNumber: stageNumber),
      seed: _randomSeed,
    );
    runStateNotifier.value = RunState.initial(stageNumber: stageNumber);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (runState.status != RunStatus.active) {
      return;
    }

    var nextState = runState.tickShieldRegen(dt);

    if (autoStartWaves) {
      final spawns = _stageDirector.update(
        dt,
        activeEnemyCount: _activeEnemies.length,
      );
      for (final instruction in spawns) {
        final spawnX =
            ArenaConstants.spawnMinX +
            instruction.normalizedX *
                (ArenaConstants.spawnMaxX - ArenaConstants.spawnMinX);
        spawnEnemy(
          archetype: instruction.archetype,
          x: spawnX,
          hpMultiplier: instruction.hpMultiplier,
        );
      }
      nextState = nextState.advanceWave(_stageDirector.currentWaveNumber);
      if (_stageDirector.isStageCompleted && _activeEnemies.isEmpty) {
        nextState = nextState.markVictory();
      }
    }

    runStateNotifier.value = nextState;
  }

  @override
  void onRemove() {
    runStateNotifier.dispose();
    super.onRemove();
  }
}
