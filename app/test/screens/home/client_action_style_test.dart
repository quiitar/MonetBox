import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/screens/home/widgets/expressive_vpn_button.dart';
import 'package:lxbox/ui/theme/client_design.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

void main() {
  testWidgets(
    'Editorial uses a wide actual action rather than the old circle',
    (tester) async {
      var accepted = 0;
      await _pump(tester, HomeDesign.editorial, 1, () => accepted++);
      final surface = find.byKey(const ValueKey('client-action-editorial'));
      expect(surface, findsOneWidget);
      final size = tester.getSize(surface);
      expect(size.width, greaterThan(size.height * 2));
      expect(size.height, greaterThanOrEqualTo(48));
      await tester.tap(surface);
      await tester.pumpAndSettle();
      expect(accepted, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'all new styles keep one reliable action at 320 dp and 170% text',
    (tester) async {
      var accepted = 0;
      for (final design in [
        HomeDesign.editorial,
        HomeDesign.instrument,
        HomeDesign.mosaic,
      ]) {
        await _pump(tester, design, 1.7, () => accepted++);
        final surface = find.byKey(ValueKey('client-action-${design.name}'));
        expect(surface, findsOneWidget);
        expect(tester.getSize(surface).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(surface).height, greaterThanOrEqualTo(48));
        expect(find.text('Disconnect'), findsOneWidget);
        await tester.tap(surface);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await _pump(tester, design, 1.7, null);
        await tester.tap(surface);
        await tester.pumpAndSettle();
      }
      expect(accepted, 3);
    },
  );

  testWidgets('Forma keeps a whole Russian action verb at 170% Onest', (
    tester,
  ) async {
    await tester.runAsync(() async {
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
    for (final label in ['Подключить', 'Отключить']) {
      await _pump(
        tester,
        HomeDesign.mosaic,
        1.7,
        () {},
        label: label,
        size: 156,
      );
      final text = find.text(label);
      final paragraph = tester.renderObject<RenderParagraph>(text);
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: label.length),
      );
      expect(boxes.map((box) => box.top).toSet().length, 1, reason: label);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('legacy Default and Signal never use alternate actions', (
    tester,
  ) async {
    for (final design in [HomeDesign.standard, HomeDesign.signal]) {
      await _pump(tester, design, 1, () {});
      expect(
        find.byKey(const ValueKey('expressive-vpn-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('client-action-${design.name}')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    }
  });
}

Future<void> _pump(
  WidgetTester tester,
  HomeDesign design,
  double scale,
  VoidCallback? onTap, {
  String label = 'Disconnect',
  double size = 180,
}) async {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final theme = expressiveTheme(brightness: Brightness.light);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme.copyWith(
        extensions: [...theme.extensions.values, ClientDesign(design)],
      ),
      builder: (context, navigator) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: navigator!,
      ),
      home: Scaffold(
        body: Center(
          child: ExpressiveVpnButton(
            label: label,
            size: size,
            icon: Icons.verified_user_outlined,
            active: true,
            transitioning: false,
            onPressed: onTap,
            signal: design == HomeDesign.signal,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
