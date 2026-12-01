import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/app_update_controller.dart';
import 'package:galaxy_mutate/data/app_update_platform.dart';
import 'package:galaxy_mutate/data/github_release_client.dart';
import 'package:galaxy_mutate/domain/update/app_update_models.dart';

class _FakeUpdatePlatform implements AppUpdatePlatform {
  _FakeUpdatePlatform({
    this.androidSupported = true,
    this.installedVersion,
    this.canInstall = true,
    this.computedDigest,
  });

  final bool androidSupported;
  final SemanticVersion? installedVersion;
  bool canInstall;
  String? computedDigest;
  final List<String> installedPaths = <String>[];
  int openedSettingsCount = 0;
  bool grantOnOpenSettings = false;

  @override
  bool get isAndroidSupported => androidSupported;

  @override
  Future<SemanticVersion?> getInstalledVersion() async => installedVersion;

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<bool> openUnknownSourcesSettings() async {
    openedSettingsCount += 1;
    if (grantOnOpenSettings) {
      canInstall = true;
    }
    return true;
  }

  @override
  Future<String?> computeFileSha256(String filePath) async => computedDigest;

  @override
  Future<bool> installApk(String filePath) async {
    installedPaths.add(filePath);
    return true;
  }
}

class _FakeReleaseFeedClient implements ReleaseFeedClient {
  _FakeReleaseFeedClient({
    this.release,
    this.shaText = '',
    this.throwOnFetch = false,
  });

  AppReleaseInfo? release;
  String shaText;
  bool throwOnFetch;

  @override
  Future<AppReleaseInfo?> fetchLatestRelease() async {
    if (throwOnFetch) {
      throw const SocketException('Offline');
    }
    return release;
  }

  @override
  Future<String> fetchText(String url) async => shaText;

  @override
  Future<void> downloadFile({
    required String url,
    required String destinationPath,
    int? expectedBytes,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0.5);
    final file = File(destinationPath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(const <int>[1, 2, 3, 4], flush: true);
    onProgress?.call(1.0);
  }
}

AppReleaseInfo _sampleRelease({String version = '1.5.0', String? shaUrl}) {
  return AppReleaseInfo(
    tagName: version,
    version: SemanticVersion.tryParse(version)!,
    releaseName: 'Galaxy Mutate $version',
    releaseNotes: 'Performance boost + new boss polish.',
    apkFileName: 'galaxy-mutate-$version.apk',
    apkDownloadUrl:
        'https://github.com/pvkarthikk/galaxy-mutate/releases/download/$version/galaxy-mutate-$version.apk',
    apkSizeBytes: 40 * 1024 * 1024,
    sha256DownloadUrl: shaUrl,
  );
}

void main() {
  group('AppUpdateController', () {
    late Directory tempRoot;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('aegis_hive_update_test_');
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test(
      'initialize cleans stale cache APKs and silent offline check stays idle',
      () async {
        final updatesDir = Directory('${tempRoot.path}/updates')
          ..createSync(recursive: true);
        final staleApk = File('${updatesDir.path}/old.apk')
          ..writeAsStringSync('x');
        final stalePart = File('${updatesDir.path}/partial.apk.part')
          ..writeAsStringSync('y');

        final platform = _FakeUpdatePlatform(
          installedVersion: SemanticVersion.tryParse('1.4.0+10'),
        );
        final client = _FakeReleaseFeedClient(throwOnFetch: true);
        final controller = AppUpdateController(
          platform: platform,
          releaseClient: client,
          cacheDirectoryProvider: () async => tempRoot,
        );

        await controller.initialize();
        expect(staleApk.existsSync(), isFalse);
        expect(stalePart.existsSync(), isFalse);
        expect(
          controller.state.currentVersion,
          equals(const SemanticVersion(major: 1, minor: 4, patch: 0)),
        );

        await controller.checkForUpdates(silent: true);
        expect(controller.state.stage, equals(AppUpdateStage.idle));
        expect(controller.state.shouldShowBanner, isFalse);

        await controller.checkForUpdates(silent: false);
        expect(controller.state.stage, equals(AppUpdateStage.error));
        expect(
          controller.state.statusMessage,
          contains('Offline or unable to reach GitHub Releases'),
        );
      },
    );

    test(
      'aborts and deletes APK when SHA-256 checksum verification fails',
      () async {
        const validHex =
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
        const wrongHex =
            'ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff';

        final platform = _FakeUpdatePlatform(
          installedVersion: SemanticVersion.tryParse('1.4.0'),
          computedDigest: wrongHex,
        );
        final client = _FakeReleaseFeedClient(
          release: _sampleRelease(
            shaUrl: 'https://github.com/pvkarthikk/galaxy-mutate/releases/download/1.5.0/galaxy-mutate-1.5.0.apk.sha256',
          ),
          shaText: '$validHex  galaxy-mutate-1.5.0.apk\n',
        );
        final controller = AppUpdateController(
          platform: platform,
          releaseClient: client,
          cacheDirectoryProvider: () async => tempRoot,
        );

        await controller.initialize();
        await controller.checkForUpdates();
        expect(controller.state.stage, equals(AppUpdateStage.available));

        await controller.downloadAndInstallUpdate();
        expect(controller.state.stage, equals(AppUpdateStage.error));
        expect(
          controller.state.statusMessage,
          contains('SHA-256 verification failed'),
        );
        expect(platform.installedPaths, isEmpty);
        expect(
          File('${tempRoot.path}/updates/galaxy-mutate-1.5.0.apk').existsSync(),
          isFalse,
        );
      },
    );

    test('handles Android unknown-sources permission prompt then launches installer', () async {
      const digestHex =
          'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789';

      final platform = _FakeUpdatePlatform(
        installedVersion: SemanticVersion.tryParse('1.4.0'),
        canInstall: false,
        computedDigest: digestHex,
      )..grantOnOpenSettings = true;

      final client = _FakeReleaseFeedClient(
        release: _sampleRelease(
          shaUrl: 'https://github.com/pvkarthikk/galaxy-mutate/releases/download/1.5.0/galaxy-mutate-1.5.0.apk.sha256',
        ),
        shaText: digestHex,
      );
      final controller = AppUpdateController(
        platform: platform,
        releaseClient: client,
        cacheDirectoryProvider: () async => tempRoot,
      );

      await controller.initialize();
      await controller.checkForUpdates();
      await controller.downloadAndInstallUpdate();

      expect(controller.state.stage, equals(AppUpdateStage.permissionRequired));
      expect(platform.installedPaths, isEmpty);

      await controller.openInstallPermissionSettings();
      expect(platform.openedSettingsCount, equals(1));
      expect(controller.state.stage, equals(AppUpdateStage.readyToInstall));

      await controller.triggerInstall();
      expect(platform.installedPaths, hasLength(1));
      expect(
        platform.installedPaths.single,
        endsWith('galaxy-mutate-1.5.0.apk'),
      );
    });

    test('respects ENABLE_SELF_UPDATE=false guard cleanly', () async {
      final platform = _FakeUpdatePlatform(
        installedVersion: SemanticVersion.tryParse('1.4.0'),
      );
      final client = _FakeReleaseFeedClient(release: _sampleRelease());
      final controller = AppUpdateController(
        platform: platform,
        releaseClient: client,
        cacheDirectoryProvider: () async => tempRoot,
        isSelfUpdateEnabled: false,
      );

      await controller.initialize(autoCheck: true);
      await controller.checkForUpdates(silent: false);
      expect(controller.state.stage, equals(AppUpdateStage.idle));
      expect(controller.state.shouldShowBanner, isFalse);

      final desktopPlatform = _FakeUpdatePlatform(
        androidSupported: false,
        installedVersion: SemanticVersion.tryParse('1.4.0'),
      );
      final desktopController = AppUpdateController(
        platform: desktopPlatform,
        releaseClient: client,
        cacheDirectoryProvider: () async => tempRoot,
      );
      await desktopController.initialize(autoCheck: true);
      await desktopController.checkForUpdates(silent: false);
      expect(desktopController.state.stage, equals(AppUpdateStage.upToDate));
      expect(
        desktopController.state.statusMessage,
        contains('Direct APK updates run on Android builds'),
      );
    });
  });
}
