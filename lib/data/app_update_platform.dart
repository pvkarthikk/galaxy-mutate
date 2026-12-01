import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/update/app_update_models.dart';

/// Error thrown by the native Android updater bridge with a structured code.
class AppUpdatePlatformException implements Exception {
  /// Creates an [AppUpdatePlatformException].
  const AppUpdatePlatformException(this.code, this.message);

  /// Machine-readable platform error code (for example `PERMISSION_REQUIRED`).
  final String code;

  /// Human-readable error details.
  final String? message;

  @override
  String toString() => message == null ? code : '$code: $message';
}

/// Platform contract bridging Flutter to Android's PackageManager & FileProvider.
abstract interface class AppUpdatePlatform {
  /// Whether the current runtime supports Android APK self-updates.
  bool get isAndroidSupported;

  /// Reads the installed app's semantic version from native package metadata.
  Future<SemanticVersion?> getInstalledVersion();

  /// Returns true when the OS permits launching an APK package install prompt.
  Future<bool> canRequestPackageInstalls();

  /// Opens the Android Settings toggle for "Allow from this source".
  Future<bool> openUnknownSourcesSettings();

  /// Computes the lowercase 64-char SHA-256 hex digest of a cached update file.
  Future<String?> computeFileSha256(String filePath);

  /// Launches Android's system Package Installer for the verified APK file.
  Future<bool> installApk(String filePath);
}

/// Default Android [MethodChannel] implementation of [AppUpdatePlatform].
class MethodChannelAppUpdatePlatform implements AppUpdatePlatform {
  /// Creates a [MethodChannelAppUpdatePlatform].
  MethodChannelAppUpdatePlatform({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  /// Platform channel name handled by Android `MainActivity`.
  static const String channelName = 'com.pvkarthikk.galaxy_mutate/updater';

  final MethodChannel _channel;

  @override
  bool get isAndroidSupported => !kIsWeb && Platform.isAndroid;

  @override
  Future<SemanticVersion?> getInstalledVersion() async {
    if (!isAndroidSupported) {
      return null;
    }
    try {
      final raw = await _channel.invokeMapMethod<Object?, Object?>(
        'getInstalledVersion',
      );
      if (raw == null) {
        return null;
      }
      final rawName = raw['versionName'];
      if (rawName is! String) {
        return null;
      }
      final parsed = SemanticVersion.tryParse(rawName);
      if (parsed == null) {
        return null;
      }
      final rawCode = raw['versionCode'];
      if (rawCode is num && parsed.buildNumber == null) {
        return SemanticVersion(
          major: parsed.major,
          minor: parsed.minor,
          patch: parsed.patch,
          buildNumber: rawCode.toInt(),
          preRelease: parsed.preRelease,
        );
      }
      return parsed;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    if (!isAndroidSupported) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('canRequestPackageInstalls') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> openUnknownSourcesSettings() async {
    if (!isAndroidSupported) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('openUnknownSourcesSettings') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<String?> computeFileSha256(String filePath) async {
    if (!isAndroidSupported) {
      return null;
    }
    try {
      return await _channel.invokeMethod<String>('computeFileSha256', {
        'path': filePath,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      throw AppUpdatePlatformException(error.code, error.message);
    }
  }

  @override
  Future<bool> installApk(String filePath) async {
    if (!isAndroidSupported) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('installApk', {
            'path': filePath,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error) {
      throw AppUpdatePlatformException(error.code, error.message);
    }
  }
}
