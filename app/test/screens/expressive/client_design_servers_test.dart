// ignore_for_file: depend_on_referenced_packages
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart'
    show RenderRepaintBoundary, RenderParagraph;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/source_entry.dart';
import 'package:lxbox/screens/home/widgets/dashboard_routes.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/subscriptions_screen.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_import_sheet.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscriptions_empty_state.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/ui/theme/client_design_theme.dart';
import 'package:lxbox/vpn/cc_channel.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.root);
  final String root;
  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
}

class _Sources extends SubscriptionController {
  @override
  Future<List<SourceEntry>> sourceEntries() async => [
    for (final entry in entries) ContainerEntry(entry.list),
  ];
}

const _config = '''
{
  "outbounds": [
    {"type":"selector","tag":"vpn-1","outbounds":["vpn-1-auto","Tallinn","Amsterdam"]},
    {"type":"urltest","tag":"vpn-1-auto","mode":"fastest","tolerance":20,"outbounds":["Tallinn","Amsterdam"]},
    {"type":"vless","tag":"Tallinn"},
    {"type":"vless","tag":"Amsterdam"}
  ]
}
''';
HomeState _routeState() => HomeState(
  configRaw: _config,
  tunnel: TunnelStatus.connected,
  selectedGroup: 'vpn-1',
  activeInGroup: 'vpn-1-auto',
  nodes: const ['vpn-1-auto', 'Tallinn', 'Amsterdam'],
  ccGroups: const [
    CcGroup(
      tag: 'vpn-1-auto',
      type: 'URLTest',
      selectable: false,
      selected: 'Tallinn',
      isExpand: false,
      items: [],
    ),
  ],
  delayByDirection: const {
    'vpn-1': {'Tallinn': 27, 'Amsterdam': 53},
  },
);
Finder _key(String key) => find.byKey(ValueKey(key));
const _frameKey = ValueKey('servers-redesign-capture');
final _capture = Platform.environment['MONETBOX_SERVERS_CAPTURE'] ?? '';

Future<void> _frame(WidgetTester tester, String name) async {
  if (_capture.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_frameKey),
  );
  await tester.runAsync(() async {
    Directory(_capture).createSync(recursive: true);
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      File('$_capture/$name.png').writeAsBytesSync(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

Widget _app(
  Widget child,
  HomeDesign design, {
  double scale = 1,
  bool rtl = false,
  Brightness brightness = Brightness.light,
  bool amoled = false,
  bool fullShell = false,
}) {
  final theme = expressiveTheme(brightness: brightness, amoled: amoled);
  return MaterialApp(
    theme: projectClientDesign(theme, design),
    builder: (context, body) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
      child: Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: body!,
      ),
    ),
    home: RepaintBoundary(
      key: _frameKey,
      child: fullShell
          ? ExpressiveHomeTabs(
              selectedIndex: 1,
              onSelect: (_) {},
              pages: [
                const SizedBox.shrink(),
                child,
                const SizedBox.shrink(),
                const SizedBox.shrink(),
              ],
            )
          : child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channels = [
    MethodChannel('com.leadaxe.lxbox/methods'),
    MethodChannel('lxbox/cc/status'),
    MethodChannel('lxbox/cc/groups'),
  ];
  late Directory dir;
  late PathProviderPlatform previous;
  late _Sources sources;
  late HomeController home;
  late AutoUpdater updater;
  late ValueNotifier<HomeState> state;

  setUpAll(() async {
    final font = FontLoader('Onest');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
          ),
        ),
      );
    }
    await font.load();
    final material = FontLoader('MaterialIcons')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
                .readAsBytesSync(),
          ),
        ),
      );
    await material.load();
  });

  setUp(() async {
    previous = PathProviderPlatform.instance;
    dir = await Directory.systemTemp.createTemp('client_design_servers_');
    await Directory('${dir.path}/docs').create();
    await Directory('${dir.path}/support').create();
    PathProviderPlatform.instance = _Paths(dir.path);
    SettingsStorage.resetCacheForTesting();
    for (final ch in channels) {
      messenger.setMockMethodCallHandler(ch, (_) async => null);
    }
    sources = _Sources();
    await sources.init();
    sources.debugSetEntries([
      SubscriptionEntry(
        list: SubscriptionServers(
          id: 'demo-feed',
          name: 'Northline',
          enabled: true,
          tagPrefix: '',
          detourPolicy: DetourPolicy.defaults,
          url: 'https://example.invalid/sub',
          lastNodeCount: 2,
        ),
      ),
    ]);
    home = HomeController()..debugSetConfigRaw(_config);
    updater = AutoUpdater(sources);
    state = ValueNotifier(_routeState());
  });
  tearDown(() async {
    home.dispose();
    updater.dispose();
    state.dispose();
    sources.dispose();
    LocaleController.I.resetForTesting();
    SettingsStorage.resetCacheForTesting();
    PathProviderPlatform.instance = previous;
    for (final ch in channels) {
      messenger.setMockMethodCallHandler(ch, null);
    }
    await dir.delete(recursive: true);
  });

  Widget servers(
    HomeDesign design, {
    double scale = 1,
    bool rtl = false,
    ValueChanged<String>? onSelect,
    VoidCallback? onLatency,
    Brightness brightness = Brightness.light,
    bool amoled = false,
    bool fullShell = false,
  }) {
    return _app(
      SubscriptionsScreen(
        subController: sources,
        homeController: home,
        autoUpdater: updater,
        embedded: true,
        serverSlivers: [
          DashboardRouteSlivers(
            listenable: state,
            stateOf: () => state.value,
            onSelect: onSelect ?? (_) {},
            onDetails: (_) {},
            onManage: () {},
            onLatency: onLatency ?? () {},
          ),
        ],
      ),
      design,
      scale: scale,
      rtl: rtl,
      brightness: brightness,
      amoled: amoled,
      fullShell: fullShell,
    );
  }

  testWidgets(
    'Instrument places one mode switch below the list on roomy screens',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 840);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(servers(HomeDesign.instrument));
      await tester.pumpAndSettle();
      final segment = _key('servers-mode-nodes');
      expect(segment, findsOneWidget);
      expect(
        tester.getRect(segment).top,
        greaterThan(tester.getRect(_key('vpn-1-auto')).bottom),
      );
      await tester.tap(_key('servers-mode-sources'));
      await tester.pumpAndSettle();
      final add = _key('servers-add');
      expect(add, findsOneWidget);
      expect(add.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(add).top,
        greaterThan(tester.getRect(_key('demo-feed')).top),
      );
      expect(tester.getRect(add).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Instrument falls back to top mode switch with 320dp / 170% text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 680);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        servers(HomeDesign.instrument, scale: 1.7, rtl: true),
      );
      await tester.pumpAndSettle();
      final segment = _key('servers-mode-nodes');
      expect(segment, findsOneWidget);
      expect(
        tester.getRect(segment).bottom,
        lessThan(tester.getRect(_key('vpn-1-auto')).top),
      );
      await tester.tap(_key('servers-mode-sources'));
      await tester.pumpAndSettle();
      expect(_key('servers-add'), findsOneWidget);
      expect(_key('servers-mode-nodes').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'source tile surface/spacing follows design without replacing callbacks',
    (tester) async {
      final entry = sources.entries.single;
      final calls = <String>[];
      Set<BorderRadiusGeometry?> radii = {};
      for (final design in const [
        HomeDesign.editorial,
        HomeDesign.instrument,
        HomeDesign.mosaic,
      ]) {
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: SubscriptionEntryTile(
                entry: entry,
                subController: sources,
                onToggle: () => calls.add('toggle'),
                onLaunchUrl: (_) {},
                onLongPress: (_) => calls.add('menu'),
                onTap: (_) => calls.add('detail'),
                onRefresh: () => calls.add('refresh'),
              ),
            ),
            design,
          ),
        );
        await tester.pumpAndSettle();
        final outer = find
            .descendant(
              of: _key('subscription-card-demo-feed'),
              matching: find.byType(DecoratedBox),
            )
            .first;
        final decoration =
            tester.widget<DecoratedBox>(outer).decoration as BoxDecoration;
        radii.add(decoration.borderRadius);
        await tester.tap(_key('refresh-subscription-demo-feed'));
        expect(calls.last, 'refresh');
        expect(tester.takeException(), isNull);
      }
      expect(radii.length, 3);
      expect(calls.length, 3);
    },
  );
  testWidgets(
    'Node layouts retain route keys, selection and layout on 320dp / RTL',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 680);
      addTearDown(tester.view.reset);
      final calls = <String>[];
      Set<EdgeInsetsGeometry> rowInsets = {};
      for (final design in const [
        HomeDesign.standard,
        HomeDesign.signal,
        HomeDesign.editorial,
        HomeDesign.instrument,
        HomeDesign.mosaic,
      ]) {
        await tester.pumpWidget(
          servers(design, scale: 1.7, rtl: true, onSelect: calls.add),
        );
        await tester.pumpAndSettle();
        final row = _key('Tallinn');
        final next = _key('Amsterdam');
        final scroll = find.descendant(
          of: find.byKey(const PageStorageKey('servers-nodes-scroll')),
          matching: find.byType(Scrollable),
        );
        // The richer sliver headers may push a lazy row below the initial
        // viewport. Assert that the real row can still be scrolled into view.
        await tester.scrollUntilVisible(row, 100, scrollable: scroll);
        await tester.pumpAndSettle();
        expect(row.hitTestable(), findsOneWidget, reason: design.name);
        final padding = tester.widget<Padding>(row).padding;
        rowInsets.add(padding);
        if (design.isLegacy) expect(padding, const EdgeInsets.only(bottom: 3));
        if (design == HomeDesign.editorial) {
          expect(padding, EdgeInsets.zero);
        }
        expect(tester.getRect(row).height, greaterThanOrEqualTo(48));
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(calls.last, 'Tallinn');
        await tester.scrollUntilVisible(next, 100, scrollable: scroll);
        await tester.pumpAndSettle();
        expect(next.hitTestable(), findsOneWidget, reason: design.name);
        expect(tester.getRect(next).height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
      }
      expect(calls.length, 5);
      expect(rowInsets.length, 4);
    },
  );

  testWidgets('Pult presents actual Nodes and Sources metrics', (tester) async {
    sources.debugSetEntries([
      ...sources.entries,
      SubscriptionEntry(
        list: SubscriptionServers(
          id: 'demo-second',
          name: 'Southline',
          enabled: true,
          tagPrefix: '',
          detourPolicy: DetourPolicy.defaults,
          url: 'https://example.invalid/second',
          lastNodeCount: 5,
        ),
      ),
    ]);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 840);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(servers(HomeDesign.instrument));
    await tester.pumpAndSettle();
    final nodes = _key('servers-node-metrics');
    expect(nodes, findsOneWidget);
    expect(
      find.descendant(of: nodes, matching: find.text('3')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: nodes, matching: find.text('1')),
      findsOneWidget,
    );
    await tester.tap(_key('servers-mode-sources'));
    await tester.pumpAndSettle();
    final summary = _key('servers-source-metrics');
    expect(summary, findsOneWidget);
    expect(
      find.descendant(of: summary, matching: find.text('2')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summary, matching: find.text('7')),
      findsOneWidget,
    );
    expect(_key('demo-feed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Atlas search action opens the existing source filter', (
    tester,
  ) async {
    sources.debugSetEntries([
      ...sources.entries,
      SubscriptionEntry(
        list: SubscriptionServers(
          id: 'demo-second',
          name: 'Southline',
          enabled: true,
          tagPrefix: '',
          detourPolicy: DetourPolicy.defaults,
          url: 'https://example.invalid/second',
          lastNodeCount: 5,
        ),
      ),
    ]);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 840);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(servers(HomeDesign.editorial));
    await tester.pumpAndSettle();
    await tester.tap(_key('servers-mode-sources'));
    await tester.pumpAndSettle();
    final search = _key('servers-source-search-trigger');
    expect(search.hitTestable(), findsOneWidget);
    expect(tester.getSize(search).height, greaterThanOrEqualTo(48));
    await tester.tap(search);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Southline');
    await tester.pumpAndSettle();
    expect(_key('demo-second'), findsOneWidget);
    expect(_key('demo-feed'), findsNothing);
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(_key('demo-feed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Forma source title and actions reflow in a genuine module', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 680);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SubscriptionEntryTile(
            entry: sources.entries.single,
            subController: sources,
            onToggle: () => calls.add('toggle'),
            onLaunchUrl: (_) {},
            onLongPress: (_) => calls.add('menu'),
            onTap: (_) => calls.add('detail'),
            onRefresh: () => calls.add('refresh'),
          ),
        ),
        HomeDesign.mosaic,
        scale: 1.7,
        rtl: true,
      ),
    );
    await tester.pumpAndSettle();
    final header = _key('source-forma-header-demo-feed');
    expect(header, findsOneWidget);
    final title = find.descendant(of: header, matching: find.text('Northline'));
    final toggle = find.descendant(of: header, matching: find.byType(Switch));
    expect(title, findsOneWidget);
    expect(toggle, findsOneWidget);
    expect(
      tester.getRect(title).top,
      greaterThanOrEqualTo(tester.getRect(toggle).bottom),
    );
    final refresh = _key('refresh-subscription-demo-feed');
    expect(refresh.hitTestable(), findsOneWidget);
    expect(tester.getSize(refresh).height, greaterThanOrEqualTo(48));
    await tester.tap(refresh);
    expect(calls, ['refresh']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty Sources have three genuinely distinct welcome surfaces', (
    tester,
  ) async {
    sources.debugSetEntries([]);
    tester.view.physicalSize = const Size(400, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final design in const [
      HomeDesign.editorial,
      HomeDesign.instrument,
      HomeDesign.mosaic,
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(servers(design));
      await tester.pumpAndSettle();
      await tester.tap(_key('servers-mode-sources'));
      await tester.pumpAndSettle();
      final heading = find.text('Getting started');
      final add = _key('servers-empty-add');
      expect(heading, findsOneWidget);
      expect(add.hitTestable(), findsOneWidget);
      final panel = _key('servers-empty-${design.name}');
      expect(panel, findsOneWidget, reason: design.name);
      if (design == HomeDesign.editorial) {
        expect(
          find.descendant(of: panel, matching: find.byType(Divider)),
          findsOneWidget,
        );
      } else {
        expect(
          find.descendant(of: panel, matching: find.byIcon(Icons.add_rounded)),
          findsWidgets,
        );
      }
    }
  });

  testWidgets(
    'real empty Sources retain import sheet on all responsive layouts',
    (tester) async {
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      sources.debugSetEntries([]);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final design in const [
        HomeDesign.editorial,
        HomeDesign.instrument,
        HomeDesign.mosaic,
      ]) {
        for (final scenario in const [
          (name: 'normal', size: Size(400, 840), scale: 1.0, rtl: false),
          (name: 'compact', size: Size(320, 680), scale: 1.7, rtl: true),
          (name: 'landscape', size: Size(840, 360), scale: 1.7, rtl: false),
        ]) {
          final name = '${design.name}-empty-${scenario.name}';
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          tester.view.physicalSize = scenario.size;
          await tester.pumpWidget(
            servers(
              design,
              scale: scenario.scale,
              rtl: scenario.rtl,
              brightness: design == HomeDesign.instrument
                  ? Brightness.dark
                  : Brightness.light,
              amoled:
                  design == HomeDesign.instrument && scenario.name == 'compact',
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(_key('servers-mode-sources'));
          await tester.pumpAndSettle();
          final panel = _key('servers-empty-${design.name}');
          expect(panel, findsOneWidget, reason: name);
          expect(tester.takeException(), isNull, reason: name);
          await _frame(tester, name);
          final add = _key('servers-empty-add');
          await tester.ensureVisible(add);
          await tester.pumpAndSettle();
          expect(add.hitTestable(), findsOneWidget, reason: name);
          expect(
            tester.getRect(add).height,
            greaterThanOrEqualTo(48),
            reason: name,
          );
          if (scenario.name == 'normal') {
            // Open the existing import sheet, but do not select an import action.
            await tester.tap(add);
            await tester.pumpAndSettle();
            expect(find.byType(SubscriptionImportSheet), findsOneWidget);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(find.byType(SubscriptionImportSheet), findsNothing);
          }
          expect(tester.takeException(), isNull, reason: name);
        }
      }
    },
  );

  testWidgets(
    'real welcome actions preserve WARP/public callbacks and busy guard',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final calls = <String>[];
      for (final design in const [
        HomeDesign.standard,
        HomeDesign.signal,
        HomeDesign.editorial,
        HomeDesign.instrument,
        HomeDesign.mosaic,
      ]) {
        Widget screen(bool busy) => _app(
          Scaffold(
            body: SingleChildScrollView(
              child: SubscriptionsEmptyState(
                design: design,
                busy: busy,
                onAdd: () => calls.add('add'),
                onGetWarp: () => calls.add('warp'),
                onPickPublicTestServer: () => calls.add('public'),
              ),
            ),
          ),
          design,
          rtl: true,
          scale: 1.7,
        );
        await tester.pumpWidget(screen(false));
        await tester.pumpAndSettle();
        final add = _key('servers-empty-add');
        final warp = find.widgetWithText(TextButton, 'Get free WARP servers');
        final public = find.widgetWithText(
          TextButton,
          'Get Public Test Servers',
        );
        for (final (button, call) in [
          (add, 'add'),
          (warp, 'warp'),
          (public, 'public'),
        ]) {
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          expect(button.hitTestable(), findsOneWidget);
          expect(tester.getRect(button).height, greaterThanOrEqualTo(48));
          final before = calls.length;
          await tester.tap(button);
          expect(calls.length, before + 1);
          expect(calls.last, call);
        }
        await tester.pumpWidget(screen(true));
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(add).onPressed, isNull);
        expect(tester.widget<TextButton>(warp).onPressed, isNull);
        expect(tester.widget<TextButton>(public).onPressed, isNull);
        expect(tester.takeException(), isNull);
      }
      expect(calls.length, 15);
    },
  );

  testWidgets('featured Forma keeps closing punctuation with the title word', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const label = 'Автовыбор (быстрейший)';
    for (final rtl in [false, true]) {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 252,
                child: ExpressiveRouteRow(
                  name: label,
                  selected: true,
                  automatic: true,
                  latency: 48,
                  subtitle: 'Швейцария',
                  workspaceDesign: HomeDesign.mosaic,
                  workspaceFeatured: true,
                  borderRadius: BorderRadius.circular(24),
                  onTap: () {},
                  onDetails: () {},
                ),
              ),
            ),
          ),
          HomeDesign.mosaic,
          rtl: rtl,
          scale: 1.7,
        ),
      );
      await tester.pumpAndSettle();
      final title = tester.renderObject<RenderParagraph>(find.text(label));
      final beforeClose = title
          .getBoxesForSelection(
            const TextSelection(
              baseOffset: label.length - 2,
              extentOffset: label.length - 1,
            ),
          )
          .single;
      final close = title
          .getBoxesForSelection(
            const TextSelection(
              baseOffset: label.length - 1,
              extentOffset: label.length,
            ),
          )
          .single;
      expect(close.top, closeTo(beforeClose.top, .01), reason: 'RTL=$rtl');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('short Pult Nodes expose the real first row before scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(840, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(servers(HomeDesign.instrument, scale: 1.7));
    await tester.pumpAndSettle();
    expect(_key('servers-node-metrics'), findsOneWidget);
    expect(_key('vpn-1-auto').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final fullShell in [false, true]) {
    testWidgets(
      'approved server styles remain readable in real RU compact and landscape layouts${fullShell ? ' with dock' : ''}',
      (tester) async {
        // Synthetic input only, with no live provider and mocked native channels.
        await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
        sources.debugSetEntries([
          SubscriptionEntry(
            list: SubscriptionServers(
              id: 'demo-feed',
              name: 'Личная подписка',
              enabled: true,
              tagPrefix: '',
              detourPolicy: DetourPolicy.defaults,
              url: 'https://example.invalid/sub',
              lastNodeCount: 4,
            ),
          ),
          SubscriptionEntry(
            list: FolderServers(
              id: 'demo-folder',
              name: 'Рабочие серверы',
              enabled: true,
              tagPrefix: '',
              detourPolicy: DetourPolicy.defaults,
            ),
          ),
          SubscriptionEntry(
            list: SubscriptionServers(
              id: 'demo-second',
              name: 'Резервная подписка',
              enabled: false,
              tagPrefix: '',
              detourPolicy: DetourPolicy.defaults,
              url: 'https://example.invalid/second',
              lastNodeCount: 2,
            ),
          ),
        ]);
        const config = '''
{"outbounds":[
  {"type":"selector","tag":"vpn-1","outbounds":["vpn-1-auto","Швейцария","Германия","Нидерланды","Финляндия"]},
  {"type":"urltest","tag":"vpn-1-auto","mode":"fastest","tolerance":20,"outbounds":["Швейцария","Германия","Нидерланды","Финляндия"]},
  {"type":"vless","tag":"Швейцария"},{"type":"vless","tag":"Германия"},
  {"type":"vless","tag":"Нидерланды"},{"type":"vless","tag":"Финляндия"}
]}
''';
        state.value = HomeState(
          configRaw: config,
          tunnel: TunnelStatus.connected,
          selectedGroup: 'vpn-1',
          activeInGroup: 'vpn-1-auto',
          nodes: const [
            'vpn-1-auto',
            'Швейцария',
            'Германия',
            'Нидерланды',
            'Финляндия',
          ],
          ccGroups: const [
            CcGroup(
              tag: 'vpn-1-auto',
              type: 'URLTest',
              selectable: false,
              selected: 'Швейцария',
              isExpand: false,
              items: [],
            ),
          ],
          delayByDirection: const {
            'vpn-1': {
              'Швейцария': 48,
              'Германия': 67,
              'Нидерланды': 82,
              'Финляндия': 94,
            },
          },
        );
        home.debugSetConfigRaw(config);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final calls = <String>[];
        for (final design in const [
          HomeDesign.editorial,
          HomeDesign.instrument,
          HomeDesign.mosaic,
        ]) {
          for (final scenario in const [
            (name: 'normal', size: Size(400, 840), scale: 1.0, rtl: false),
            (name: 'compact', size: Size(320, 680), scale: 1.7, rtl: true),
            (name: 'landscape', size: Size(840, 360), scale: 1.7, rtl: false),
          ]) {
            final name =
                '${design.name}-${scenario.name}${fullShell ? '-full' : ''}';
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpAndSettle();
            tester.view.physicalSize = scenario.size;
            await tester.pumpWidget(
              servers(
                design,
                scale: scenario.scale,
                rtl: scenario.rtl,
                onSelect: calls.add,
                fullShell: fullShell,
                brightness: design == HomeDesign.instrument
                    ? Brightness.dark
                    : Brightness.light,
                amoled:
                    design == HomeDesign.instrument &&
                    scenario.name == 'compact',
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$name Nodes');
            if (fullShell) {
              for (var index = 0; index < 4; index++) {
                final target = _key('home-tab-$index');
                expect(target.hitTestable(), findsOneWidget, reason: name);
                expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
                expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
              }
            }
            await _frame(tester, '$name-nodes');
            final nodeScroll = find.descendant(
              of: find.byKey(const PageStorageKey('servers-nodes-scroll')),
              matching: find.byType(Scrollable),
            );
            final nodeSearch = _key('servers-node-search-trigger');
            await tester.scrollUntilVisible(
              nodeSearch,
              100,
              scrollable: nodeScroll,
            );
            await tester.pumpAndSettle();
            expect(nodeSearch.hitTestable(), findsOneWidget, reason: name);
            expect(tester.getRect(nodeSearch).height, greaterThanOrEqualTo(48));
            final selected = _key('Швейцария');
            await tester.scrollUntilVisible(
              selected,
              120,
              scrollable: nodeScroll,
            );
            await tester.pumpAndSettle();
            expect(selected.hitTestable(), findsOneWidget, reason: name);
            expect(tester.getRect(selected).height, greaterThanOrEqualTo(48));
            await tester.tap(selected);
            expect(calls.last, 'Швейцария', reason: name);
            await tester.pumpAndSettle();
            final mode = _key('servers-mode-sources');
            expect(mode.hitTestable(), findsOneWidget, reason: name);
            await tester.tap(mode);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$name Sources');
            await _frame(tester, '$name-sources');
            final sourceScroll = find.descendant(
              of: find.byKey(const PageStorageKey('servers-sources-scroll')),
              matching: find.byType(Scrollable),
            );
            for (final target in [
              'servers-arrange',
              'servers-source-search-trigger',
            ]) {
              final control = _key(target);
              await tester.scrollUntilVisible(
                control,
                100,
                scrollable: sourceScroll,
              );
              await tester.pumpAndSettle();
              expect(
                control.hitTestable(),
                findsOneWidget,
                reason: '$name $target',
              );
              expect(tester.getRect(control).height, greaterThanOrEqualTo(48));
            }
            final source = _key('demo-feed');
            await tester.scrollUntilVisible(
              source,
              120,
              scrollable: sourceScroll,
            );
            await tester.pumpAndSettle();
            expect(source.hitTestable(), findsOneWidget, reason: name);
            expect(tester.getRect(source).height, greaterThanOrEqualTo(48));
            final add = _key('servers-add');
            expect(add.hitTestable(), findsOneWidget, reason: name);
            expect(tester.getSize(add).height, greaterThanOrEqualTo(48));
            expect(tester.takeException(), isNull, reason: name);
          }
        }
        expect(calls.length, 9);
      },
    );
  }
}
