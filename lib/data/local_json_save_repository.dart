import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/progression/player_profile.dart';
import 'save_repository.dart';

/// Offline atomic JSON persistence backed by app documents storage.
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

  /// Target JSON save filename.
  final String fileName;

  @override
  bool get persistsToDisk => true;

  /// Resolves the backing [File] on disk.
  Future<File> resolveSaveFile() async {
    final dir = await _directoryProvider();
    return File('${dir.path}/$fileName');
  }

  @override
  Future<PlayerProfile> loadProfile() async {
    final file = await resolveSaveFile();
    if (!await file.exists()) {
      return PlayerProfile.initial();
    }

    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<Object?, Object?>) {
        await _quarantineCorruptFile(file, raw);
        return PlayerProfile.initial();
      }

      final jsonMap = <String, Object?>{
        for (final entry in decoded.entries)
          if (entry.key is String) entry.key as String: entry.value,
      };
      final schema = jsonMap['schemaVersion'];
      if (schema is! num || schema.toInt() < 1) {
        await _quarantineCorruptFile(file, raw);
        return PlayerProfile.initial();
      }
      return PlayerProfile.fromJson(jsonMap);
    } on Object {
      try {
        final raw = await file.readAsString();
        await _quarantineCorruptFile(file, raw);
      } on Object {
        // Ignore read failures on unrecoverable files and return clean save.
      }
      return PlayerProfile.initial();
    }
  }

  @override
  Future<void> saveProfile(PlayerProfile profile) async {
    final file = await resolveSaveFile();
    await file.parent.create(recursive: true);
    final tempFile = File('${file.path}.tmp');
    const encoder = JsonEncoder.withIndent('  ');
    final encoded = '${encoder.convert(profile.toJson())}\n';

    await tempFile.writeAsString(encoded, flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await tempFile.rename(file.path);
  }

  @override
  Future<void> resetProfile() async {
    final file = await resolveSaveFile();
    final tempFile = File('${file.path}.tmp');
    if (await tempFile.exists()) {
      await tempFile.delete();
    }
    if (await file.exists()) {
      await file.delete();
    }
    await saveProfile(PlayerProfile.initial());
  }

  Future<void> _quarantineCorruptFile(File file, String contents) async {
    try {
      final backupFile = File('${file.path}.corrupt');
      await backupFile.writeAsString(contents, flush: true);
    } on Object {
      // Best-effort backup; recovery still returns a clean default profile.
    }
  }
}
