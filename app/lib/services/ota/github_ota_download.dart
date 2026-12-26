import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../subscription/user_agent.dart';
import 'github_ota_release.dart';

enum OtaDownloadProblem { canceled, network, integrity, storage }

class OtaDownloadFailure implements Exception {
  const OtaDownloadFailure(this.problem);

  final OtaDownloadProblem problem;
}

/// One user-initiated transfer. Holds a client so cancellation closes the
/// socket as well as removing staged bytes. No network request survives it.
class GitHubOtaDownload {
  GitHubOtaDownload({
    http.Client? client,
    Future<Directory> Function()? cacheDirectory,
  }) : _client = client ?? http.Client(),
       _cacheDirectory = cacheDirectory ?? getTemporaryDirectory;

  final http.Client _client;
  final Future<Directory> Function() _cacheDirectory;
  bool _canceled = false;
  bool _started = false;
  static const _timeout = Duration(seconds: 25);
  static const _cdnHosts = {
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
    'github-releases.githubusercontent.com',
  };

  void cancel() {
    _canceled = true;
    _client.close();
  }

  void _requireActive() {
    if (_canceled) throw const OtaDownloadFailure(OtaDownloadProblem.canceled);
  }

  Future<File> fetch(
    GitHubOtaRelease release,
    GitHubOtaAsset asset, {
    void Function(double)? onProgress,
  }) async {
    if (_started) throw StateError('An OTA downloader is single-use');
    _started = true;
    Directory? stage;
    var complete = false;
    try {
      _requireActive();
      if (!release.owns(asset)) {
        throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
      }
      final expectedHash = asset.sha256 ?? await _readChecksum(release, asset);
      final cache = await _cacheDirectory();
      final ota = await Directory('${cache.path}/ota').create(recursive: true);
      await _discardOldStaging(ota);
      stage = await ota.createTemp('release-');
      final partial = File('${stage.path}/package.part');
      final target = File('${stage.path}/${asset.name}');
      final response = await _get(asset.uri);
      final length = response.contentLength;
      if (length != null && length != asset.size) {
        await response.stream.listen(null).cancel();
        throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
      }
      var downloaded = 0;
      var reportedPercent = -1;
      final digest = _DigestSink();
      final converter = sha256.startChunkedConversion(digest);
      final output = await partial.open(mode: FileMode.writeOnly);
      try {
        await for (final chunk in response.stream.timeout(_timeout)) {
          _requireActive();
          downloaded += chunk.length;
          if (downloaded > asset.size) {
            throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
          }
          converter.add(chunk);
          await output.writeFrom(chunk);
          final percent = downloaded * 100 ~/ asset.size;
          if (percent != reportedPercent) {
            onProgress?.call(downloaded / asset.size);
            reportedPercent = percent;
          }
        }
      } finally {
        converter.close();
        await output.close();
      }
      _requireActive();
      if (downloaded != asset.size || digest.value.toString() != expectedHash) {
        throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
      }
      await partial.rename(target.path);
      _requireActive();
      complete = true;
      return target;
    } on OtaDownloadFailure {
      _requireActive();
      rethrow;
    } on FileSystemException {
      _requireActive();
      throw const OtaDownloadFailure(OtaDownloadProblem.storage);
    } catch (_) {
      _requireActive();
      throw const OtaDownloadFailure(OtaDownloadProblem.network);
    } finally {
      _client.close();
      if (!complete && stage != null) await discard(stage);
    }
  }

  Future<String> _readChecksum(
    GitHubOtaRelease release,
    GitHubOtaAsset asset,
  ) async {
    final url = release.checksums;
    if (url == null) {
      throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
    }
    final response = await _get(url);
    final body = <int>[];
    await for (final chunk in response.stream.timeout(_timeout)) {
      _requireActive();
      if (body.length + chunk.length > maxOtaChecksumBytes) {
        throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
      }
      body.addAll(chunk);
    }
    final digest = checksumForAsset(
      utf8.decode(body, allowMalformed: true),
      asset.name,
    );
    if (digest == null) {
      throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
    }
    return digest;
  }

  Future<http.StreamedResponse> _get(Uri canonical) async {
    var url = canonical;
    for (var hop = 0; hop <= 4; hop++) {
      _requireActive();
      final request = http.Request('GET', url)
        ..followRedirects = false
        ..headers['User-Agent'] = resolveAppUserAgent()
        ..headers['Accept-Encoding'] = 'identity';
      final response = await _client.send(request).timeout(_timeout);
      if (response.statusCode == 200) return response;
      await response.stream.listen(null).cancel();
      if (!const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        throw const OtaDownloadFailure(OtaDownloadProblem.network);
      }
      final location = response.headers['location'];
      if (location == null) {
        throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
      }
      final Uri next;
      try {
        next = url.resolve(location);
      } on FormatException {
        throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
      }
      if (next.scheme != 'https' ||
          next.userInfo.isNotEmpty ||
          next.port != 443 ||
          next.hasFragment ||
          (next != canonical && !_cdnHosts.contains(next.host))) {
        throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
      }
      url = next;
    }
    throw const OtaDownloadFailure(OtaDownloadProblem.integrity);
  }

  static Future<void> _discardOldStaging(Directory ota) async {
    final cutoff = DateTime.now().subtract(const Duration(days: 1));
    await for (final directory in ota.list(followLinks: false)) {
      if (directory is! Directory ||
          !directory.uri.pathSegments.any(
            (segment) => segment.startsWith('release-'),
          )) {
        continue;
      }
      if ((await directory.stat()).modified.isBefore(cutoff)) {
        await discard(directory);
      }
    }
  }

  static Future<void> discard(Directory staging) async {
    // Best-effort cleanup; anything left is still private and age-pruned later.
    try {
      await staging.delete(recursive: true);
    } on FileSystemException {
      // Already purged by Android or temporarily in use by the installer.
    }
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
