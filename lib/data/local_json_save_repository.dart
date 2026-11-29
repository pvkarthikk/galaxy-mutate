import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/progression/player_profile.dart';
import 'save_repository.dart';

/// Exception thrown when persistent offline save storage fails.
class SaveStorageException implements Exception {
  /// Creates a [SaveStorageException] wrapping [message] and optional [cause].
  const SaveStorageException(this.message, [this.cause]);

  /// Human-readable error summary.
  final String message;

  /// Underlying storage exception, if any.
  final Object? cause;

  @override
  String toString() =>
      cause == null ? 'SaveStorageException: $message' : '$message ($cause)';
}

/// Offline atomic JSON persistence backed by app documents storage,
/// rolling `.bak` recovery, and serialized write ordering.
class LocalJsonSaveRepository implements SaveRepository {
  /// Creates a [LocalJsonSaveRepository] with optional custom [directoryProvider]
  /// (useful for deterministic unit tests) and [fileName].
  LocalJsonSaveRepository({
    Future<Directory> Function()? directoryProvider,
    this.fileName = defaultFileName,
  }) : _directoryProvider =
           directoryProvider ?? getApplicationDocumentsDirectory;

  /// Default save file name under the documents directory.
  static const String defaultFileName = 'aegis_hive_save_v1.json';

  final Future<Directory> Function() _directoryProvider;
  Future<void> _pendingOp = Future<void>.value();

  /// Target JSON save filename.
  final String fileName;

  @override
  bool get persistsToDisk => true;

  /// Resolves the backing [File] on disk.
  Future<File> resolveSaveFile() async {
    final dir = await _directoryProvider();
    return File('${dir.path}/$fileName');
  }

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _pendingOp = _pendingOp.then((_) async {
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

  @override
  Future<PlayerProfile> loadProfile() {
    return _synchronized(() async {
      try {
        final file = await resolveSaveFile();
        final tmpFile = File('${file.path}.tmp');
        if (await tmpFile.exists()) {
          // Discard leftover incomplete temp write without touching main save.
          await _safeDelete(tmpFile);
        }

        final primaryProfile = await _tryReadProfile(file);
        if (primaryProfile != null) {
          return primaryProfile;
        }

        if (await file.exists()) {
          try {
            final corruptRaw = await file.readAsString();
            await _quarantineCorruptFile(file, corruptRaw);
          } on Object {
            // Best-effort quarantine only.
          }
        }

        // Fall back to rolling backup if present and valid, restoring primary.
        final backupFile = File('${file.path}.bak');
        final backupProfile = await _tryReadProfile(backupFile);
        if (backupProfile != null) {
          await _writeProfileAtomically(file, backupProfile, updateBak: false);
          return backupProfile;
        }

        return PlayerProfile.initial();
      } on Object {
        // Storage unavailable or permission denied: fail gracefully with defaults.
        return PlayerProfile.initial();
      }
    });
  }

  Future<PlayerProfile?> _tryReadProfile(File file) async {
    try {
      if (!await file.exists()) {
        return null;
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<Object?, Object?>) {
        return null;
      }
      final jsonMap = <String, Object?>{
        for (final entry in decoded.entries)
          if (entry.key is String) entry.key as String: entry.value,
      };
      return PlayerProfile.fromJson(jsonMap);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> saveProfile(PlayerProfile profile) {
    return _synchronized(() async {
      try {
        final file = await resolveSaveFile();
        await _writeProfileAtomically(file, profile, updateBak: true);
      } on SaveStorageException {
        rethrow;
      } on Object catch (error) {
        throw SaveStorageException('Failed to save player profile', error);
      }
    });
  }

  Future<void> _writeProfileAtomically(
    File file,
    PlayerProfile profile, {
    required bool updateBak,
  }) async {
    await file.parent.create(recursive: true);

    if (updateBak) {
      final existingValid = await _tryReadProfile(file);
      if (existingValid != null) {
        try {
          await file.copy('${file.path}.bak');
        } on Object {
          // Non-fatal: continue with atomic write to preserve forward progress.
        }
      }
    }

    final tempFile = File('${file.path}.tmp');
    const encoder = JsonEncoder.withIndent('  ');
    final encoded = '${encoder.convert(profile.toJson())}\n';

    await tempFile.writeAsString(encoded, flush: true);

    // Sanity-verify written JSON before replacing primary save.
    final verifyDecoded = jsonDecode(await tempFile.readAsString());
    if (verifyDecoded is! Map<Object?, Object?>) {
      await _safeDelete(tempFile);
      throw const SaveStorageException('Save verification failed');
    }

    try {
      await tempFile.rename(file.path);
    } on FileSystemException {
      // Some non-POSIX filesystems disallow overwriting via rename directly;
      // .bak already preserves the last valid save if this fallback is interrupted.
      if (await file.exists()) {
        await file.delete();
      }
      await tempFile.rename(file.path);
    }
  }

  @override
  Future<void> resetProfile() {
    return _synchronized(() async {
      try {
        final file = await resolveSaveFile();
        await _safeDelete(File('${file.path}.tmp'));
        await _safeDelete(File('${file.path}.bak'));
        await _safeDelete(file);
        await _writeProfileAtomically(
          file,
          PlayerProfile.initial(),
          updateBak: false,
        );
      } on SaveStorageException {
        rethrow;
      } on Object catch (error) {
        throw SaveStorageException('Failed to reset player profile', error);
      }
    });
  }

  Future<void> _quarantineCorruptFile(File file, String contents) async {
    try {
      final backupFile = File('${file.path}.corrupt');
      await backupFile.writeAsString(contents, flush: true);
    } on Object {
      // Best-effort backup; recovery still continues.
    }
  }

  Future<void> _safeDelete(File target) async {
    try {
      if (await target.exists()) {
        await target.delete();
      }
    } on Object {
      // Best-effort cleanup only.
    }
  }
}
