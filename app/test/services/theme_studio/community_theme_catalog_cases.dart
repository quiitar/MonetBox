import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:lxbox/services/theme_studio/community_theme_catalog.dart';
import 'theme_wav_cases.dart' show makeWav;

final root = Directory.current.path.endsWith('/app')
    ? Directory('test/fixtures/theme_studio')
    : Directory('app/test/fixtures/theme_studio');
final index = File('${root.path}/catalog/catalog.json').readAsBytesSync();
final package = File('${root.path}/harbor-glass.monettheme').readAsBytesSync();
final preview = File('${root.path}/catalog/preview.png').readAsBytesSync();
final v2 = File(
  '${root.path}/harbor-glass-studio-v2.monettheme',
).readAsBytesSync();
// Exact public v1 gallery metadata fetched from the owner's community-themes
// main. Its pinned package and preview hashes match the existing v1 fixtures.
final currentIndex = File(
  '${root.path}/catalog/catalog-agpl-current.json',
).readAsBytesSync();
const currentPin = '4923fd2837685a94614b9a992e50d3997f783a54';
const pin = '5afc9b6d90bc9601f3e48c952dd218628eaf8180';
const otherPin = '5f55c34dc4b7698833f09bfd96c617162e7282c9';

void check(bool condition, String reason) {
  if (!condition) throw StateError(reason);
}

Map<String, dynamic> fresh() =>
    jsonDecode(utf8.decode(index)) as Map<String, dynamic>;
Map<String, dynamic> entry(Map<String, dynamic> data) =>
    (data['themes'] as List).single as Map<String, dynamic>;

Object? sorted(Object? input) {
  if (input is Map) {
    final keys = input.keys.cast<String>().toList()..sort();
    return {for (final k in keys) k: sorted(input[k])};
  }
  if (input is List) return input.map(sorted).toList();
  return input;
}

Uint8List canonical(Object? input) => Uint8List.fromList(
  utf8.encode('${const JsonEncoder.withIndent('  ').convert(sorted(input))}\n'),
);

Future<void> rejects(
  Future<void> Function() body, [
  CommunityThemeErrorCode? code,
]) async {
  try {
    await body();
  } on CommunityThemeException catch (error) {
    if (code != null) {
      check(error.code == code, 'wrong rejection: ${error.code}');
    }
    return;
  }
  throw StateError('untrusted catalog input was accepted');
}

final requests = <Uri>[];
CommunityThemeCatalog service({
  Uint8List? bytes,
  Uint8List? manifest,
  Uint8List? image,
  String? ref,
  int indexStatus = 200,
  int assetStatus = 200,
}) => CommunityThemeCatalog(
  clientFactory: () => MockClient((req) async {
    requests.add(req.url);
    check(
      req.method == 'GET' && !req.followRedirects,
      'unsafe method/redirect',
    );
    check(
      !req.headers.containsKey('authorization') &&
          !req.headers.containsKey('cookie'),
      'private header',
    );
    if (req.url.host == 'api.github.com') {
      check(
        req.url.path == '/repos/quiitar/community-themes/git/ref/heads/main',
        'wrong ref endpoint',
      );
      return http.Response(
        jsonEncode({
          'ref': 'refs/heads/main',
          'object': {'type': 'commit', 'sha': ref ?? pin},
        }),
        200,
      );
    }
    check(req.url.host == 'raw.githubusercontent.com', 'untrusted host');
    final path = req.url.path;
    check(
      path.startsWith('/quiitar/community-themes/${ref ?? pin}/'),
      'not pinned',
    );
    if (path.endsWith('/catalog.json')) {
      return http.Response.bytes(bytes ?? index, indexStatus);
    }
    if (path.endsWith('/theme.monettheme')) {
      return http.Response.bytes(manifest ?? package, assetStatus);
    }
    if (path.endsWith('/preview.png')) {
      return http.Response.bytes(image ?? preview, assetStatus);
    }
    throw StateError('unexpected URL');
  }),
);

Future<void> main() async {
  final cases = <String, Future<void> Function()>{
    'explicit browse, pinned lazy package and preview': () async {
      requests.clear();
      final svc = service();
      check(requests.isEmpty, 'background fetch');
      final catalog = await svc.browse();
      check(
        requests.length == 2 && catalog.revision == pin,
        'browse fetch count or pin',
      );
      final item = catalog.entries.single;
      check(
        item.name == 'Harbor Glass' &&
            item.author == 'MonetBox contributors' &&
            item.license == 'MIT',
        'bad metadata',
      );
      check(
        item.previewWidth == 864 && item.previewHeight == 480,
        'bad dimensions',
      );
      final profile = await svc.fetchTheme(catalog, item);
      check(
        profile.name == item.name && profile.wireSchemaVersion == 1,
        'wrong profile',
      );
      final art = await svc.fetchPreview(catalog, item);
      check(
        sha256.convert(art).toString() == sha256.convert(preview).toString(),
        'wrong preview',
      );
      check(requests.length == 4, 'unexpected bulk network');
    },
    'actual public AGPL v1 catalog retains license and verifies pinned assets':
        () async {
          requests.clear();
          check(
            sha256.convert(currentIndex).toString() ==
                '58385ff0cf3cd2a14ce42f92f73bdb8e9bcfa06c5c4d3e2da18fd47e844f491e',
            'current public fixture drifted',
          );
          final svc = service(bytes: currentIndex, ref: currentPin);
          final snapshot = await svc.browse();
          final item = snapshot.entries.single;
          check(
            snapshot.revision == currentPin && snapshot.schemaVersion == 1,
            'actual public pin/version lost',
          );
          check(
            item.license == 'AGPL-3.0-only' && item.themeSchemaVersion == 1,
            'public license not preserved',
          );
          final profile = await svc.fetchTheme(snapshot, item);
          check(
            profile.wireSchemaVersion == 1 && profile.name == item.name,
            'current v1 package failed',
          );
          final art = await svc.fetchPreview(snapshot, item);
          check(
            sha256.convert(art).toString() ==
                'd2b760fe946bb779c7a1587a8c5a233fc3aff92fd1b26c4948142998708f32b5',
            'current preview differs',
          );
          check(
            requests.length == 4 &&
                requests
                    .skip(1)
                    .every((uri) => uri.path.contains('/$currentPin/')),
            'current assets not pinned',
          );
        },
    'license allowlist is exact, no unknown or compound SPDX metadata':
        () async {
          for (final license in <Object?>[
            'AGPL-3.0-or-later',
            'GPL-3.0-only',
            'Apache-2.0',
            'agpl-3.0-only',
            'AGPL-3.0-only ',
            'MIT OR AGPL-3.0-only',
            null,
            3,
          ]) {
            final data = fresh();
            entry(data)['license'] = license;
            await rejects(() async {
              await service(bytes: canonical(data)).browse();
            }, CommunityThemeErrorCode.invalidCatalog);
          }
        },
    'pin cannot drift and foreign entry is rejected before request': () async {
      final one = service();
      final old = await one.browse();
      final next = await service(ref: otherPin).browse();
      final before = requests.length;
      await rejects(() async {
        await one.fetchTheme(old, next.entries.single);
      }, CommunityThemeErrorCode.invalidCatalog);
      check(requests.length == before, 'foreign entry used network');
      check(
        old.revision == pin && next.revision == otherPin,
        'snapshot changed',
      );
      await one.fetchTheme(old, old.entries.single);
      check(requests.last.path.contains(pin), 'old snapshot did not pin');
    },
    'unknown version/status, extra fields, duplicate entries and path traversal':
        () async {
          for (final mutate in <void Function(Map<String, dynamic>)>[
            (x) => x['schemaVersion'] = 2,
            (x) => x['status'] = 'released',
            (x) => x['arbitrary'] = true,
            (x) => entry(x)['package']['path'] =
                'themes/harbor-glass/../theme.monettheme',
            (x) => entry(x)['preview']['path'] =
                'https://evil.invalid/preview.png',
            (x) => entry(x)['id'] = '../../private',
            (x) => entry(x)['author'] = 'https://evil.invalid',
            (x) => entry(x)['license'] = 'GPL',
            (x) => entry(x)['preview']['height'] = 961,
            (x) => entry(x)['package']['bytes'] = 1600001,
            (x) => (x['themes'] as List).add(entry(x)),
          ]) {
            final data = fresh();
            mutate(data);
            await rejects(() async {
              await service(bytes: canonical(data)).browse();
            }, CommunityThemeErrorCode.invalidCatalog);
          }
        },
    'canonical lexical form, depth and size': () async {
      for (final data in [
        Uint8List.fromList(
          utf8.encode(
            utf8
                .decode(index)
                .replaceFirst(
                  '"status": "preview"',
                  '"status": "preview", "status": "preview"',
                ),
          ),
        ),
        Uint8List.fromList(utf8.encode(jsonEncode(fresh()))),
        Uint8List.fromList(
          utf8.encode(
            utf8
                .decode(index)
                .replaceFirst('"schemaVersion": 1', '"schemaVersion": 1.0'),
          ),
        ),
        Uint8List.fromList(utf8.encode('${'[' * 200}${']' * 200}')),
        Uint8List(524289),
      ]) {
        await rejects(() async {
          await service(bytes: data).browse();
        });
      }
    },
    'wrong ref and redirects, oversized response': () async {
      await rejects(() async {
        await service(ref: '../../main').browse();
      }, CommunityThemeErrorCode.invalidCatalog);
      await rejects(() async {
        await service(indexStatus: 302).browse();
      }, CommunityThemeErrorCode.network);
      for (final declared in [true, false]) {
        final streamed = CommunityThemeCatalog(
          clientFactory: () => MockClient.streaming((req, _) async {
            if (req.url.host == 'api.github.com') {
              final bytes = utf8.encode(
                jsonEncode({
                  'ref': 'refs/heads/main',
                  'object': {'type': 'commit', 'sha': pin},
                }),
              );
              return http.StreamedResponse(Stream.value(bytes), 200);
            }
            // Actual stream, not Response.bytes (which infers content length).
            return http.StreamedResponse(
              Stream.value(declared ? index : Uint8List(524289)),
              200,
              contentLength: declared ? 9999999 : null,
            );
          }),
        );
        await rejects(() async {
          await streamed.browse();
        }, CommunityThemeErrorCode.tooLarge);
      }
      final svc = service(assetStatus: 302);
      final snap = await svc.browse();
      await rejects(() async {
        await svc.fetchTheme(snap, snap.entries.single);
      }, CommunityThemeErrorCode.network);
    },
    'full catalog bound and canonical order': () async {
      final full = fresh();
      final rows = <Map<String, dynamic>>[];
      for (var i = 0; i < 201; i++) {
        final row = entry(fresh());
        final id = 'theme-${i.toString().padLeft(3, '0')}';
        row['id'] = id;
        row['package']['path'] = 'themes/$id/theme.monettheme';
        row['preview']['path'] = 'themes/$id/preview.png';
        rows.add(row);
      }
      full['themes'] = rows.take(200).toList();
      final valid = await service(bytes: canonical(full)).browse();
      check(valid.entries.length == 200, 'legitimate maximum rejected');
      full['themes'] = rows;
      await rejects(() async {
        await service(bytes: canonical(full)).browse();
      }, CommunityThemeErrorCode.invalidCatalog);
      full['themes'] = [rows[1], rows[0]];
      await rejects(() async {
        await service(bytes: canonical(full)).browse();
      }, CommunityThemeErrorCode.invalidCatalog);
      final bad = fresh();
      entry(bad)['id'] = 'harbor-glass\n';
      entry(bad)['package']['path'] = 'themes/harbor-glass\n/theme.monettheme';
      entry(bad)['preview']['path'] = 'themes/harbor-glass\n/preview.png';
      await rejects(() async {
        await service(bytes: canonical(bad)).browse();
      }, CommunityThemeErrorCode.invalidCatalog);
    },
    'slow drip is bounded by the total deadline': () async {
      var deliveredChunks = 0;
      final svc = CommunityThemeCatalog(
        timeout: const Duration(milliseconds: 80),
        clientFactory: () => MockClient.streaming((req, _) async {
          if (req.url.host == 'api.github.com') {
            final bytes = utf8.encode(
              jsonEncode({
                'ref': 'refs/heads/main',
                'object': {'type': 'commit', 'sha': pin},
              }),
            );
            return http.StreamedResponse(Stream.value(bytes), 200);
          }
          // Every chunk arrives well before an inactivity timeout, but the
          // complete body exceeds the allowed total request duration.
          final chunks = Stream<List<int>>.periodic(
            const Duration(milliseconds: 18),
            (i) {
              deliveredChunks++;
              return index.sublist(i * 60, (i + 1) * 60);
            },
          ).take(6);
          return http.StreamedResponse(chunks, 200);
        }),
      );
      await rejects(() async {
        await svc.browse();
      }, CommunityThemeErrorCode.network);
      check(
        deliveredChunks >= 2 && deliveredChunks < 6,
        'deadline did not interrupt a genuine slow body',
      );
    },
    'package and preview hashes, sizes and canonical PNG': () async {
      final corrupt = Uint8List.fromList(package)..[package.length - 2] = 65;
      final svc = service(manifest: corrupt);
      final snap = await svc.browse();
      await rejects(() async {
        await svc.fetchTheme(snap, snap.entries.single);
      }, CommunityThemeErrorCode.integrity);
      final badImage = Uint8List.fromList(preview)..[0] = 0;
      final data = fresh();
      entry(data)['preview']['sha256'] = sha256.convert(badImage).toString();
      final imgSvc = service(bytes: canonical(data), image: badImage);
      final imgSnap = await imgSvc.browse();
      await rejects(() async {
        await imgSvc.fetchPreview(imgSnap, imgSnap.entries.single);
      }, CommunityThemeErrorCode.integrity);
    },
    'v2 preview index explicitly declares each accepted package version':
        () async {
          final data = fresh();
          data['schemaVersion'] = 2;
          final item = entry(data);
          item['themeSchemaVersion'] = 2;
          item['name'] = jsonDecode(utf8.decode(v2))['name'];
          item['package']['sha256'] = sha256.convert(v2).toString();
          item['package']['bytes'] = v2.length;
          final svc = service(bytes: canonical(data), manifest: v2);
          final snap = await svc.browse();
          check(
            snap.schemaVersion == 2 &&
                snap.entries.single.themeSchemaVersion == 2,
            'missing v2 declaration',
          );
          final profile = await svc.fetchTheme(snap, snap.entries.single);
          check(profile.wireSchemaVersion == 2, 'v2 downgraded');
          check(snap.entries.single.license == 'MIT', 'legacy v2 license lost');
          item['license'] = 'AGPL-3.0-only';
          final agpl = service(bytes: canonical(data), manifest: v2);
          final agplSnap = await agpl.browse();
          check(
            agplSnap.entries.single.license == 'AGPL-3.0-only',
            'v2 AGPL license lost',
          );
          check(
            (await agpl.fetchTheme(
                  agplSnap,
                  agplSnap.entries.single,
                )).wireSchemaVersion ==
                2,
            'AGPL v2 downgraded',
          );
          for (final invalid in [0, 3, 2.0, true, '2', 1]) {
            item['themeSchemaVersion'] = invalid;
            await rejects(() async {
              await service(bytes: canonical(data)).browse();
            }, CommunityThemeErrorCode.invalidCatalog);
          }
          item['themeSchemaVersion'] = 2;
          data['schemaVersion'] = 1;
          await rejects(() async {
            await service(bytes: canonical(data)).browse();
          }, CommunityThemeErrorCode.invalidCatalog);
        },
    'v3 preview index requires exact v3 package and version-specific cap':
        () async {
          final wave = makeWav();
          final digest = sha256.convert(wave).toString();
          final feedbackProfile =
              jsonDecode(utf8.decode(v2)) as Map<String, dynamic>;
          feedbackProfile['schemaVersion'] = 3;
          feedbackProfile['feedback'] = {
            'defaults': {
              'sound': {
                'mode': 'clip',
                'sha256': digest,
                'volumePermille': 350,
              },
            },
            'groups': {},
            'actions': {},
            'clips': {
              digest: {
                'mimeType': 'audio/wav',
                'bytes': wave.length,
                'sha256': digest,
                'sampleCount': (wave.length - 44) ~/ 2,
                'data': base64Encode(wave),
              },
            },
          };
          final raw = canonical(feedbackProfile);
          final doc = fresh();
          doc['schemaVersion'] = 3;
          final row = entry(doc);
          row['name'] = feedbackProfile['name'];
          row['themeSchemaVersion'] = 3;
          row['package']['bytes'] = raw.length;
          row['package']['sha256'] = sha256.convert(raw).toString();
          final svc = service(bytes: canonical(doc), manifest: raw);
          final snap = await svc.browse();
          check(
            snap.schemaVersion == 3 &&
                snap.entries.single.themeSchemaVersion == 3,
            'v3 explicit version',
          );
          final profile = await svc.fetchTheme(snap, snap.entries.single);
          check(
            profile.wireSchemaVersion == 3 &&
                profile.feedback.clips.length == 1,
            'v3 feedback and clip lost',
          );
          check(snap.entries.single.license == 'MIT', 'legacy v3 license lost');
          // Newly published community v3 reference entries use the current
          // AGPL policy, not the historic MIT gallery metadata.
          row['license'] = 'AGPL-3.0-only';
          final agpl = service(bytes: canonical(doc), manifest: raw);
          final agplSnap = await agpl.browse();
          check(
            agplSnap.entries.single.license == 'AGPL-3.0-only',
            'v3 AGPL license lost',
          );
          check(
            (await agpl.fetchTheme(
                  agplSnap,
                  agplSnap.entries.single,
                )).wireSchemaVersion ==
                3,
            'AGPL v3 downgraded',
          );
          // An index v3 must contain at least one v3 package, every entry is typed.
          row['themeSchemaVersion'] = 2;
          await rejects(() async {
            await service(bytes: canonical(doc)).browse();
          }, CommunityThemeErrorCode.invalidCatalog);
          row['themeSchemaVersion'] = 3;
          doc['schemaVersion'] = 2;
          await rejects(() async {
            await service(bytes: canonical(doc)).browse();
          }, CommunityThemeErrorCode.invalidCatalog);
          doc['schemaVersion'] = 3;
          row['package']['bytes'] = 4194304;
          final maximum = await service(bytes: canonical(doc)).browse();
          check(
            maximum.entries.single.packageBytes == 4194304,
            'v3 legal cap rejected',
          );
          row['package']['bytes'] = 4194305;
          await rejects(() async {
            await service(bytes: canonical(doc)).browse();
          }, CommunityThemeErrorCode.invalidCatalog);
        },
    'catalog cannot mislabel name or advertise a v2 package as v1': () async {
      final data = fresh();
      entry(data)['name'] = 'Different name';
      final svc = service(bytes: canonical(data));
      final snap = await svc.browse();
      await rejects(() async {
        await svc.fetchTheme(snap, snap.entries.single);
      }, CommunityThemeErrorCode.integrity);
      final extended = fresh();
      entry(extended)['package']['sha256'] = sha256.convert(v2).toString();
      entry(extended)['package']['bytes'] = v2.length;
      final ver = service(bytes: canonical(extended), manifest: v2);
      final selected = await ver.browse();
      await rejects(() async {
        await ver.fetchTheme(selected, selected.entries.single);
      }, CommunityThemeErrorCode.integrity);
    },
  };
  for (final row in cases.entries) {
    await row.value();
    stdout.writeln('PASS ${row.key}');
  }
  stdout.writeln('${cases.length}/${cases.length} catalog cases passed');
}
