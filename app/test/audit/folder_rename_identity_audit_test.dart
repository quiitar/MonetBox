import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/screens/subscriptions_screen/entry_context_menu.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';

// Observe the actual live target at the UI/controller boundary without writing
// any user settings or invoking any network or native operations.
class _RenameObserver extends SubscriptionController {
  final calls = <(SubscriptionEntry, String)>[];

  @override
  Future<void> renameAt(int index, String name) async {
    calls.add((entries[index], name));
  }
}

SubscriptionEntry _folder(String id, String label) => SubscriptionEntry(
  list: FolderServers(
    id: id,
    name: label,
    enabled: true,
    tagPrefix: '',
    detourPolicy: DetourPolicy.defaults,
  ),
);

enum _Change { none, reorder, remove, replaceSameId }

void main() {
  for (final change in _Change.values) {
    testWidgets(
      'rename confirmation preserves selected folder: ${change.name}',
      (tester) async {
        final chosen = _folder('folder-chosen-fixture', 'Chosen folder');
        final other = _folder('folder-other-fixture', 'Other folder');
        final controller = _RenameObserver()..debugSetEntries([chosen, other]);
        final updater = AutoUpdater(controller);
        addTearDown(controller.dispose);
        addTearDown(updater.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => FilledButton(
                  onPressed: () => showEntryContextMenu(
                    context,
                    0,
                    chosen,
                    subController: controller,
                    autoUpdater: updater,
                  ),
                  child: const Text('Open folder menu'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open folder menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rename…'));
        await tester.pumpAndSettle();
        expect(find.text('Rename folder'), findsOneWidget);
        expect(find.text('Chosen folder'), findsOneWidget);
        await tester.enterText(find.byType(TextFormField), 'Renamed fixture');
        expect(controller.calls, isEmpty);

        // The confirmation remains open while the local list changes.
        final replacement = _folder(chosen.id, 'Replacement folder');
        controller.debugSetEntries(switch (change) {
          _Change.none => [chosen, other],
          _Change.reorder => [other, chosen],
          _Change.remove => [other],
          _Change.replaceSameId => [replacement, other],
        });
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        debugPrint(
          'audit rename dispatch ${change.name}: '
          '${controller.calls.map((c) => (c.$1.id, c.$1.name, c.$2)).toList()}',
        );
        expect(controller.calls, switch (change) {
          _Change.none || _Change.reorder => [(chosen, 'Renamed fixture')],
          _Change.remove || _Change.replaceSameId => isEmpty,
        });
        expect(tester.takeException(), isNull);
      },
    );
  }
}
