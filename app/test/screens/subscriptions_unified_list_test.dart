// ignore_for_file: depend_on_referenced_packages
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/node_link.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/source_chain.dart';
import 'package:lxbox/models/source_entry.dart';
import 'package:lxbox/models/ui_msg.dart';
import 'package:lxbox/screens/subscriptions_screen.dart';
import 'package:lxbox/screens/home/widgets/dashboard_routes.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscriptions_empty_state.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_import_sheet.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/parser/uri_parsers.dart';
import 'package:lxbox/services/payloads/request_redirects.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../parser/engine_test_setup.dart';

// §524 — экран Servers рисует ОДИН список источников: подписки, серверы, папки
// и цепочки в порядке `sources[]`, строками одного рода.
//
// До §524 экран сшивал три источника истины (`entries` контроллера, буфер
// цепочек, `List<String>` ключей) в `_rows()` на каждый кадр, а один drag писал
// на диск ДВАЖДЫ (`reorderSources` + `applyEntryOrder`), каждая запись падала
// независимо. Здесь проверяется, что строк ровно столько, сколько записей, что
// порядок берётся с диска, и что жест даёт ОДНУ запись.
//
// `pumpAndSettle` не используется (§504): таймеры экрана фейковые, кадры
// прокручиваются `pump(Duration)`.

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  final String tempRoot;
  _FakePathProvider(this.tempRoot);
  @override
  Future<String?> getApplicationSupportPath() async => '$tempRoot/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$tempRoot/docs';
}

/// Контроллер без сборки конфига и без диска.
///
/// `applySourceOrder` перехвачен и НЕ идёт в хранилище: настоящий файловый I/O
/// в fake-async зоне `testWidgets` не завершается никогда (та же грабля, что в
/// `subscriptions_new_entry_highlight_test.dart`). Тест смотрит на ЧИСЛО
/// вызовов и на переданные ключи — ровно то, что §524 менял: одна запись на
/// жест вместо двух.
class _CountingSubController extends SubscriptionController {
  final orderCalls = <List<String>>[];
  bool loading = false;
  UiMsg? error;
  Completer<SubscriptionUpdateOutcome>? refreshGate;
  Completer<void>? addGate;
  Completer<String?>? rebuildGate;
  final refreshIds = <String>[];
  final addedInputs = <String>[];

  @override
  Future<SubscriptionUpdateOutcome> updateAt(
    int index, {
    ConfirmSubscriptionRedirect? confirmRedirect,
  }) async {
    final gate = refreshGate;
    if (gate == null) {
      return super.updateAt(index, confirmRedirect: confirmRedirect);
    }
    // Same contract as the real controller: a single subscription refresh
    // uses its own request lifetime, not the global controller busy flag.
    refreshIds.add(entries[index].id);
    return gate.future;
  }

  @override
  Future<void> addFromInput(
    String input, {
    String? nameHint,
    UserSource origin = UserSource.paste,
    String subscriptionName = '',
    String? payloadId,
    bool forceSubscription = false,
    ConfirmSubscriptionRedirect? confirmRedirect,
  }) async {
    final gate = addGate;
    if (gate == null) {
      return super.addFromInput(
        input,
        nameHint: nameHint,
        origin: origin,
        subscriptionName: subscriptionName,
        payloadId: payloadId,
        forceSubscription: forceSubscription,
        confirmRedirect: confirmRedirect,
      );
    }
    addedInputs.add(input);
    loading = true;
    notifyListeners();
    try {
      await gate.future;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void finishImportWith(UiMsg status) {
    loading = false;
    error = status;
    notifyListeners();
  }

  @override
  bool get busy => loading;

  @override
  UiMsg? get lastError => error;

  /// Список, который отдаётся экрану вместо чтения с диска.
  List<SourceEntry> scene = const [];

  @override
  Future<String?> generateConfig() async =>
      rebuildGate == null ? '{"outbounds":[]}' : await rebuildGate!.future;

  @override
  Future<List<SourceEntry>> sourceEntries() async => scene;

  @override
  Future<bool> applySourceOrder(List<String> keys) async {
    orderCalls.add(keys);
    // Применяем в памяти, как это сделала бы запись на диск.
    final rank = {for (var i = 0; i < keys.length; i++) keys[i]: i};
    scene = [...scene]
      ..sort(
        (a, b) => (rank[a.sourceKey] ?? rank.length).compareTo(
          rank[b.sourceKey] ?? rank.length,
        ),
      );
    notifyListeners();
    return true;
  }
}

SubscriptionEntry _entry(String id, String uri, String name) =>
    SubscriptionEntry(
      list: UserServer(
        id: id,
        name: name,
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        rawBody: uri,
        nodes: [parseUri(uri)!],
      ),
      nodeCount: 1,
    );

String _uri(int i, String tag) =>
    'vless://u$i@h$i.example:443?type=ws&security=tls#$tag';

const _hops = [NodeLink(tag: 'a'), NodeLink(tag: 'b')];

Future<void> _pumpServersScreen(
  WidgetTester tester, {
  required SubscriptionController controller,
  required HomeController home,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: LocaleController.supportedLocales,
      home: SubscriptionsScreen(
        subController: controller,
        homeController: home,
        autoUpdater: AutoUpdater(controller),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methods = MethodChannel('com.leadaxe.lxbox/methods');
  const ccStatus = MethodChannel('lxbox/cc/status');
  const ccGroups = MethodChannel('lxbox/cc/groups');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUpAll(loadEngineSections);
  tearDownAll(unloadEngineSections);

  late Directory tempDir;
  late _CountingSubController controller;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('unified_list_');
    await Directory('${tempDir.path}/docs').create();
    await Directory('${tempDir.path}/support').create();
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    SettingsStorage.resetCacheForTesting();
    for (final ch in [methods, ccStatus, ccGroups]) {
      messenger.setMockMethodCallHandler(ch, (call) async {
        if (call.method == 'saveConfig') return true;
        if (call.method == 'hasCamera') return false;
        return null;
      });
    }
    controller = _CountingSubController();
    // Настоящая зона: прогрев хранилища и состав записей в памяти. Смешанный
    // список — сервер, ЦЕПОЧКА, сервер: цепочка стоит МЕЖДУ контейнерами,
    // а не хвостом (§509).
    await controller.init();
    await SettingsStorage.getAutoUpdateSubs();
    final first = _entry('u1', _uri(1, 'First'), 'First');
    final second = _entry('u2', _uri(2, 'Second'), 'Second');
    controller.debugSetEntries([first, second]);
    controller.scene = [
      ContainerEntry(first.list),
      ChainEntry(const SourceChain(tag: 'c1', hops: _hops)),
      ContainerEntry(second.list),
    ];
  });

  tearDown(() async {
    for (final ch in [methods, ccStatus, ccGroups]) {
      messenger.setMockMethodCallHandler(ch, null);
    }
    SettingsStorage.resetCacheForTesting();
    try {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    } on FileSystemException {
      // ignore
    }
  });

  testWidgets(
    'embedded Servers separates nodes and source rows, and preserves search',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final home = HomeController()
        ..debugSetConfigRaw(
          '{"outbounds":[{"type":"vless","tag":"Tallinn"},{"type":"vless","tag":"Amsterdam"}]}',
        );
      addTearDown(home.dispose);
      Widget screen(int request) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.7),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: SubscriptionsScreen(
          subController: controller,
          homeController: home,
          autoUpdater: AutoUpdater(controller),
          embedded: true,
          addRequest: request,
          serverSlivers: [
            DashboardRouteSlivers(
              listenable: home,
              stateOf: () => home.state,
              onSelect: (_) {},
              onDetails: (_) {},
              onManage: () {},
            ),
          ],
        ),
      );
      await tester.pumpWidget(screen(0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Tallinn'), findsOneWidget);
      expect(find.text('First'), findsNothing);
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'tallinn');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('servers-mode-sources')));
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      expect(find.text('Tallinn'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('servers-mode-nodes')));
      await tester.pumpAndSettle();
      expect(find.text('tallinn'), findsOneWidget);
      expect(find.text('Amsterdam'), findsNothing);
      await tester.pumpWidget(screen(1));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('servers-import-sheet')),
        findsOneWidget,
      );
      expect(find.text('First'), findsOneWidget);
      expect(find.text('Tallinn'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('welcome direct link opens once and retains the external draft', (
    tester,
  ) async {
    final home = HomeController();
    final draft = TextEditingController();
    addTearDown(home.dispose);
    addTearDown(draft.dispose);
    Widget screen(ServerImportAction? action) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: SubscriptionsScreen(
        subController: controller,
        homeController: home,
        autoUpdater: AutoUpdater(controller),
        onboardingImport: true,
        initialImportAction: action,
        importDraft: draft,
      ),
    );
    await tester.pumpWidget(screen(ServerImportAction.link));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('server-import-link-form')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byType(TextField),
      'https://example.com/private',
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('servers-import-sheet')), findsNothing);
    expect(draft.text, 'https://example.com/private');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(screen(null));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('servers-import-sheet')),
      findsNothing,
      reason: 'review saved sources must not reopen an abandoned manual draft',
    );
    expect(find.byKey(const ValueKey('welcome-import-done')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome source result excludes raw provider diagnostics', (
    tester,
  ) async {
    final home = HomeController();
    addTearDown(home.dispose);
    const secret = 'private-token-in-error';
    controller.finishImportWith(const RawMsg(secret));
    await tester.pumpWidget(
      MaterialApp(
        home: SubscriptionsScreen(
          subController: controller,
          homeController: home,
          autoUpdater: AutoUpdater(controller),
          onboardingImport: true,
        ),
      ),
    );
    await tester.pump();
    expect(find.text(secret), findsNothing);
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'welcome refresh keeps Done and Back blocked until same ID settles',
    (tester) async {
      final home = HomeController();
      final draft = TextEditingController();
      addTearDown(home.dispose);
      addTearDown(draft.dispose);
      final subscription = SubscriptionEntry(
        list: SubscriptionServers(
          id: 'happ-feed',
          name: 'Saved feed',
          enabled: true,
          tagPrefix: '',
          detourPolicy: DetourPolicy.defaults,
          url: 'https://example.com/private',
          payloadId: 'happ-android',
          lastUpdateStatus: UpdateStatus.failed,
        ),
      );
      controller.debugSetEntries([subscription]);
      controller.scene = [ContainerEntry(subscription.list)];
      controller.refreshGate = Completer<SubscriptionUpdateOutcome>();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SubscriptionsScreen(
                      subController: controller,
                      homeController: home,
                      autoUpdater: AutoUpdater(controller),
                      onboardingImport: true,
                      importDraft: draft,
                    ),
                  ),
                ),
                child: const Text('Open welcome sources'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open welcome sources'));
      await tester.pumpAndSettle();
      final refresh = find.byKey(
        const ValueKey('refresh-subscription-happ-feed'),
      );
      final done = find.byKey(const ValueKey('welcome-import-done'));
      await tester.ensureVisible(refresh);
      await tester.tap(refresh);
      await tester.pump();
      expect(controller.refreshIds, ['happ-feed']);
      expect(controller.busy, isFalse);
      expect(tester.widget<ExpressiveIconButton>(done).onPressed, isNull);
      await tester.tap(done);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(done, findsOneWidget);
      expect(controller.refreshIds, ['happ-feed']);
      controller.refreshGate!.complete(SubscriptionUpdateOutcome.unchanged);
      await tester.pumpAndSettle();
      expect(tester.widget<ExpressiveIconButton>(done).onPressed, isNotNull);
      await tester.tap(done);
      await tester.pumpAndSettle();
      expect(find.text('Open welcome sources'), findsOneWidget);
      expect(controller.entries.single.id, 'happ-feed');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'welcome manual submit remains blocked through config save even if sheet closes',
    (tester) async {
      final home = HomeController();
      final draft = TextEditingController();
      addTearDown(home.dispose);
      addTearDown(draft.dispose);
      controller.addGate = Completer<void>();
      controller.rebuildGate = Completer<String?>();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SubscriptionsScreen(
                      subController: controller,
                      homeController: home,
                      autoUpdater: AutoUpdater(controller),
                      onboardingImport: true,
                      initialImportAction: ServerImportAction.link,
                      importDraft: draft,
                    ),
                  ),
                ),
                child: const Text('Open manual setup'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open manual setup'));
      await tester.pumpAndSettle();
      const input = 'https://example.com/private';
      await tester.enterText(find.byType(TextField), input);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('servers-submit-link')),
      );
      await tester.tap(find.byKey(const ValueKey('servers-submit-link')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(controller.addedInputs, [input]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('servers-import-sheet')), findsNothing);
      controller.addGate!.complete();
      await tester.pumpAndSettle();
      expect(controller.busy, isFalse);
      final done = find.byKey(const ValueKey('welcome-import-done'));
      expect(tester.widget<ExpressiveIconButton>(done).onPressed, isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(done, findsOneWidget);
      controller.rebuildGate!.complete(null);
      await tester.pumpAndSettle();
      expect(tester.widget<ExpressiveIconButton>(done).onPressed, isNotNull);
      expect(controller.addedInputs, [input]);
      await tester.tap(done);
      await tester.pumpAndSettle();
      expect(find.text('Open manual setup'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty Servers reports pending import and exposes its error', (
    tester,
  ) async {
    final home = HomeController();
    addTearDown(home.dispose);
    controller.debugSetEntries([]);
    controller.scene = [];
    controller.loading = true;
    await _pumpServersScreen(tester, controller: controller, home: home);
    expect(find.text('Loading…'), findsOneWidget);
    expect(find.text('Getting started'), findsNothing);

    controller.finishImportWith(const RawMsg('Invalid subscription URL'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Invalid subscription URL'), findsWidgets);
    expect(find.text('Getting started'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('first-run server action fits narrow large text and works', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.7),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SubscriptionsEmptyState(
                busy: false,
                onAdd: () => taps++,
                onGetWarp: () {},
              ),
            ),
          ),
        ),
      ),
    );
    final button = find.byKey(const ValueKey('servers-empty-add'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    expect(button.hitTestable(), findsOneWidget);
    expect(tester.getSize(button).width, greaterThanOrEqualTo(240));
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    expect(
      tester
          .getRect(button)
          .contains(tester.getCenter(find.text('Add servers'))),
      isTrue,
    );
    await tester.tap(button);
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual routes do not show subscription refresh', (tester) async {
    final home = HomeController();
    addTearDown(home.dispose);
    await _pumpServersScreen(tester, controller: controller, home: home);
    expect(find.byTooltip('Refresh all subscriptions'), findsNothing);
    final viewport = find.byType(CustomScrollView);
    final scroll = find.descendant(
      of: viewport,
      matching: find.byType(Scrollable),
    );
    final refresh = tester.widget<RefreshIndicator>(
      find.byType(RefreshIndicator),
    );
    final notification = ScrollStartNotification(
      metrics: tester.state<ScrollableState>(scroll).position,
      context: tester.element(viewport),
    );
    expect(refresh.notificationPredicate(notification), isFalse);
    expect(find.byTooltip('Add servers'), findsOneWidget);
  });

  testWidgets(
    'строки одного списка: цепочка между серверами, в порядке диска',
    (tester) async {
      final home = HomeController();
      addTearDown(home.dispose);
      await _pumpServersScreen(tester, controller: controller, home: home);

      // Контроллер держит только контейнеры; экран рисует ВСЕ записи.
      expect(controller.entries.map((e) => e.id), ['u1', 'u2']);
      expect(find.text('First'), findsOneWidget);
      expect(find.text('c1'), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);

      // Порядок на экране — порядок `sources[]`, а не «сначала контейнеры».
      final yFirst = tester.getCenter(find.text('First')).dy;
      final yVia = tester.getCenter(find.text('c1')).dy;
      final ySecond = tester.getCenter(find.text('Second')).dy;
      expect(yFirst, lessThan(yVia));
      expect(yVia, lessThan(ySecond));
    },
  );

  testWidgets('перестановка — ОДНА запись на жест', (tester) async {
    final home = HomeController();
    addTearDown(home.dispose);
    await _pumpServersScreen(tester, controller: controller, home: home);

    expect(controller.orderCalls, isEmpty);
    final state = tester.state<State<SubscriptionsScreen>>(
      find.byType(SubscriptionsScreen),
    );
    // Жест: первая строка (сервер u1) уезжает в конец списка.
    await (state as dynamic).debugReorderRows(0, 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      controller.orderCalls,
      hasLength(1),
      reason: 'до §524 жест писал дважды, каждая запись падала независимо',
    );
    // Ключи ОБОИХ родов в одном списке — цепочка адресуется наравне.
    expect(controller.orderCalls.single, ['chain:c1', 'id:u2', 'id:u1']);
    expect(controller.scene.map((e) => e.sourceKey), [
      'chain:c1',
      'id:u2',
      'id:u1',
    ]);
  });

  testWidgets('удаление записи из середины соседей не двигает', (tester) async {
    final home = HomeController();
    addTearDown(home.dispose);
    await _pumpServersScreen(tester, controller: controller, home: home);

    // §511 M1 — цепочка ушла из СЕРЕДИНЫ списка: серверы остаются на местах,
    // в освободившееся место никто не съезжает.
    controller.scene = [
      for (final e in controller.scene)
        if (e.sourceKey != 'chain:c1') e,
    ];
    final state = tester.state<State<SubscriptionsScreen>>(
      find.byType(SubscriptionsScreen),
    );
    await (state as dynamic).debugReloadSources();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('c1'), findsNothing);
    expect(find.text('First'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    expect(
      tester.getCenter(find.text('First')).dy,
      lessThan(tester.getCenter(find.text('Second')).dy),
    );
  });
}
