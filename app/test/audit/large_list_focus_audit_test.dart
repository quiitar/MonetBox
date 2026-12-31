import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/node_spec.dart';
import 'package:lxbox/models/node_warning.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/source_entry.dart';
import 'package:lxbox/models/source_chain.dart';
import 'package:lxbox/screens/folder_detail_screen.dart';
import 'package:lxbox/screens/subscriptions_screen.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/services/template_loader.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import '../parser/engine_test_setup.dart';
import '../services/assistant/assistant_fixtures.dart' show setUpTempStorage;

class _LocalSources extends SubscriptionController {
  List<SourceEntry>? scene;
  @override
  Future<List<SourceEntry>> sourceEntries() async =>
      scene ?? [for (final entry in entries) ContainerEntry(entry.list)];
  void replace(List<SubscriptionEntry> current) {
    debugSetEntries(current);
    notifyListeners();
  }
}

class _SwappableFolderEntry extends SubscriptionEntry {
  _SwappableFolderEntry(this.current) : super(list: current);
  FolderServers current;
  @override
  ServerList get list => current;
  void replaceSnapshot(FolderServers next) {
    current = next;
    notifyListeners();
  }
}

String _memberLabel(int i) => 'Fixture member ${i.toString().padLeft(3, '0')}';
String _sourceLabel(int i) =>
    'Fixture source ${i.toString().padLeft(3, '0')}'
    '${switch (i % 3) {
      0 => '',
      1 => ' with a normal label',
      _ => ' with an ordinary long name and more words',
    }}';
FolderMember _member(int i) => FolderMember(
  raw: '',
  node: UnknownTypeSpec(
    id: 'fixture-member-$i',
    tag: _memberLabel(i),
    label: _memberLabel(i),
    type: 'local-display-fixture',
    body: const {},
    warnings: i % 4 == 0
        ? [const RegistryWarning(code: 'form_unrecognized')]
        : [],
  ),
);
SubscriptionEntry _folder(String id, String label, {int count = 0}) =>
    SubscriptionEntry(
      list: FolderServers(
        id: id,
        name: label,
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        members: [for (var i = 0; i < count; i++) _member(i)],
      ),
    );
Widget _app(Widget child) => MaterialApp(
  theme: expressiveTheme(brightness: Brightness.light),
  builder: (context, navigator) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(1.7)),
    child: navigator!,
  ),
  home: child,
);
Future<void> _warm(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.runAsync(() async {
    await SettingsStorage.getDirections();
    await SettingsStorage.getLinkGroups();
    await SettingsStorage.getChains();
    await SettingsStorage.getAutoUpdateSubs();
  });
}

Future<void> _settleFocus(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 400));
  expect(tester.takeException(), isNull);
}

void _reportVisible(WidgetTester t, Finder list, String prefix) {
  final scrollable = find
      .descendant(of: list, matching: find.byType(Scrollable))
      .first;
  final pos = t.state<ScrollableState>(scrollable).position;
  final labels = find
      .byWidgetPredicate(
        (w) => w is Text && (w.data?.startsWith(prefix) ?? false),
      )
      .hitTestable()
      .evaluate()
      .map((e) => (e.widget as Text).data)
      .toList();
  debugPrint('audit $prefix scroll offset=${pos.pixels}, visible=$labels');
}

Finder _folderHighlights() => find.descendant(
  of: find.byType(ReorderableListView),
  matching: find.byWidgetPredicate(
    (w) =>
        w is AnimatedContainer &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).color != null,
  ),
);
List<SubscriptionEntry> _sourceHighlights(WidgetTester t) => t
    .widgetList<SubscriptionEntryTile>(find.byType(SubscriptionEntryTile))
    .where((tile) => tile.highlight > 0)
    .map((tile) => tile.entry)
    .toList();
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadEngineSections();
    await TemplateLoader.load();
  });
  tearDownAll(unloadEngineSections);
  setUp(setUpTempStorage);
  for (final target in [1, 137]) {
    testWidgets('member owner navigation reveals row $target at large text', (
      tester,
    ) async {
      await _warm(tester);
      final entry = _folder('fixture-folder', 'Fixture folder', count: 160);
      final controller = _LocalSources()..debugSetEntries([entry]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _app(
          FolderDetailScreen(
            entry: entry,
            controller: controller,
            focusMemberIndex: target,
          ),
        ),
      );
      await _settleFocus(tester);
      _reportVisible(
        tester,
        find.byType(ReorderableListView),
        'Fixture member',
      );
      final label = find.text(_memberLabel(target));
      expect(label.hitTestable(), findsOneWidget);
      final highlighted = find.ancestor(
        of: label,
        matching: find.byWidgetPredicate(
          (w) =>
              w is AnimatedContainer &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color != null,
        ),
      );
      expect(highlighted, findsOneWidget);
    });
  }
  for (final target in [1, 104]) {
    testWidgets('source owner navigation reveals card $target at large text', (
      tester,
    ) async {
      await _warm(tester);
      final entries = [
        for (var i = 0; i < 120; i++)
          _folder('fixture-source-$i', _sourceLabel(i)),
      ];
      final controller = _LocalSources()..debugSetEntries(entries);
      final home = HomeController();
      final updater = AutoUpdater(controller);
      addTearDown(controller.dispose);
      addTearDown(home.dispose);
      addTearDown(updater.dispose);
      await tester.pumpWidget(
        _app(
          SubscriptionsScreen(
            subController: controller,
            homeController: home,
            autoUpdater: updater,
            focusEntryId: entries[target].id,
          ),
        ),
      );
      await _settleFocus(tester);
      _reportVisible(
        tester,
        find.byKey(const PageStorageKey('servers-sources-scroll')),
        'Fixture source',
      );
      expect(find.text(_sourceLabel(target)).hitTestable(), findsOneWidget);
      expect(_sourceHighlights(tester), [entries[target]]);
    });
  }
  testWidgets(
    'source owner focus cancels if target disappears during navigation',
    (tester) async {
      await _warm(tester);
      final entries = [
        for (var i = 0; i < 120; i++)
          _folder('fixture-source-$i', _sourceLabel(i)),
      ];
      final controller = _LocalSources()..debugSetEntries(entries);
      final home = HomeController();
      final updater = AutoUpdater(controller);
      addTearDown(controller.dispose);
      addTearDown(home.dispose);
      addTearDown(updater.dispose);
      await tester.pumpWidget(
        _app(
          SubscriptionsScreen(
            subController: controller,
            homeController: home,
            autoUpdater: updater,
            focusEntryId: entries[104].id,
          ),
        ),
      );
      controller.replace([
        for (final (i, entry) in entries.indexed)
          if (i != 104) entry,
      ]);
      await _settleFocus(tester);
      expect(_sourceHighlights(tester), isEmpty);
      expect(find.text(_sourceLabel(104)), findsNothing);
    },
  );
  testWidgets('disposing the owner screen cancels its pending focus', (
    tester,
  ) async {
    await _warm(tester);
    final entry = _folder('fixture-folder', 'Fixture folder', count: 160);
    final controller = _LocalSources()..debugSetEntries([entry]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        FolderDetailScreen(
          entry: entry,
          controller: controller,
          focusMemberIndex: 137,
        ),
      ),
    );
    await tester.pumpWidget(_app(const SizedBox.shrink()));
    await _settleFocus(tester);
    expect(find.byType(FolderDetailScreen), findsNothing);
  });
  testWidgets('source focus does not transfer flash to a same-ID replacement', (
    tester,
  ) async {
    await _warm(tester);
    final entries = [
      for (var i = 0; i < 3; i++) _folder('fixture-source-$i', _sourceLabel(i)),
    ];
    final controller = _LocalSources()..debugSetEntries(entries);
    final home = HomeController();
    final updater = AutoUpdater(controller);
    addTearDown(controller.dispose);
    addTearDown(home.dispose);
    addTearDown(updater.dispose);
    await tester.pumpWidget(
      _app(
        SubscriptionsScreen(
          subController: controller,
          homeController: home,
          autoUpdater: updater,
          focusEntryId: entries[1].id,
        ),
      ),
    );
    await _settleFocus(tester);
    expect(_sourceHighlights(tester), [entries[1]]);
    final replacement = _folder(entries[1].id, 'Replacement source');
    controller.replace([entries[0], replacement, entries[2]]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Replacement source').hitTestable(), findsOneWidget);
    expect(_sourceHighlights(tester), isEmpty);
  });
  testWidgets('folder focus does not transfer flash to a reordered member', (
    tester,
  ) async {
    await _warm(tester);
    final members = [for (var i = 0; i < 3; i++) _member(i)];
    FolderServers folder(List<FolderMember> rows) => FolderServers(
      id: 'fixture-folder',
      name: 'Fixture folder',
      enabled: true,
      tagPrefix: '',
      detourPolicy: DetourPolicy.defaults,
      members: rows,
    );
    final entry = _SwappableFolderEntry(folder(members));
    final controller = _LocalSources()..debugSetEntries([entry]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        FolderDetailScreen(
          entry: entry,
          controller: controller,
          focusMemberIndex: 1,
        ),
      ),
    );
    await _settleFocus(tester);
    expect(_folderHighlights(), findsOneWidget);
    expect(
      find.descendant(
        of: _folderHighlights(),
        matching: find.text(_memberLabel(1)),
      ),
      findsOneWidget,
    );
    entry.replaceSnapshot(folder([members[0], members[2], members[1]]));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(_memberLabel(2)).hitTestable(), findsOneWidget);
    expect(_folderHighlights(), findsNothing);
  });
  testWidgets(
    'source focus uses unified list indices including non-container cards',
    (tester) async {
      await _warm(tester);
      final entries = [
        for (var i = 0; i < 42; i++)
          _folder('fixture-source-$i', _sourceLabel(i)),
      ];
      final controller = _LocalSources()..debugSetEntries(entries);
      controller.scene = [
        for (final (i, entry) in entries.indexed) ...[
          ChainEntry(
            SourceChain(tag: 'Inactive UI fixture $i', enabled: false),
          ),
          ContainerEntry(entry.list),
        ],
      ];
      final home = HomeController();
      final updater = AutoUpdater(controller);
      addTearDown(controller.dispose);
      addTearDown(home.dispose);
      addTearDown(updater.dispose);
      await tester.pumpWidget(
        _app(
          SubscriptionsScreen(
            subController: controller,
            homeController: home,
            autoUpdater: updater,
            focusEntryId: entries[36].id,
          ),
        ),
      );
      await _settleFocus(tester);
      expect(find.text(_sourceLabel(36)).hitTestable(), findsOneWidget);
      expect(_sourceHighlights(tester), [entries[36]]);
    },
  );
}
