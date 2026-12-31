import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

bool _fontsLoaded = false;

Future<void> prepareCompactRu(WidgetTester tester) async {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(LocaleController.I.resetForTesting);
  await tester.runAsync(() async {
    await LocaleController.I.bootstrap('ru');
    expect(LocaleController.I.effectiveTag, 'ru');
    expect(
      getLocalText.s('DNS Rules'),
      isNot('DNS Rules'),
      reason: 'exercise real Russian localization, never English fallback',
    );
    if (_fontsLoaded) return;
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
    _fontsLoaded = true;
  });
}

Widget compactRuApp(
  Widget child,
  TextDirection direction, {
  double textScale = 1.7,
}) => MaterialApp(
  locale: direction == TextDirection.ltr
      ? const Locale('ru')
      : const Locale('ar'),
  supportedLocales: const [Locale('ru'), Locale('ar')],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  theme: expressiveTheme(brightness: Brightness.dark, amoled: true),
  builder: (context, navigator) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      disableAnimations: true,
      textScaler: TextScaler.linear(textScale),
    ),
    child: Directionality(textDirection: direction, child: navigator!),
  ),
  home: Directionality(textDirection: direction, child: child),
);

Future<void> revealCompact(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    final scroll = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    final position = tester.state<ScrollableState>(scroll).position;
    for (var i = 0; i < 50 && target.evaluate().isEmpty; i++) {
      final next = (position.pixels + 400)
          .clamp(0, position.maxScrollExtent)
          .toDouble();
      if (next == position.pixels) break;
      position.jumpTo(next);
      await tester.pump();
    }
    expect(
      target,
      findsOneWidget,
      reason: 'control must be reachable in the outer screen scroll',
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target, findsOneWidget);
}

void expectHorizontallyVisible(WidgetTester tester, Finder target) {
  final rect = tester.getRect(target);
  expect(rect.left, greaterThanOrEqualTo(0));
  expect(rect.right, lessThanOrEqualTo(320));
  final renderObject = tester.renderObject(target);
  if (renderObject is RenderParagraph) {
    expect(renderObject.didExceedMaxLines, isFalse);
  }
}
