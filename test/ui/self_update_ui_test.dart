import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/data/app_update_controller.dart';
import 'package:galaxy_mutate/data/app_update_platform.dart';
import 'package:galaxy_mutate/data/github_release_client.dart';
import 'package:galaxy_mutate/data/save_repository.dart';
import 'package:galaxy_mutate/data/session_controller.dart';
import 'package:galaxy_mutate/domain/progression/player_profile.dart';
import 'package:galaxy_mutate/domain/update/app_update_models.dart';
import 'package:galaxy_mutate/ui/aegis_hive_app.dart';
import 'package:material_ui/material_ui.dart';

class _InMemorySaveRepo implements SaveRepository {
  String _json = jsonEncode(PlayerProfile.initial().toJson());

  @override
  bool get persistsToDisk => true;

  @override
  Future<PlayerProfile> loadProfile() async {
    return PlayerProfile.fromJson(jsonDecode(_json) as Map<String, Object?>);
  }

  @override
  Future<void> saveProfile(PlayerProfile profile) async {
    _json = jsonEncode(profile.toJson());
  }

  @override
  Future<void> resetProfile() async {
    _json = jsonEncode(PlayerProfile.initial().toJson());
  }
}

class _InMemoryUpdateCacheStorage implements UpdateCacheStorage {
  final Set<String> files = <String>{};

  @override
  Future<void> cleanStaleUpdateFiles() async {
    files.clear();
  }

  @override
  Future<void> deleteFileQuietly(String path) async {
    files.remove(path);
  }

  @override
  Future<bool> fileExists(String path) async => files.contains(path);

  @override
  Future<String> prepareApkDestination(String sanitizedFileName) async {
    return '/memory/cache/updates/$sanitizedFileName';
  }
}

class _UiFakeUpdatePlatform implements AppUpdatePlatform {
  bool canInstall = false;
  bool grantOnSettings = true;
  final List<String> launchedApkPaths = <String>[];

  @override
  bool get isAndroidSupported => true;

  @override
  Future<SemanticVersion?> getInstalledVersion() async =>
      SemanticVersion.tryParse('1.4.0+10');

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<bool> openUnknownSourcesSettings() async {
    if (grantOnSettings) {
      canInstall = true;
    }
    return true;
  }

  @override
  Future<String?> computeFileSha256(String filePath) async =>
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  @override
  Future<bool> installApk(String filePath) async {
    launchedApkPaths.add(filePath);
    return true;
  }
}

class _UiFakeReleaseFeedClient implements ReleaseFeedClient {
  _UiFakeReleaseFeedClient(this._storage);

  final _InMemoryUpdateCacheStorage _storage;

  @override
  Future<AppReleaseInfo?> fetchLatestRelease() async {
    return AppReleaseInfo(
      tagName: '1.5.0',
      version: SemanticVersion.tryParse('1.5.0')!,
      releaseName: 'Aegis Hive 1.5.0',
      releaseNotes: 'New orbital defense turret optimizations.',
      apkFileName: 'galaxy-mutate-1.5.0.apk',
      apkDownloadUrl: 'https://github.com/pvkarthikk/galaxy-mutate/releases/download/1.5.0/galaxy-mutate-1.5.0.apk',
      apkSizeBytes: 51 * 1024 * 1024,
      sha256DownloadUrl: 'https://github.com/pvkarthikk/galaxy-mutate/releases/download/1.5.0/galaxy-mutate-1.5.0.apk.sha256',
    );
  }

  @override
  Future<String> fetchText(String url) async =>
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef  galaxy-mutate-1.5.0.apk\n';

  @override
  Future<void> downloadFile({
    required String url,
    required String destinationPath,
    int? expectedBytes,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0.5);
    _storage.files.add(destinationPath);
    onProgress?.call(1.0);
  }
}

Future<void> _scrollAndTap(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    250.0,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _scrollUpAndEnsure(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    -250.0,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'CommandHub renders self-update check, download, permission flow, and banner restore with zero overflows at 360x640 1.3x scale',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final session = SessionController(diskRepository: _InMemorySaveRepo());
      await session.initialize();

      final storage = _InMemoryUpdateCacheStorage();
      final platform = _UiFakeUpdatePlatform();
      final updateController = AppUpdateController(
        platform: platform,
        releaseClient: _UiFakeReleaseFeedClient(storage),
        cacheStorage: storage,
      );
      await updateController.initialize();
      addTearDown(updateController.dispose);

      await tester.pumpWidget(
        AegisHiveApp(
          sessionController: session,
          updateController: updateController,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      final checkBtn = find.byKey(const Key('hub_check_updates_btn'));
      await _scrollAndTap(tester, checkBtn);

      final banner = find.byKey(const Key('hub_update_banner'));
      await _scrollUpAndEnsure(tester, banner);
      expect(find.text('UPDATE AVAILABLE • v1.5.0'), findsOneWidget);

      final downloadBtn = find.byKey(const Key('hub_update_download_btn'));
      await tester.ensureVisible(downloadBtn);
      await tester.pumpAndSettle();
      await tester.tap(downloadBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('hub_update_settings_btn')), findsOneWidget);

      final settingsBtn = find.byKey(const Key('hub_update_settings_btn'));
      await tester.ensureVisible(settingsBtn);
      await tester.pumpAndSettle();
      await tester.tap(settingsBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('hub_update_install_btn')), findsOneWidget);

      final installBtn = find.byKey(const Key('hub_update_install_btn'));
      await tester.ensureVisible(installBtn);
      await tester.pumpAndSettle();
      await tester.tap(installBtn);
      await tester.pumpAndSettle();
      expect(platform.launchedApkPaths, hasLength(1));

      final dismissBtn = find.byKey(const Key('hub_update_dismiss_btn'));
      await tester.ensureVisible(dismissBtn);
      await tester.pumpAndSettle();
      await tester.tap(dismissBtn);
      await tester.pumpAndSettle();
      expect(banner, findsNothing);

      await _scrollAndTap(tester, checkBtn);
      await _scrollUpAndEnsure(tester, banner);
      expect(banner, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
