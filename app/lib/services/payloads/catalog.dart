import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

const communityPayloadAsset = 'assets/community_payloads.json';
const identityHeaderNames = {
  'User-Agent',
  'x-hwid',
  'x-device-os',
  'x-ver-os',
  'x-device-model',
};
const _maxBundleBytes = 1024 * 1024;
final _id = RegExp(r'^[a-z0-9][a-z0-9._-]{2,63}$');
final _scheme = RegExp(r'^[a-z][a-z0-9+.-]{1,31}$');
final _version = RegExp(r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$');
final _preset = RegExp(r'^[a-z0-9][a-z0-9._-]{1,63}$');
final _template = RegExp(
  r'^(?:[A-Za-z0-9 ._/,;()+=@-]|\{\{(?:app_version|app_build|hwid_md5_32|hwid_uuid|device_os|ver_os|android_ver|device_model|locale|timezone)\}\})+$',
);
final _placeholder = RegExp(r'\{\{([a-z0-9_]+)\}\}');

// Dart's IO client accepts ASCII and Latin-1 header values. Exclude controls,
// including line breaks, before handing user or catalog data to the client.
bool isIdentityHeaderValue(String value) =>
    value.length <= 256 &&
    value.codeUnits.every(
      (c) => (c >= 32 && c <= 126) || (c >= 160 && c <= 255),
    );

bool _matches(Object? value, RegExp pattern) =>
    value is String && pattern.matchAsPrefix(value)?.end == value.length;

bool _keys(
  Map<String, dynamic> map,
  Set<String> required, [
  Set<String> optional = const {},
]) =>
    map.keys.toSet().containsAll(required) &&
    map.keys.every((key) => required.contains(key) || optional.contains(key));

bool _label(Object? value) =>
    value is String && value.trim().isNotEmpty && value.runes.length <= 80;

class CommunityPayload {
  const CommunityPayload._(
    this.id,
    this.name,
    this.author,
    this.version,
    this.schemes,
    this.headerTemplates,
  );

  final String id;
  final String name;
  final String author;
  final String version;
  final List<String> schemes;
  final Map<String, String> headerTemplates;

  factory CommunityPayload._parse(Object? value) {
    if (value is! Map<String, dynamic> ||
        !_keys(
          value,
          {
            'schema_version',
            'id',
            'name',
            'author',
            'version',
            'deeplink_schemes',
            'request',
            'parser',
          },
          {'dpi_preset_ref'},
        ) ||
        value['schema_version'] is! int ||
        value['schema_version'] != 1 ||
        !_matches(value['id'], _id) ||
        !_label(value['name']) ||
        !_label(value['author']) ||
        !_matches(value['version'], _version) ||
        (value['version'] as String).length > 64 ||
        (value.containsKey('dpi_preset_ref') &&
            !_matches(value['dpi_preset_ref'], _preset))) {
      throw const FormatException('Invalid community adapter');
    }
    final schemes = value['deeplink_schemes'];
    final request = value['request'];
    final parser = value['parser'];
    if (schemes is! List ||
        schemes.isEmpty ||
        schemes.length > 8 ||
        schemes.toSet().length != schemes.length ||
        schemes.any((scheme) => !_matches(scheme, _scheme)) ||
        request is! Map<String, dynamic> ||
        !_keys(request, {'headers'}) ||
        parser is! Map<String, dynamic> ||
        !_keys(parser, {'exclude_name_regex'}) ||
        parser['exclude_name_regex'] != null) {
      throw const FormatException('Invalid community adapter options');
    }
    final headers = request['headers'];
    if (headers is! Map<String, dynamic> ||
        headers.isEmpty ||
        !headers.entries.every(
          (e) =>
              identityHeaderNames.contains(e.key) &&
              e.value is String &&
              (e.value as String).length <= 256 &&
              _matches(e.value, _template),
        )) {
      throw const FormatException('Invalid community adapter headers');
    }
    return CommunityPayload._(
      value['id'] as String,
      value['name'] as String,
      value['author'] as String,
      value['version'] as String,
      List.unmodifiable(schemes),
      Map.unmodifiable(headers.cast<String, String>()),
    );
  }

  Map<String, String> renderHeaders(Map<String, String> placeholders, {
    bool includeDeviceHeaders = true,
  }) {
    final result = <String, String>{};
    for (final entry in headerTemplates.entries) {
      if (!includeDeviceHeaders && entry.key != 'User-Agent') continue;
      final value = entry.value.replaceAllMapped(
        _placeholder,
        (match) => placeholders[match[1]] ?? '',
      );
      if (!isIdentityHeaderValue(value)) {
        throw const FormatException('Invalid device profile header');
      }
      if (value.isNotEmpty) result[entry.key] = value;
    }
    return result;
  }
}

enum PayloadCatalogSource { bundled, github, jsdelivr, cached }

class PayloadCatalog {
  PayloadCatalog._(this.payloads, this.source, this.updatedAt);
  final Map<String, CommunityPayload> payloads;
  final PayloadCatalogSource source;
  final DateTime? updatedAt;
  static const schemaVersion = 1;

  factory PayloadCatalog.parse(
    List<int> bytes, {
    PayloadCatalogSource source = PayloadCatalogSource.bundled,
    DateTime? updatedAt,
  }) {
    if (bytes.length > _maxBundleBytes) {
      throw const FormatException('Community catalog is too large');
    }
    final value = jsonDecode(utf8.decode(bytes));
    if (value is! Map<String, dynamic> ||
        !_keys(value, {'schema_version', 'payloads'}) ||
        value['schema_version'] is! int ||
        value['schema_version'] != schemaVersion) {
      throw const FormatException('Unsupported community catalog');
    }
    final entries = value['payloads'];
    if (entries is! List || entries.isEmpty || entries.length > 256) {
      throw const FormatException('Invalid community catalog');
    }
    final payloads = <String, CommunityPayload>{};
    for (final entry in entries) {
      final payload = CommunityPayload._parse(entry);
      if (payloads.containsKey(payload.id)) {
        throw const FormatException('Duplicate community adapter');
      }
      payloads[payload.id] = payload;
    }
    return PayloadCatalog._(Map.unmodifiable(payloads), source, updatedAt);
  }
}

class PayloadCatalogStore {
  PayloadCatalogStore._();
  static final instance = PayloadCatalogStore._();

  static final _sources = [
    Uri.https(
      'raw.githubusercontent.com',
      '/quiitar/community-payloads/dist/bundle.json',
    ),
    Uri.https(
      'cdn.jsdelivr.net',
      '/gh/quiitar/community-payloads@dist/bundle.json',
    ),
  ];
  Future<PayloadCatalog>? _refresh;

  Future<File> _cacheFile() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/community_payloads.json');
  }

  Future<PayloadCatalog> load() async {
    try {
      final file = await _cacheFile();
      if (await file.length() <= 2 * _maxBundleBytes) {
        final text = await file.readAsString();
        final cached = jsonDecode(text);
        if (cached case {
          'bundle': final String bundle,
          'source': final String source,
          'updated_at': final String timestamp,
        }) {
          final origin = PayloadCatalogSource.values.firstWhere(
            (item) => item.name == source,
            orElse: () => PayloadCatalogSource.cached,
          );
          return PayloadCatalog.parse(
            utf8.encode(bundle),
            source: origin,
            updatedAt: DateTime.tryParse(timestamp),
          );
        }
        return PayloadCatalog.parse(
          utf8.encode(text),
          source: PayloadCatalogSource.cached,
        );
      }
    } on FileSystemException {
      // The first launch is served by the bundled copy.
    } on FormatException {
      // A broken cache cannot prevent offline import.
    } on MissingPluginException {
      // The asset is sufficient in contexts without a storage channel.
    }
    final asset = await rootBundle.load(communityPayloadAsset);
    return PayloadCatalog.parse(
      asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
    );
  }

  Future<PayloadCatalog> refresh() =>
      _refresh ??= _download().whenComplete(() => _refresh = null);

  Future<PayloadCatalog> _download() async {
    for (final (index, uri) in _sources.indexed) {
      final client = http.Client();
      try {
        final bytes = await _readCatalog(
          client,
          uri,
        ).timeout(const Duration(seconds: 10));
        final source = index == 0
            ? PayloadCatalogSource.github
            : PayloadCatalogSource.jsdelivr;
        final updatedAt = DateTime.now();
        final catalog = PayloadCatalog.parse(
          bytes,
          source: source,
          updatedAt: updatedAt,
        );
        final target = await _cacheFile();
        final pending = await target.parent.createTemp('payload-catalog-');
        try {
          final file = File('${pending.path}/bundle.json');
          await file.writeAsString(
            jsonEncode({
              'bundle': utf8.decode(bytes),
              'source': source.name,
              'updated_at': updatedAt.toUtc().toIso8601String(),
            }),
            flush: true,
          );
          await file.rename(target.path);
        } finally {
          await pending.delete(recursive: true);
        }
        return catalog;
      } on Exception {
        // Try the mirror while keeping the last complete catalog available.
      } finally {
        client.close();
      }
    }
    throw const HttpException('Could not update the community catalog');
  }

  Future<List<int>> _readCatalog(http.Client client, Uri uri) async {
    final request = http.Request('GET', uri)..followRedirects = false;
    final response = await client.send(request);
    if (response.statusCode != 200 ||
        (response.contentLength ?? 0) > _maxBundleBytes) {
      throw const HttpException('Invalid community catalog response');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > _maxBundleBytes) {
        throw const FormatException('Community catalog is too large');
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }
}
