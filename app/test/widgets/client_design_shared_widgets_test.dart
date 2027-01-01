import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/ui/theme/client_design_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/blocks.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

void main() {
  const designs = [
    HomeDesign.editorial,
    HomeDesign.instrument,
    HomeDesign.mosaic,
  ];
  ThemeData theme(
    HomeDesign design, {
    Brightness brightness = Brightness.light,
  }) => projectClientDesign(
    expressiveTheme(brightness: brightness, seed: Colors.deepOrange),
    design,
  );
  Future<void> host(
    WidgetTester tester,
    HomeDesign design,
    Widget child, {
    double width = 400,
    double scale = 1,
    Brightness brightness = Brightness.light,
    TextDirection direction = TextDirection.ltr,
  }) async {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme(design, brightness: brightness),
        builder: (context, navigator) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: Directionality(textDirection: direction, child: navigator!),
        ),
        home: child,
      ),
    );
    await tester.pumpAndSettle();
  }

  Iterable<Material> rows(WidgetTester tester) => tester.widgetList<Material>(
    find.descendant(of: find.byType(Block), matching: find.byType(Material)),
  );

  testWidgets(
    'Atlas separates flat rows; retired compact aliases Atlas; Panel groups rows',
    (tester) async {
      for (final design in [
        HomeDesign.editorial,
        HomeDesign.compact,
        HomeDesign.instrument,
      ]) {
        var taps = 0;
        await host(
          tester,
          design,
          Scaffold(
            body: ListView(
              children: [
                Block(
                  children: [
                    BlockRow(title: 'Appearance', onTap: () => taps++),
                    const BlockRow(title: 'Updates'),
                  ],
                ),
              ],
            ),
          ),
        );
        expect(find.byType(Divider), findsOneWidget);
        // Atlas has flat rows; Panel retains a distinct outlined section.
        final first = rows(tester).first;
        expect(
          first.borderRadius,
          design == HomeDesign.editorial || design == HomeDesign.compact
              ? BorderRadius.zero
              : isNot(BorderRadius.zero),
        );
        await tester.tap(find.text('Appearance'));
        await tester.pump();
        expect(taps, 1);
      }
    },
  );

  testWidgets(
    'legacy and Signal keep identical island geometry; new systems differ',
    (tester) async {
      final signatures = <HomeDesign, String>{};
      for (final design in HomeDesign.values) {
        await host(
          tester,
          design,
          Scaffold(
            body: Column(
              children: const [
                Block(
                  children: [
                    BlockRow(title: 'Appearance'),
                    BlockRow(title: 'Settings'),
                  ],
                ),
              ],
            ),
          ),
        );
        final materials = rows(tester).toList();
        final first = tester.getRect(find.byType(BlockRow).first);
        final next = tester.getRect(find.byType(BlockRow).last);
        signatures[design] =
            '${materials.map((m) => '${m.color} ${m.borderRadius}').join(';')} gap=${next.top - first.bottom}';
      }
      expect(signatures[HomeDesign.standard], signatures[HomeDesign.signal]);
      expect(signatures[HomeDesign.compact], signatures[HomeDesign.editorial]);
      expect(signatures[HomeDesign.prism], signatures[HomeDesign.instrument]);
      expect(signatures[HomeDesign.obsidian], signatures[HomeDesign.mosaic]);
      expect(
        designs.map((d) => signatures[d]).toSet(),
        hasLength(designs.length),
      );
    },
  );

  testWidgets(
    'new systems style toolbar and shared actions and retain full targets',
    (tester) async {
      final shapes = <String>{};
      final common = <String>{};
      for (final design in HomeDesign.visibleValues) {
        var taps = 0;
        const outside = Key('outside');
        const inside = Key('inside');
        await host(
          tester,
          design,
          Scaffold(
            appBar: ExpressiveTopBar(
              title: const Text('Connection'),
              actions: [
                ExpressiveIconButton(
                  key: inside,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Refresh',
                  onPressed: () => taps++,
                ),
              ],
            ),
            body: ExpressiveIconButton(
              key: outside,
              icon: const Icon(Icons.add),
              onPressed: () => taps++,
            ),
          ),
        );
        ExpressivePressable pressable(Key key) => tester.widget(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(ExpressivePressable),
          ),
        );
        final local = pressable(inside);
        final shared = pressable(outside);
        if (design.isLegacy) {
          expect(shared.customBorder, const CircleBorder());
        } else {
          shapes.add('${local.customBorder} ${local.color}');
          common.add('${shared.customBorder} ${shared.color}');
        }
        expect(tester.getSize(find.byKey(inside)), const Size.square(48));
        expect(tester.getSize(find.byKey(outside)), const Size.square(48));
        await tester.tap(find.byKey(inside));
        await tester.tap(find.byKey(outside));
        await tester.pump();
        expect(taps, 2);
      }
      expect(shapes, hasLength(3));
      expect(common, hasLength(3));
    },
  );

  testWidgets(
    'large text on 320dp, RTL and dark/light preserves switch and actions',
    (tester) async {
      for (final design in designs) {
        for (final brightness in Brightness.values) {
          final calls = <bool>[];
          var actions = 0;
          await host(
            tester,
            design,
            Scaffold(
              appBar: ExpressiveTopBar(
                title: const Text('Community network adapters'),
                actions: [
                  ExpressiveIconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh',
                    onPressed: () => actions++,
                  ),
                  IconButton(
                    icon: const Icon(Icons.add),
                    tooltip: 'Add',
                    onPressed: () => actions++,
                  ),
                ],
              ),
              body: ListView(
                children: [
                  const BlockTitle('Режим маршрутизации'),
                  Block(
                    children: [
                      BlockSwitchRow(
                        title: 'Раздельное туннелирование',
                        value: false,
                        onChanged: calls.add,
                      ),
                      const BlockValueRow(
                        title: 'Адрес сервера',
                        value: '2001:db8:1234:5678:9abc:def0:1234:5678',
                      ),
                      const BlockRow(
                        title: 'Адаптеры сообщества',
                        leading: Icon(Icons.extension),
                        trailing: Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            width: 320,
            scale: 1.7,
            brightness: brightness,
            direction: TextDirection.rtl,
          );
          expect(tester.takeException(), isNull, reason: '$design $brightness');
          await tester.tap(find.byType(Switch));
          await tester.tap(find.byTooltip('Refresh'));
          await tester.tap(find.byTooltip('Add'));
          await tester.pumpAndSettle();
          expect(calls, [true]);
          expect(actions, 2);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'explicit Mosaic navigation tile reflows its original controls and retains action',
    (tester) async {
      var calls = 0;
      var longs = 0;
      const tile = Key('tile');
      const leading = Key('leading');
      const arrow = Key('arrow');
      const title = 'Network adapters';
      for (final (design, enabledTile) in [
        (HomeDesign.mosaic, true),
        (HomeDesign.mosaic, false),
        (HomeDesign.standard, true),
        (HomeDesign.signal, true),
      ]) {
        await host(
          tester,
          design,
          Scaffold(
            body: ListView(
              children: [
                Block(
                  children: [
                    BlockRow(
                      key: tile,
                      title: title,
                      tile: enabledTile,
                      details: const Text('Local and community'),
                      leading: const Icon(Icons.extension, key: leading),
                      trailing: const Icon(Icons.chevron_right, key: arrow),
                      onTap: () => calls++,
                      onLongPress: () => longs++,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
        final label = tester.getRect(find.text(title));
        final glyph = tester.getRect(find.byKey(leading));
        final right = tester.getRect(find.byKey(arrow));
        final row = tester.getRect(find.byKey(tile));
        final isTile = design == HomeDesign.mosaic && enabledTile;
        expect(glyph.bottom <= label.top, isTile);
        expect(right.bottom <= label.top, isTile);
        expect(row.height, greaterThanOrEqualTo(isTile ? 108 : 48));
        expect(
          find.descendant(
            of: find.byKey(tile),
            matching: find.byType(ExpressivePressable),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Local and community'));
        await tester.longPress(find.text(title));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(calls, 4);
      expect(longs, 4);
    },
  );

  testWidgets('changing the design retains a focused row field and its text', (
    tester,
  ) async {
    final focus = FocusNode();
    final controller = TextEditingController();
    addTearDown(focus.dispose);
    addTearDown(controller.dispose);
    final child = Scaffold(
      body: ListView(
        children: [
          Block(
            children: [
              BlockRow(
                title: 'Server name',
                leading: const Icon(Icons.edit),
                details: TextField(
                  key: const Key('field'),
                  focusNode: focus,
                  controller: controller,
                ),
              ),
            ],
          ),
        ],
      ),
    );
    await host(tester, HomeDesign.standard, child, width: 320, scale: 1.7);
    await tester.enterText(find.byKey(const Key('field')), 'Personal server');
    expect(focus.hasFocus, isTrue);
    final state = tester.state(find.byType(EditableText));
    for (final design in [...designs, HomeDesign.signal]) {
      await host(tester, design, child, width: 320, scale: 1.7);
      expect(focus.hasFocus, isTrue, reason: '$design');
      expect(controller.text, 'Personal server');
      expect(tester.state(find.byType(EditableText)), same(state));
      expect(tester.takeException(), isNull);
    }
  });
}
