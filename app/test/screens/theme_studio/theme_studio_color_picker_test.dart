import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show ThemeNotifier;
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/screens/theme_studio/app_theme_studio_services.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_colors.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_services.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';

const _openButton = ValueKey('open-color-picker');
const _seedConfirm = ValueKey('studio-seed-confirm');
const _codeToggle = ValueKey('studio-seed-code-toggle');
const _seedInput = ValueKey('studio-seed-input');

Future<void> _openPicker<T>(
  WidgetTester tester,
  Future<T?> Function(BuildContext) open,
  ValueChanged<T?> onResult, {
  String language = 'en',
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  await tester.runAsync(() => LocaleController.I.bootstrap(language));
  addTearDown(LocaleController.I.resetForTesting);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorSchemeSeed: Colors.deepOrange,
        brightness: brightness,
      ),
      locale: Locale(language),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: LocaleController.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(1.7), disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            key: _openButton,
            onPressed: () async => onResult(await open(context)),
            child: const Text('Open picker'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(_openButton));
  await tester.pumpAndSettle();
}

void main() {
  for (final (language, forest, copper) in [
    ('ru', 'Лес', 'Медь'),
    ('zh', '森林绿', '铜色'),
  ]) {
    testWidgets('$language: choose a color by name with no keyboard', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        int? result;
        await _openPicker<int>(
          tester,
          (context) => showStudioSeedDialog(context, 0xc6531b),
          (value) => result = value,
          language: language,
        );
        final forestChoice = find.bySemanticsLabel(forest);
        final copperChoice = find.bySemanticsLabel(copper);
        final original = tester.getSemantics(copperChoice).getSemanticsData();
        expect(original.flagsCollection.isSelected, Tristate.isTrue);
        await tester.ensureVisible(find.text(forest));
        await tester.pumpAndSettle();
        expect(forestChoice.hitTestable(), findsOneWidget);
        final next = tester.getSemantics(forestChoice).getSemanticsData();
        expect(next.flagsCollection.isButton, isTrue);
        expect(next.flagsCollection.isSelected, Tristate.isFalse);
        expect(next.hasAction(SemanticsAction.tap), isTrue);
        expect(
          tester.getSize(forestChoice).shortestSide,
          greaterThanOrEqualTo(48),
        );

        await tester.tap(forestChoice);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isFalse);
        expect(
          tester
              .getSemantics(forestChoice)
              .getSemanticsData()
              .flagsCollection
              .isSelected,
          Tristate.isTrue,
        );
        expect(result, isNull, reason: 'choosing a swatch only previews it');
        await tester.tap(find.byKey(_seedConfirm));
        await tester.pumpAndSettle();
        expect(result, 0x3b8066);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('a custom starting color is shown and Cancel returns no change', (
    tester,
  ) async {
    int? result;
    var completed = false;
    await _openPicker<int>(
      tester,
      (context) => showStudioSeedDialog(context, 0x193b5d),
      (value) {
        result = value;
        completed = true;
      },
      brightness: Brightness.dark,
    );
    final selectedSample = find.byWidgetPredicate(
      (widget) =>
          widget is StudioColorSample &&
          widget.color == const Color(0xff193b5d),
    );
    expect(selectedSample.hitTestable(), findsOneWidget);
    expect(find.text('#193B5D').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Ocean'));
    await tester.pumpAndSettle();
    expect(completed, isFalse);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(result, isNull);
  });

  testWidgets('exact color entry is reachable with an IME and rejects alpha', (
    tester,
  ) async {
    int? result;
    await _openPicker<int>(
      tester,
      (context) => showStudioSeedDialog(context, 0x193b5d),
      (value) => result = value,
      language: 'ru',
    );
    expect(
      find.byKey(_seedInput),
      findsNothing,
      reason: 'advanced entry is optional',
    );
    final toggle = find.byKey(_codeToggle);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final input = find.byKey(_seedInput);
    await tester.ensureVisible(input);
    await tester.showKeyboard(input);
    tester.view.viewInsets = const FakeViewPadding(bottom: 230);
    await tester.pumpAndSettle();
    await tester.enterText(input, '#AABBCCDD');
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byKey(_seedConfirm)).onPressed,
      isNull,
    );
    expect(result, isNull);
    expect(tester.takeException(), isNull);

    await tester.enterText(input, '#a1b2c3');
    await tester.pumpAndSettle();
    expect(find.byKey(_seedConfirm).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(_seedConfirm));
    await tester.pumpAndSettle();
    expect(result, 0xa1b2c3);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'advanced role edits still enforce contrast and keep other settings',
    (tester) async {
      final notifier = ThemeNotifier();
      final services = AppThemeStudioServices(notifier);
      addTearDown(() {
        services.dispose();
        notifier.dispose();
      });
      final profile = services.createDraft(
        fromCurrent: false,
        name: 'My colors',
      );
      ThemeProfile? result;
      await _openPicker<ThemeProfile>(
        tester,
        (context) => showStudioRoleDialog(
          context,
          profile: profile,
          variant: StudioVariant.light,
          roles: ['primary', 'onPrimary'],
          services: services,
        ),
        (value) => result = value,
      );
      await tester.enterText(
        find.byKey(const ValueKey('studio-role-primary')),
        '#000000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('studio-role-onPrimary')),
        '#111111',
      );
      await tester.pumpAndSettle();
      final confirm = find.byKey(const ValueKey('studio-role-confirm'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      expect(result, isNull);

      final suggest = find.byKey(const ValueKey('studio-role-suggest'));
      await tester.ensureVisible(suggest);
      await tester.tap(suggest);
      await tester.pumpAndSettle();
      expect(confirm.hitTestable(), findsOneWidget);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(result?.light.roles, {'primary': 0x000000, 'onPrimary': 0xffffff});
      expect(result?.light.seed, profile.light.seed);
      expect(result?.dark, profile.dark);
      expect(result?.appearance, profile.appearance);
      expect(tester.takeException(), isNull);
    },
  );
}
