/// Pure-Dart version, GitHub release feed, checksum, and state models
/// for the built-in Android self-updater.
class SemanticVersion implements Comparable<SemanticVersion> {
  /// Creates a [SemanticVersion] with explicit numeric components.
  const SemanticVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.buildNumber,
    this.preRelease,
  });

  /// Major version number.
  final int major;

  /// Minor version number.
  final int minor;

  /// Patch version number.
  final int patch;

  /// Optional Android build number (`+N`), ignored during upgrade comparison.
  final int? buildNumber;

  /// Optional pre-release identifier (for example `rc.1`).
  final String? preRelease;

  static final RegExp _coreSegmentPattern = RegExp(r'^\d+$');

  /// Parses strings like `1.4.0`, `v1.4.0`, `1.4.0+10`, or `1.4.0-rc.1`.
  ///
  /// Returns `null` when [raw] does not represent a valid semantic version.
  static SemanticVersion? tryParse(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      trimmed = trimmed.substring(1).trim();
    }
    if (trimmed.isEmpty) {
      return null;
    }

    int? buildNumber;
    final plusIndex = trimmed.indexOf('+');
    var withoutBuild = trimmed;
    if (plusIndex >= 0) {
      final buildRaw = trimmed.substring(plusIndex + 1).trim();
      withoutBuild = trimmed.substring(0, plusIndex).trim();
      final parsedBuild = int.tryParse(buildRaw);
      if (parsedBuild == null || parsedBuild < 0) {
        return null;
      }
      buildNumber = parsedBuild;
    }

    String? preRelease;
    final dashIndex = withoutBuild.indexOf('-');
    var core = withoutBuild;
    if (dashIndex >= 0) {
      final preRaw = withoutBuild.substring(dashIndex + 1).trim();
      core = withoutBuild.substring(0, dashIndex).trim();
      if (preRaw.isEmpty) {
        return null;
      }
      preRelease = preRaw;
    }

    final parts = core.split('.');
    if (parts.isEmpty || parts.length > 3) {
      return null;
    }
    for (final part in parts) {
      if (!_coreSegmentPattern.hasMatch(part)) {
        return null;
      }
    }

    final major = int.tryParse(parts[0]);
    final minor = parts.length >= 2 ? int.tryParse(parts[1]) : 0;
    final patch = parts.length == 3 ? int.tryParse(parts[2]) : 0;
    if (major == null || minor == null || patch == null) {
      return null;
    }

    return SemanticVersion(
      major: major,
      minor: minor,
      patch: patch,
      buildNumber: buildNumber,
      preRelease: preRelease,
    );
  }

  /// Normalized `major.minor.patch[-preRelease]` display string.
  String get normalized {
    final base = '$major.$minor.$patch';
    final pre = preRelease;
    return pre == null ? base : '$base-$pre';
  }

  /// Returns true when this version is strictly newer than [current].
  bool isNewerThan(SemanticVersion current) => compareTo(current) > 0;

  @override
  int compareTo(SemanticVersion other) {
    final majorCmp = major.compareTo(other.major);
    if (majorCmp != 0) return majorCmp;

    final minorCmp = minor.compareTo(other.minor);
    if (minorCmp != 0) return minorCmp;

    final patchCmp = patch.compareTo(other.patch);
    if (patchCmp != 0) return patchCmp;

    final aPre = preRelease;
    final bPre = other.preRelease;
    if (aPre == null && bPre == null) return 0;
    if (aPre == null) return 1;
    if (bPre == null) return -1;

    return _comparePreRelease(aPre, bPre);
  }

  static int _comparePreRelease(String a, String b) {
    final aParts = a.split('.');
    final bParts = b.split('.');
    final minLen = aParts.length < bParts.length
        ? aParts.length
        : bParts.length;
    for (var i = 0; i < minLen; i++) {
      final aSeg = aParts[i];
      final bSeg = bParts[i];
      final aNum = int.tryParse(aSeg);
      final bNum = int.tryParse(bSeg);
      if (aNum != null && bNum != null) {
        final numCmp = aNum.compareTo(bNum);
        if (numCmp != 0) return numCmp;
      } else if (aNum != null) {
        return -1;
      } else if (bNum != null) {
        return 1;
      } else {
        final strCmp = aSeg.compareTo(bSeg);
        if (strCmp != 0) return strCmp;
      }
    }
    return aParts.length.compareTo(bParts.length);
  }

  /// Equality intentionally ignores [buildNumber] so local `1.4.0+10` matches
  /// GitHub release tag `1.4.0` without re-triggering self-update prompts.
  @override
  bool operator ==(Object other) {
    return other is SemanticVersion &&
        other.major == major &&
        other.minor == minor &&
        other.patch == patch &&
        other.preRelease == preRelease;
  }

  @override
  int get hashCode => Object.hash(major, minor, patch, preRelease);

  @override
  String toString() => normalized;
}

/// Parsed GitHub release metadata containing a downloadable Android APK asset.
class AppReleaseInfo {
  /// Creates an [AppReleaseInfo] record.
  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.releaseName,
    required this.releaseNotes,
    required this.apkFileName,
    required this.apkDownloadUrl,
    required this.apkSizeBytes,
    this.sha256DownloadUrl,
    this.htmlUrl,
    this.isPrerelease = false,
    this.publishedAt,
  });

  /// Original Git tag on GitHub (for example `1.4.0`).
  final String tagName;

  /// Parsed semantic version derived from [tagName].
  final SemanticVersion version;

  /// Human-readable release title.
  final String releaseName;

  /// Markdown or plain-text release notes.
  final String releaseNotes;

  /// APK asset file name selected for direct installation.
  final String apkFileName;

  /// Verified HTTPS GitHub download URL for the APK asset.
  final String apkDownloadUrl;

  /// Byte length reported by the GitHub release asset metadata.
  final int apkSizeBytes;

  /// Optional HTTPS GitHub URL for the matching `.sha256` checksum sidecar.
  final String? sha256DownloadUrl;

  /// Optional HTTPS web URL for viewing the GitHub release in a browser.
  final String? htmlUrl;

  /// Whether GitHub marks the release as a prerelease.
  final bool isPrerelease;

  /// Optional publication timestamp parsed from GitHub metadata.
  final DateTime? publishedAt;

  /// Validates that [rawUrl] uses HTTPS on an official GitHub domain.
  static bool isTrustedGitHubHttpsUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https') {
      return false;
    }
    final host = uri.host.toLowerCase();
    if (host.isEmpty) {
      return false;
    }
    return host == 'github.com' ||
        host == 'api.github.com' ||
        host == 'githubusercontent.com' ||
        host.endsWith('.githubusercontent.com');
  }

  /// Extracts [AppReleaseInfo] from a GitHub Releases API JSON map.
  ///
  /// Returns `null` for drafts, unparseable tags, or releases without a valid
  /// `.apk` asset hosted on a trusted GitHub HTTPS domain.
  static AppReleaseInfo? fromGitHubReleaseJson(Map<String, Object?> json) {
    if (json['draft'] == true) {
      return null;
    }
    final rawTag = json['tag_name'];
    if (rawTag is! String || rawTag.trim().isEmpty) {
      return null;
    }
    final version = SemanticVersion.tryParse(rawTag);
    if (version == null) {
      return null;
    }

    final rawAssets = json['assets'];
    if (rawAssets is! List<Object?>) {
      return null;
    }

    final apkCandidates = <({String name, String url, int size})>[];
    final shaCandidates = <({String name, String url})>[];

    for (final entry in rawAssets) {
      if (entry is! Map<Object?, Object?>) {
        continue;
      }
      final name = entry['name'];
      final url = entry['browser_download_url'];
      if (name is! String || url is! String) {
        continue;
      }
      if (!isTrustedGitHubHttpsUrl(url)) {
        continue;
      }
      final lowerName = name.trim().toLowerCase();
      if (lowerName.endsWith('.apk')) {
        final rawSize = entry['size'];
        final sizeBytes = rawSize is num ? rawSize.toInt() : 0;
        apkCandidates.add((
          name: name.trim(),
          url: url.trim(),
          size: sizeBytes < 0 ? 0 : sizeBytes,
        ));
      } else if (lowerName.endsWith('.sha256')) {
        shaCandidates.add((name: name.trim(), url: url.trim()));
      }
    }

    if (apkCandidates.isEmpty) {
      return null;
    }

    var selectedApk = apkCandidates.first;
    for (final candidate in apkCandidates) {
      if (candidate.name.toLowerCase().startsWith('galaxy-mutate-')) {
        selectedApk = candidate;
        break;
      }
    }

    String? selectedShaUrl;
    final expectedShaName = '${selectedApk.name.toLowerCase()}.sha256';
    for (final candidate in shaCandidates) {
      if (candidate.name.toLowerCase() == expectedShaName) {
        selectedShaUrl = candidate.url;
        break;
      }
    }
    selectedShaUrl ??= shaCandidates.isEmpty ? null : shaCandidates.first.url;

    final rawName = json['name'];
    final releaseName = rawName is String && rawName.trim().isNotEmpty
        ? rawName.trim()
        : 'Release ${version.normalized}';

    final rawBody = json['body'];
    final releaseNotes = rawBody is String ? rawBody.trim() : '';

    final rawHtmlUrl = json['html_url'];
    final htmlUrl = rawHtmlUrl is String && isTrustedGitHubHttpsUrl(rawHtmlUrl)
        ? rawHtmlUrl.trim()
        : null;

    final rawPublished = json['published_at'];
    final publishedAt = rawPublished is String
        ? DateTime.tryParse(rawPublished.trim())
        : null;

    return AppReleaseInfo(
      tagName: rawTag.trim(),
      version: version,
      releaseName: releaseName,
      releaseNotes: releaseNotes,
      apkFileName: selectedApk.name,
      apkDownloadUrl: selectedApk.url,
      apkSizeBytes: selectedApk.size,
      sha256DownloadUrl: selectedShaUrl,
      htmlUrl: htmlUrl,
      isPrerelease: json['prerelease'] == true,
      publishedAt: publishedAt,
    );
  }
}

/// Validates and extracts lowercase 64-hex SHA-256 checksums from `.sha256` text.
abstract final class Sha256Parser {
  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
  static final RegExp _whitespacePattern = RegExp(r'\s+');

  /// Extracts a normalized 64-character lowercase SHA-256 hex digest from [raw],
  /// supporting both `<hash>` and `sha256sum` (`<hash>  filename.apk`) formats.
  static String? parseSha256Text(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final token = trimmed.split(_whitespacePattern).first.toLowerCase();
    return _sha256Pattern.hasMatch(token) ? token : null;
  }
}

/// Pure eligibility evaluation for prompting an in-app self-update.
abstract final class AppUpdateEvaluator {
  /// Returns true when [latestRelease] is newer than [currentVersion] and
  /// matches prerelease policy.
  static bool isUpdateAvailable({
    required SemanticVersion currentVersion,
    required AppReleaseInfo latestRelease,
    bool allowPrerelease = false,
  }) {
    if (!allowPrerelease &&
        (latestRelease.isPrerelease ||
            latestRelease.version.preRelease != null)) {
      return false;
    }
    return latestRelease.version.isNewerThan(currentVersion);
  }
}

/// Lifecycle stage of the in-app self-updater.
enum AppUpdateStage {
  /// No check started yet, or silent check skipped while offline.
  idle,

  /// Querying GitHub Releases API for the latest tag.
  checking,

  /// Installed version already matches or exceeds the latest release.
  upToDate,

  /// Newer GitHub release is ready to download.
  available,

  /// Streaming the release APK to temporary app cache.
  downloading,

  /// Verifying the downloaded APK SHA-256 digest against the release sidecar.
  verifying,

  /// Waiting for the user to enable "Allow from this source" in Android settings.
  permissionRequired,

  /// APK verified and install permission granted; ready to open installer.
  readyToInstall,

  /// Android package installer intent has been launched.
  installing,

  /// Non-fatal update failure (download, hash mismatch, or launch error).
  error,
}

/// Immutable snapshot of self-updater UI and download progress state.
class AppUpdateState {
  /// Creates an [AppUpdateState].
  const AppUpdateState({
    required this.stage,
    this.currentVersion,
    this.availableRelease,
    this.downloadProgress,
    this.downloadedApkPath,
    this.statusMessage,
    this.lastCheckedAt,
    this.isSelfUpdateEnabled = true,
    this.isBannerDismissed = false,
  });

  /// Initial idle state before platform version resolution completes.
  const AppUpdateState.initial({this.isSelfUpdateEnabled = true})
    : stage = AppUpdateStage.idle,
      currentVersion = null,
      availableRelease = null,
      downloadProgress = null,
      downloadedApkPath = null,
      statusMessage = null,
      lastCheckedAt = null,
      isBannerDismissed = false;

  /// Current updater workflow stage.
  final AppUpdateStage stage;

  /// Installed application version read from the platform or fallback build info.
  final SemanticVersion? currentVersion;

  /// Newest eligible release discovered on GitHub, if any.
  final AppReleaseInfo? availableRelease;

  /// Download completion fraction in `0.0..1.0`, or `null` when unknown.
  final double? downloadProgress;

  /// Local cache path to the verified APK ready for installation.
  final String? downloadedApkPath;

  /// Optional concise status or error description displayed in Command Hub.
  final String? statusMessage;

  /// Timestamp of the last completed update check.
  final DateTime? lastCheckedAt;

  /// Compile-time toggle (`ENABLE_SELF_UPDATE`) controlling updater availability.
  final bool isSelfUpdateEnabled;

  /// Whether the user dismissed the top Command Hub update banner for this session.
  final bool isBannerDismissed;

  /// Whether an asynchronous network, hashing, or launch step is active.
  bool get isBusy =>
      stage == AppUpdateStage.checking ||
      stage == AppUpdateStage.downloading ||
      stage == AppUpdateStage.verifying ||
      stage == AppUpdateStage.installing;

  /// Whether the prominent Command Hub top banner should currently appear.
  bool get shouldShowBanner {
    if (!isSelfUpdateEnabled || isBannerDismissed || availableRelease == null) {
      return false;
    }
    return stage == AppUpdateStage.available ||
        stage == AppUpdateStage.downloading ||
        stage == AppUpdateStage.verifying ||
        stage == AppUpdateStage.permissionRequired ||
        stage == AppUpdateStage.readyToInstall ||
        stage == AppUpdateStage.installing ||
        stage == AppUpdateStage.error;
  }

  /// Returns an updated copy while allowing nullable fields to be cleared.
  AppUpdateState copyWith({
    AppUpdateStage? stage,
    SemanticVersion? currentVersion,
    AppReleaseInfo? availableRelease,
    bool clearAvailableRelease = false,
    double? downloadProgress,
    bool clearDownloadProgress = false,
    String? downloadedApkPath,
    bool clearDownloadedApkPath = false,
    String? statusMessage,
    bool clearStatusMessage = false,
    DateTime? lastCheckedAt,
    bool? isSelfUpdateEnabled,
    bool? isBannerDismissed,
  }) {
    return AppUpdateState(
      stage: stage ?? this.stage,
      currentVersion: currentVersion ?? this.currentVersion,
      availableRelease: clearAvailableRelease
          ? null
          : (availableRelease ?? this.availableRelease),
      downloadProgress: clearDownloadProgress
          ? null
          : (downloadProgress ?? this.downloadProgress),
      downloadedApkPath: clearDownloadedApkPath
          ? null
          : (downloadedApkPath ?? this.downloadedApkPath),
      statusMessage: clearStatusMessage
          ? null
          : (statusMessage ?? this.statusMessage),
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      isSelfUpdateEnabled: isSelfUpdateEnabled ?? this.isSelfUpdateEnabled,
      isBannerDismissed: isBannerDismissed ?? this.isBannerDismissed,
    );
  }
}
