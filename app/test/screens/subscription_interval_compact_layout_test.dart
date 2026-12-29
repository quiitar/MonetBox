// ignore_for_file: depend_on_referenced_packages

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/node_spec.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/screens/subscription_detail_screen.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  final String tempRoot;
  _FakePathProvider(this.tempRoot);
  @override
  Future<String?> getApplicationSupportPath() async => '$tempRoot/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$tempRoot/docs';
}

// §626 — подписка: переименование в AppBar (Back с изменённым именем) и
// редактор правила вкладки Filters (Back с правкой) спрашивают общий диалог
// Unsaved changes.

VlessSpec _node(String label) => VlessSpec(
  id: label,
  tag: label,
  label: label,
  server: 'example.com',
  port: 443,
  rawSource: '',
  uuid: '00000000-0000-0000-0000-000000000000',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
  late Directory tempDir;
  late PathProviderPlatform previousPathProvider;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tempDir = await Directory.systemTemp.createTemp('sub_unsaved_');
    await Directory('${tempDir.path}/docs').create();
    await Directory('${tempDir.path}/support').create();
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    SettingsStorage.resetCacheForTesting();
  });

  tearDown(() async {
    SettingsStorage.resetCacheForTesting();
    PathProviderPlatform.instance = previousPathProvider;
    try {
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    } on FileSystemException {
      // ignore
    }
  });

  Future<SubscriptionEntry> open(
    WidgetTester tester,
    void Function() onClosed,
  ) async {
    final entry = SubscriptionEntry(
      list: SubscriptionServers(
        id: 'sub-1',
        name: 'Sub',
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        url: 'https://example.com/sub',
        nodes: [_node('A')],
      ),
    );
    final c = SubscriptionController()..debugSetEntries([entry]);
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.dark),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        SubscriptionDetailScreen(entry: entry, controller: c),
                  ),
                );
                onClosed();
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return entry;
  }

  testWidgets('interval picker fits 320dp enlarged text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 680);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.7;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, () {});
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final row = find.text('Update interval');
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    debugPrint('AUDIT vertical count=${vertical.evaluate().length}');
    for (var i = 0; i < 30 && row.hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(vertical.last, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    expect(row.hitTestable(), findsOneWidget);
    await tester.tap(row.hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(SimpleDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
    final option = find.text("Don't auto-update");
    await tester.ensureVisible(option);
    await tester.pumpAndSettle();
    expect(option.hitTestable(), findsOneWidget);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(find.byType(SimpleDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
