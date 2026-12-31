// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/screens/dns_settings_tab.dart';
import 'package:lxbox/screens/dns_settings_screen/user_rule_edit_screen.dart';
import 'package:lxbox/screens/dns_settings_screen/widgets/resolver_picker.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/template_loader.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../parser/engine_test_setup.dart';
import '../support/secondary_compact_fixture.dart';
import 'real_io_pump.dart';

class _LocalPaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _LocalPaths(this.root);
  final String root;
  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadEngineSections);
  tearDownAll(unloadEngineSections);
  for (final direction in TextDirection.values) {
    testWidgets(
      'DNS editor long headings and actions fit 320dp / 170% $direction',
      (tester) async {
        await prepareCompactRu(tester);
        final root = Directory.systemTemp.createTempSync(
          'dns_secondary_layout_',
        );
        Directory('${root.path}/docs').createSync();
        Directory('${root.path}/support').createSync();
        final previous = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _LocalPaths(root.path);
        SettingsStorage.resetCacheForTesting();
        final messenger = tester.binding.defaultBinaryMessenger;
        const channels = [
          MethodChannel('com.leadaxe.lxbox/methods'),
          MethodChannel('lxbox/cc/status'),
          MethodChannel('lxbox/cc/groups'),
        ];
        for (final ch in channels) {
          messenger.setMockMethodCallHandler(ch, (_) async => null);
        }
        final sub = SubscriptionController();
        final home = HomeController();
        addTearDown(() {
          home.dispose();
          sub.dispose();
          for (final ch in channels) {
            messenger.setMockMethodCallHandler(ch, null);
          }
          SettingsStorage.resetCacheForTesting();
          PathProviderPlatform.instance = previous;
          if (root.existsSync()) root.deleteSync(recursive: true);
        });
        await tester.runAsync(() async {
          await TemplateLoader.load();
          await SettingsStorage.getAllVars();
        });
        await tester.pumpWidget(
          compactRuApp(
            Scaffold(
              body: DnsSettingsTab(subController: sub, homeController: home),
            ),
            direction,
          ),
        );
        for (
          var i = 0;
          i < 200 && find.byType(ListView).evaluate().isEmpty;
          i++
        ) {
          await realIoStep(tester);
        }
        expect(
          find.byType(ListView),
          findsWidgets,
          reason: 'local DNS model loads before UI assertions',
        );
        expect(
          Directionality.of(tester.element(find.byType(DnsSettingsTab))),
          direction,
        );
        final strategy = find.text(getLocalText.s('Strategy'));
        await revealCompact(tester, strategy);
        expect(tester.takeException(), isNull);
        expectHorizontallyVisible(tester, strategy);
        final strategyControl = find.byWidgetPredicate(
          (w) =>
              w is DropdownButton<String> &&
              (w.items ?? []).any(
                (item) =>
                    item.child is Text &&
                    (item.child as Text).data ==
                        getLocalText.s('Not set (default)'),
              ),
        );
        expect(strategyControl, findsOneWidget);
        expectHorizontallyVisible(tester, strategyControl);
        final selectedDefault = find
            .descendant(
              of: strategyControl,
              matching: find.text(getLocalText.s('Not set (default)')),
            )
            .first;
        expectHorizontallyVisible(tester, selectedDefault);
        final header = find.text(getLocalText.s('DNS Rules'));
        final add = find
            .ancestor(
              of: find.text(getLocalText.s('Add user rule')),
              matching: find.byWidgetPredicate((w) => w is TextButton),
            )
            .first;
        await revealCompact(tester, header);
        expectHorizontallyVisible(tester, header);
        await revealCompact(tester, add);
        expectHorizontallyVisible(tester, add);
        expect(add.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(add);
        await tester.pumpAndSettle();
        expect(find.byType(UserRuleEditScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(UserRuleEditScreen))).pop();
        await tester.pumpAndSettle();
        for (final label in ['DNS Final', 'Default Domain Resolver']) {
          final resolverTitle = find.text(getLocalText.s(label));
          await revealCompact(tester, resolverTitle);
          expectHorizontallyVisible(tester, resolverTitle);
          final picker = find.ancestor(
            of: resolverTitle,
            matching: find.byType(ResolverPicker),
          );
          final dropdown = find.descendant(
            of: picker,
            matching: find.byType(DropdownButton<String>),
          );
          expect(dropdown, findsOneWidget);
          await revealCompact(tester, dropdown);
          expectHorizontallyVisible(tester, dropdown);
        }
        expect(tester.takeException(), isNull);
        // Never change/apply DNS state; local fixture only.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
        for (
          var i = 0;
          SettingsStorage.hasPendingIoForTesting && i < 200;
          i++
        ) {
          await realIoStep(tester);
        }
        expect(SettingsStorage.hasPendingIoForTesting, isFalse);
      },
    );
    testWidgets('long local resolver label and tunnel warning fit $direction', (
      tester,
    ) async {
      await prepareCompactRu(tester);
      const tag = 'local_resolver_identifier_long_enough_to_require_wrapping';
      await tester.pumpWidget(
        compactRuApp(
          Scaffold(
            body: SingleChildScrollView(
              child: ResolverPicker(
                title: getLocalText.s('Default Domain Resolver'),
                subtitle: 'Local test fixture',
                value: tag,
                serverTags: const [tag],
                onChanged: (_) => fail(
                  'Selecting a resolver is not part of this layout test',
                ),
                tooltip: 'Local test fixture',
                warnIfLocal: true,
                tunnelDetour: 'local-example',
              ),
            ),
          ),
          direction,
        ),
      );
      await tester.pumpAndSettle();
      final warning = find.byKey(const ValueKey('resolver_tunnel_warning'));
      final dropdown = find.byType(DropdownButton<String>);
      for (final finder in [warning, dropdown, find.text(tag)]) {
        expect(finder, findsOneWidget);
        expectHorizontallyVisible(tester, finder);
      }
      expect(warning.hitTestable(), findsOneWidget);
      expect(dropdown.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      expect(find.text(tag).hitTestable(), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    });
  }
}
