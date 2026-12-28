// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/source_entry.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/ui/theme/resolved_theme_appearance.dart';
import 'package:lxbox/screens/home/widgets/dashboard_routes.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/subscriptions_screen.dart';
import 'package:lxbox/screens/subscriptions_screen/entry_context_menu.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_import_sheet.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/vpn/cc_channel.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../services/theme_studio/theme_feedback_dispatcher_cases.dart'
    show Harness, feedback, tick, pulse;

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
Finder _inside(Finder parent, String value) =>
    find.descendant(of: parent, matching: find.text(value));

/// Overflow assertions miss illegible line breaks. Test the line geometry of
/// the actual Onest glyphs and verify the full system scale survives.
void _wholeWords(
  WidgetTester tester,
  Finder finder,
  double scale, {
  bool singleLine = false,
}) {
  expect(finder, findsOneWidget);
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  expect(paragraph.textScaler.scale(16), closeTo(16 * scale, .01));
  final text = paragraph.text.toPlainText();
  final ranges = singleLine
      ? [TextSelection(baseOffset: 0, extentOffset: text.length)]
      : [
          for (final match in RegExp(r'\S+').allMatches(text))
            TextSelection(baseOffset: match.start, extentOffset: match.end),
        ];
  for (final selection in ranges) {
    final boxes = paragraph.getBoxesForSelection(selection);
    expect(boxes, isNotEmpty);
    expect(
      boxes.map((box) => box.top.round()).toSet(),
      hasLength(1),
      reason:
          'word must not split across rows: "${selection.textInside(text)}" in "$text"',
    );
  }
}

void _target(WidgetTester tester, Finder finder) {
  expect(finder.hitTestable(), findsOneWidget);
  expect(tester.getSize(finder).width, greaterThanOrEqualTo(48));
  expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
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
  });

  setUp(() async {
    previous = PathProviderPlatform.instance;
    dir = await Directory.systemTemp.createTemp('compact_route_words_');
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
  });

  tearDown(() async {
    sources.dispose();
    LocaleController.I.resetForTesting();
    SettingsStorage.resetCacheForTesting();
    PathProviderPlatform.instance = previous;
    for (final ch in channels) {
      messenger.setMockMethodCallHandler(ch, null);
    }
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  Future<void> localeAndSize(
    WidgetTester tester,
    String locale,
    double width,
    double scale,
  ) async {
    await tester.runAsync(() => LocaleController.I.bootstrap(locale));
    tester.view.physicalSize = Size(width, 760);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
  }

  Widget themed(
    Widget child,
    double scale, {
    ThemePersonalization personalization = ThemePersonalization.empty,
  }) => MaterialApp(
    theme: expressiveTheme(
      brightness: Brightness.dark,
      amoled: true,
      resolved: personalization.isEmpty
          ? null
          : ResolvedThemeAppearance(
              colors: expressiveTheme(
                brightness: Brightness.dark,
                amoled: true,
              ).colorScheme,
              appearance: ThemeAppearance.legacy,
              personalization: personalization,
            ),
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
      child: child!,
    ),
    home: child,
  );

  Future<void> servers(
    WidgetTester tester,
    double scale, {
    ValueChanged<String>? onDetails,
    ThemePersonalization personalization = ThemePersonalization.empty,
  }) async {
    final home = HomeController()..debugSetConfigRaw(_config);
    final state = ValueNotifier(_routeState());
    final updater = AutoUpdater(sources);
    addTearDown(home.dispose);
    addTearDown(state.dispose);
    addTearDown(updater.dispose);
    await tester.pumpWidget(
      themed(
        SubscriptionsScreen(
          subController: sources,
          homeController: home,
          autoUpdater: updater,
          embedded: true,
          serverSlivers: [
            DashboardRouteSlivers(
              listenable: state,
              stateOf: () => state.value,
              onSelect: (_) {},
              onDetails: onDetails ?? (_) {},
              onManage: () {},
              onLatency: () {},
            ),
          ],
        ),
        scale,
        personalization: personalization,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> sourcesMode(WidgetTester tester) async {
    await tester.tap(_key('servers-mode-sources'));
    await tester.pumpAndSettle();
  }

  void title(WidgetTester tester, double scale) {
    final bar = find.byType(ExpressiveTopBar);
    _wholeWords(tester, _inside(bar, getLocalText.s('Servers')), scale);
    _target(tester, _key('servers-add'));
    _target(
      tester,
      find.byTooltip(getLocalText.s('Refresh all subscriptions')),
    );
  }

  void segments(WidgetTester tester, double scale) {
    for (final (mode, value) in [('nodes', 'Nodes'), ('sources', 'Sources')]) {
      final segment = _key('servers-mode-$mode');
      _target(tester, segment);
      _wholeWords(
        tester,
        _inside(segment, getLocalText.s(value)),
        scale,
        singleLine: true,
      );
    }
  }

  void autoRow(WidgetTester tester, double scale) {
    final row = _key('vpn-1-auto');
    _wholeWords(
      tester,
      _inside(row, getLocalText.s('Auto-select (fastest)')),
      scale,
    );
    _wholeWords(tester, _inside(row, 'Tallinn'), scale);
    _wholeWords(tester, _inside(row, getLocalText.s('%d ms', 27)), scale);
    _target(
      tester,
      find.descendant(
        of: row,
        matching: find.byTooltip(getLocalText.s('Details')),
      ),
    );
  }

  testWidgets('actual source context edit and copy dispatch once', (
    tester,
  ) async {
    await localeAndSize(tester, 'en', 400, 1);
    final h = Harness();
    h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
    final updater = AutoUpdater(sources);
    addTearDown(updater.dispose);
    final entry = sources.entries.single;
    await tester.pumpWidget(
      ThemeFeedbackScope(
        dispatcher: h.dispatcher,
        refresh: (_) {},
        child: themed(
          Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                style: const ButtonStyle(enableFeedback: false),
                onPressed: () => showEntryContextMenu(
                  context,
                  0,
                  entry,
                  subController: sources,
                  autoUpdater: updater,
                ),
                child: const Text('Open actual sources menu'),
              ),
            ),
          ),
          1,
        ),
      ),
    );
    await tester.tap(find.text('Open actual sources menu'));
    await tester.pumpAndSettle();
    expect(h.driver.calls, isEmpty);
    await tester.tap(find.text('Edit source…'));
    await tester.pumpAndSettle();
    expect(h.driver.calls.single.action, ThemeFeedbackAction.sourceEdit);
    expect(find.text('Edit source'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    h.clock.advance(110);
    await tester.tap(find.text('Open actual sources menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy URL'));
    await tester.pumpAndSettle();
    expect(h.driver.calls.map((c) => c.action), [
      ThemeFeedbackAction.sourceEdit,
      ThemeFeedbackAction.commonCopy,
    ]);
    expect(entry.url, 'https://example.invalid/sub');
  });

  testWidgets(
    'actual source card nested actions each resolve the correct accepted ID once',
    (tester) async {
      await localeAndSize(tester, 'en', 400, 1);
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      var toggles = 0;
      var refreshes = 0;
      var details = 0;
      var menus = 0;
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: themed(
            Scaffold(
              body: SubscriptionEntryTile(
                entry: sources.entries.single,
                subController: sources,
                onToggle: () => toggles++,
                onLaunchUrl: (_) {},
                onLongPress: (_) => menus++,
                onTap: (_) => details++,
                onRefresh: () => refreshes++,
              ),
            ),
            1,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(toggles, 1);
      expect(h.driver.calls.single.action, ThemeFeedbackAction.sourceToggle);
      h.clock.advance(110);
      await tester.tap(
        find.byKey(const ValueKey('refresh-subscription-demo-feed')),
      );
      await tester.pumpAndSettle();
      expect(refreshes, 1);
      expect(h.driver.calls.last.action, ThemeFeedbackAction.sourceRefreshOne);
      h.clock.advance(110);
      await tester.tap(find.text('Northline'));
      await tester.pumpAndSettle();
      expect(details, 1);
      expect(h.driver.calls.last.action, ThemeFeedbackAction.sourceDetail);
      h.clock.advance(110);
      await tester.tap(find.byTooltip(getLocalText.s('More options')));
      await tester.pumpAndSettle();
      expect(menus, 1);
      expect(h.driver.calls.last.action, ThemeFeedbackAction.sourceMenu);
      expect(h.driver.calls.length, 4);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'import scroll reserves navigation inset exactly once in compact direct and modal layouts',
    (tester) async {
      await localeAndSize(tester, 'en', 320, 1.7);
      final draft = TextEditingController(text: 'https://example.invalid/sub');
      addTearDown(draft.dispose);
      Widget importer() => SubscriptionImportSheet(
        controller: sources,
        draft: draft,
        onSubmit: () async => false,
        hasCamera: true,
        hasPublicServers: false,
        autoUpdateEnabled: false,
        startWithLink: true,
      );
      final scroll = _key('servers-import-sheet');
      final submit = _key('servers-submit-link');
      double scrollBottomPadding() => tester
          .widget<SingleChildScrollView>(scroll)
          .padding!
          .resolve(TextDirection.ltr)
          .bottom;
      Future<void> lastControlReachable(double safeEdge) async {
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        expect(submit.hitTestable(), findsOneWidget);
        expect(tester.getRect(submit).bottom, lessThanOrEqualTo(safeEdge));
        expect(tester.takeException(), isNull);
      }

      // A standalone presentation has no ancestor consuming the nav bar.
      await tester.pumpWidget(themed(Scaffold(body: importer()), 1.7));
      await tester.pumpAndSettle();
      expect(MediaQuery.paddingOf(tester.element(scroll)).bottom, 24);
      expect(scrollBottomPadding(), 20 + 24);
      await lastControlReachable(760 - 24);

      // The real shared sheet owns nav/IME insets; the nested scroll retains
      // just its 20dp content padding rather than adding the bars twice.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => showExpressiveBottomSheet<void>(
                  context: context,
                  builder: (_) => importer(),
                ),
                child: const Text('Open import'),
              ),
            ),
          ),
          1.7,
        ),
      );
      await tester.tap(find.text('Open import'));
      await tester.pumpAndSettle();
      for (final keyboard in [false, true]) {
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard ? 160 : 0);
        tester.view.padding = FakeViewPadding(
          top: 24,
          bottom: keyboard ? 0 : 24,
        );
        await tester.pumpAndSettle();
        final mq = MediaQuery.of(tester.element(scroll));
        expect(mq.padding.bottom, 0);
        expect(mq.viewInsets.bottom, 0);
        expect(scrollBottomPadding(), 20);
        final safeEdge = 760.0 - (keyboard ? 160 : 24);
        expect(tester.getRect(scroll).bottom, lessThanOrEqualTo(safeEdge));
        await lastControlReachable(safeEdge);
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'import method choices and actual link submission keep distinct feedback IDs',
    (tester) async {
      await localeAndSize(tester, 'en', 400, 1);
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      final draft = TextEditingController(text: 'https://example.invalid/sub');
      addTearDown(draft.dispose);
      var submits = 0;
      final choices = <ServerImportAction>[];
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: themed(
            Scaffold(
              body: Builder(
                builder: (context) => FilledButton(
                  style: const ButtonStyle(enableFeedback: false),
                  onPressed: () async {
                    final selected =
                        await showExpressiveBottomSheet<ServerImportAction>(
                          context: context,
                          builder: (_) => SubscriptionImportSheet(
                            controller: sources,
                            draft: draft,
                            onSubmit: () async {
                              submits++;
                              return false;
                            },
                            hasCamera: true,
                            hasPublicServers: false,
                            autoUpdateEnabled: false,
                          ),
                        );
                    if (selected != null) choices.add(selected);
                  },
                  child: const Text('Open import'),
                ),
              ),
            ),
            1,
          ),
        ),
      );
      await tester.tap(find.text('Open import'));
      await tester.pumpAndSettle();
      await tester.tap(_key('servers-link-method'));
      await tester.pumpAndSettle();
      expect(
        h.driver.calls.single.action,
        ThemeFeedbackAction.overlaysSheetTab,
      );
      h.clock.advance(110);
      await tester.tap(_key('servers-submit-link'));
      await tester.pumpAndSettle();
      expect(submits, 1);
      expect(h.driver.calls.last.action, ThemeFeedbackAction.sourceImportLink);
      h.clock.advance(110);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        h.driver.calls.length,
        2,
        reason: 'modal dismissal never auto-emits',
      );
      await tester.tap(find.text('Open import'));
      await tester.pumpAndSettle();
      await tester.tap(_key('servers-clipboard-method'));
      await tester.pumpAndSettle();
      expect(choices, [ServerImportAction.clipboard]);
      expect(
        h.driver.calls.last.action,
        ThemeFeedbackAction.sourceImportClipboard,
      );
      h.clock.advance(110);
      await tester.tap(find.text('Open import'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(getLocalText.s('Scan QR code')));
      await tester.pumpAndSettle();
      expect(choices, [ServerImportAction.clipboard, ServerImportAction.qr]);
      expect(h.driver.calls.last.action, ThemeFeedbackAction.sourceImportQr);
      expect(h.driver.calls.length, 4);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RU Sources header keeps server word intact beside real actions at 320/1.7',
    (tester) async {
      await localeAndSize(tester, 'ru', 320, 1.7);
      await servers(tester, 1.7);
      await sourcesMode(tester);
      title(tester, 1.7);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'source action aliases stay pinned and compact mode retains canonical header actions',
    (tester) async {
      final personalization = ThemePersonalization(
        labels: {
          ThemeLabelId.sourceAddAlias: {ThemeLabelLocale.en: 'My sources'},
          ThemeLabelId.sourceRefreshAlias: {ThemeLabelLocale.en: 'Sync'},
        },
      );
      sources.debugSetEntries([
        for (var i = 0; i < 12; i++)
          SubscriptionEntry(
            list: SubscriptionServers(
              id: 'demo-feed-$i',
              name: 'Source $i',
              enabled: true,
              tagPrefix: '',
              detourPolicy: DetourPolicy.defaults,
              url: 'https://example.invalid/sub/$i',
              lastNodeCount: 2,
            ),
          ),
      ]);
      await localeAndSize(tester, 'en', 400, 1);
      await servers(tester, 1, personalization: personalization);
      await sourcesMode(tester);
      final add = _key('servers-add');
      final refresh = find.ancestor(
        of: find.text('Sync'),
        matching: find.byType(OutlinedButton),
      );
      _target(tester, add);
      _target(tester, refresh);
      expect(find.text('My sources'), findsOneWidget);
      expect(find.text('Sync'), findsOneWidget);
      final initialAdd = tester.getRect(add);
      final initialRefresh = tester.getRect(refresh);
      final viewport = find.byKey(
        const PageStorageKey('servers-sources-scroll'),
      );
      await tester.drag(viewport, const Offset(0, -450));
      await tester.pumpAndSettle();
      _target(tester, add);
      _target(tester, refresh);
      expect(tester.getRect(add), initialAdd);
      expect(tester.getRect(refresh), initialRefresh);

      await tester.pumpWidget(const SizedBox.shrink());
      await localeAndSize(tester, 'en', 320, 1.7);
      await servers(tester, 1.7, personalization: personalization);
      await sourcesMode(tester);
      title(tester, 1.7);
      expect(find.text('My sources'), findsNothing);
      expect(find.text('Sync'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RU dock keeps selected caption whole and icon targets stable at 320/1.7',
    (tester) async {
      await localeAndSize(tester, 'ru', 320, 1.7);
      var selected = 0;
      await tester.pumpWidget(
        themed(
          StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: const SizedBox.shrink(),
              bottomNavigationBar: ExpressiveBottomDock(
                index: selected,
                onSelect: (index) => setState(() => selected = index),
                showUnreadBadge: false,
              ),
            ),
          ),
          1.7,
        ),
      );
      await tester.pumpAndSettle();
      final targets = [
        for (var i = 0; i < 3; i++) tester.getRect(_key('home-tab-$i')),
      ];
      for (final (index, canonical) in [
        (0, 'Home'),
        (1, 'Servers'),
        (2, 'Settings'),
      ]) {
        final target = _key('home-tab-$index');
        await tester.tap(target);
        await tester.pumpAndSettle();
        _target(tester, target);
        _wholeWords(
          tester,
          find.text(getLocalText.s(canonical)),
          1.7,
          singleLine: true,
        );
        for (var i = 0; i < 3; i++) {
          expect(tester.getRect(_key('home-tab-$i')), targets[i]);
          expect(
            find.bySemanticsLabel(
              getLocalText.s(['Home', 'Servers', 'Settings'][i]),
            ),
            findsWidgets,
          );
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'source workspace stays selected when routes appear in the background',
    (tester) async {
      await localeAndSize(tester, 'ru', 400, 1);
      final home = HomeController()..debugSetConfigRaw('{}');
      final updater = AutoUpdater(sources);
      addTearDown(home.dispose);
      addTearDown(updater.dispose);
      await tester.pumpWidget(
        themed(
          SubscriptionsScreen(
            subController: sources,
            homeController: home,
            autoUpdater: updater,
            embedded: true,
            serverSlivers: [
              DashboardRouteSlivers(
                listenable: home,
                stateOf: () => home.state,
                onSelect: (_) {},
                onDetails: (_) {},
                onManage: () {},
                onLatency: () {},
              ),
            ],
          ),
          1,
        ),
      );
      await tester.pumpAndSettle();
      expect(_key('servers-add').hitTestable(), findsOneWidget);
      home.debugSetConfigRaw(_config);
      await tester.pumpAndSettle();
      expect(
        _key('servers-add').hitTestable(),
        findsOneWidget,
        reason:
            'config rebuild must not unexpectedly replace the user’s source workspace',
      );
      await tester.tap(_key('servers-mode-nodes'));
      await tester.pumpAndSettle();
      expect(_key('servers-add').hitTestable(), findsNothing);
    },
  );

  testWidgets('RU Nodes/Sources segments never split words at 320/1.7', (
    tester,
  ) async {
    await localeAndSize(tester, 'ru', 320, 1.7);
    await servers(tester, 1.7);
    await sourcesMode(tester);
    segments(tester, 1.7);
    await tester.tap(_key('servers-mode-nodes'));
    await tester.pumpAndSettle();
    segments(tester, 1.7);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'RU fastest auto row keeps title words intact and detail action at 320/1.7',
    (tester) async {
      await localeAndSize(tester, 'ru', 320, 1.7);
      final details = <String>[];
      await servers(tester, 1.7, onDetails: details.add);
      autoRow(tester, 1.7);
      await tester.tap(
        find.descendant(
          of: _key('vpn-1-auto'),
          matching: find.byTooltip(getLocalText.s('Details')),
        ),
      );
      expect(details, ['vpn-1-auto']);
      expect(tester.takeException(), isNull);
    },
  );

  for (final locale in ['ru', 'en', 'zh']) {
    for (final (width, scale) in [(320.0, 1.7), (400.0, 1.0)]) {
      testWidgets(
        'actual picker and Sources/Nodes preserve words $locale $width/$scale',
        (tester) async {
          await localeAndSize(tester, locale, width, scale);
          final state = ValueNotifier(_routeState());
          addTearDown(state.dispose);
          await tester.pumpWidget(
            themed(
              Scaffold(
                body: Builder(
                  builder: (context) => FilledButton(
                    onPressed: () => showExpressiveBottomSheet<String>(
                      context: context,
                      builder: (_) => DashboardRoutePicker(
                        listenable: state,
                        stateOf: () => state.value,
                        onLatency: () {},
                      ),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
              scale,
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          final picker = find.byType(DashboardRoutePicker);
          _wholeWords(
            tester,
            _inside(picker, getLocalText.s('Choose a server')),
            scale,
          );
          for (final label in ['Search', 'Test latency']) {
            _target(
              tester,
              find.descendant(
                of: picker,
                matching: find.byTooltip(getLocalText.s(label)),
              ),
            );
          }
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await servers(tester, scale);
          segments(tester, scale);
          autoRow(tester, scale);
          await sourcesMode(tester);
          segments(tester, scale);
          title(tester, scale);
          if (width == 400) {
            expect(
              tester.getSize(_key('servers-mode-nodes')).width,
              closeTo(tester.getSize(_key('servers-mode-sources')).width, .5),
            );
            final titleRect = tester.getRect(
              _inside(find.byType(ExpressiveTopBar), getLocalText.s('Servers')),
            );
            final addRect = tester.getRect(_key('servers-add'));
            expect(titleRect.center.dy, closeTo(addRect.center.dy, 1));
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
