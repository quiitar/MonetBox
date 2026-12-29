// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/app_log.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/services/subscription/http_cache.dart';
import 'package:lxbox/services/subscription/sources.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../parser/engine_test_setup.dart';

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  final String tempRoot;
  _FakePathProvider(this.tempRoot);
  @override
  Future<String?> getApplicationSupportPath() async => '$tempRoot/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$tempRoot/docs';
}

/// §603 — проход AutoUpdater: один URL за проход запрашивается один раз
/// (§027F); повторный вызов во время идущего прохода сообщает, что пропущен.
void main() {
  setUpAll(loadEngineSections);

  late Directory tempDir;
  const url = 'https://same.example/sub';
  const body = 'vless://u1@h1.example:443?type=ws&security=tls#N1\n'
      'vless://u2@h2.example:443?type=ws&security=tls#N2\n';

  SubscriptionServers sub(String id, String u,
          {SubscriptionOnUpdateAction action =
              SubscriptionOnUpdateAction.none}) =>
      SubscriptionServers(
        id: id,
        name: id,
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        url: u,
        onUpdateAction: action,
      );

  /// Подменный клиент: каждый запрос ждёт [release], пока держится — считает
  /// одновременные запросы всего и по хосту.
  ({
    MockClient client,
    Completer<void> release,
    Map<String, int> peakPerHost,
    int Function() peak,
    int Function() active,
    int Function() hits,
  }) gatedClient() {
    final release = Completer<void>();
    final activePerHost = <String, int>{};
    final peakPerHost = <String, int>{};
    var active = 0, peak = 0, hits = 0;
    final client = MockClient((req) async {
      hits++;
      active++;
      if (active > peak) peak = active;
      final h = req.url.host;
      activePerHost[h] = (activePerHost[h] ?? 0) + 1;
      if (activePerHost[h]! > (peakPerHost[h] ?? 0)) {
        peakPerHost[h] = activePerHost[h]!;
      }
      await release.future;
      active--;
      activePerHost[h] = activePerHost[h]! - 1;
      return http.Response(body, 200);
    });
    return (
      client: client,
      release: release,
      peakPerHost: peakPerHost,
      peak: () => peak,
      active: () => active,
      hits: () => hits,
    );
  }

  /// Ждёт событие: сколько идёт проход до запроса, зависит от машины. По
  /// сроку не бросает — падает содержательный expect после вызова.
  Future<void> until(bool Function() happened) async {
    final sw = Stopwatch()..start();
    while (!happened() && sw.elapsed < const Duration(seconds: 20)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// Выдержка перед «лишнего запроса нет»: у отсутствия события нет своего
  /// сигнала. Медленная машина такую проверку не роняет.
  Future<void> holdOff() =>
      Future<void>.delayed(const Duration(milliseconds: 200));

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempDir = await Directory.systemTemp.createTemp('au_pass_');
    await Directory('${tempDir.path}/docs').create();
    await Directory('${tempDir.path}/support').create();
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    SettingsStorage.resetCacheForTesting();
    fetchBackoffsForTesting = const [Duration.zero, Duration.zero];
  });

  tearDown(() async {
    fetchBackoffsForTesting = null;
    try {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    } on FileSystemException {
      // ignore
    }
  });

  for (final check in ['log', 'status']) {
    test('audit round2: transport failure hides token from $check', () async {
      const secret = 'AUDIT_UNIQUE_TOKEN_43af';
      const badUrl = 'https://audit.invalid/sub/$secret?token=also-secret';
      AppLog.I.resetForTesting();
      final c = SubscriptionController();
      addTearDown(c.dispose);
      c.httpClientForTesting = MockClient((request) async =>
          throw http.ClientException('Connection closed', request.url));
      await c.init();
      await c.rehydrationDone;
      await c.addFromInput(badUrl);
      expect(c.entries, hasLength(1));
      final observed = check == 'log'
          ? AppLog.I.entries.map((e) => e.message).join('\n')
          : c.entries.single.status?.renderEn() ?? '';
      expect(observed, isNot(contains(secret)), reason: 'token must not appear in $check');
    });
  }

  test('an unattended refresh uses only its own approved redirect origins', () async {
    final controller = SubscriptionController();
    addTearDown(controller.dispose);
    final first = sub('approved', url).copyWith(
        trustedRedirectOrigins: ['https://cdn.example']);
    await SettingsStorage.saveServerLists([first, sub('other', url)]);
    var destinationRequests = 0;
    controller.httpClientForTesting = MockClient((request) async {
      if (request.url.host == 'cdn.example') {
        destinationRequests++;
        return http.Response(body, 200);
      }
      return http.Response('', 302, headers: {'location': 'https://cdn.example/sub'});
    });
    await controller.init();
    await controller.rehydrationDone;
    final updater = AutoUpdater(controller);
    addTearDown(updater.dispose);
    await updater.maybeUpdateAll(UpdateTrigger.manual, force: true);
    expect(destinationRequests, 1);
    expect(controller.entries.first.lastUpdateStatus, UpdateStatus.ok);
    expect(controller.entries.last.lastUpdateStatus, UpdateStatus.failed);
    expect(controller.entries.last.blockedRedirectOrigin, 'https://cdn.example');
    await controller.updateAt(1,
        confirmRedirect: (origin) async => origin.host == 'cdn.example');
    final saved = (await SettingsStorage.getServerLists())
        .whereType<SubscriptionServers>().last;
    expect(saved.trustedRedirectOrigins, ['https://cdn.example']);
    expect(saved.blockedRedirectOrigin, isNull);
    await controller.lastCacheSaveForTesting;
  });

  test('две подписки с одним URL → один запрос, узлы у обеих', () async {
    await SettingsStorage.saveServerLists([sub('a', url), sub('b', url)]);
    final c = SubscriptionController();
    var hits = 0;
    c.httpClientForTesting = MockClient((req) async {
      hits++;
      return http.Response(body, 200);
    });
    await c.init();
    await c.rehydrationDone;
    final updater = AutoUpdater(c);

    final ran = await updater.maybeUpdateAll(UpdateTrigger.manual, force: true);

    expect(ran, isTrue);
    expect(hits, 1, reason: 'второй записи того же URL хватает ответа первой');
    for (final e in c.entries) {
      final list = e.list as SubscriptionServers;
      expect(list.nodes, hasLength(2), reason: list.id);
      expect(list.lastUpdateStatus, UpdateStatus.ok, reason: list.id);
    }
  });

  test('первый фетч URL неудачен → вторая запись того же URL не идёт в сеть',
      () async {
    await SettingsStorage.saveServerLists([sub('a', url), sub('b', url)]);
    final c = SubscriptionController();
    var hits = 0;
    c.httpClientForTesting = MockClient((req) async {
      hits++;
      return http.Response('boom', 500);
    });
    await c.init();
    await c.rehydrationDone;

    await AutoUpdater(c).maybeUpdateAll(UpdateTrigger.manual, force: true);

    // 3 попытки ретрая одного фетча; второй фетч дал бы 6.
    expect(hits, 3);
  });

  test('вызов во время идущего прохода → false', () async {
    await SettingsStorage.saveServerLists([sub('a', url)]);
    final c = SubscriptionController();
    final started = Completer<void>();
    final release = Completer<void>();
    c.httpClientForTesting = MockClient((req) async {
      if (!started.isCompleted) started.complete();
      await release.future;
      return http.Response(body, 200);
    });
    await c.init();
    await c.rehydrationDone;
    final updater = AutoUpdater(c);

    final first = updater.maybeUpdateAll(UpdateTrigger.periodic, force: true);
    await started.future;
    final second =
        await updater.maybeUpdateAll(UpdateTrigger.manual, force: true);
    release.complete();

    expect(second, isFalse, reason: 'второй вызов ничего не обновил');
    expect(await first, isTrue);
  });

  test('ручной ⟳: не больше 10 загрузок всего и 4 с хоста, чужие хосты не ждут',
      () async {
    // 12 подписок одного хоста идут ПЕРВЫМИ: при двух вложенных семафорах
    // они заняли бы общие слоты, и шесть других хостов ждали бы.
    final subs = [
      for (var i = 0; i < 12; i++) sub('a$i', 'https://same.example:8443/s$i'),
      for (var i = 0; i < 6; i++) sub('o$i', 'https://h$i.example/sub'),
    ];
    await SettingsStorage.saveServerLists(subs);
    final c = SubscriptionController();
    final g = gatedClient();
    c.httpClientForTesting = g.client;
    await c.init();
    await c.rehydrationDone;

    final pass =
        AutoUpdater(c).maybeUpdateAll(UpdateTrigger.manual, force: true);
    await until(() => g.active() >= 10);
    await holdOff();
    expect(g.active(), 10, reason: 'общий лимит занят целиком');
    expect(g.peakPerHost['same.example'], 4);
    for (var i = 0; i < 6; i++) {
      expect(g.peakPerHost['h$i.example'], 1, reason: 'h$i не ждёт same');
    }
    g.release.complete();

    expect(await pass, isTrue);
    expect(g.peak(), 10);
    expect(g.peakPerHost['same.example'], 4);
    expect(g.hits(), 18, reason: 'каждый URL один раз, без ретраев');
    for (final e in c.entries) {
      final list = e.list as SubscriptionServers;
      expect(list.lastUpdateStatus, UpdateStatus.ok, reason: list.id);
      expect(list.nodes, hasLength(2), reason: list.id);
    }
  });

  test('ручной ⟳: реакция onUpdateAction один раз за проход', () async {
    await SettingsStorage.saveServerLists([
      for (var i = 0; i < 3; i++)
        sub('r$i', 'https://h$i.example/sub',
            action: SubscriptionOnUpdateAction.rebuild),
    ]);
    final c = SubscriptionController();
    c.httpClientForTesting =
        MockClient((req) async => http.Response(body, 200));
    await c.init();
    await c.rehydrationDone;
    final updater = AutoUpdater(c);
    c.bindAutoUpdater(updater);
    var reactions = 0;
    updater.bindOnUpdateReaction(({required reload}) async => reactions++);

    expect(await updater.maybeUpdateAll(UpdateTrigger.manual, force: true),
        isTrue);
    expect(reactions, 1);
  });

  test('ручной ⟳: halt посреди параллели — очередь не стартует, записей нет',
      () async {
    await SettingsStorage.saveServerLists([
      for (var i = 0; i < 6; i++)
        sub('s$i', 'https://same.example/s$i',
            action: SubscriptionOnUpdateAction.rebuild),
    ]);
    final c = SubscriptionController();
    final g = gatedClient();
    c.httpClientForTesting = g.client;
    await c.init();
    await c.rehydrationDone;
    final updater = AutoUpdater(c);
    var reactions = 0;
    updater.bindOnUpdateReaction(({required reload}) async => reactions++);

    final pass = updater.maybeUpdateAll(UpdateTrigger.manual, force: true);
    await until(() => g.active() >= 4);
    await holdOff();
    expect(g.active(), 4, reason: 'лимит хоста; двое ждут в очереди');
    updater.halt();
    g.release.complete();

    expect(await pass, isFalse);
    await holdOff();
    expect(g.hits(), 4, reason: 'загрузки из очереди после halt не стартуют');
    expect(reactions, 0);
    for (final e in c.entries) {
      final list = e.list as SubscriptionServers;
      expect(list.lastUpdateStatus, isNot(UpdateStatus.ok), reason: list.id);
      expect(list.nodes, isEmpty, reason: list.id);
    }
  });

  test('автотриггер — по одной: вторая загрузка ждёт первую и паузу', () async {
    await SettingsStorage.saveServerLists([
      sub('a', 'https://h1.example/sub'),
      sub('b', 'https://h2.example/sub'),
    ]);
    final c = SubscriptionController();
    final g = gatedClient();
    c.httpClientForTesting = g.client;
    await c.init();
    await c.rehydrationDone;
    final updater = AutoUpdater(c);

    final pass = updater.maybeUpdateAll(UpdateTrigger.periodic, force: true);
    await until(() => g.hits() >= 1);
    await holdOff();
    expect(g.peak(), 1);
    g.release.complete();
    UpdateStatus statusOf(String id) => c.entries
        .map((e) => e.list as SubscriptionServers)
        .firstWhere((l) => l.id == id)
        .lastUpdateStatus;
    await until(() => statusOf('a') == UpdateStatus.ok);
    expect(statusOf('a'), UpdateStatus.ok);
    await holdOff();
    // Первая применена, идёт пауза perSubscriptionDelay — второй запрос ещё
    // не ушёл. halt прерывает паузу, чтобы тест не ждал 10 с.
    expect(g.hits(), 1);
    updater.halt();
    expect(await pass, isFalse);
    expect(g.hits(), 1);
  });

  test('distinct custom identities on same URL rehydrate own response', () async {
    final c=SubscriptionController();
    final client=MockClient((req) async {final h=req.headers['x-hwid']??'default'; return http.Response('vless://u$h@${h.toLowerCase()}.example:443?type=ws&security=tls#$h',200);});
    c.httpClientForTesting=client; await c.init(); await c.rehydrationDone;
    await c.addFromInput(url, forceSubscription:true); await c.lastCacheSaveForTesting;
    await c.addFromInput(url, forceSubscription:true); await c.lastCacheSaveForTesting;
    expect(c.entries,hasLength(2));
    for(var i=0;i<2;i++){c.entries[i].enableCustomIdentity(); c.entries[i].updateIdentity(SubscriptionIdentityOverride(sendHwid:true,hwid:i==0?'A':'B'));}
    await c.persistSources(); await c.updateAt(0); await c.lastCacheSaveForTesting; await c.updateAt(1); await c.lastCacheSaveForTesting;
    expect(c.entries[0].list.nodes.single.server,'a.example'); expect(c.entries[1].list.nodes.single.server,'b.example');
    c.dispose(); final restored=SubscriptionController(); addTearDown(restored.dispose); await restored.init(); await restored.rehydrationDone;
    expect(restored.entries[0].list.nodes.single.server,'a.example'); expect(restored.entries[1].list.nodes.single.server,'b.example');
  });

  test('bulk prefetch cannot overwrite edited source or restore old redirect trust', () async {
    const oldUrl='https://old.example/sub'; const newUrl='https://new.example/sub';
    await SettingsStorage.saveServerLists([sub('s',oldUrl).copyWith(trustedRedirectOrigins:['https://old-cdn.example'])]);
    final c=SubscriptionController(); addTearDown(c.dispose);
    final started=Completer<void>(), release=Completer<void>();
    c.httpClientForTesting=MockClient((req) async { if(req.url.origin=='https://old.example'){if(!started.isCompleted)started.complete(); await release.future; return http.Response('vless://u1@old-node.example:443?type=ws&security=tls#Old',200);} return http.Response('vless://u2@new-node.example:443?type=ws&security=tls#New',200); });
    await c.init(); await c.rehydrationDone; final u=AutoUpdater(c); addTearDown(u.dispose);
    final pass=u.maybeUpdateAll(UpdateTrigger.manual,force:true,confirmRedirect: (_) async=>true);
    try { await started.future.timeout(const Duration(seconds:5)); expect(await c.updateSourceAt(0,httpUrl:newUrl),isNull); final fresh=c.entries.single.list as SubscriptionServers; expect(fresh.nodes.single.server,'new-node.example'); expect(fresh.trustedRedirectOrigins,isEmpty); } finally { release.complete(); await pass; await c.lastCacheSaveForTesting; }
    final after=c.entries.single.list as SubscriptionServers;
    expect(after.url,newUrl); expect(after.nodes.single.server,'new-node.example'); expect(after.trustedRedirectOrigins,isEmpty);
  });

  test('legacy mixed profiles retain ambiguous bytes but require refresh', () async {
    const ordinaryUrl = 'https://ordinary.example/sub';
    const fileUrl = 'file:fixture';
    final now = DateTime.now();
    SubscriptionServers cached(SubscriptionServers source) =>
        source.copyWith(lastNodeCount: 2, lastUpdated: now);
    await SettingsStorage.saveServerLists([
      cached(sub('default', url)),
      cached(sub('custom', url)).copyWith(
        identity: const SubscriptionIdentityOverride(sendHwid: true, hwid: 'Custom'),
      ),
      cached(sub('ordinary', ordinaryUrl)),
      cached(sub('file', fileUrl)),
    ]);
    const legacyBody = 'vless://u@legacy.example:443?type=ws&security=tls#Legacy';
    await HttpCache.save(url, legacyBody, {'fixture': 'legacy'});
    await HttpCache.save(ordinaryUrl, body, const {});
    await HttpCache.save(fileUrl, body, const {});
    final c = SubscriptionController();
    await c.init();
    await c.rehydrationDone;
    expect(c.entries[0].nodesNotLoaded, isTrue);
    expect(c.entries[1].nodesNotLoaded, isTrue);
    expect(c.entries[0].list.nodes, isEmpty);
    expect(c.entries[1].list.nodes, isEmpty);
    expect(c.entries[2].list.nodes, hasLength(2));
    expect(c.entries[3].list.nodes, hasLength(2));
    expect(await HttpCache.loadBody(url), isNull);
    final cacheDir = Directory('${tempDir.path}/support/sub_cache');
    final savedBytes = cacheDir.listSync().whereType<File>()
        .map((file) => file.readAsStringSync()).toList();
    expect(savedBytes, contains(legacyBody));
    expect(savedBytes, contains('{"fixture":"legacy"}'));

    c.httpClientForTesting = MockClient((req) async => http.Response(body, 200));
    await c.updateAt(0);
    await c.lastCacheSaveForTesting;
    await c.updateAt(1);
    await c.lastCacheSaveForTesting;
    c.dispose();
    final restored = SubscriptionController();
    addTearDown(restored.dispose);
    await restored.init();
    await restored.rehydrationDone;
    expect(restored.entries[0].list.nodes, hasLength(2));
    expect(restored.entries[1].list.nodes, hasLength(2));
    expect(restored.entries[2].list.nodes, hasLength(2));
    expect(restored.entries[3].list.nodes, hasLength(2));
  });

  test('ключ хоста: без порта и пути, в нижнем регистре', () {
    expect(subscriptionHostKey('https://Sub.Example.com:8443/a/b?t=1'),
        'sub.example.com');
    expect(subscriptionHostKey('not a url'), 'not a url');
  });
}
