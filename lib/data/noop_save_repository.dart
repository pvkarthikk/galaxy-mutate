import '../domain/progression/player_profile.dart';
import 'save_repository.dart';

/// Strict memory-only [SaveRepository] active during ephemeral God Mode.
///
/// Holds zero references to disk paths or files so God Mode sessions can
/// never touch persisted player saves.
class NoOpSaveRepository implements SaveRepository {
  /// Creates an isolated in-memory sandbox cloned from [realProfile].
  NoOpSaveRepository.fromProfile(
    PlayerProfile realProfile, {
    this.throwOnWrite = false,
  }) : _sandboxProfile = PlayerProfile.godModeSandbox(realProfile);

  /// Optional strict test flag causing writes to throw [UnsupportedError].
  final bool throwOnWrite;

  PlayerProfile _sandboxProfile;
  int _interceptedWriteCount = 0;

  @override
  bool get persistsToDisk => false;

  /// Number of write attempts intercepted in memory during this session.
  int get interceptedWriteCount => _interceptedWriteCount;

  @override
  Future<PlayerProfile> loadProfile() async {
    return _sandboxProfile.deepCopy();
  }

  @override
  Future<void> saveProfile(PlayerProfile profile) async {
    if (throwOnWrite) {
      throw UnsupportedError(
        'Disk persistence is disabled during ephemeral God Mode.',
      );
    }
    _interceptedWriteCount++;
    _sandboxProfile = profile.deepCopy();
  }

  @override
  Future<void> resetProfile() async {
    if (throwOnWrite) {
      throw UnsupportedError(
        'Disk persistence is disabled during ephemeral God Mode.',
      );
    }
    _interceptedWriteCount++;
    _sandboxProfile = PlayerProfile.godModeSandbox(PlayerProfile.initial());
  }
}
