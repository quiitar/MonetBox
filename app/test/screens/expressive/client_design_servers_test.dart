// ignore_for_file: depend_on_referenced_packages
import 'dart:io';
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
import 'package:lxbox/screens/subscriptions_screen.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/ui/theme/client_design.dart';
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

Widget _app(
  Widget child,
  HomeDesign design, {
  double scale = 1,
  bool rtl = false,
}) {
  final theme = expressiveTheme(brightness: Brightness.light);
  return MaterialApp(
    theme: theme.copyWith(
      extensions: [...theme.extensions.values, ClientDesign(design)],
    ),
    builder: (context, body) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
      child: Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: body!,
      ),
    ),
    home: child,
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
      for (final design in HomeDesign.values.where((d) => !d.isLegacy)) {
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
      expect(radii.length, greaterThanOrEqualTo(4));
      expect(calls.length, 6);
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
      for (final design in HomeDesign.values) {
        await tester.pumpWidget(
          servers(design, scale: 1.7, rtl: true, onSelect: calls.add),
        );
        await tester.pumpAndSettle();
        final row = _key('Tallinn');
        final next = _key('Amsterdam');
        expect(row, findsOneWidget);
        expect(next, findsOneWidget);
        final padding = tester.widget<Padding>(row).padding;
        rowInsets.add(padding);
        if (design.isLegacy) expect(padding, const EdgeInsets.only(bottom: 3));
        if (design == HomeDesign.editorial || design == HomeDesign.obsidian) {
          expect(padding, EdgeInsets.zero);
        }
        expect(tester.getRect(row).height, greaterThanOrEqualTo(48));
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(calls.last, 'Tallinn');
        expect(tester.takeException(), isNull);
      }
      expect(calls.length, HomeDesign.values.length);
      expect(rowInsets.length, greaterThanOrEqualTo(5));
    },
  );
}
