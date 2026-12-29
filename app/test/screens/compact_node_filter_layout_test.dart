import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/node_filter_picker_screen.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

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
  testWidgets('node filter picker fits 320dp large text with keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.dark),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c)
              .copyWith(textScaler: const TextScaler.linear(1.7)),
          child: w!,
        ),
        home: const NodeFilterPickerScreen(
          pattern: '',
          invert: false,
          pool: [
            '🇩🇪 Berlin',
            '🇳🇱 Amsterdam',
            '🇺🇸 NYC',
            '🇬🇧 London',
            '🇫🇮 Helsinki',
            '🇸🇪 Stockholm',
            '🇫🇷 Paris',
            '🇪🇸 Madrid',
            '🇵🇱 Warsaw',
            '🇮🇹 Rome',
            '🇯🇵 Tokyo',
            '🇸🇬 SG',
            '🇨🇦 Toronto',
            '🇦🇺 Sydney',
            '🇧🇷 Rio',
            '🇹🇷 Istanbul',
            '🇮🇳 Mumbai',
            '🇨🇭 Zurich',
            '🇦🇹 Vienna',
            '🇦🇪 Dubai',
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    expect(field.hitTestable(), findsOneWidget);
    final chip = find.byType(FilterChip).first;
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    expect(chip.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
