import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/node_spec.dart';
import 'package:lxbox/models/node_link.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/screens/folder_detail_screen.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/template_loader.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

import '../parser/engine_test_setup.dart';
import '../services/assistant/assistant_fixtures.dart' show setUpTempStorage;

// Count actual reads from the model's existing list, without altering results.
class _CountedMembers extends ListBase<FolderMember> {
  _CountedMembers(this._members);
  final List<FolderMember> _members;
  int reads = 0;
  @override
  int get length => _members.length;
  @override
  set length(int value) => throw UnsupportedError('read-only fixture');
  @override
  FolderMember operator [](int index) {
    reads++;
    return _members[index];
  }

  @override
  void operator []=(int index, FolderMember value) =>
      throw UnsupportedError('read-only fixture');
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadEngineSections();
    await TemplateLoader.load();
  });
  tearDownAll(unloadEngineSections);
  setUp(setUpTempStorage);

  for (final linked in [false, true]) {
    testWidgets(
      'large folder initial viewport scales without quadratic scans (fixed links=$linked)',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.runAsync(() async {
          await SettingsStorage.getDirections();
          await SettingsStorage.getLinkGroups();
          await SettingsStorage.getChains();
        });
        // Keep the number of local references fixed as list length changes,
        // so this isolates the row badge's repeated traversal from the
        // separate fixed-workload probe-note calculation.
        Future<(int, int)> sample(int count) async {
          final members = _CountedMembers([
            for (var i = 0; i < count; i++)
              FolderMember(
                raw: '',
                detour: linked && i < 16 && i % 10 == 1
                    ? NodeLink(
                        folderId: 'fixture-folder-$count',
                        tag: 'Fixture ${i - 1}',
                      )
                    : NodeLink.none,
                node: UnknownTypeSpec(
                  id: 'fixture-$i',
                  tag: 'Fixture $i',
                  label: 'Fixture $i',
                  type: 'local-display-fixture',
                  body: const {},
                ),
              ),
          ]);
          final folder = FolderServers(
            id: 'fixture-folder-$count',
            name: 'Folder',
            enabled: true,
            tagPrefix: '',
            detourPolicy: DetourPolicy.defaults,
            members: members,
          );
          expect(identical(folder.members, members), isTrue);
          final entry = SubscriptionEntry(list: folder);
          final controller = SubscriptionController()..debugSetEntries([entry]);
          members.reads = 0;
          try {
            await tester.pumpWidget(
              MaterialApp(
                theme: expressiveTheme(brightness: Brightness.light),
                home: FolderDetailScreen(entry: entry, controller: controller),
              ),
            );
            // Sample identical first-layout phase; no scrolling or probing.
            expect(tester.takeException(), isNull);
            final rendered = find
                .byWidgetPredicate(
                  (w) =>
                      w is Text &&
                      ((w.data?.startsWith('Fixture ') ?? false) ||
                          (w.data?.startsWith('⚙ Fixture ') ?? false)),
                )
                .evaluate()
                .length;
            return (members.reads, rendered);
          } finally {
            await tester.pumpWidget(const SizedBox());
            controller.dispose();
          }
        }

        final small = await sample(80);
        final large = await sample(160);
        debugPrint('audit folder reads small=$small, large=$large');
        expect(
          large.$2,
          small.$2,
          reason: 'same viewport renders same number of rows',
        );
        expect(
          large.$2,
          lessThan(80),
          reason: 'lazy rows, not eagerly rendered',
        );
        expect(
          large.$1,
          lessThan(small.$1 * 3),
          reason:
              'doubling list length should not quadruple model reads for the same viewport',
        );
      },
    );
  }
  testWidgets(
    'folder badge display preserves local references across list changes',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await SettingsStorage.getDirections();
        await SettingsStorage.getLinkGroups();
        await SettingsStorage.getChains();
      });
      final first = _row('relay', 'Relay first', enabled: false);
      final second = _row('relay', 'Relay second');
      final replacement = _row('other', 'Replacement');
      final self = _row(
        'self',
        'Self only',
        detour: const NodeLink(folderId: 'fixture-folder', tag: 'self'),
      );
      final external = _row(
        'outside',
        'Foreign only',
        detour: const NodeLink(folderId: 'other-folder', tag: 'other'),
      );
      final missing = _row(
        'missing',
        'Missing target',
        detour: const NodeLink(folderId: 'fixture-folder', tag: 'absent'),
      );
      final unnamed = _row('', 'Nameless');
      final unreadable = FolderMember(
        raw: '',
        nameHint: 'Unreadable local fixture',
      );
      FolderMember origin(String tag) => _row(
        'origin',
        'Origin',
        detour: NodeLink(folderId: 'fixture-folder', tag: tag),
      );

      final initial = _folder([
        first,
        second,
        replacement,
        origin('relay'),
        self,
        external,
        missing,
        unnamed,
        unreadable,
      ]);
      final entry = _SwappableFolderEntry(initial);
      final controller = SubscriptionController()..debugSetEntries([entry]);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          home: FolderDetailScreen(entry: entry, controller: controller),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(
        _badgeNames(tester),
        unorderedEquals(['⚙ Relay first', '⚙ Relay second']),
      );
      for (final title in [
        'Origin',
        'Self only',
        'Foreign only',
        'Missing target',
        'Nameless',
        'Replacement',
      ]) {
        expect(find.text(title), findsOneWidget);
      }

      // Same folder ID, different snapshot; changed local target and row order.
      entry.replaceSnapshot(
        _folder([
          replacement,
          origin('other'),
          second,
          first,
          self,
          external,
          missing,
          unnamed,
          unreadable,
        ]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(_badgeNames(tester), ['⚙ Replacement']);
      expect(find.text('Relay first'), findsOneWidget);
      expect(find.text('Relay second'), findsOneWidget);

      // Remove the reference, leave the same ID and target in the folder.
      entry.replaceSnapshot(
        _folder([
          replacement,
          first,
          second,
          self,
          external,
          missing,
          unnamed,
          unreadable,
        ]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(_badgeNames(tester), isEmpty);
      expect(find.text('Replacement'), findsOneWidget);
    },
  );
}

FolderMember _row(
  String tag,
  String label, {
  NodeLink detour = NodeLink.none,
  bool enabled = true,
}) => FolderMember(
  raw: '',
  node: UnknownTypeSpec(
    id: label,
    tag: tag,
    label: label,
    type: 'local-display-fixture',
    body: const {},
  ),
  detour: detour,
  enabled: enabled,
);

FolderServers _folder(List<FolderMember> members) => FolderServers(
  id: 'fixture-folder',
  name: 'Folder',
  enabled: true,
  tagPrefix: 'Local prefix',
  detourPolicy: DetourPolicy.defaults,
  members: members,
);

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

List<String> _badgeNames(WidgetTester tester) => tester
    .widgetList<Text>(
      find.byWidgetPredicate(
        (w) => w is Text && (w.data?.startsWith('⚙ ') ?? false),
      ),
    )
    .map((text) => text.data!)
    .toList();
