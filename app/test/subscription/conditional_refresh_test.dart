// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/subscription/sources.dart';
import 'package:lxbox/services/subscription/subscription_identity.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../parser/engine_test_setup.dart';

class _LocalPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _LocalPathProvider(this.root);
  final String root;
  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
}

void main() {
  setUpAll(loadEngineSections);
  late Directory temp;
  late SubscriptionController controller;
  const url = 'https://fixture.invalid/sub';
  const firstBody =
      'vless://uuid-1@one.invalid:443#First\n'
      'vless://uuid-2@two.invalid:443#Second\n';
  const nextBody = 'vless://uuid-3@three.invalid:443#Replacement\n';
  const tag = '"revision-1"';

  SubscriptionServers record(
    String id, {
    String address = url,
    SubscriptionIdentityOverride? identity,
  }) => SubscriptionServers(
    id: id,
    name: id,
    enabled: true,
    tagPrefix: '',
    detourPolicy: DetourPolicy.defaults,
    url: address,
    identity: identity,
  );

  Future<void> start([List<SubscriptionServers>? records]) async {
    await SettingsStorage.saveServerLists(records ?? [record('s1')]);
    controller = SubscriptionController();
    await controller.init();
    await controller.rehydrationDone;
  }

  Future<bool> refresh([int index = 0]) async {
    final changed = await controller.refreshEntry(controller.entries[index]);
    await controller.lastCacheSaveForTesting;
    return changed;
  }

  SubscriptionServers current([int index = 0]) =>
      controller.entries[index].list as SubscriptionServers;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    temp = await Directory.systemTemp.createTemp('conditional_refresh_');
    await Directory('${temp.path}/support').create();
    await Directory('${temp.path}/docs').create();
    PathProviderPlatform.instance = _LocalPathProvider(temp.path);
    SettingsStorage.resetCacheForTesting();
    SubscriptionIdentity.apply(
      userAgentOverride: 'fixture-A',
      sendHwid: false,
      hwid: 'never-forward-when-disabled',
    );
    fetchBackoffsForTesting = const [Duration.zero, Duration.zero];
  });
  tearDown(() async {
    controller.dispose();
    SubscriptionIdentity.apply(
      userAgentOverride: '',
      sendHwid: false,
      hwid: '',
    );
    fetchBackoffsForTesting = null;
    await temp.delete(recursive: true);
  });

  test(
    '304 preserves accepted nodes and updates supplied response metadata',
    () async {
      await start();
      var n = 0;
      controller.httpClientForTesting = MockClient((req) async {
        n++;
        expect(req.headers['x-hwid'], isNull);
        if (n == 1) {
          expect(req.headers['if-none-match'], isNull);
          return http.Response(
            firstBody,
            200,
            headers: {
              'etag': tag,
              'subscription-userinfo': 'download=10; total=1000',
            },
          );
        }
        expect(req.headers['if-none-match'], tag);
        return http.Response(
          '',
          304,
          headers: {
            'etag': tag,
            'subscription-userinfo': 'download=20; total=1000',
          },
        );
      });
      expect(await refresh(), isTrue);
      final tags = current().nodes.map((n) => n.tag).toList();
      controller.configDirty = false;
      expect(await refresh(), isFalse);
      expect(n, 2);
      expect(current().lastUpdateStatus, UpdateStatus.ok);
      expect(current().nodes.map((n) => n.tag), tags);
      expect(current().meta?.downloadBytes, 20);
      expect(controller.configDirty, isFalse);
    },
  );

  test(
    'changed effective global profile cannot reuse a validator or old body',
    () async {
      await start();
      var n = 0;
      controller.httpClientForTesting = MockClient((req) async {
        n++;
        expect(req.headers['if-none-match'], isNull);
        if (n == 1) {
          return http.Response(firstBody, 200, headers: {'etag': tag});
        }
        expect(req.headers['user-agent'], 'fixture-B');
        return http.Response(nextBody, 200, headers: {'etag': '"revision-2"'});
      });
      expect(await refresh(), isTrue);
      SubscriptionIdentity.apply(userAgentOverride: 'fixture-B');
      expect(await refresh(), isTrue);
      expect(current().nodes, hasLength(1));
    },
  );

  test(
    'invalid/empty conditional response retains last successful state',
    () async {
      await start();
      var n = 0;
      controller.httpClientForTesting = MockClient((req) async {
        n++;
        if (n == 1) {
          return http.Response(firstBody, 200, headers: {'etag': tag});
        }
        expect(req.headers['if-none-match'], tag);
        return http.Response(
          '<html>temporary error</html>',
          200,
          headers: {'etag': '"bad-response"'},
        );
      });
      expect(await refresh(), isTrue);
      final before = current().lastUpdated;
      controller.configDirty = false;
      expect(await refresh(), isFalse);
      expect(current().lastUpdated, before);
      expect(current().nodes, hasLength(2));
      expect(current().lastUpdateStatus, UpdateStatus.failed);
      expect(controller.configDirty, isFalse);
      expect(n, 2);
    },
  );

  test(
    'conditional header remains scoped to original URI across redirects',
    () async {
      await start();
      var n = 0;
      controller.httpClientForTesting = MockClient((req) async {
        n++;
        if (n == 1) {
          return http.Response(firstBody, 200, headers: {'etag': tag});
        }
        if (req.url.path == '/sub') {
          expect(req.headers['if-none-match'], tag);
          return http.Response('', 302, headers: {'location': '/next'});
        }
        expect(req.url.path, '/next');
        expect(req.headers['if-none-match'], isNull);
        return http.Response(nextBody, 200, headers: {'etag': '"redirected"'});
      });
      expect(await refresh(), isTrue);
      expect(await refresh(), isTrue);
      expect(n, 3);
      expect(current().nodes, hasLength(1));
    },
  );

  test('no-store and Vary star never generate a conditional request', () async {
    await start();
    var n = 0;
    controller.httpClientForTesting = MockClient((req) async {
      n++;
      expect(req.headers['if-none-match'], isNull);
      return http.Response(
        firstBody,
        200,
        headers: {
          'etag': tag,
          if (n == 1) 'cache-control': 'private, no-store',
          if (n == 2) 'vary': '*',
        },
      );
    });
    expect(await refresh(), isTrue);
    expect(await refresh(), isFalse);
    expect(await refresh(), isFalse);
    expect(n, 3);
  });

  test(
    'different custom subscription entries at same URL remain separate',
    () async {
      await start([
        record(
          'a',
          identity: const SubscriptionIdentityOverride(userAgent: 'A'),
        ),
        record(
          'b',
          identity: const SubscriptionIdentityOverride(userAgent: 'B'),
        ),
      ]);
      var n = 0;
      controller.httpClientForTesting = MockClient((req) async {
        n++;
        if (n == 1) {
          expect(req.headers['user-agent'], 'A');
          expect(req.headers['if-none-match'], isNull);
          return http.Response(firstBody, 200, headers: {'etag': tag});
        }
        if (n == 2) {
          expect(req.headers['user-agent'], 'B');
          expect(req.headers['if-none-match'], isNull);
          return http.Response(
            nextBody,
            200,
            headers: {'etag': '"revision-B"'},
          );
        }
        expect(req.headers['user-agent'], 'A');
        expect(req.headers['if-none-match'], tag);
        return http.Response('', 304, headers: {'etag': tag});
      });
      expect(await refresh(0), isTrue);
      expect(await refresh(1), isTrue);
      expect(await refresh(0), isFalse);
      expect(n, 3);
      expect(current(0).lastUpdateStatus, UpdateStatus.ok);
      expect(current(0).nodes, hasLength(2));
      expect(current(1).nodes, hasLength(1));
    },
  );

  test('global profile edit discards response already in flight', () async {
    await start();
    controller.httpClientForTesting = MockClient(
      (req) async => http.Response(firstBody, 200, headers: {'etag': tag}),
    );
    expect(await refresh(), isTrue);
    final started = Completer<void>();
    final reply = Completer<http.Response>();
    controller.httpClientForTesting = MockClient((req) {
      started.complete();
      return reply.future;
    });
    final pending = refresh();
    await started.future;
    SubscriptionIdentity.apply(userAgentOverride: 'fixture-B');
    reply.complete(http.Response(nextBody, 200, headers: {'etag': '"new"'}));
    expect(await pending, isFalse);
    expect(current().nodes, hasLength(2));
    expect(current().lastUpdateStatus, UpdateStatus.ok);
  });

  test('unexpected 304 for a changed profile cannot reuse old body', () async {
    await start();
    var n = 0;
    controller.httpClientForTesting = MockClient((req) async {
      n++;
      expect(req.headers['if-none-match'], isNull);
      if (n == 1) return http.Response(firstBody, 200, headers: {'etag': tag});
      return http.Response('', 304);
    });
    expect(await refresh(), isTrue);
    SubscriptionIdentity.apply(userAgentOverride: 'fixture-B');
    expect(await refresh(), isFalse);
    expect(current().lastUpdateStatus, UpdateStatus.failed);
    expect(current().nodes, hasLength(2));
  });
  test(
    'unsolicited HTTP partial content cannot replace working subscription',
    () async {
      await start();
      var n = 0;
      controller.httpClientForTesting = MockClient((req) async {
        n++;
        if (n == 1) {
          return http.Response(firstBody, 200, headers: {'etag': tag});
        }
        return http.Response(
          nextBody,
          206,
          headers: {'etag': '"partial"', 'content-range': 'bytes 0-19/500'},
        );
      });
      expect(await refresh(), isTrue);
      final before = current().lastUpdated;
      expect(await refresh(), isFalse);
      expect(current().lastUpdated, before);
      expect(current().nodes, hasLength(2));
      expect(current().lastUpdateStatus, UpdateStatus.failed);
    },
  );

  test('changing import settings makes refresh use a full request', () async {
    await start();
    controller.httpClientForTesting = MockClient((req) async {
      expect(req.headers['if-none-match'], isNull);
      return http.Response(firstBody, 200, headers: {'etag': tag});
    });
    expect(await refresh(), isTrue);
    controller.entries.single.importRulesEnabled = false;
    expect(await refresh(), isFalse);
    expect(current().lastUpdateStatus, UpdateStatus.ok);
  });

  test('plain HTTP does not transmit a conditional validator', () async {
    await start([record('s1', address: 'http://fixture.invalid/sub')]);
    controller.httpClientForTesting = MockClient((req) async {
      expect(req.headers['if-none-match'], isNull);
      return http.Response(firstBody, 200, headers: {'etag': tag});
    });
    expect(await refresh(), isTrue);
    expect(await refresh(), isFalse);
    expect(current().lastUpdateStatus, UpdateStatus.ok);
  });
  test(
    'disabling HWID does not send its prior validator or device header',
    () async {
      await start();
      SubscriptionIdentity.apply(sendHwid: true, hwid: 'fixture-only-id');
      var n = 0;
      controller.httpClientForTesting = MockClient((req) async {
        n++;
        expect(req.headers['if-none-match'], isNull);
        if (n == 1) {
          expect(req.headers['x-hwid'], 'fixture-only-id');
          return http.Response(firstBody, 200, headers: {'etag': tag});
        }
        expect(req.headers['x-hwid'], isNull);
        return http.Response(nextBody, 200);
      });
      expect(await refresh(), isTrue);
      SubscriptionIdentity.apply(sendHwid: false);
      expect(await refresh(), isTrue);
      expect(current().nodes, hasLength(1));
    },
  );

  test('mismatched 304 entity tag forces an unconditional retry', () async {
    await start();
    var n = 0;
    final validators = <String?>[];
    controller.httpClientForTesting = MockClient((req) async {
      n++;
      validators.add(req.headers['if-none-match']);
      if (n == 1) return http.Response(firstBody, 200, headers: {'etag': tag});
      if (n == 2) {
        return http.Response('', 304, headers: {'etag': '"other-entity"'});
      }
      expect(req.headers['if-none-match'], isNull);
      return http.Response(nextBody, 200);
    });
    expect(await refresh(), isTrue);
    expect(await refresh(), isTrue);
    expect(n, 3);
    expect(validators, [null, tag, null]);
    expect(current().nodes, hasLength(1));
  });

  test(
    'profile toggled away and back still invalidates an in-flight result',
    () async {
      await start();
      controller.httpClientForTesting = MockClient(
        (req) async => http.Response(firstBody, 200, headers: {'etag': tag}),
      );
      expect(await refresh(), isTrue);
      final started = Completer<void>();
      final reply = Completer<http.Response>();
      controller.httpClientForTesting = MockClient((req) {
        started.complete();
        return reply.future;
      });
      final pending = refresh();
      await started.future;
      SubscriptionIdentity.apply(sendHwid: true, hwid: 'fixture-only-id');
      SubscriptionIdentity.apply(
        sendHwid: false,
        hwid: 'never-forward-when-disabled',
      );
      reply.complete(http.Response(nextBody, 200));
      expect(await pending, isFalse);
      expect(current().nodes, hasLength(2));
      expect(current().lastUpdateStatus, UpdateStatus.ok);
    },
  );
  test(
    'a restarted controller does not trust ETag from the offline disk cache',
    () async {
      await start();
      controller.httpClientForTesting = MockClient(
        (req) async => http.Response(firstBody, 200, headers: {'etag': tag}),
      );
      expect(await refresh(), isTrue);
      controller.dispose();
      controller = SubscriptionController();
      await controller.init();
      await controller.rehydrationDone;
      final validators = <String?>[];
      controller.httpClientForTesting = MockClient((req) async {
        validators.add(req.headers['if-none-match']);
        return http.Response(nextBody, 200);
      });
      expect(await refresh(), isTrue);
      expect(validators, [null]);
      expect(current().nodes, hasLength(1));
    },
  );

  test('malformed entity-tag is never sent back as a header', () async {
    await start();
    var n = 0;
    final validators = <String?>[];
    controller.httpClientForTesting = MockClient((req) async {
      n++;
      validators.add(req.headers['if-none-match']);
      return http.Response(firstBody, 200, headers: {'etag': '"bad"\n'});
    });
    expect(await refresh(), isTrue);
    expect(await refresh(), isFalse);
    expect(n, 2);
    expect(validators, [null, null]);
    expect(current().lastUpdateStatus, UpdateStatus.ok);
  });

  test(
    'trusted cross-origin redirect never receives the source validator',
    () async {
      await start([
        record(
          's1',
          address: 'https://fixture:fixture@fixture.invalid/sub',
        ).copyWith(trustedRedirectOrigins: ['https://redirect.invalid']),
      ]);
      final requests = <http.Request>[];
      controller.httpClientForTesting = MockClient((req) async {
        requests.add(req);
        if (requests.length == 1) {
          return http.Response(firstBody, 200, headers: {'etag': tag});
        }
        if (req.url.host == 'fixture.invalid') {
          return http.Response(
            '',
            302,
            headers: {'location': 'https://redirect.invalid/next'},
          );
        }
        return http.Response(nextBody, 200, headers: {'etag': '"redirected"'});
      });
      expect(await refresh(), isTrue);
      expect(await refresh(), isTrue);
      expect(requests, hasLength(3));
      expect(requests[1].headers['if-none-match'], tag);
      expect(requests[1].headers['authorization'], isNotNull);
      expect(requests[2].headers['if-none-match'], isNull);
      expect(requests[2].headers['authorization'], isNull);
      expect(current().nodes, hasLength(1));
    },
  );
  test(
    'a pending 304 cannot overwrite a newer accepted 200 response',
    () async {
      await start();
      var n = 0;
      controller.httpClientForTesting = MockClient((req) async {
        n++;
        if (n == 1) {
          return http.Response(firstBody, 200, headers: {'etag': tag});
        }
        if (n == 2) return http.Response('', 304, headers: {'etag': tag});
        return http.Response(nextBody, 200, headers: {'etag': '"fresh"'});
      });
      expect(await refresh(), isTrue);
      final oldRequest = current();
      // Mirrors an already completed manual-pass prefetch whose apply slot is
      // delayed while a newer single-source refresh finishes.
      final delayed = await controller.fetchSubscriptionBody(oldRequest);
      expect(delayed.body, firstBody);
      expect(await refresh(), isTrue);
      final freshUpdatedAt = current().lastUpdated;
      expect(current().nodes, hasLength(1));

      final changed = await controller.refreshEntry(
        controller.entries.single,
        pending: Future.value(delayed),
        requested: oldRequest,
      );
      expect(changed, isFalse);
      expect(current().lastUpdated, freshUpdatedAt);
      expect(current().nodes, hasLength(1));
      expect(current().lastUpdateStatus, UpdateStatus.ok);
      expect(
        await controller.refreshEntry(
          controller.entries.single,
          pending: Future.value(delayed),
        ),
        isFalse,
      );
      expect(current().nodes, hasLength(1));
      expect(current().lastUpdated, freshUpdatedAt);
    },
  );
  test('shared default cache key uses ordinary full responses', () async {
    await start([record('a'), record('b')]);
    final validators = <String?>[];
    controller.httpClientForTesting = MockClient((req) async {
      validators.add(req.headers['if-none-match']);
      return http.Response(firstBody, 200, headers: {'etag': tag});
    });
    expect(await refresh(0), isTrue);
    expect(await refresh(1), isTrue);
    expect(await refresh(0), isFalse);
    expect(validators, [null, null, null]);
    expect(current(0).lastUpdateStatus, UpdateStatus.ok);
    expect(current(1).lastUpdateStatus, UpdateStatus.ok);
  });

  test('a valid 304 is not offered as a reusable auto-pass body', () async {
    await start();
    var n = 0;
    controller.httpClientForTesting = MockClient((req) async {
      n++;
      if (n == 1) return http.Response(firstBody, 200, headers: {'etag': tag});
      return http.Response('', 304, headers: {'etag': tag});
    });
    expect(await refresh(), isTrue);
    var shared = 0;
    expect(
      await controller.refreshEntry(
        controller.entries.single,
        onFetched: (_) => shared++,
      ),
      isFalse,
    );
    await controller.lastCacheSaveForTesting;
    expect(current().lastUpdateStatus, UpdateStatus.ok);
    expect(shared, 0);
  });

  test(
    'a pending full response cannot undo a newer accepted full response',
    () async {
      await start();
      var n = 0;
      controller.httpClientForTesting = MockClient((req) async {
        n++;
        if (n <= 2) return http.Response(firstBody, 200);
        return http.Response(nextBody, 200);
      });
      expect(await refresh(), isTrue);
      final oldRequest = current();
      final pending = await controller.fetchSubscriptionBody(oldRequest);
      expect(await refresh(), isTrue);
      final lastUpdated = current().lastUpdated;
      expect(
        await controller.refreshEntry(
          controller.entries.single,
          pending: Future.value(pending),
          requested: oldRequest,
        ),
        isFalse,
      );
      expect(current().nodes, hasLength(1));
      expect(current().lastUpdated, lastUpdated);
    },
  );
  test(
    'redirect approval and failed hop discard the conditional retry',
    () async {
      await start();
      var n = 0;
      final validators = <String?>[];
      controller.httpClientForTesting = MockClient((req) async {
        n++;
        validators.add(req.headers['if-none-match']);
        if (n == 1) {
          return http.Response(firstBody, 200, headers: {'etag': tag});
        }
        if (n == 2) {
          return http.Response(
            '',
            302,
            headers: {'location': 'https://redirect.invalid/next'},
          );
        }
        if (req.url.host == 'redirect.invalid') return http.Response('', 503);
        return http.Response(nextBody, 200);
      });
      expect(await refresh(), isTrue);
      expect(
        await controller.refreshEntry(
          controller.entries.single,
          confirmRedirect: (_) async => true,
        ),
        isTrue,
      );
      await controller.lastCacheSaveForTesting;
      expect(validators, [null, tag, null, null]);
      expect(
        current().trustedRedirectOrigins,
        contains('https://redirect.invalid'),
      );
      expect(current().nodes, hasLength(1));
    },
  );
}
