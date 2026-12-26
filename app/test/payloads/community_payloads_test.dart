import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/models/codec/source_record.dart';
import 'package:lxbox/models/node_spec.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/services/payloads/catalog.dart';
import 'package:lxbox/services/payloads/device_profile.dart';
import 'package:lxbox/services/payloads/happ_link.dart';
import 'package:lxbox/services/payloads/request_redirects.dart';
import 'package:lxbox/services/subscription/sources.dart';

import '../parser/engine_test_setup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadEngineSections);
  setUp(() => fetchBackoffsForTesting = const [Duration.zero, Duration.zero]);
  tearDown(() => fetchBackoffsForTesting = null);

  test(
    'bundled catalog contains full adapters and rejects injected options',
    () async {
      final text = await rootBundle.loadString(communityPayloadAsset);
      final catalog = PayloadCatalog.parse(utf8.encode(text));
      expect(catalog.payloads['forward-vpn']?.schemes, ['happ']);

      final document = jsonDecode(text) as Map<String, dynamic>;
      final payload =
          (document['payloads'] as List).first as Map<String, dynamic>;
      final headers = payload['request']['headers'] as Map<String, dynamic>;
      headers['Host'] = 'another.example';
      expect(
        () => PayloadCatalog.parse(utf8.encode(jsonEncode(document))),
        throwsFormatException,
      );
      headers.remove('Host');
      headers['User-Agent'] = 'Allowed\r\nX-injected: yes';
      expect(
        () => PayloadCatalog.parse(utf8.encode(jsonEncode(document))),
        throwsFormatException,
      );
      headers['User-Agent'] = 'Valid/1';
      payload['url'] = 'https://another.example';
      expect(
        () => PayloadCatalog.parse(utf8.encode(jsonEncode(document))),
        throwsFormatException,
      );
      payload.remove('url');
      payload['parser']['exclude_name_regex'] = '.*';
      expect(
        () => PayloadCatalog.parse(utf8.encode(jsonEncode(document))),
        throwsFormatException,
      );
    },
  );

  test(
    'device profile preserves imported HWID verbatim and generates 32 hex characters',
    () {
      const profile = SubscriptionIdentityOverride(
        hwid: 'server-ID-ABC',
        deviceOs: 'Android',
        verOs: '15',
        deviceModel: 'Pixel',
        userAgent: 'Happ/3.8.0/android',
        sendHwid: true,
      );
      expect(importDeviceProfile(exportDeviceProfile(profile)), profile);
      final generated = generateDeviceHwid();
      expect(generated, matches(RegExp(r'^[a-f0-9]{32}$')));
      expect(generateDeviceHwid(), isNot(generated));
      expect(
        () => importDeviceProfile(
          exportDeviceProfile(profile.copyWith(hwid: 'bad\r\nvalue')),
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'Forward sends the chosen HTTP identity and leaves nodes and metadata intact',
    () async {
      const uuid1 = '550e8400-e29b-41d4-a716-446655440000';
      const uuid2 = '650e8400-e29b-41d4-a716-446655440000';
      final client = MockClient((request) async {
        expect(request.url, Uri.parse('https://vpn.example/sub'));
        expect(request.headers['user-agent'], 'Happ/3.8.0/android');
        expect(
          request.headers['x-hwid'],
          '7A86C08E-7DBE-4762-9A5C-F02772919DEE',
        );
        expect(request.headers['x-device-os'], 'Android');
        expect(request.headers['x-ver-os'], '14');
        expect(request.headers['x-device-model'], 'My server');
        return http.Response(
          'vless://$uuid1@vpn1.example:443#VPN%20Basic\n'
          'vless://$uuid2@vpn2.example:443#Premium',
          200,
          headers: {
            'profile-title': 'Forward',
            'profile-update-interval': '24',
            'subscription-userinfo':
                'upload=8; download=24; total=256; expire=1900000000',
          },
        );
      });
      final result = await parseFromSource(
        const UrlSource(
          'https://vpn.example/sub',
          payloadId: 'forward-vpn',
          identity: SubscriptionIdentityOverride(
            hwid: '7A86C08E-7DBE-4762-9A5C-F02772919DEE',
            sendHwid: true,
            verOs: '14',
            deviceModel: 'My server',
          ),
        ),
        client: client,
      );
      expect(result.nodes.whereType<VlessSpec>().map((node) => node.uuid), [
        uuid1,
        uuid2,
      ]);
      expect(result.meta?.profileTitle, 'Forward');
      expect(result.meta?.updateIntervalHours, 24);
      expect(result.meta?.totalBytes, 256);
      expect(result.meta?.expireTimestamp, 1900000000);
    },
  );

  test(
    'cross-origin redirect waits for explicit trust and strips original Basic auth',
    () async {
      final visited = <String>[];
      final client = MockClient((request) async {
        visited.add(request.url.host);
        expect(request.followRedirects, isFalse);
        if (request.url.host == 'vpn.example') {
          expect(request.headers['authorization'], startsWith('Basic '));
          return http.Response(
            '',
            302,
            headers: {'location': 'https://cdn.example/new'},
          );
        }
        expect(request.headers['authorization'], isNull);
        expect(request.headers['x-hwid'], 'same-device');
        return http.Response('body', 200);
      });
      const url = 'https://user:pass@vpn.example/sub';
      const identity = SubscriptionIdentityOverride(
        hwid: 'same-device',
        sendHwid: true,
      );
      await expectLater(
        fetchRaw(const UrlSource(url, identity: identity), client: client),
        throwsA(
          isA<SubscriptionRedirectBlocked>().having(
            (error) => error.origin,
            'origin',
            'https://cdn.example',
          ),
        ),
      );
      expect(visited, ['vpn.example']);
      final approved = await fetchRaw(
        UrlSource(
          url,
          identity: identity,
          confirmRedirect: (origin) async =>
              origin.origin == 'https://cdn.example',
        ),
        client: client,
      );
      expect(approved.trustedRedirectOrigins, ['https://cdn.example']);
      final scheduled = await fetchRaw(
        UrlSource(
          url,
          identity: identity,
          trustedRedirectOrigins: approved.trustedRedirectOrigins,
        ),
        client: client,
      );
      expect(scheduled.body, 'body');
      expect(visited, [
        'vpn.example',
        'vpn.example',
        'cdn.example',
        'vpn.example',
        'cdn.example',
      ]);
    },
  );

  test(
    'same-origin redirects work and downgrade is blocked even with confirmation',
    () async {
      var confirmations = 0;
      final client = MockClient(
        (request) async => request.url.path == '/start'
            ? http.Response('', 302, headers: {'location': '/next'})
            : http.Response(
                '',
                302,
                headers: {'location': 'http://vpn.example/unsafe'},
              ),
      );
      await expectLater(
        fetchRaw(
          UrlSource(
            'https://vpn.example/start',
            confirmRedirect: (_) async {
              confirmations++;
              return true;
            },
          ),
          client: client,
        ),
        throwsException,
      );
      expect(confirmations, 0);
    },
  );

  test(
    'source storage round-trips the adapter and local redirect approval',
    () {
    final source = SubscriptionServers(
        id: 'my-source',
        name: 'My VPN',
      enabled: true,
      tagPrefix: '',
      detourPolicy: DetourPolicy.defaults,
        url: 'https://vpn.example/sub',
        payloadId: 'forward-vpn',
        trustedRedirectOrigins: ['https://cdn.example'],
        blockedRedirectOrigin: 'https://other.example',
      );
      final decoded = sourceFromRecord(sourceToRecord(source)).value;
      expect(decoded, source);
      expect(
        source.copyWith(url: 'https://new.example/sub').trustedRedirectOrigins,
        isEmpty,
      );
    },
  );

  test(
    'Happ URLs support encoded queries and report encrypted links separately',
    () {
      const url = 'https://vpn.example/sub?token=a%2Bb%2Fz&name=a+b';
      expect(
        parseHappSubscriptionLink('happ://add/${Uri.encodeComponent(url)}'),
        url,
      );
      expect(parseHappSubscriptionLink('happ://add/$url'), url);
      expect(
        () => parseHappSubscriptionLink('happ://add/file%3A%2F%2Fetc%2Fpasswd'),
        throwsA(isA<HappLinkException>()),
      );
      expect(
        () => parseHappSubscriptionLink('happ://crypt5/ciphertext'),
        throwsA(
          isA<HappLinkException>().having(
            (error) => error.encrypted,
            'encrypted',
            true,
          ),
        ),
      );
    },
  );
}
