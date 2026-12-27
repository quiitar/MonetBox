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
  required Future<bool> Function(String) onImport,
  required Future<void> Function(OnboardingAppearanceDraft?) onComplete,
  Future<void> Function()? onPrivacy,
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

String _draftText(WidgetTester tester) =>
    tester.widget<TextField>(_control('link')).controller!.text;

Future<void> _enterLink(WidgetTester tester) async {
  await _visible(tester, 'link');
  await tester.enterText(_control('link'), _link);
  await _idle(tester);
  expect(_draftText(tester), _link);
}

Future<void> _chooseAppearanceAndOpenImport(WidgetTester tester) async {
  await _tap(tester, 'next');
  await _tap(tester, 'appearance-amoled');
  await _tap(tester, 'next');
  expect(_control('link'), findsOneWidget);
}

void main() {
  testWidgets('Back retains both drafts; only explicit import submits', (
    tester,
  ) async {
    final imported = <String>[];
    final completed = <OnboardingAppearanceDraft?>[];
    var succeed = false;
    var privacyOpens = 0;
    await _open(
      tester,
      onImport: (link) async {
        imported.add(link);
        return succeed;
      },
      onComplete: (draft) async => completed.add(draft),
      onPrivacy: () async {
        privacyOpens++;
      },
    );

    await _chooseAppearanceAndOpenImport(tester);
    await _enterLink(tester);
    await _tap(tester, 'privacy');
    expect(privacyOpens, 1);
    expect(_draftText(tester), _link);
    expect(imported, isEmpty);
    expect(completed, isEmpty);

    // Remove the keyboard first so Android Back exercises the wizard, not the
    // platform input method. Both appearance and unsubmitted link are drafts.
    FocusManager.instance.primaryFocus?.unfocus();
    await _idle(tester);
    await tester.binding.handlePopRoute();
    await _idle(tester);
    expect(_control('appearance-amoled'), findsOneWidget);
    expect(imported, isEmpty);
    expect(completed, isEmpty);
    await _tap(tester, 'next');
    expect(_draftText(tester), _link);

    // A canceled import is not a successful source and does not erase the URL.
    await _tap(tester, 'import');
    expect(imported, [_link]);
    expect(_draftText(tester), _link);
    expect(completed, isEmpty);

    // The alternate import workflow is also explicitly invoked and may cancel.
    await _tap(tester, 'other-methods');
    expect(imported, [_link, '']);
    expect(_draftText(tester), _link);
    expect(completed, isEmpty);

    succeed = true;
    await _tap(tester, 'import');
    expect(imported, [_link, '', _link]);
    expect(completed, isEmpty);
    await _tap(tester, 'finish');
    expect(completed, hasLength(1));
    expect(completed.single!.appearance, ExpressiveAppearance.amoled);
    expect(completed.single!.dynamicColor, isFalse);
    expect(imported, [_link, '', _link]);
  });

  testWidgets('explicit Skip does not commit a changed theme or fetch a link', (
    tester,
  ) async {
    final completed = <OnboardingAppearanceDraft?>[];
    final imported = <String>[];
    await _open(
      tester,
      onImport: (link) async {
        imported.add(link);
        return false;
      },
      onComplete: (draft) async => completed.add(draft),
    );
    await _chooseAppearanceAndOpenImport(tester);
    await _enterLink(tester);
    FocusManager.instance.primaryFocus?.unfocus();
    await _idle(tester);
    expect(completed, isEmpty);
    expect(imported, isEmpty);

    // Skip abandons both uncommitted choices, even after personalization.
    await _tap(tester, 'skip');
    expect(completed, [null]);
    expect(imported, isEmpty);
  });

  testWidgets('save failure is retryable; repeated Finish is single-flight', (
    tester,
  ) async {
    final choices = <OnboardingAppearanceDraft?>[];
    final imported = <String>[];
    final storage = Completer<void>();
    await _open(
      tester,
      onImport: (link) async {
        imported.add(link);
        return false;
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
    await _enterLink(tester);

    // Even with the IME occupying part of a 320dp / 1.7x viewport, the active
    // controls must be reachable and must not overflow.
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pump();
    await _idle(tester);
    await _visible(tester, 'finish');
    tester.view.resetViewInsets();
    FocusManager.instance.primaryFocus?.unfocus();
    await _idle(tester);

    // Finishing with a URL typed but never explicitly submitted must not
    // trigger a fetch. A failed storage write does not mark the flow finished.
    await _tap(tester, 'finish');
    expect(choices, hasLength(1));
    expect(choices.single!.appearance, ExpressiveAppearance.amoled);
    expect(imported, isEmpty);
    expect(_draftText(tester), _link);
    await _visible(tester, 'finish');

    // Keep the second persistence attempt unresolved. No two commits can be
    // in flight, even if the user taps the same button again immediately.
    await tester.tap(_control('finish'));
    await tester.pump();
    expect(choices, hasLength(2));
    await tester.tap(_control('finish'), warnIfMissed: false);
    await tester.pump();
    expect(choices, hasLength(2));
    expect(choices.last!.appearance, ExpressiveAppearance.amoled);
    expect(imported, isEmpty);
    storage.complete();
    await _idle(tester);
  });
}
