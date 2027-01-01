import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/changelog_screen.dart';
import 'package:lxbox/services/changelog_history.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';

void main() {
  late ReleaseHistory history;
  setUpAll(() {
    history = ReleaseHistory.parse(
      File('assets/changelog.json').readAsStringSync(),
    );
  });
  tearDown(() => LocaleController.I.resetForTesting());

  final failure = find.text('Release history could not be opened.');
  final retry = find.widgetWithText(TextButton, 'Try again');
  final loading = find.text('Loading…');
  final done = find.byKey(const ValueKey('changelog-done'));
  final selectedTag = find.byKey(const ValueKey('changelog-selected-tag'));

  Future<List<Completer<ReleaseHistory>>> openScreen(
    WidgetTester tester,
  ) async {
    final attempts = <Completer<ReleaseHistory>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ChangelogScreen(
          installedVersion: '2.27.6-rc.3',
          loadHistory: () {
            final attempt = Completer<ReleaseHistory>();
            attempts.add(attempt);
            return attempt.future;
          },
        ),
      ),
    );
    expect(attempts, hasLength(1));
    expect(loading, findsOneWidget);
    expect(retry, findsNothing);
    return attempts;
  }

  Future<void> fail(
    WidgetTester tester,
    Completer<ReleaseHistory> attempt,
  ) async {
    attempt.completeError(const FormatException('Test offline history error'));
    await tester.pumpAndSettle();
    expect(failure.hitTestable(), findsOneWidget);
    expect(retry.hitTestable(), findsOneWidget);
    expect(loading, findsNothing);
  }

  Future<void> expectPendingRetry(
    WidgetTester tester,
    List<Completer<ReleaseHistory>> attempts,
    int count,
  ) async {
    await tester.tap(retry);
    // A second tap can reach the old rendered button before the frame that
    // removes it. Only the first accepted tap may create a new Future.
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(attempts, hasLength(count));
    expect(loading.hitTestable(), findsOneWidget);
    expect(failure, findsNothing);
    expect(retry, findsNothing);
    expect(done.hitTestable(), findsOneWidget);
  }

  Future<void> finish(
    WidgetTester tester,
    Completer<ReleaseHistory> attempt,
  ) async {
    attempt.complete(history);
    await tester.pumpAndSettle();
    expect(selectedTag, findsOneWidget);
    expect(tester.widget<Text>(selectedTag).data, contains('v2.27.6-rc.3'));
    expect(failure, findsNothing);
    expect(retry, findsNothing);
    expect(loading, findsNothing);
    expect(tester.takeException(), isNull);
  }

  testWidgets('a pending retry replaces the old failure with loading', (
    tester,
  ) async {
    final attempts = await openScreen(tester);
    await fail(tester, attempts.single);
    await expectPendingRetry(tester, attempts, 2);
    await finish(tester, attempts.last);
    expect(attempts, hasLength(2));
  });

  testWidgets('a failed retry allows a further single attempt', (tester) async {
    final attempts = await openScreen(tester);
    await fail(tester, attempts.single);
    await expectPendingRetry(tester, attempts, 2);
    await fail(tester, attempts.last);
    await expectPendingRetry(tester, attempts, 3);
    await finish(tester, attempts.last);
    expect(attempts, hasLength(3));
  });
}
