import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/onboarding/onboarding_appearance.dart';
import 'package:lxbox/screens/onboarding/onboarding_screen.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _control(String name) => find.byKey(ValueKey('onboarding-$name'));

void main() {
  for (final (size, reduced, direction) in [
    (const Size(320, 680), false, TextDirection.ltr),
    (const Size(320, 640), true, TextDirection.rtl),
    (const Size(740, 360), false, TextDirection.ltr),
  ]) {
    testWidgets('onboarding fits $size / 1.7×; reduced=$reduced; $direction', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.reset);
      var completions = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          builder: (context, navigator) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.7),
              disableAnimations: reduced,
            ),
            child: Directionality(textDirection: direction, child: navigator!),
          ),
          home: MonetBoxOnboardingScreen(
            initialDraft: const OnboardingAppearanceDraft(
              appearance: ExpressiveAppearance.light,
              dynamicColor: false,
            ),
            onImport: (_) async => true,
            onPrivacy: () async {},
            onComplete: (_) async {
              completions++;
            },
          ),
        ),
      );
      Future<void> idle() async {
        await tester.pumpAndSettle(
          const Duration(milliseconds: 16),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 3),
        );
        expect(tester.takeException(), isNull);
        expect(tester.binding.hasScheduledFrame, isFalse);
      }

      Future<void> tap(String name) async {
        final finder = _control(name);
        await tester.ensureVisible(finder);
        await idle();
        expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
        await tester.tap(finder);
        await idle();
      }

      await idle();
      expect(_control('skip'), findsOneWidget);
      if (size.width < 360) {
        final title = find.text('Welcome to MonetBox');
        expect(title, findsOneWidget);
        // Keep the system font scale while choosing a narrower base headline
        // so the brand can fit without an arbitrary break inside its name.
        final style = tester.widget<Text>(title).style!;
        expect(style.fontSize, lessThanOrEqualTo(24));
        expect(
          MediaQuery.textScalerOf(tester.element(title)).scale(24),
          closeTo(40.8, .01),
        );
      }
      await tap('next');
      await tap('next');
      final link = _control('link');
      await tester.ensureVisible(link);
      await tester.enterText(link, 'https://example.invalid/sub');
      await idle();
      tester.testTextInput.hide();
      await tester.pump();
      await tap('import');
      expect(find.text('Source added').hitTestable(), findsOneWidget);
      await tap('finish');
      expect(completions, 1);
    });
  }
}
