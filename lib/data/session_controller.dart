import 'package:flutter/foundation.dart';

import '../domain/hive/hive_config.dart';
import '../domain/progression/meta_upgrades.dart';
import '../domain/progression/player_profile.dart';
import '../domain/progression/run_outcome.dart';
import '../domain/synergy/fusion_models.dart';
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

  /// Whether the app is currently inside an ephemeral God Mode session.
  bool get isGodMode => _isGodMode;

  /// Whether [initialize] has completed at least once.
  bool get isInitialized => _initialized;

  /// Active repository (either disk-backed in normal mode or no-op in God Mode).
  SaveRepository get activeRepository => _activeRepository;

  /// Active player profile snapshot (real save or sandbox clone).
  PlayerProfile get profile => _profile;

  /// Combat modifiers derived from [profile] and [isGodMode].
  RunModifiers get currentRunModifiers =>
      RunModifiers.fromProfile(_profile, infiniteRerolls: _isGodMode);

  /// Boots cleanly in normal mode from [diskRepository].
  Future<void> initialize() async {
    _isGodMode = false;
    _activeRepository = _diskRepository;
    _profile = await _diskRepository.loadProfile();
    _initialized = true;
    notifyListeners();
  }

  /// Enters ephemeral God Mode using an in-memory sandbox clone and
  /// [NoOpSaveRepository], performing zero disk I/O.
  Future<void> enterGodMode() async {
    if (_isGodMode) {
      return;
    }
    _activeRepository = NoOpSaveRepository.fromProfile(_profile);
    _profile = await _activeRepository.loadProfile();
    _isGodMode = true;
    notifyListeners();
  }

  /// Exits God Mode, discards all sandbox mutations, and restores real disk save.
  Future<void> exitGodMode() async {
    if (!_isGodMode) {
      return;
    }
    _activeRepository = _diskRepository;
    _profile = await _diskRepository.loadProfile();
    _isGodMode = false;
    notifyListeners();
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
    await _commitProfile(_profile.applyRunOutcome(outcome));
  }

  /// Persists a newly discovered Layer-2 fusion pair via [activeRepository].
  Future<void> recordComboDiscovery(WeaponPairKey pairKey) async {
    if (_profile.discoveredFusions.contains(pairKey)) {
      return;
    }
    await _commitProfile(
      _profile.mergeDiscoveredFusions(<WeaponPairKey>[pairKey]),
    );
  }

  /// Purchases one level of permanent upgrade [id].
  Future<void> purchaseUpgrade(PermanentUpgradeId id) async {
    final next = _profile.purchaseUpgrade(id);
    if (!identical(next, _profile)) {
      await _commitProfile(next);
    }
  }

  /// Unlocks Chip [id] with Scrap.
  Future<void> unlockChip(ChipId id) async {
    final next = _profile.unlockChip(id);
    if (!identical(next, _profile)) {
      await _commitProfile(next);
    }
  }

  /// Toggles equipping an unlocked Chip [id].
  Future<void> toggleEquipChip(ChipId id) async {
    final next = _profile.toggleEquipChip(id);
    if (!identical(next, _profile)) {
      await _commitProfile(next);
    }
  }

  /// Unlocks [weaponId] with Blueprints.
  Future<void> unlockWeapon(WeaponId weaponId) async {
    final next = _profile.unlockWeapon(weaponId);
    if (!identical(next, _profile)) {
      await _commitProfile(next);
    }
  }

  /// Selects campaign stage [stageNumber].
  Future<void> selectStage(int stageNumber) async {
    final next = _profile.selectStage(stageNumber);
    if (next.selectedStage != _profile.selectedStage) {
      await _commitProfile(next);
    }
  }

  /// Updates persistent Hive evolution difficulty configuration.
  Future<void> updateHiveConfig(HiveConfig nextConfig) async {
    await _commitProfile(_profile.updateHiveConfig(nextConfig));
  }

  /// Toggles whether floating combat callouts are enabled.
  Future<void> setShowFloatingCallouts(bool enabled) async {
    if (_profile.showFloatingCallouts == enabled) {
      return;
    }
    await _commitProfile(_profile.copyWith(showFloatingCallouts: enabled));
  }

  Future<void> _commitProfile(PlayerProfile next) async {
    if (_isGodMode && _activeRepository.persistsToDisk) {
      throw StateError(
        'Invariant violated: disk repository cannot write during God Mode.',
      );
    }
    _profile = next;
    await _activeRepository.saveProfile(_profile);
    notifyListeners();
  }
}
