import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/screens/subscription_detail_screen.dart';
import 'package:lxbox/screens/subscription_detail_screen/widgets/subscription_settings_tab.dart';

import '../parser/engine_test_setup.dart';
import '../services/assistant/assistant_fixtures.dart';

const _url = 'https://fixture.invalid/sub?token=synthetic-secret';
const _copyError = 'synthetic-platform-private-error';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadEngineSections);
  tearDownAll(unloadEngineSections);
  setUp(setUpTempStorage);

  Future<Finder> openSettings(WidgetTester tester) async {
    final entry = SubscriptionEntry(
      list: SubscriptionServers(
        id: 'sub-fixture',
        name: 'Subscription',
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        url: _url,
      ),
    );
    final controller = SubscriptionController()..debugSetEntries([entry]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SubscriptionDetailScreen(entry: entry, controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final tab = find.byType(SubscriptionSettingsTab);
    final copy = find.descendant(of: tab, matching: find.byTooltip('Copy URL'));
    if (copy.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        copy,
        140,
        scrollable: find
            .descendant(of: tab, matching: find.byType(Scrollable))
            .first,
      );
    }
    await tester.ensureVisible(copy);
    await tester.pumpAndSettle();
    expect(copy.hitTestable(), findsOneWidget);
    expect(find.text(_url), findsNothing);
    return copy;
  }

  testWidgets(
    'actual Settings URL copy failure is handled without exposing exception or URL',
    (tester) async {
      var attempts = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          expect((call.arguments as Map)['text'], _url);
          attempts++;
          throw PlatformException(
            code: 'clipboard-denied',
            message: _copyError,
          );
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final copy = await openSettings(tester);
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(attempts, 1);
      expect(find.text('Could not copy URL'), findsOneWidget);
      expect(find.text('URL copied'), findsNothing);
      expect(find.textContaining(_copyError), findsNothing);
      expect(find.text(_url), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'actual Settings URL copy success preserves exact bytes and remains hidden',
    (tester) async {
      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final copy = await openSettings(tester);
      expect(copied, isEmpty);
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(copied, [_url]);
      expect(find.text('URL copied'), findsOneWidget);
      expect(find.text('Could not copy URL'), findsNothing);
      expect(find.text(_url), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
