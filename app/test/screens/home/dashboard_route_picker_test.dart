import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/screens/home/widgets/dashboard_routes.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/vpn/cc_channel.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

HomeState _tunnel({
  bool busy = false,
  bool balanced = false,
  bool held = false,
}) => HomeState(
  configRaw:
      '''
  {
    "outbounds": [
      {"type":"direct", "tag":"direct-out"},
      {"type":"urltest", "tag":"vpn-1-auto",
       "mode": "${balanced ? 'balancer' : 'fastest'}",
       "tolerance": ${held ? false : 20},
       "outbounds":["🇳🇱 Amsterdam", "🇪🇪 Tallinn"]},
      {"type":"vless", "tag":"🇳🇱 Amsterdam"},
      {"type":"vless", "tag":"🇪🇪 Tallinn"},
      {"type":"vless", "tag":"Outside the current route"}
    ]
  }
  ''',
  tunnel: TunnelStatus.connected,
  busy: busy,
  selectedGroup: 'vpn-1',
  activeInGroup: 'vpn-1-auto',
  directionAutoTags: const {'vpn-1-auto'},
  nodes: const ['direct-out', 'vpn-1-auto', '🇳🇱 Amsterdam', '🇪🇪 Tallinn'],
  ccGroups: const [
    CcGroup(
      tag: 'vpn-1-auto',
      type: 'URLTest',
      selectable: false,
      selected: '🇪🇪 Tallinn',
      isExpand: false,
      items: [],
    ),
  ],
  delayByDirection: const {
    'vpn-1': {'🇳🇱 Amsterdam': 53, '🇪🇪 Tallinn': 27},
  },
);

void main() {
  testWidgets('route row retargets color and pending delay then settles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Widget app(bool selected, {bool testing = false, bool reduced = false}) =>
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.7),
              disableAnimations: reduced,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: ExpressiveRouteRow(
              name: 'Tallinn',
              subtitle: 'My subscription',
              selected: selected,
              borderRadius: BorderRadius.circular(6),
              latency: 27,
              testing: testing,
              onTap: () {},
            ),
          ),
        );
    Color? labelTone() =>
        tester.widget<Text>(find.text('Tallinn')).style?.color;
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    final original = labelTone();
    await tester.pumpWidget(app(true, testing: true));
    await tester.pump(const Duration(milliseconds: 48));
    final intermediate = labelTone();
    await tester.pumpAndSettle();
    final target = labelTone();
    expect(intermediate, isNot(target));
    expect(original, isNot(target));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(app(false));
    await tester.pump(const Duration(milliseconds: 32));
    await tester.pumpWidget(app(true, reduced: true));
    await tester.pumpAndSettle();
    expect(labelTone(), target);
    expect(find.text('27 ms'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  test('a route only offers members of its own running selector', () {
    final routes = DashboardRoutes(_tunnel());
    expect(routes.featuredAuto, 'vpn-1-auto');
    expect(routes.regular, unorderedEquals(['🇳🇱 Amsterdam', '🇪🇪 Tallinn']));
    expect(routes.winnerOf('vpn-1-auto'), '🇪🇪 Tallinn');
    expect(routes.delayOf('vpn-1-auto'), 27);
    expect(routes.canSwitch, isTrue);
    expect(DashboardRoutes(_tunnel(busy: true)).canSwitch, isFalse);
  });

  test('automatic route labels the source of the displayed delay', () {
    final routes = DashboardRoutes(
      _tunnel().copyWith(
        delayByDirection: const {
          'other-direction': {'vpn-1-auto': 91},
        },
      ),
    );
    final row =
        routes.row(
              tag: 'vpn-1-auto',
              radius: BorderRadius.circular(24),
              onTap: null,
            )
            as Padding;
    final route = row.child! as ExpressiveRouteRow;
    expect(route.latency, 91);
    expect(route.approximate, isTrue);
  });

  testWidgets('node search is optional and can recover from no matches', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = ValueNotifier(_tunnel());
    addTearDown(state.dispose);
    final selected = <String>[];
    var pingTaps = 0;
    var testing = false;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.7),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              DashboardRouteSlivers(
                listenable: state,
                stateOf: () => state.value,
                onSelect: selected.add,
                onDetails: (_) {},
                onManage: () {},
                onLatency: () {
                  pingTaps++;
                  testing = !testing;
                  state.value = state.value.copyWith(
                    pingBusy: testing ? const {'🇪🇪 Tallinn': '…'} : const {},
                  );
                },
                isLatencyRunning: () => testing,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(TextField), findsNothing);
    final ping = find.byTooltip('Test latency');
    expect(tester.getSize(ping), const Size(48, 48));
    await tester.tap(ping);
    await tester.pumpAndSettle();
    expect(find.text('Testing…'), findsWidgets);
    await tester.tap(find.byTooltip('Cancel latency test'));
    await tester.pumpAndSettle();
    expect(pingTaps, 2);
    expect(find.text('Testing…'), findsNothing);

    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'unmatched');
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
    expect(find.text('Amsterdam'), findsNothing);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsNothing);
    await tester.enterText(find.byType(TextField), 'tallinn');
    await tester.pumpAndSettle();
    expect(
      find.text('Auto-select (fastest)'),
      findsOneWidget,
      reason: 'Auto search includes the displayed winner name',
    );
    expect(find.text('Amsterdam'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('🇪🇪 Tallinn')));
    expect(selected, ['🇪🇪 Tallinn']);
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Amsterdam'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('balanced pools have no single winner; hold is not fastest', () {
    final balanced = DashboardRoutes(_tunnel(balanced: true));
    expect(balanced.winnerOf('vpn-1-auto'), isNull);
    expect(balanced.automaticTitle('vpn-1-auto'), 'Auto-select');
    final held = DashboardRoutes(_tunnel(held: true));
    expect(held.winnerOf('vpn-1-auto'), '🇪🇪 Tallinn');
    expect(held.automaticTitle('vpn-1-auto'), 'Auto-select');
  });

  testWidgets('route sheet returns the chosen existing tag at 320 dp / 1.7×', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = ValueNotifier(_tunnel());
    addTearDown(state.dispose);
    String? chosen;
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.7),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => ActiveRouteCard(
              nodeName: '🇪🇪 Tallinn',
              automatic: true,
              latency: 27,
              onSelect: () async {
                chosen = await showExpressiveBottomSheet<String>(
                  context: context,
                  builder: (_) => DashboardRoutePicker(
                    listenable: state,
                    stateOf: () => state.value,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('active-route-card')));
    await tester.pumpAndSettle();
    expect(find.text('Auto-select (fastest)'), findsOneWidget);
    expect(find.text('Outside the current route'), findsNothing);
    final amsterdam = find.byKey(const ValueKey('🇳🇱 Amsterdam'));
    final scroll = find.descendant(
      of: find.byType(DashboardRoutePicker),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    );
    await tester.scrollUntilVisible(amsterdam, 90, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(find.text('Amsterdam'), findsOneWidget);
    await tester.tap(amsterdam.hitTestable());
    await tester.pumpAndSettle();
    expect(chosen, '🇳🇱 Amsterdam');
    expect(tester.takeException(), isNull);
  });
}
