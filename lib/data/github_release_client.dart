import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../domain/update/app_update_models.dart';

/// Abstraction for querying release metadata and downloading release assets.
abstract interface class ReleaseFeedClient {
  /// Fetches the latest published release, or returns `null` when none exist.
  Future<AppReleaseInfo?> fetchLatestRelease();

  /// Downloads small UTF-8 metadata text (such as a `.sha256` sidecar).
  Future<String> fetchText(String url);

  /// Streams a binary release artifact to [destinationPath].
  Future<void> downloadFile({
    required String url,
    required String destinationPath,
    int? expectedBytes,
    void Function(double progress)? onProgress,
  });
}

/// HTTPS client reading official GitHub Releases for `pvkarthikk/galaxy-mutate`.
class GitHubReleaseClient implements ReleaseFeedClient {
  /// Creates a [GitHubReleaseClient].
  GitHubReleaseClient({
    this.latestReleaseUrl = defaultLatestReleaseUrl,
    this.connectionTimeout = const Duration(seconds: 6),
    HttpClient Function()? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory ?? HttpClient.new;

  /// GitHub Releases API endpoint returning the latest published tag.
  static const String defaultLatestReleaseUrl =
      'https://api.github.com/repos/pvkarthikk/galaxy-mutate/releases/latest';

  /// Hard upper bound (`250 MB`) on APK downloads to guard storage & memory.
  static const int maxDownloadBytes = 250 * 1024 * 1024;

  /// Hard upper bound (`64 KB`) on metadata/checksum text responses.
  static const int maxTextBytes = 64 * 1024;

  /// Maximum HTTP redirect hops followed manually while enforcing domain checks.
  static const int maxRedirectHops = 5;

  /// Latest release API endpoint URL.
  final String latestReleaseUrl;

  /// TCP/TLS connection timeout.
  final Duration connectionTimeout;

  final HttpClient Function() _httpClientFactory;

  @override
  Future<AppReleaseInfo?> fetchLatestRelease() async {
    final httpClient = _httpClientFactory()
      ..connectionTimeout = connectionTimeout;
    try {
      final response = await _getFollowingTrustedRedirects(
        httpClient: httpClient,
        rawUrl: latestReleaseUrl,
        headers: const <String, String>{
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
          'User-Agent': 'AegisHive-SelfUpdater',
        },
      );
      if (response.statusCode == HttpStatus.notFound) {
        await response.drain<void>();
        return null;
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException(
          'GitHub Releases check failed with HTTP ${response.statusCode}.',
        );
      }
      final body = await _readBoundedUtf8(response, maxBytes: 512 * 1024);
      final decoded = jsonDecode(body);
      if (decoded is! Map<Object?, Object?>) {
        throw const FormatException('Unexpected GitHub release JSON payload.');
      }
      return AppReleaseInfo.fromGitHubReleaseJson(
        decoded.map<String, Object?>(
          (key, value) => MapEntry(key.toString(), value),
        ),
      );
    } finally {
      httpClient.close(force: true);
    }
  }

  @override
  Future<String> fetchText(String url) async {
    final httpClient = _httpClientFactory()
      ..connectionTimeout = connectionTimeout;
    try {
      final response = await _getFollowingTrustedRedirects(
        httpClient: httpClient,
        rawUrl: url,
        headers: const <String, String>{'User-Agent': 'AegisHive-SelfUpdater'},
      );
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException(
          'Checksum download failed with HTTP ${response.statusCode}.',
        );
      }
      return await _readBoundedUtf8(response, maxBytes: maxTextBytes);
    } finally {
      httpClient.close(force: true);
    }
  }

  @override
  Future<void> downloadFile({
    required String url,
    required String destinationPath,
    int? expectedBytes,
    void Function(double progress)? onProgress,
  }) async {
    final destFile = File(destinationPath);
    await destFile.parent.create(recursive: true);
    final partFile = File('$destinationPath.part');
    if (await partFile.exists()) {
      await partFile.delete();
    }

    final httpClient = _httpClientFactory()
      ..connectionTimeout = connectionTimeout;
    IOSink? sink;
    try {
      final response = await _getFollowingTrustedRedirects(
        httpClient: httpClient,
        rawUrl: url,
        headers: const <String, String>{'User-Agent': 'AegisHive-SelfUpdater'},
      );
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw HttpException(
          'APK download failed with HTTP ${response.statusCode}.',
        );
      }

      final totalBytes = response.contentLength > 0
          ? response.contentLength
          : (expectedBytes != null && expectedBytes > 0 ? expectedBytes : 0);
      if (totalBytes > maxDownloadBytes) {
        await response.drain<void>();
        throw const FormatException('Release APK exceeds maximum size limit.');
      }

      sink = partFile.openWrite(mode: FileMode.writeOnly);
      var receivedBytes = 0;
      await for (final chunk in response) {
        receivedBytes += chunk.length;
        if (receivedBytes > maxDownloadBytes) {
          throw const FormatException(
            'Downloaded APK exceeded maximum allowed size.',
          );
        }
        sink.add(chunk);
        if (totalBytes > 0 && onProgress != null) {
          final fraction = (receivedBytes / totalBytes).clamp(0.0, 1.0);
          onProgress(fraction);
        }
      }
      if (receivedBytes == 0) {
        throw const FormatException('Downloaded APK file was empty.');
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (await destFile.exists()) {
        await destFile.delete();
      }
      await partFile.rename(destinationPath);
      onProgress?.call(1.0);
    } catch (_) {
      await sink?.close();
      if (await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {}
      }
      rethrow;
    } finally {
      httpClient.close(force: true);
    }
  }

  Future<HttpClientResponse> _getFollowingTrustedRedirects({
    required HttpClient httpClient,
    required String rawUrl,
    required Map<String, String> headers,
  }) async {
    var currentUrl = rawUrl;
    for (var hop = 0; hop <= maxRedirectHops; hop++) {
      if (!AppReleaseInfo.isTrustedGitHubHttpsUrl(currentUrl)) {
        throw FormatException('Blocked untrusted update URL: $currentUrl');
      }
      final uri = Uri.parse(currentUrl);
      final request = await httpClient.getUrl(uri);
      request.followRedirects = false;
      headers.forEach(request.headers.set);

      final response = await request.close();
      final status = response.statusCode;
      final isRedirect =
          status == HttpStatus.movedPermanently ||
          status == HttpStatus.found ||
          status == HttpStatus.seeOther ||
          status == HttpStatus.temporaryRedirect ||
          status == HttpStatus.permanentRedirect;
      if (!isRedirect) {
        return response;
      }

      final location = response.headers.value(HttpHeaders.locationHeader);
      await response.drain<void>();
      if (location == null || location.trim().isEmpty) {
        throw const HttpException('Redirect response missing Location header.');
      }
      currentUrl = uri.resolve(location.trim()).toString();
    }
    throw const HttpException('Too many redirects while fetching release.');
  }

  Future<String> _readBoundedUtf8(
    HttpClientResponse response, {
    required int maxBytes,
  }) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (builder.length + chunk.length > maxBytes) {
        throw const FormatException('Response payload exceeded size limit.');
      }
      builder.add(chunk);
    }
    return utf8.decode(builder.takeBytes());
  }
}
