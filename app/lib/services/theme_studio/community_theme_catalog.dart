import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../../models/theme_profile.dart';
import 'canonical_png.dart';
import 'portable_theme_codec.dart';
import 'strict_theme_json.dart';
import 'theme_text.dart';

/// Stable, localizable failures. Never surface response bodies, URLs, schema
/// values, provider settings, or exception messages from the transport.
enum CommunityThemeErrorCode { network, tooLarge, invalidCatalog, integrity }

final class CommunityThemeException implements Exception {
  const CommunityThemeException(this.code);
  final CommunityThemeErrorCode code;
  @override
  String toString() => 'CommunityThemeException(${code.name})';
}

final class _Asset {
  const _Asset(this.path, this.bytes, this.sha256);
  final String path, sha256;
  final int bytes;
}

/// An entry belongs to a single immutable reviewed catalog snapshot. Its
/// author is display metadata, not proof of identity.
final class CommunityThemeEntry {
  const CommunityThemeEntry._(
    this.id,
    this.name,
    this.author,
    this.license,
    this.themeSchemaVersion,
    this._package,
    this._preview,
    this.previewWidth,
    this.previewHeight,
  );
  final String id, name, author, license;
  final int themeSchemaVersion;
  final _Asset _package, _preview;
  final int previewWidth, previewHeight;
  int get packageBytes => _package.bytes;
  int get previewBytes => _preview.bytes;
}

final class CommunityThemeSnapshot {
  CommunityThemeSnapshot._(
    this.revision,
    this.schemaVersion,
    List<CommunityThemeEntry> entries,
  ) : entries = List.unmodifiable(entries);

  /// Git commit, not a mutable branch name. All subsequent requests use it.
  final String revision;
  final int schemaVersion;
  final List<CommunityThemeEntry> entries;
  bool get isPreview => true;
}

/// Explicitly user-driven browse and fetch only. Construction is offline.
/// No account, VPN or subscription state is accessed; the only allowed
/// network destinations and paths are hardcoded. Images are fetched lazily
/// and verified before rendering. Neither download nor preview saves/applies.
final class CommunityThemeCatalog {
  CommunityThemeCatalog({
    http.Client Function()? clientFactory,
    this.timeout = const Duration(seconds: 12),
  }) : _clientFactory = clientFactory ?? http.Client.new;
  final http.Client Function() _clientFactory;
  final Duration timeout;
  static const repository = 'quiitar/community-themes';
  static const _refLimit = 16384;
  static const _indexLimit = 524288;
  static const _entryLimit = 200;
  static final _sha = RegExp(r'^[0-9a-f]{64}$');
  static final _commit = RegExp(r'^[0-9a-f]{40}$');
  static final _slug = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

  Future<CommunityThemeSnapshot> browse() => _withClient((client) async {
    final ref = await _read(
      client,
      Uri.https('api.github.com', '/repos/$repository/git/ref/heads/main'),
      _refLimit,
      accept: 'application/vnd.github+json',
    );
    final revision = _refRevision(ref);
    final raw = await _read(
      client,
      _raw(revision, 'catalog.json'),
      _indexLimit,
    );
    return Isolate.run(() => _parseIndex(raw, revision));
  });

  Future<ThemeProfile> fetchTheme(
    CommunityThemeSnapshot snapshot,
    CommunityThemeEntry entry,
  ) async {
    _checkMember(snapshot, entry);
    final bytes = await _withClient(
      (client) => _verifiedAsset(client, snapshot, entry._package),
    );
    try {
      final profile = await PortableThemeCodec.decode(bytes);
      // A v1 index implies version 1 for every entry. A v2/v3 preview index
      // requires the version of every package to be declared explicitly.
      if (profile.wireSchemaVersion != entry.themeSchemaVersion ||
          profile.name != entry.name) {
        _integrity();
      }
      return profile;
    } on CommunityThemeException {
      rethrow;
    } catch (_) {
      _integrity();
    }
  }

  /// Verified canonical gallery preview bytes, not a theme background.
  /// The interface can render MemoryImage after receiving this byte copy.
  Future<Uint8List> fetchPreview(
    CommunityThemeSnapshot snapshot,
    CommunityThemeEntry entry,
  ) async {
    _checkMember(snapshot, entry);
    final bytes = await _withClient(
      (client) => _verifiedAsset(client, snapshot, entry._preview),
    );
    try {
      final info = await Isolate.run(
        () => CanonicalPng.validate(
          bytes,
          byteLimit: CanonicalPng.previewMaxBytes,
          sideLimit: CanonicalPng.previewMaxSide,
          pixelLimit: CanonicalPng.previewMaxPixels,
        ),
      );
      if (info.width != entry.previewWidth ||
          info.height != entry.previewHeight) {
        _integrity();
      }
      return bytes.asUnmodifiableView();
    } on CommunityThemeException {
      rethrow;
    } catch (_) {
      _integrity();
    }
  }

  static void _checkMember(
    CommunityThemeSnapshot snapshot,
    CommunityThemeEntry entry,
  ) {
    if (!snapshot.entries.contains(entry) ||
        !_commit.hasMatch(snapshot.revision)) {
      _invalid();
    }
  }

  static Uri _raw(String rev, String path) =>
      Uri.https('raw.githubusercontent.com', '/$repository/$rev/$path');

  Future<T> _withClient<T>(Future<T> Function(http.Client) body) async {
    final client = _clientFactory();
    try {
      return await body(client);
    } on CommunityThemeException {
      rethrow;
    } catch (_) {
      throw const CommunityThemeException(CommunityThemeErrorCode.network);
    } finally {
      client.close();
    }
  }

  Future<Uint8List> _verifiedAsset(
    http.Client client,
    CommunityThemeSnapshot snapshot,
    _Asset asset,
  ) async {
    final bytes = await _read(
      client,
      _raw(snapshot.revision, asset.path),
      asset.bytes,
    );
    if (bytes.length != asset.bytes) _integrity();
    final digest = await Isolate.run(() => sha256.convert(bytes).toString());
    if (digest != asset.sha256) _integrity();
    return bytes;
  }

  Future<Uint8List> _read(
    http.Client client,
    Uri uri,
    int maximum, {
    String accept = '*/*',
  }) async {
    final elapsed = Stopwatch()..start();
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['Accept'] = accept
      ..headers['Accept-Encoding'] = 'identity';
    final response = await client.send(request).timeout(timeout);
    if (response.statusCode != 200) {
      // No redirect, even to another GitHub URL. No raw error body is read.
      throw const CommunityThemeException(CommunityThemeErrorCode.network);
    }
    final contentLength = response.contentLength;
    if (contentLength != null && contentLength > maximum) _large();
    final output = BytesBuilder(copy: false);
    final iterator = StreamIterator(response.stream);
    try {
      // Total deadline, not merely an inactivity timeout: slow drip is bounded.
      while (true) {
        final remaining = timeout - elapsed.elapsed;
        if (remaining <= Duration.zero) {
          throw const CommunityThemeException(CommunityThemeErrorCode.network);
        }
        if (!await iterator.moveNext().timeout(remaining)) break;
        final chunk = iterator.current;
        if (chunk.length > maximum - output.length) _large();
        output.add(chunk);
      }
    } finally {
      try {
        await iterator.cancel().timeout(const Duration(milliseconds: 250));
      } on TimeoutException {
        // The per-operation client is closed by _withClient in all cases.
      }
    }
    if (output.isEmpty ||
        (contentLength != null && contentLength != output.length)) {
      throw const CommunityThemeException(CommunityThemeErrorCode.network);
    }
    return output.takeBytes();
  }

  static String _refRevision(Uint8List bytes) {
    try {
      final obj = parseStrictThemeJson(bytes);
      final target = obj['object'];
      if (obj['ref'] != 'refs/heads/main' ||
          target is! Map ||
          target['type'] != 'commit' ||
          target['sha'] is! String) {
        _invalid();
      }
      final sha = target['sha'] as String;
      if (!_commit.hasMatch(sha) || sha.length != 40) _invalid();
      return sha;
    } on CommunityThemeException {
      rethrow;
    } catch (_) {
      _invalid();
    }
  }

  static CommunityThemeSnapshot _parseIndex(Uint8List bytes, String revision) {
    try {
      if (bytes.isEmpty || bytes.length > _indexLimit) _large();
      if (bytes.length >= 3 &&
          bytes[0] == 0xef &&
          bytes[1] == 0xbb &&
          bytes[2] == 0xbf) {
        _invalid();
      }
      final text = utf8.decode(bytes, allowMalformed: false);
      _guardJson(text);
      final raw = jsonDecode(text);
      final doc = _object(raw, const {
        'format',
        'schemaVersion',
        'status',
        'themes',
      });
      final version = doc['schemaVersion'];
      if (doc['format'] != 'monetbox.theme-catalog' ||
          version is! int ||
          (version < 1 || version > 3) ||
          doc['status'] != 'preview') {
        _invalid();
      }
      final entries = doc['themes'];
      if (entries is! List || entries.length > _entryLimit) _invalid();
      final result = <CommunityThemeEntry>[];
      String? lastId;
      var highestThemeVersion = 1;
      for (final rawEntry in entries) {
        final item = _object(rawEntry, {
          'id',
          'name',
          'author',
          'license',
          'package',
          'preview',
          if (version >= 2) 'themeSchemaVersion',
        });
        final themeVersion = version == 1
            ? 1
            : _integer(item['themeSchemaVersion'], version);
        if (themeVersion > highestThemeVersion) {
          highestThemeVersion = themeVersion;
        }
        final id = _string(item['id']);
        if (id.length > 64 ||
            _slug.firstMatch(id)?.end != id.length ||
            (lastId != null && id.compareTo(lastId) <= 0)) {
          _invalid();
        }
        lastId = id;
        final name = _string(item['name']);
        final author = _string(item['author']);
        validateThemeName(name);
        validateThemeName(author, maxScalars: 80);
        // Published legacy catalogs use MIT; the current gallery explicitly
        // declares AGPL-3.0-only. Preserve the reviewed wire license, and
        // reject every other license expression rather than guessing.
        final license = _string(item['license']);
        if (license != 'MIT' && license != 'AGPL-3.0-only') _invalid();
        final pkg = _object(item['package'], const {'path', 'bytes', 'sha256'});
        final art = _object(item['preview'], const {
          'path',
          'bytes',
          'sha256',
          'width',
          'height',
        });
        final package = _parseAsset(
          pkg,
          'themes/$id/theme.monettheme',
          themeVersion == ThemeProfile.feedbackSchemaVersion
              ? ThemeProfile.maxFeedbackManifestBytes
              : ThemeProfile.maxManifestBytes,
        );
        final preview = _parseAsset(
          art,
          'themes/$id/preview.png',
          CanonicalPng.previewMaxBytes,
        );
        final width = _integer(art['width'], CanonicalPng.previewMaxSide);
        final height = _integer(art['height'], CanonicalPng.previewMaxSide);
        if (width * height > CanonicalPng.previewMaxPixels) _invalid();
        result.add(
          CommunityThemeEntry._(
            id,
            name,
            author,
            license,
            themeVersion,
            package,
            preview,
            width,
            height,
          ),
        );
      }
      if (version != highestThemeVersion) _invalid();
      // Exact published canonical bytes are required. This rejects duplicate
      // keys (including escaped equivalents), alternate integer tokens and
      // extra whitespace without relying on jsonDecode's last-wins behavior.
      final canonical =
          '${const JsonEncoder.withIndent('  ').convert(_sort(raw))}\n';
      if (text != canonical) _invalid();
      return CommunityThemeSnapshot._(revision, version, result);
    } on CommunityThemeException {
      rethrow;
    } catch (_) {
      _invalid();
    }
  }

  /// Bound nesting and potential allocation before jsonDecode handles arrays.
  /// Structural validity and exact canonical representation are checked later.
  static void _guardJson(String text) {
    var depth = 0, tokens = 0;
    var string = false, escaped = false;
    for (final c in text.codeUnits) {
      if (string) {
        if (escaped) {
          escaped = false;
          continue;
        }
        if (c == 92) {
          escaped = true;
          continue;
        }
        if (c == 34) string = false;
        continue;
      }
      if (c == 34) {
        string = true;
        continue;
      }
      if (c == 91 || c == 123) {
        if (++depth > 8 || ++tokens > 10000) _invalid();
      } else if (c == 93 || c == 125) {
        if (--depth < 0) _invalid();
      } else if (c == 44 || c == 58) {
        if (++tokens > 10000) _invalid();
      }
    }
    if (depth != 0 || string || escaped) _invalid();
  }

  static Map<String, dynamic> _object(Object? value, Set<String> keys) {
    if (value is! Map<String, dynamic> ||
        value.length != keys.length ||
        !value.keys.every(keys.contains)) {
      _invalid();
    }
    return value;
  }

  static String _string(Object? value) {
    if (value is! String || !themeHasValidScalars(value)) _invalid();
    return value;
  }

  static int _integer(Object? value, int max) {
    if (value is! int || value < 1 || value > max) _invalid();
    return value;
  }

  static _Asset _parseAsset(Map<String, dynamic> value, String path, int cap) {
    if (value['path'] != path) _invalid();
    final digest = _string(value['sha256']);
    if (!_sha.hasMatch(digest) || digest.length != 64) _invalid();
    return _Asset(path, _integer(value['bytes'], cap), digest);
  }

  static Object? _sort(Object? value) {
    if (value is Map<String, dynamic>) {
      final keys = value.keys.toList()..sort();
      return {for (final k in keys) k: _sort(value[k])};
    }
    if (value is List) return value.map(_sort).toList();
    return value;
  }

  static Never _invalid() => throw const CommunityThemeException(
    CommunityThemeErrorCode.invalidCatalog,
  );
  static Never _integrity() =>
      throw const CommunityThemeException(CommunityThemeErrorCode.integrity);
  static Never _large() =>
      throw const CommunityThemeException(CommunityThemeErrorCode.tooLarge);
}
