import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/services/ota/github_ota_download.dart';
import 'package:lxbox/services/ota/github_ota_release.dart';

void main() {
  const tag = 'v2.28.0';
  const name = 'LxBox-$tag-arm64-v8a.apk';
  const base = '$githubOtaReleases/download/$tag';
  final bytes = [1, 2, 3, 4];
  final digest = sha256.convert(bytes).toString();
  late Directory cache;

  GitHubOtaRelease release({bool sidecar = false}) => GitHubOtaRelease.parse({
    'tag_name': tag,
    'html_url': githubOtaReleasePage(tag),
    'draft': false,
    'prerelease': false,
    'assets': [
      {
        'name': name,
        'state': 'uploaded',
        'size': bytes.length,
        'browser_download_url': '$base/$name',
        if (!sidecar) 'digest': 'sha256:$digest',
      },
      if (sidecar)
        {
          'name': 'checksums.txt',
          'state': 'uploaded',
          'size': 100,
          'browser_download_url': '$base/checksums.txt',
        },
    ],
  })!;

  Future<File> fetch(
    GitHubOtaRelease release,
    Future<http.Response> Function(http.Request) handler,
  ) => GitHubOtaDownload(
    client: MockClient(handler),
    cacheDirectory: () async => cache,
  ).fetch(release, release.selectAsset(['arm64-v8a'])!);

  setUp(() async => cache = await Directory.systemTemp.createTemp('lxbox_ota'));
  tearDown(() async => cache.delete(recursive: true));

  test(
    'verifies digest and follows only canonical GitHub CDN redirects',
    () async {
      final urls = <Uri>[];
      final file = await fetch(release(), (request) async {
        urls.add(request.url);
        if (request.url.host == 'github.com') {
          return http.Response(
            '',
            302,
            headers: {
              'location':
                  'https://release-assets.githubusercontent.com/object?signed=1',
            },
          );
        }
        return http.Response.bytes(bytes, 200);
      });
      expect(await file.readAsBytes(), bytes);
      expect(file.path, endsWith('/$name'));
      expect(urls.map((u) => u.host), [
        'github.com',
        'release-assets.githubusercontent.com',
      ]);
    },
  );

  test('rejects cross-origin redirects without touching destination', () async {
    final hosts = <String>[];
    await expectLater(
      fetch(release(), (request) async {
        hosts.add(request.url.host);
        return http.Response(
          '',
          302,
          headers: {
            'location':
                'https://release-assets.githubusercontent.com.evil.test/1',
          },
        );
      }),
      throwsA(
        isA<OtaDownloadFailure>().having(
          (e) => e.problem,
          'problem',
          OtaDownloadProblem.integrity,
        ),
      ),
    );
    expect(hosts, ['github.com']);
  });

  test('deletes staged files on a digest mismatch', () async {
    await expectLater(
      fetch(release(), (_) async => http.Response.bytes([4, 3, 2, 1], 200)),
      throwsA(
        isA<OtaDownloadFailure>().having(
          (e) => e.problem,
          'problem',
          OtaDownloadProblem.integrity,
        ),
      ),
    );
    expect(
      await cache
          .list(recursive: true)
          .where((entity) => entity is File)
          .toList(),
      isEmpty,
    );
  });

  test('rejects shorter or larger APKs before using them', () async {
    for (final body in [
      [1],
      [1, 2, 3, 4, 5],
    ]) {
      await expectLater(
        fetch(release(), (_) async => http.Response.bytes(body, 200)),
        throwsA(
          isA<OtaDownloadFailure>().having(
            (e) => e.problem,
            'problem',
            OtaDownloadProblem.integrity,
          ),
        ),
      );
    }
  });

  test(
    'verifies a legacy release using its canonical checksums asset',
    () async {
      final file = await fetch(release(sidecar: true), (request) async {
        if (request.url.path.endsWith('/checksums.txt')) {
          return http.Response('$digest  $name\n', 200);
        }
        return http.Response.bytes(bytes, 200);
      });
      expect(await file.readAsBytes(), bytes);
    },
  );
}
