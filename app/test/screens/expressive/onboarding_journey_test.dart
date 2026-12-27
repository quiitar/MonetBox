import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/onboarding/onboarding_appearance.dart';
import 'package:lxbox/screens/onboarding/onboarding_screen.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _control(String name) => find.byKey(ValueKey('onboarding-$name'));

const _link = 'https://example.invalid/subscription';
const _initial = OnboardingAppearanceDraft(
  appearance: ExpressiveAppearance.light,
  dynamicColor: false,
);

Future<void> _idle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 3),
  );
  expect(tester.takeException(), isNull);
  expect(tester.binding.hasScheduledFrame, isFalse);
}

Future<void> _visible(WidgetTester tester, String name) async {
  final finder = _control(name);
  expect(finder, findsOneWidget, reason: name);
  await tester.ensureVisible(finder);
  await _idle(tester);
  expect(finder.hitTestable(), findsOneWidget, reason: name);
}

Future<void> _tap(WidgetTester tester, String name) async {
  await _visible(tester, name);
  expect(tester.getSize(_control(name)).height, greaterThanOrEqualTo(48));
  await tester.tap(_control(name));
  await _idle(tester);
}

Future<void> _open(
  WidgetTester tester, {
  required Future<OnboardingSourceSummary?> Function(
    WelcomeImportIntent,
    TextEditingController,
    ThemeData,
  )
  onImport,
  required Future<void> Function(OnboardingAppearanceDraft?) onComplete,
  Future<void> Function(ThemeData)? onPrivacy,
  bool narrow = false,
}) async {
  tester.view.physicalSize = narrow
      ? const Size(320, 680)
      : const Size(400, 840);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: expressiveTheme(brightness: Brightness.light),
      debugShowCheckedModeBanner: false,
      builder: (context, navigator) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(narrow ? 1.7 : 1),
          disableAnimations: narrow,
        ),
        child: navigator!,
      ),
      home: MonetBoxOnboardingScreen(
        initialDraft: _initial,
        onImport: onImport,
        onComplete: onComplete,
        onPrivacy: onPrivacy,
      ),
    ),
  );
  await _idle(tester);
}

Future<void> _chooseAppearanceAndOpenImport(WidgetTester tester) async {
  await _tap(tester, 'next');
  await _tap(tester, 'appearance-amoled');
  await _tap(tester, 'next');
  expect(_control('manual-link'), findsOneWidget);
  expect(find.byType(TextField), findsNothing);
}

void main() {
  testWidgets(
    'quick subscription access opens methods without a second input',
    (tester) async {
      final imported = <WelcomeImportIntent>[];
      final completed = <OnboardingAppearanceDraft?>[];
      await _open(
        tester,
        onImport: (intent, _, _) async {
          imported.add(intent);
          return null;
        },
        onComplete: (draft) async => completed.add(draft),
      );
      await _tap(tester, 'quick-subscription');
      expect(find.byType(TextField), findsNothing);
      expect(_control('clipboard'), findsOneWidget);
      expect(_control('manual-link'), findsOneWidget);
      expect(imported, isEmpty);
      expect(completed, isEmpty);
      await _tap(tester, 'back');
      expect(_control('quick-subscription'), findsOneWidget);
    },
  );

  testWidgets(
    'Back and cancellation retain in-memory draft until explicit import',
    (tester) async {
      final imported = <WelcomeImportIntent>[];
      final completed = <OnboardingAppearanceDraft?>[];
      String? lastDraft;
      TextEditingController? firstDraft;
      var succeed = false;
      var privacyOpens = 0;
      await _open(
        tester,
        onImport: (intent, draft, _) async {
          imported.add(intent);
          lastDraft = draft.text;
          if (firstDraft == null) {
            firstDraft = draft;
            // Simulate input typed in the existing child import form.
            draft.text = _link;
          } else {
            expect(identical(firstDraft, draft), isTrue);
          }
          return succeed
              ? const OnboardingSourceSummary(
                  sourceCount: 1,
                  nodeCount: 3,
                  failedCount: 0,
                )
              : null;
        },
        onComplete: (draft) async => completed.add(draft),
        onPrivacy: (_) async {
          privacyOpens++;
        },
      );

      await _chooseAppearanceAndOpenImport(tester);
      await _tap(tester, 'privacy');
      expect(privacyOpens, 1);
      expect(imported, isEmpty);
      expect(completed, isEmpty);

      await _tap(tester, 'manual-link');
      expect(imported, [WelcomeImportIntent.link]);
      expect(lastDraft, '');
      expect(firstDraft!.text, _link);
      // System Back goes to appearance, not another import.
      await tester.binding.handlePopRoute();
      await _idle(tester);
      expect(_control('appearance-amoled'), findsOneWidget);
      expect(completed, isEmpty);
      await _tap(tester, 'next');

      await _tap(tester, 'manual-link');
      expect(lastDraft, _link);
      expect(imported, [WelcomeImportIntent.link, WelcomeImportIntent.link]);
      expect(completed, isEmpty);
      expect(
        find.byKey(const ValueKey('onboarding-review-sources')),
        findsNothing,
      );

      await _tap(tester, 'other-methods');
      await _tap(tester, 'file');
      expect(imported.last, WelcomeImportIntent.file);
      expect(lastDraft, _link);

      succeed = true;
      await _tap(tester, 'clipboard');
      expect(imported.last, WelcomeImportIntent.clipboard);
      expect(completed, isEmpty);
      expect(_control('review-sources'), findsOneWidget);
      await _tap(tester, 'finish');
      expect(completed, hasLength(1));
      expect(completed.single!.appearance, ExpressiveAppearance.amoled);
      expect(completed.single!.dynamicColor, isFalse);
    },
  );

  testWidgets('saved failed source has review action but no connected claim', (
    tester,
  ) async {
    final intents = <WelcomeImportIntent>[];
    await _open(
      tester,
      onImport: (intent, _, _) async {
        intents.add(intent);
        return const OnboardingSourceSummary(
          sourceCount: 1,
          nodeCount: 0,
          failedCount: 1,
        );
      },
      onComplete: (_) async {},
    );
    await _tap(tester, 'quick-subscription');
    await _tap(tester, 'clipboard');
    expect(find.text('Source saved, no servers loaded'), findsOneWidget);
    await _tap(tester, 'review-sources');
    expect(intents, [
      WelcomeImportIntent.clipboard,
      WelcomeImportIntent.review,
    ]);
    expect(find.textContaining('VPN connected'), findsNothing);
  });

  testWidgets('mixed source status keeps saved nodes and offers review', (
    tester,
  ) async {
    await _open(
      tester,
      onImport: (_, _, _) async => const OnboardingSourceSummary(
        sourceCount: 2,
        nodeCount: 3,
        failedCount: 1,
      ),
      onComplete: (_) async {},
    );
    await _tap(tester, 'quick-subscription');
    await _tap(tester, 'clipboard');
    expect(find.text('3 servers saved'), findsOneWidget);
    expect(find.text('Some sources need attention.'), findsOneWidget);
    expect(find.text('Source saved, no servers loaded'), findsNothing);
    expect(_control('review-sources'), findsOneWidget);
  });

  testWidgets('explicit Skip does not commit a changed theme or fetch a link', (
    tester,
  ) async {
    final completed = <OnboardingAppearanceDraft?>[];
    final imported = <WelcomeImportIntent>[];
    await _open(
      tester,
      onImport: (intent, _, _) async {
        imported.add(intent);
        return null;
      },
      onComplete: (draft) async => completed.add(draft),
    );
    await _chooseAppearanceAndOpenImport(tester);
    await _tap(tester, 'skip');
    expect(completed, [null]);
    expect(imported, isEmpty);
  });

  testWidgets('save failure is retryable; repeated Finish is single-flight', (
    tester,
  ) async {
    final choices = <OnboardingAppearanceDraft?>[];
    final imported = <WelcomeImportIntent>[];
    final storage = Completer<void>();
    await _open(
      tester,
      onImport: (intent, _, _) async {
        imported.add(intent);
        return null;
      },
      onComplete: (draft) {
        choices.add(draft);
        if (choices.length == 1) {
          return Future<void>.error(StateError('settings write failed'));
        }
        return storage.future;
      },
      narrow: true,
    );
    await _chooseAppearanceAndOpenImport(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pump();
    await _idle(tester);
    await _visible(tester, 'finish');
    tester.view.resetViewInsets();
    await _idle(tester);

    await _tap(tester, 'finish');
    expect(choices, hasLength(1));
    expect(choices.single!.appearance, ExpressiveAppearance.amoled);
    expect(imported, isEmpty);
    await _visible(tester, 'finish');
    await tester.tap(_control('finish'));
    await tester.pump();
    expect(choices.length, 2);
    await tester.tap(_control('finish'), warnIfMissed: false);
    await tester.pump();
    expect(choices.length, 2);
    expect(choices.last!.appearance, ExpressiveAppearance.amoled);
    expect(imported, isEmpty);
    storage.complete();
    await _idle(tester);
  });
}
