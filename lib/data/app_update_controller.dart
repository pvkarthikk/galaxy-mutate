import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/update/app_update_models.dart';
import 'app_update_platform.dart';
import 'github_release_client.dart';

/// Cache storage boundary for temporary downloaded update APKs, enabling
/// deterministic in-memory fakes inside `FakeAsync` widget tests.
abstract interface class UpdateCacheStorage {
  /// Ensures the updates cache folder exists and returns the full file path
  /// for [sanitizedFileName].
  Future<String> prepareApkDestination(String sanitizedFileName);

  /// Best-effort purge of leftover `.apk` and `.part` files on app startup.
  Future<void> cleanStaleUpdateFiles();

  /// Returns true when an update artifact currently exists at [path].
  Future<bool> fileExists(String path);

  /// Deletes [path] if it exists, ignoring filesystem errors.
  Future<void> deleteFileQuietly(String path);
}

/// Default `dart:io` temporary-cache implementation of [UpdateCacheStorage].
class LocalUpdateCacheStorage implements UpdateCacheStorage {
  /// Creates a [LocalUpdateCacheStorage].
  LocalUpdateCacheStorage({
    Future<Directory> Function()? cacheDirectoryProvider,
  }) : _cacheDirectoryProvider =
           cacheDirectoryProvider ?? getTemporaryDirectory;

  final Future<Directory> Function() _cacheDirectoryProvider;

  Future<Directory> _resolveUpdatesDirectory() async {
    final cacheDir = await _cacheDirectoryProvider();
    return Directory('${cacheDir.path}${Platform.pathSeparator}updates');
  }

  @override
  Future<String> prepareApkDestination(String sanitizedFileName) async {
    final updatesDir = await _resolveUpdatesDirectory();
    await updatesDir.create(recursive: true);
    return '${updatesDir.path}${Platform.pathSeparator}$sanitizedFileName';
  }

  @override
  Future<void> cleanStaleUpdateFiles() async {
    try {
      final updatesDir = await _resolveUpdatesDirectory();
      if (!await updatesDir.exists()) {
        return;
      }
      await for (final entity in updatesDir.list(followLinks: false)) {
        if (entity is File) {
          final lower = entity.path.toLowerCase();
          if (lower.endsWith('.apk') || lower.endsWith('.part')) {
            await entity.delete();
          }
        }
      }
    } catch (_) {
      // Cache cleanup is best-effort and must never fail startup.
    }
  }

  @override
  Future<bool> fileExists(String path) => File(path).exists();

  @override
  Future<void> deleteFileQuietly(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}

/// Coordinates offline-safe GitHub Release checks, APK download caching,
/// SHA-256 verification, and Android package-installer handoff.
class AppUpdateController extends ChangeNotifier {
  /// Creates an [AppUpdateController].
  AppUpdateController({
    AppUpdatePlatform? platform,
    ReleaseFeedClient? releaseClient,
    UpdateCacheStorage? cacheStorage,
    Future<Directory> Function()? cacheDirectoryProvider,
    this.fallbackCurrentVersion = defaultFallbackVersion,
    this.allowPrerelease = false,
    bool isSelfUpdateEnabled = defaultSelfUpdateEnabled,
  }) : _platform = platform ?? MethodChannelAppUpdatePlatform(),
       _releaseClient = releaseClient ?? GitHubReleaseClient(),
       _cacheStorage =
           cacheStorage ??
           LocalUpdateCacheStorage(
             cacheDirectoryProvider: cacheDirectoryProvider,
           ),
       _state = AppUpdateState.initial(
         isSelfUpdateEnabled: isSelfUpdateEnabled,
       );

  /// Compile-time toggle so Store builds can disable self-updating cleanly via
  /// `--dart-define=ENABLE_SELF_UPDATE=false`.
  static const bool defaultSelfUpdateEnabled = bool.fromEnvironment(
    'ENABLE_SELF_UPDATE',
    defaultValue: true,
  );

  /// Fallback app version used on non-Android targets or when native lookup fails.
  static const String defaultFallbackVersion = '1.4.0';

  final AppUpdatePlatform _platform;
  final ReleaseFeedClient _releaseClient;
  final UpdateCacheStorage _cacheStorage;

  /// Fallback version string parsed when platform version metadata is absent.
  final String fallbackCurrentVersion;

  /// Whether pre-release GitHub tags qualify as update candidates.
  final bool allowPrerelease;

  AppUpdateState _state;
  bool _disposed = false;

  /// Current immutable self-updater snapshot.
  AppUpdateState get state => _state;

  /// Resolves the installed version, purges stale cached APKs, and optionally
  /// triggers a silent background check against GitHub Releases.
  Future<void> initialize({bool autoCheck = false}) async {
    final fallback =
        SemanticVersion.tryParse(fallbackCurrentVersion) ??
        const SemanticVersion(major: 1, minor: 4, patch: 0);
    final installed = await _platform.getInstalledVersion();
    await _cacheStorage.cleanStaleUpdateFiles();

    _emit(_state.copyWith(currentVersion: installed ?? fallback));

    if (autoCheck &&
        _state.isSelfUpdateEnabled &&
        _platform.isAndroidSupported) {
      unawaited(checkForUpdates(silent: true));
    }
  }

  /// Queries GitHub Releases for a newer signed APK build.
  ///
  /// When [silent] is true, offline or HTTP errors keep the app in
  /// [AppUpdateStage.idle] without disturbing gameplay or offline users.
  Future<void> checkForUpdates({bool silent = false}) async {
    if (!_state.isSelfUpdateEnabled || _state.isBusy) {
      return;
    }

    final current =
        _state.currentVersion ??
        SemanticVersion.tryParse(fallbackCurrentVersion) ??
        const SemanticVersion(major: 1, minor: 4, patch: 0);

    if (!_platform.isAndroidSupported) {
      if (!silent) {
        _emit(
          _state.copyWith(
            stage: AppUpdateStage.upToDate,
            currentVersion: current,
            lastCheckedAt: DateTime.now(),
            statusMessage:
                'Direct APK updates run on Android builds (${current.normalized}).',
          ),
        );
      }
      return;
    }

    _emit(
      _state.copyWith(
        stage: AppUpdateStage.checking,
        currentVersion: current,
        clearDownloadProgress: true,
        statusMessage: 'Checking GitHub Releases...',
      ),
    );

    try {
      final latest = await _releaseClient.fetchLatestRelease();
      final checkedAt = DateTime.now();
      if (latest != null &&
          AppUpdateEvaluator.isUpdateAvailable(
            currentVersion: current,
            latestRelease: latest,
            allowPrerelease: allowPrerelease,
          )) {
        _emit(
          _state.copyWith(
            stage: AppUpdateStage.available,
            currentVersion: current,
            availableRelease: latest,
            clearDownloadedApkPath: true,
            clearDownloadProgress: true,
            isBannerDismissed: false,
            lastCheckedAt: checkedAt,
            statusMessage:
                'Version ${latest.version.normalized} (${_formatBytes(latest.apkSizeBytes)}) is ready to download.',
          ),
        );
      } else {
        _emit(
          _state.copyWith(
            stage: silent ? AppUpdateStage.idle : AppUpdateStage.upToDate,
            currentVersion: current,
            clearAvailableRelease: true,
            clearDownloadedApkPath: true,
            clearDownloadProgress: true,
            lastCheckedAt: checkedAt,
            statusMessage: silent
                ? null
                : 'You are on the latest version (${current.normalized}).',
            clearStatusMessage: silent,
          ),
        );
      }
    } catch (_) {
      if (silent) {
        _emit(
          _state.copyWith(
            stage: AppUpdateStage.idle,
            clearDownloadProgress: true,
            clearStatusMessage: true,
          ),
        );
      } else {
        _emit(
          _state.copyWith(
            stage: AppUpdateStage.error,
            clearDownloadProgress: true,
            statusMessage: 'Offline or unable to reach GitHub Releases.',
          ),
        );
      }
    }
  }

  /// Downloads [AppUpdateState.availableRelease], verifies its `.sha256` sidecar
  /// when provided, checks install permission, and opens the Android installer.
  Future<void> downloadAndInstallUpdate() async {
    final release = _state.availableRelease;
    if (!_state.isSelfUpdateEnabled || release == null || _state.isBusy) {
      return;
    }

    var destinationPath = _state.downloadedApkPath;
    if (destinationPath != null &&
        await _cacheStorage.fileExists(destinationPath)) {
      await triggerInstall();
      return;
    }

    try {
      final safeName = _sanitizeApkFileName(release.apkFileName);
      destinationPath = await _cacheStorage.prepareApkDestination(safeName);

      var lastNotifiedPercent = -1;
      _emit(
        _state.copyWith(
          stage: AppUpdateStage.downloading,
          downloadProgress: 0.0,
          isBannerDismissed: false,
          statusMessage: 'Downloading v${release.version.normalized}...',
        ),
      );

      await _releaseClient.downloadFile(
        url: release.apkDownloadUrl,
        destinationPath: destinationPath,
        expectedBytes: release.apkSizeBytes,
        onProgress: (progress) {
          final clamped = progress.clamp(0.0, 1.0);
          final percent = (clamped * 100).round();
          if (percent != lastNotifiedPercent || clamped >= 1.0) {
            lastNotifiedPercent = percent;
            _emit(
              _state.copyWith(
                stage: AppUpdateStage.downloading,
                downloadProgress: clamped,
                statusMessage:
                    'Downloading v${release.version.normalized} ($percent%)...',
              ),
            );
          }
        },
      );

      final shaUrl = release.sha256DownloadUrl;
      if (shaUrl != null) {
        _emit(
          _state.copyWith(
            stage: AppUpdateStage.verifying,
            clearDownloadProgress: true,
            statusMessage: 'Verifying SHA-256 checksum...',
          ),
        );

        final shaText = await _releaseClient.fetchText(shaUrl);
        final expectedDigest = Sha256Parser.parseSha256Text(shaText);
        if (expectedDigest == null) {
          await _cacheStorage.deleteFileQuietly(destinationPath);
          _emit(
            _state.copyWith(
              stage: AppUpdateStage.error,
              clearDownloadedApkPath: true,
              clearDownloadProgress: true,
              statusMessage: 'Invalid SHA-256 checksum file. Update aborted.',
            ),
          );
          return;
        }

        final actualDigest = await _platform.computeFileSha256(destinationPath);
        if (actualDigest == null ||
            actualDigest.trim().toLowerCase() != expectedDigest) {
          await _cacheStorage.deleteFileQuietly(destinationPath);
          _emit(
            _state.copyWith(
              stage: AppUpdateStage.error,
              clearDownloadedApkPath: true,
              clearDownloadProgress: true,
              statusMessage:
                  'SHA-256 verification failed. Downloaded APK was discarded.',
            ),
          );
          return;
        }
      }

      final canInstall = await _platform.canRequestPackageInstalls();
      if (!canInstall) {
        _emit(
          _state.copyWith(
            stage: AppUpdateStage.permissionRequired,
            downloadedApkPath: destinationPath,
            clearDownloadProgress: true,
            statusMessage: 'Enable "Allow from this source" in Android settings, then tap Install APK.',
          ),
        );
        return;
      }

      await _launchVerifiedApk(destinationPath, release);
    } catch (_) {
      if (destinationPath != null) {
        await _cacheStorage.deleteFileQuietly(destinationPath);
      }
      _emit(
        _state.copyWith(
          stage: AppUpdateStage.error,
          clearDownloadedApkPath: true,
          clearDownloadProgress: true,
          statusMessage:
              'Update download failed. Check your connection and retry.',
        ),
      );
    }
  }

  /// Opens Android's per-app "Install unknown apps" permission screen.
  Future<void> openInstallPermissionSettings() async {
    if (!_platform.isAndroidSupported) {
      return;
    }
    await _platform.openUnknownSourcesSettings();
    final granted = await _platform.canRequestPackageInstalls();
    if (granted && _state.downloadedApkPath != null) {
      _emit(
        _state.copyWith(
          stage: AppUpdateStage.readyToInstall,
          statusMessage: 'Permission granted. Tap Install APK to finish.',
        ),
      );
    }
  }

  /// Launches Android's system installer for a verified cached APK.
  Future<void> triggerInstall() async {
    final release = _state.availableRelease;
    final apkPath = _state.downloadedApkPath;
    if (release == null || _state.isBusy) {
      return;
    }
    if (apkPath == null || !await _cacheStorage.fileExists(apkPath)) {
      _emit(
        _state.copyWith(
          stage: AppUpdateStage.available,
          clearDownloadedApkPath: true,
          clearDownloadProgress: true,
          statusMessage: 'Cached installer cleared. Tap Update Now to fetch.',
        ),
      );
      return;
    }

    final canInstall = await _platform.canRequestPackageInstalls();
    if (!canInstall) {
      _emit(
        _state.copyWith(
          stage: AppUpdateStage.permissionRequired,
          statusMessage: 'Enable "Allow from this source" in Android settings, then tap Install APK.',
        ),
      );
      return;
    }

    await _launchVerifiedApk(apkPath, release);
  }

  /// Dismisses the top Command Hub update banner for the current session.
  void dismissBanner() {
    if (_state.isBannerDismissed) {
      return;
    }
    _emit(_state.copyWith(isBannerDismissed: true));
  }

  /// Restores the top update banner when triggered from the bottom update card.
  void unhideBanner() {
    if (!_state.isBannerDismissed) {
      return;
    }
    _emit(_state.copyWith(isBannerDismissed: false));
  }

  Future<void> _launchVerifiedApk(
    String apkPath,
    AppReleaseInfo release,
  ) async {
    _emit(
      _state.copyWith(
        stage: AppUpdateStage.installing,
        downloadedApkPath: apkPath,
        clearDownloadProgress: true,
        statusMessage: 'Opening Android installer...',
      ),
    );
    try {
      final launched = await _platform.installApk(apkPath);
      if (launched) {
        _emit(
          _state.copyWith(
            stage: AppUpdateStage.readyToInstall,
            downloadedApkPath: apkPath,
            statusMessage:
                'Installer opened for v${release.version.normalized}. Confirm Update in Android.',
          ),
        );
      } else {
        _emit(
          _state.copyWith(
            stage: AppUpdateStage.error,
            downloadedApkPath: apkPath,
            statusMessage: 'Unable to open the Android package installer.',
          ),
        );
      }
    } on AppUpdatePlatformException catch (error) {
      if (error.code == 'PERMISSION_REQUIRED') {
        _emit(
          _state.copyWith(
            stage: AppUpdateStage.permissionRequired,
            downloadedApkPath: apkPath,
            statusMessage: 'Enable "Allow from this source" in Android settings, then tap Install APK.',
          ),
        );
      } else {
        _emit(
          _state.copyWith(
            stage: AppUpdateStage.error,
            downloadedApkPath: apkPath,
            statusMessage: error.message ?? 'Failed to start APK installer.',
          ),
        );
      }
    }
  }

  String _sanitizeApkFileName(String rawName) {
    final baseName = rawName.split(RegExp(r'[/\\]')).last;
    var sanitized = baseName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (sanitized.isEmpty) {
      sanitized = 'aegis-hive-update.apk';
    }
    if (!sanitized.toLowerCase().endsWith('.apk')) {
      sanitized = '$sanitized.apk';
    }
    return sanitized;
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) {
      return 'APK';
    }
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  void _emit(AppUpdateState next) {
    if (_disposed) {
      return;
    }
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
