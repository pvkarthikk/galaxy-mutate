/// Persistence contract for saving and loading player progress offline.
abstract interface class SaveRepository {
  /// Whether mutations through this repository persist to disk.
  ///
  /// Returns `false` in ephemeral sandbox sessions such as God Mode.
  bool get persistsToDisk;
}
