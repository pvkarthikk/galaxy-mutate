import '../domain/progression/player_profile.dart';

/// Persistence contract for saving and loading player progress offline.
abstract interface class SaveRepository {
  /// Whether mutations through this repository persist to disk.
  ///
  /// Returns `false` in ephemeral sandbox sessions such as God Mode.
  bool get persistsToDisk;

  /// Loads the current [PlayerProfile], or a clean default profile if absent.
  Future<PlayerProfile> loadProfile();

  /// Persists [profile] (or stores it ephemerally in no-op mode).
  Future<void> saveProfile(PlayerProfile profile);

  /// Resets stored profile data back to [PlayerProfile.initial].
  Future<void> resetProfile();
}
