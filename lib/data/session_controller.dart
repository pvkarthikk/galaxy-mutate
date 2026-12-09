import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/combat/wave_spec.dart';
import '../domain/hive/hive_config.dart';
import '../domain/progression/meta_upgrades.dart';
import '../domain/progression/player_profile.dart';
import '../domain/progression/run_outcome.dart';
import '../domain/synergy/fusion_models.dart';
import '../domain/tutorial/tutorial_catalog.dart';
import '../domain/weapons/weapon_id.dart';
import 'noop_save_repository.dart';
import 'save_repository.dart';

/// Coordinates real offline persistence and ephemeral Session-Only God Mode.
class SessionController extends ChangeNotifier {
  /// Creates a [SessionController] backed by [diskRepository].
  SessionController({required SaveRepository diskRepository})
    : _diskRepository = diskRepository,
      _activeRepository = diskRepository;

  final SaveRepository _diskRepository;
  SaveRepository _activeRepository;

  PlayerProfile _profile = PlayerProfile.initial();
  bool _isGodMode = false;
  bool _initialized = false;
  int _sessionEpoch = 0;
  Object? _lastStorageError;
  Future<void> _serialQueue = Future<void>.value();

  /// Whether the app is currently inside an ephemeral God Mode session.
  bool get isGodMode => _isGodMode;

  /// Whether [initialize] has completed at least once.
  bool get isInitialized => _initialized;

  /// Latest non-fatal persistence error encountered during disk saves, if any.
  Object? get lastStorageError => _lastStorageError;

  /// Clears [lastStorageError] after the UI acknowledges it.
  void clearStorageError() {
    if (_lastStorageError != null) {
      _lastStorageError = null;
      notifyListeners();
    }
  }

  /// Active repository (either disk-backed in normal mode or no-op in God Mode).
  SaveRepository get activeRepository => _activeRepository;

  /// Active player profile snapshot (real save or sandbox clone).
  PlayerProfile get profile => _profile;

  /// Combat modifiers derived from [profile] and [isGodMode].
  RunModifiers get currentRunModifiers =>
      RunModifiers.fromProfile(_profile, infiniteRerolls: _isGodMode);

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _serialQueue = _serialQueue.then((_) async {
      try {
        final result = await action();
        if (!completer.isCompleted) {
          completer.complete(result);
        }
      } on Object catch (error, stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      }
    });
    return completer.future;
  }

  /// Boots cleanly in normal mode from [diskRepository].
  Future<void> initialize() {
    return _enqueue(() async {
      _sessionEpoch++;
      _isGodMode = false;
      _lastStorageError = null;
      _activeRepository = _diskRepository;
      _profile = await _diskRepository.loadProfile();
      _initialized = true;
      notifyListeners();
    });
  }

  /// Enters ephemeral God Mode using an in-memory sandbox clone and
  /// [NoOpSaveRepository], performing zero disk I/O.
  Future<void> enterGodMode() {
    return _enqueue(() async {
      if (_isGodMode) {
        return;
      }
      _sessionEpoch++;
      _activeRepository = NoOpSaveRepository.fromProfile(_profile);
      _profile = await _activeRepository.loadProfile();
      _isGodMode = true;
      notifyListeners();
    });
  }

  /// Exits God Mode, discards all sandbox mutations, and restores real disk save.
  Future<void> exitGodMode() {
    return _enqueue(() async {
      if (!_isGodMode) {
        return;
      }
      _sessionEpoch++;
      _activeRepository = _diskRepository;
      _profile = await _diskRepository.loadProfile();
      _isGodMode = false;
      notifyListeners();
    });
  }

  /// Toggles between normal persisted mode and ephemeral God Mode.
  Future<void> toggleGodMode() async {
    if (_isGodMode) {
      await exitGodMode();
    } else {
      await enterGodMode();
    }
  }

  /// Records a completed/failed combat run outcome via [activeRepository].
  Future<void> recordRunOutcome(RunOutcomeSummary outcome) async {
    await _commitProfile(() => _profile.applyRunOutcome(outcome));
  }

  /// Persists a newly discovered Layer-2 fusion pair via [activeRepository].
  Future<void> recordComboDiscovery(WeaponPairKey pairKey) async {
    await _commitProfile(() {
      if (_profile.discoveredFusions.contains(pairKey)) {
        return null;
      }
      return _profile.mergeDiscoveredFusions(<WeaponPairKey>[pairKey]);
    });
  }

  /// Purchases one level of permanent upgrade [id].
  Future<void> purchaseUpgrade(PermanentUpgradeId id) async {
    await _commitProfile(() {
      final next = _profile.purchaseUpgrade(id);
      return identical(next, _profile) ? null : next;
    });
  }

  /// Unlocks Chip [id] with Scrap.
  Future<void> unlockChip(ChipId id) async {
    await _commitProfile(() {
      final next = _profile.unlockChip(id);
      return identical(next, _profile) ? null : next;
    });
  }

  /// Toggles equipping an unlocked Chip [id].
  Future<void> toggleEquipChip(ChipId id) async {
    await _commitProfile(() {
      final next = _profile.toggleEquipChip(id);
      return identical(next, _profile) ? null : next;
    });
  }

  /// Unlocks [weaponId] with Blueprints.
  Future<void> unlockWeapon(WeaponId weaponId) async {
    await _commitProfile(() {
      final next = _profile.unlockWeapon(weaponId);
      return identical(next, _profile) ? null : next;
    });
  }

  /// Selects campaign stage [stageNumber].
  Future<void> selectStage(int stageNumber) async {
    await _commitProfile(() {
      final next = _profile.selectStage(stageNumber);
      return next.selectedStage != _profile.selectedStage ? next : null;
    });
  }

  /// Updates persistent Hive evolution difficulty configuration.
  Future<void> updateHiveConfig(HiveConfig nextConfig) async {
    await _commitProfile(() => _profile.updateHiveConfig(nextConfig));
  }

  /// Updates persistent player Swarm density, enemy cap, and spawn pace config.
  Future<void> updateSwarmConfig(SwarmWaveConfig nextConfig) async {
    await _commitProfile(() {
      if (_profile.swarmConfig == nextConfig) {
        return null;
      }
      return _profile.copyWith(swarmConfig: nextConfig);
    });
  }

  /// Marks tutorial [lessonId] completed and credits one-time [bonusScrap].
  Future<void> markTutorialCompleted(
    TutorialLessonId lessonId, {
    int bonusScrap = 0,
  }) async {
    await _commitProfile(() {
      final firstCompletion = !_profile.completedTutorials.contains(lessonId);
      final nextCompleted = Set<TutorialLessonId>.from(
        _profile.completedTutorials,
      )..add(lessonId);
      final allDone = nextCompleted.length >= TutorialLessonId.values.length;
      if (!firstCompletion && (!allDone || _profile.tutorialDismissed)) {
        return null;
      }
      return _profile.copyWith(
        scrap: firstCompletion && bonusScrap > 0
            ? _profile.scrap + bonusScrap
            : _profile.scrap,
        completedTutorials: nextCompleted,
        tutorialDismissed: allDone ? true : _profile.tutorialDismissed,
      );
    });
  }

  /// Dismisses the Command Hub new-commander Academy prompt without losing
  /// access to tutorials in the Field Guide.
  Future<void> dismissTutorialBanner() async {
    await _commitProfile(() {
      if (_profile.tutorialDismissed) {
        return null;
      }
      return _profile.copyWith(tutorialDismissed: true);
    });
  }

  /// Toggles whether floating combat callouts are enabled.
  Future<void> setShowFloatingCallouts(bool enabled) async {
    await _commitProfile(() {
      if (_profile.showFloatingCallouts == enabled) {
        return null;
      }
      return _profile.copyWith(showFloatingCallouts: enabled);
    });
  }

  /// Toggles reduced-motion / reduced-particle accessibility mode.
  Future<void> setReducedVfx(bool enabled) async {
    await _commitProfile(() {
      if (_profile.reducedVfx == enabled) {
        return null;
      }
      return _profile.copyWith(reducedVfx: enabled);
    });
  }

  /// Toggles procedural combat & UI sound effects.
  Future<void> setSoundEnabled(bool enabled) async {
    await _commitProfile(() {
      if (_profile.soundEnabled == enabled) {
        return null;
      }
      return _profile.copyWith(soundEnabled: enabled);
    });
  }

  /// Toggles tactile haptic feedback for combat & UI triggers.
  Future<void> setHapticsEnabled(bool enabled) async {
    await _commitProfile(() {
      if (_profile.hapticsEnabled == enabled) {
        return null;
      }
      return _profile.copyWith(hapticsEnabled: enabled);
    });
  }

  Future<void> _commitProfile(PlayerProfile? Function() transform) {
    return _enqueue(() async {
      final epoch = _sessionEpoch;
      final repo = _activeRepository;
      final godMode = _isGodMode;
      if (godMode && repo.persistsToDisk) {
        throw StateError(
          'Invariant violated: disk repository cannot write during God Mode.',
        );
      }

      final next = transform();
      if (next == null) {
        return;
      }

      _profile = next;
      try {
        await repo.saveProfile(next);
        if (epoch == _sessionEpoch) {
          _lastStorageError = null;
        }
      } on Object catch (error) {
        _lastStorageError = error;
      }
      notifyListeners();
    });
  }
}
