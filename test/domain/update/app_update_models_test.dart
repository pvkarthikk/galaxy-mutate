import 'package:flutter_test/flutter_test.dart';
import 'package:galaxy_mutate/domain/update/app_update_models.dart';

void main() {
  group('App Update Domain Models', () {
    test('SemanticVersion parses tags, ignores build numbers, and orders pre-releases', () {
      final v140Build = SemanticVersion.tryParse('v1.4.0+15');
      final v140 = SemanticVersion.tryParse('1.4.0');
      final v14 = SemanticVersion.tryParse('1.4');
      final v141 = SemanticVersion.tryParse('1.4.1');
      final vRc2 = SemanticVersion.tryParse('1.4.0-rc.2');
      final vRc10 = SemanticVersion.tryParse('1.4.0-rc.10');

      expect(v140Build, isNotNull);
      expect(v140Build!.buildNumber, equals(15));
      expect(v140Build, equals(v140));
      expect(v140, equals(v14));
      expect(v140Build.isNewerThan(v140!), isFalse);

      expect(v141!.isNewerThan(v140), isTrue);
      expect(v140.isNewerThan(vRc2!), isTrue);
      expect(vRc10!.isNewerThan(vRc2), isTrue);

      expect(SemanticVersion.tryParse(''), isNull);
      expect(SemanticVersion.tryParse('v'), isNull);
      expect(SemanticVersion.tryParse('1.2.3.4'), isNull);
      expect(SemanticVersion.tryParse('1.2.a'), isNull);
      expect(SemanticVersion.tryParse('1.4.0-'), isNull);
    });

    test('AppReleaseInfo enforces HTTPS GitHub domains and pairs APK + SHA-256 assets', () {
      expect(
        AppReleaseInfo.isTrustedGitHubHttpsUrl(
          'https://api.github.com/repos/pvkarthikk/galaxy-mutate/releases/latest',
        ),
        isTrue,
      );
      expect(
        AppReleaseInfo.isTrustedGitHubHttpsUrl(
          'https://release-assets.githubusercontent.com/files/app.apk',
        ),
        isTrue,
      );
      expect(
        AppReleaseInfo.isTrustedGitHubHttpsUrl('http://github.com/a/b.apk'),
        isFalse,
      );
      expect(
        AppReleaseInfo.isTrustedGitHubHttpsUrl(
          'https://github.com.evil.org/a.apk',
        ),
        isFalse,
      );
      expect(
        AppReleaseInfo.isTrustedGitHubHttpsUrl('https://evilgithub.com/a.apk'),
        isFalse,
      );

      final parsed = AppReleaseInfo.fromGitHubReleaseJson(<String, Object?>{
        'tag_name': '1.4.0',
        'name': 'Galaxy Mutate 1.4.0',
        'body': 'Added built-in self-updater.',
        'draft': false,
        'prerelease': false,
        'html_url':
            'https://github.com/pvkarthikk/galaxy-mutate/releases/tag/1.4.0',
        'published_at': '2026-12-01T06:00:00Z',
        'assets': <Object?>[
          <String, Object?>{
            'name': 'other-debug.apk',
            'browser_download_url': 'https://github.com/pvkarthikk/galaxy-mutate/releases/download/1.4.0/other-debug.apk',
            'size': 1024,
          },
          <String, Object?>{
            'name': 'galaxy-mutate-1.4.0.apk',
            'browser_download_url': 'https://github.com/pvkarthikk/galaxy-mutate/releases/download/1.4.0/galaxy-mutate-1.4.0.apk',
            'size': 52428800,
          },
          <String, Object?>{
            'name': 'galaxy-mutate-1.4.0.apk.sha256',
            'browser_download_url': 'https://github.com/pvkarthikk/galaxy-mutate/releases/download/1.4.0/galaxy-mutate-1.4.0.apk.sha256',
            'size': 65,
          },
        ],
      });

      expect(parsed, isNotNull);
      expect(
        parsed!.version,
        equals(const SemanticVersion(major: 1, minor: 4, patch: 0)),
      );
      expect(parsed.apkFileName, equals('galaxy-mutate-1.4.0.apk'));
      expect(
        parsed.sha256DownloadUrl,
        equals(
          'https://github.com/pvkarthikk/galaxy-mutate/releases/download/1.4.0/galaxy-mutate-1.4.0.apk.sha256',
        ),
      );

      final draftIgnored = AppReleaseInfo.fromGitHubReleaseJson(
        <String, Object?>{
          'tag_name': '1.5.0',
          'draft': true,
          'assets': <Object?>[
            <String, Object?>{
              'name': 'galaxy-mutate-1.5.0.apk',
              'browser_download_url': 'https://github.com/pvkarthikk/galaxy-mutate/releases/download/1.5.0/galaxy-mutate-1.5.0.apk',
            },
          ],
        },
      );
      expect(draftIgnored, isNull);

      final untrustedHostIgnored = AppReleaseInfo.fromGitHubReleaseJson(
        <String, Object?>{
          'tag_name': '1.5.0',
          'draft': false,
          'assets': <Object?>[
            <String, Object?>{
              'name': 'galaxy-mutate-1.5.0.apk',
              'browser_download_url': 'https://cdn.untrusted.example/app.apk',
            },
          ],
        },
      );
      expect(untrustedHostIgnored, isNull);
    });

    test('Sha256Parser and AppUpdateEvaluator handle sha256sum text and prereleases', () {
      const sampleUpper =
          'A1B2C3D4E5F60718293A4B5C6D7E8F90123456789ABCDEF0123456789ABCDEF0';
      expect(
        Sha256Parser.parseSha256Text('$sampleUpper  galaxy-mutate-1.4.0.apk\n'),
        equals(sampleUpper.toLowerCase()),
      );
      expect(Sha256Parser.parseSha256Text('not-a-digest'), isNull);
      expect(Sha256Parser.parseSha256Text(''), isNull);

      final current = SemanticVersion.tryParse('1.3.0+9')!;
      final prerelease = AppReleaseInfo(
        tagName: '1.4.0-rc.1',
        version: SemanticVersion.tryParse('1.4.0-rc.1')!,
        releaseName: 'RC 1',
        releaseNotes: '',
        apkFileName: 'galaxy-mutate-1.4.0-rc.1.apk',
        apkDownloadUrl: 'https://github.com/pvkarthikk/galaxy-mutate/releases/download/1.4.0-rc.1/galaxy-mutate-1.4.0-rc.1.apk',
        apkSizeBytes: 1000,
        isPrerelease: true,
      );
      expect(
        AppUpdateEvaluator.isUpdateAvailable(
          currentVersion: current,
          latestRelease: prerelease,
        ),
        isFalse,
      );
      expect(
        AppUpdateEvaluator.isUpdateAvailable(
          currentVersion: current,
          latestRelease: prerelease,
          allowPrerelease: true,
        ),
        isTrue,
      );
    });
  });
}
