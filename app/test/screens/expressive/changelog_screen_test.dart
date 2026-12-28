import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/changelog_screen.dart';
import 'package:lxbox/services/changelog_history.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ReleaseHistory history;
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
    // The exact data shipped in the APK, loaded directly to avoid relying on
    // asynchronous disk I/O under a widget-test fake clock.
    history = ReleaseHistory.parse(
      File('assets/changelog.json').readAsStringSync(),
    );
  });
  tearDown(() => LocaleController.I.resetForTesting());

  for (final (rtl, reduced, brightness) in [
    (false, false, Brightness.light),
    (true, true, Brightness.dark),
  ]) {
    testWidgets(
      'history at 320dp / 1.7x: real revisions, full notes, stable footer; rtl=$rtl reduced=$reduced',
      (tester) async {
        tester.view.physicalSize = const Size(320, 620);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
        await tester.pumpWidget(
          MaterialApp(
            theme: expressiveTheme(
              brightness: brightness,
              amoled: brightness == Brightness.dark,
            ),
            builder: (context, navigator) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.7),
                disableAnimations: reduced,
              ),
              child: Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: navigator!,
              ),
            ),
            home: ChangelogScreen(
              installedVersion: '2.27.3',
              loadHistory: () async => history,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final footer = find.byKey(const ValueKey('changelog-done'));
        final footerRect = tester.getRect(footer);
        expect(footer.hitTestable(), findsOneWidget);
        expect(footerRect.height, greaterThanOrEqualTo(48));
        expect(footerRect.bottom, lessThanOrEqualTo(596));
        final stable = find.byKey(const ValueKey('changelog-version-2.27.3'));
        final vertical = find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first;
        await tester.scrollUntilVisible(stable, 100, scrollable: vertical);
        await tester.ensureVisible(stable);
        await tester.pumpAndSettle();
        expect(stable.hitTestable(), findsOneWidget);

        // More notes and collapsed categories are actual UI actions, not
        // strings assembled in a detached mock. Scroll to make the control
        // visible first (the document is intentionally scrollable).
        final more = find.byKey(
          const ValueKey('changelog-more-v2.27.3-interface'),
        );
        final thirdNote = find.byKey(
          const ValueKey('changelog-note-v2.27.3-interface-2'),
        );
        final category = find.byKey(
          const ValueKey('changelog-category-v2.27.3-interface'),
        );
        await tester.scrollUntilVisible(more, 160, scrollable: vertical);
        await tester.ensureVisible(more);
        await tester.pumpAndSettle();
        expect(more.hitTestable(), findsOneWidget);
        expect(thirdNote, findsNothing);
        await tester.tap(more);
        await tester.pumpAndSettle();
        expect(thirdNote, findsOneWidget);
        await tester.ensureVisible(thirdNote);
        await tester.pumpAndSettle();
        final realNote = tester.widget<Text>(thirdNote);
        expect(realNote.textScaler, isNull);
        expect(realNote.maxLines, isNull);
        expect(
          realNote.data,
          history.initial('2.27.3').sections.first.entries[2].textFor('ru'),
        );
        expect(realNote.data, matches(RegExp('[А-Яа-яЁё]')));
        expect(footer.hitTestable(), findsOneWidget);
        expect(tester.getRect(footer), footerRect);
        await tester.ensureVisible(category);
        await tester.pumpAndSettle();
        await tester.tap(category);
        await tester.pumpAndSettle();
        expect(thirdNote, findsNothing);

        // Back to the version strip, select historical material. The footer
        // remains fixed while the list and horizontal chips scroll.
        await tester.scrollUntilVisible(stable, -160, scrollable: vertical);
        await tester.ensureVisible(stable);
        await tester.pumpAndSettle();
        final old = find.byKey(const ValueKey('changelog-version-2.27.0'));
        await tester.ensureVisible(old);
        await tester.pumpAndSettle();
        expect(old.hitTestable(), findsOneWidget);
        await tester.tap(old);
        await tester.pumpAndSettle();
        final revisions = find.byKey(
          const ValueKey('changelog-edition-v2.27.0-rc.3'),
        );
        await tester.scrollUntilVisible(revisions, 100, scrollable: vertical);
        await tester.ensureVisible(revisions);
        await tester.pumpAndSettle();
        expect(revisions.hitTestable(), findsOneWidget);
        expect(
          find.descendant(of: revisions, matching: find.text('v3')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('changelog-edition-v2.27.0-rc.2')),
          findsNothing,
        );
        await tester.tap(revisions);
        await tester.pumpAndSettle();
        final selectedTag = find.byKey(
          const ValueKey('changelog-selected-tag'),
        );
        await tester.scrollUntilVisible(
          selectedTag,
          -100,
          scrollable: vertical,
        );
        await tester.ensureVisible(selectedTag);
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(selectedTag).data, contains('v2.27.0-rc.3'));
        // The active base chip does not reset a selected revision.
        await tester.scrollUntilVisible(old, 100, scrollable: vertical);
        await tester.ensureVisible(old);
        await tester.pumpAndSettle();
        await tester.tap(old);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          selectedTag,
          -100,
          scrollable: vertical,
        );
        await tester.ensureVisible(selectedTag);
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(selectedTag).data, contains('v2.27.0-rc.3'));
        final archive = find.byKey(
          const ValueKey('changelog-upstream-archive'),
        );
        await tester.scrollUntilVisible(archive, 100, scrollable: vertical);
        await tester.ensureVisible(archive);
        await tester.pumpAndSettle();
        expect(archive.hitTestable(), findsOneWidget);
        expect(footer.hitTestable(), findsOneWidget);
        expect(tester.getRect(footer), footerRect);
        expect(tester.takeException(), isNull);
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );
  }

  testWidgets('Stable notes coexist with actual beta editions', (tester) async {
    tester.view.physicalSize = const Size(320, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        builder: (context, navigator) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.7)),
          child: navigator!,
        ),
        home: ChangelogScreen(
          installedVersion: '2.27.4',
          loadHistory: () async => history,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final selected = find.byKey(const ValueKey('changelog-selected-tag'));
    expect(tester.widget<Text>(selected).data, contains('v2.27.4'));
    expect(
      find.byKey(const ValueKey('changelog-installed-not-included')),
      findsNothing,
    );
    final vertical = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    final editions = find.byKey(const ValueKey('changelog-editions-2.27.4'));
    await tester.scrollUntilVisible(editions, 100, scrollable: vertical);
    await tester.ensureVisible(editions);
    await tester.pumpAndSettle();
    expect(
      editions,
      findsOneWidget,
      reason: 'both the stable notes and actual RC have their own edition',
    );
    final entry = find.byKey(
      const ValueKey('changelog-note-v2.27.4-newFeatures-0'),
    );
    await tester.scrollUntilVisible(entry, 100, scrollable: vertical);
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(entry).data,
      history.initial('2.27.4').sections.first.entries.first.textFor('ru'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('installed RC1 shows its own notes beside the real RC2', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        builder: (context, navigator) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.7)),
          child: navigator!,
        ),
        home: ChangelogScreen(
          installedVersion: '2.27.4-rc.1',
          loadHistory: () async => history,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final selected = find.byKey(const ValueKey('changelog-selected-tag'));
    expect(tester.widget<Text>(selected).data, contains('v2.27.4-rc.1'));
    expect(
      find.byKey(const ValueKey('changelog-installed-not-included')),
      findsNothing,
    );
    final entry = find.byKey(
      const ValueKey('changelog-note-v2.27.4-rc.1-interface-0'),
    );
    final vertical = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    final edition = find.byKey(
      const ValueKey('changelog-edition-v2.27.4-rc.1'),
    );
    await tester.scrollUntilVisible(edition, 100, scrollable: vertical);
    await tester.ensureVisible(edition);
    await tester.pumpAndSettle();
    expect(edition.hitTestable(), findsOneWidget);
    expect(
      find.byKey(const ValueKey('changelog-edition-v2.27.4-rc.2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('changelog-edition-v2.27.4-rc.3')),
      findsNothing,
    );
    await tester.scrollUntilVisible(entry, 100, scrollable: vertical);
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(entry).data,
      history.initial('2.27.4-rc.1').sections.first.entries.first.textFor('ru'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'unknown installed build never receives an Installed badge on old notes',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ChangelogScreen(
            installedVersion: '2.27.3-rc.1',
            loadHistory: () async => history,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('changelog-installed-not-included')),
        findsOneWidget,
      );
      expect(find.text('Installed'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
