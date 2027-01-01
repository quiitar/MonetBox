import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/subscriptions_screen/update_result_snack.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';

Future<void> _showResult(
  WidgetTester tester, {
  required String language,
  required bool single,
  required int changed,
  required int failed,
  required int servers,
}) async {
  await tester.runAsync(() => LocaleController.I.bootstrap(language));
  addTearDown(LocaleController.I.resetForTesting);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(1.7)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showSubscriptionUpdateSnack(
                context,
                single: single,
                changed: changed,
                failed: failed,
                servers: servers,
              ),
              child: const Text('Refresh'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Refresh'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  for (final (language, expected) in const [
    ('en', 'Subscriptions: 2 updated · 1 failed'),
    ('ru', 'Подписки: обновлено 2 · не удалось 1'),
    ('zh', '订阅：已更新 2 项 · 失败 1 项'),
  ]) {
    testWidgets('mixed result reports both counts ($language)', (tester) async {
      await _showResult(
        tester,
        language: language,
        single: false,
        changed: 2,
        failed: 1,
        servers: 88,
      );
      expect(find.text(expected), findsOneWidget);
    });
  }

  for (final (single, changed, failed, servers, expected) in const [
    (true, 1, 0, 1, 'Subscription updated: 1 server'),
    (false, 2, 0, 4, 'Subscriptions updated: 4 servers'),
    (true, 0, 1, 3, 'Could not update the subscription'),
    (false, 0, 2, 5, 'Could not update subscriptions'),
    // An accepted HTTP 304 leaves composition unchanged, not failed.
    (true, 0, 0, 3, 'Subscription is up to date'),
    (false, 0, 0, 5, 'Subscriptions are up to date'),
  ]) {
    testWidgets(expected, (tester) async {
      await _showResult(
        tester,
        language: 'en',
        single: single,
        changed: changed,
        failed: failed,
        servers: servers,
      );
      expect(find.text(expected), findsOneWidget);
    });
  }
}
