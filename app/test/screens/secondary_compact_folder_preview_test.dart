// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/import_rule.dart';
import 'package:lxbox/screens/folder_detail/find_replace_tab.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/widgets/import_rule_editor.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../parser/engine_test_setup.dart';
import '../services/folder_rule_helper.dart';
import '../support/secondary_compact_fixture.dart';

class _LocalPaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _LocalPaths(this.root);
  final String root;
  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
}

void main() {
  setUpAll(loadEngineSections);
  tearDownAll(unloadEngineSections);
  for (final direction in TextDirection.values) {
    testWidgets(
      'Folder preview count remains visible at 320dp / 170% $direction',
      (tester) async {
        await prepareCompactRu(tester);
        final root = Directory.systemTemp.createTempSync(
          'folder_secondary_layout_',
        );
        Directory('${root.path}/docs').createSync();
        Directory('${root.path}/support').createSync();
        final previous = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _LocalPaths(root.path);
        SettingsStorage.resetCacheForTesting();
        final c = SubscriptionController();
        addTearDown(() {
          c.dispose();
          SettingsStorage.resetCacheForTesting();
          PathProviderPlatform.instance = previous;
          if (root.existsSync()) root.deleteSync(recursive: true);
        });
        await tester.runAsync(() async {
          await c.init();
          await c.addFolder('Local folder');
          await c.addMembersToFolder(
            0,
            'vless://11111111-2222-3333-4444-555555555555@n1.example:443?security=tls&sni=n1.example#A-NL',
          );
        });
        await tester.pumpWidget(
          compactRuApp(
            Scaffold(
              body: FolderFindReplaceTab(
                entry: c.entries.single,
                controller: c,
                onApplied: (_) => fail('Preview test must not apply'),
              ),
            ),
            direction,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          Directionality.of(tester.element(find.byType(FolderFindReplaceTab))),
          direction,
        );
        await tester.tap(find.byTooltip(getLocalText.s('Add rule')));
        await tester.pumpAndSettle();
        Navigator.of(tester.element(find.byType(ImportRuleEditorScreen))).pop(
          oneRule(
            action: ImportRuleAction.replace,
            targetField: 'tag',
            replaceWith: 'NL',
          ).single,
        );
        await tester.pumpAndSettle();
        final heading = find.text(getLocalText.s('Preview'));
        final count = find.text(getLocalText.s('%s of %s servers', '1', '1'));
        for (final label in [heading, count]) {
          await revealCompact(tester, label);
          expectHorizontallyVisible(tester, label);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      },
    );
  }
}
