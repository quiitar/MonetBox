import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/screens/home/widgets/dashboard_routes.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/vpn/cc_channel.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

import '../../services/theme_studio/theme_feedback_dispatcher_cases.dart'
    show Harness, feedback, tick, pulse;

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

  testWidgets(
    'real live route rows map auto, ordinary, detail and ping actions',
    (tester) async {
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      final state = ValueNotifier(_tunnel());
      addTearDown(state.dispose);
      final selected = <String>[];
      final details = <String>[];
      var pings = 0;
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  DashboardRouteSlivers(
                    listenable: state,
                    stateOf: () => state.value,
                    onSelect: selected.add,
                    onDetails: details.add,
                    onManage: () {},
                    onLatency: () => pings++,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('🇳🇱 Amsterdam')));
      await tester.pumpAndSettle();
      expect(selected, ['🇳🇱 Amsterdam']);
      expect(h.driver.calls.single.action, ThemeFeedbackAction.nodeSelect);
      h.clock.advance(110);
      state.value = _tunnel().copyWith(activeInGroup: '🇳🇱 Amsterdam');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('vpn-1-auto')));
      await tester.pumpAndSettle();
      expect(selected.last, 'vpn-1-auto');
      expect(h.driver.calls.last.action, ThemeFeedbackAction.nodeAutoSelect);
      h.clock.advance(110);
      final row = find.byKey(const ValueKey('🇪🇪 Tallinn'));
      await tester.tap(
        find.descendant(
          of: row,
          matching: find.byTooltip(getLocalText.s('Details')),
        ),
      );
      await tester.pumpAndSettle();
      expect(details, ['🇪🇪 Tallinn']);
      expect(selected.length, 2);
      expect(h.driver.calls.last.action, ThemeFeedbackAction.nodeDetail);
      h.clock.advance(110);
      await tester.tap(find.byTooltip(getLocalText.s('Test latency')));
      await tester.pumpAndSettle();
      expect(pings, 1);
      expect(h.driver.calls.last.action, ThemeFeedbackAction.nodePingAll);
      h.clock.advance(110);
      state.value = _tunnel(busy: true);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(selected.length, 2);
      expect(h.driver.calls.length, 4);
    },
  );

  testWidgets(
    'home picker yields one scoped route choice, not a second completion cue',
    (tester) async {
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      final state = ValueNotifier(_tunnel());
      addTearDown(state.dispose);
      final choices = <String>[];
      final bindings = <ThemeFeedbackBinding>[];
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => FilledButton(
                  style: const ButtonStyle(enableFeedback: false),
                  onPressed: () async {
                    final chosen = await showExpressiveBottomSheet<String>(
                      context: context,
                      builder: (_) => DashboardRoutePicker(
                        listenable: state,
                        stateOf: () => state.value,
                        onPickFeedback: bindings.add,
                      ),
                    );
                    if (chosen != null) choices.add(chosen);
                  },
                  child: const Text('Pick'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('🇳🇱 Amsterdam')));
      await tester.pumpAndSettle();
      expect(choices, ['🇳🇱 Amsterdam']);
      expect(bindings.single.owned, isTrue);
      expect(h.driver.calls.single.action, ThemeFeedbackAction.homeSelectRoute);
    },
  );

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

  testWidgets(
    'node search retains its text when the direction header changes',
    (tester) async {
      final state = ValueNotifier(_tunnel());
      addTearDown(state.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                DashboardRouteSlivers(
                  listenable: state,
                  stateOf: () => state.value,
                  onSelect: (_) {},
                  onDetails: (_) {},
                  onManage: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      await tester.enterText(field, ' Amsterdam ');
      await tester.pumpAndSettle();
      TextEditingController input() =>
          tester.widget<TextField>(field).controller!;
      final original = input();
      original.selection = const TextSelection.collapsed(offset: 3);
      await tester.pump();
      final match = find.byKey(const ValueKey('🇳🇱 Amsterdam'));
      final hidden = find.byKey(const ValueKey('🇪🇪 Tallinn'));
      expect(match, findsOneWidget);
      expect(hidden, findsNothing);

      for (final group in <String?>[null, 'vpn-1']) {
        state.value = state.value.copyWith(selectedGroup: group);
        await tester.pumpAndSettle();
        expect(input().text, ' Amsterdam ');
        expect(input().selection, const TextSelection.collapsed(offset: 3));
        expect(match, findsOneWidget);
        expect(hidden, findsNothing);
      }

      await tester.tap(find.byTooltip('Clear'));
      await tester.pumpAndSettle();
      expect(input().text, isEmpty);
      expect(hidden, findsOneWidget);

      await tester.enterText(field, 'Amsterdam');
      await tester.pumpAndSettle();
      state.value = state.value.copyWith(nodes: const []);
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      expect(find.text('No nodes available'), findsOneWidget);
      state.value = _tunnel();
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      expect(match, findsOneWidget);
      expect(hidden, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'picker search retains its text when the direction notice changes',
    (tester) async {
      final state = ValueNotifier(_tunnel());
      addTearDown(state.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => showExpressiveBottomSheet<String>(
                  context: context,
                  builder: (_) => DashboardRoutePicker(
                    listenable: state,
                    stateOf: () => state.value,
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      await tester.enterText(field, ' Amsterdam ');
      await tester.pumpAndSettle();
      TextEditingController input() =>
          tester.widget<TextField>(field).controller!;
      input().selection = const TextSelection.collapsed(offset: 3);
      await tester.pump();
      final match = find.byKey(const ValueKey('🇳🇱 Amsterdam'));
      final hidden = find.byKey(const ValueKey('🇪🇪 Tallinn'));
      final notice = find.text(
        'Direction changed. Close and reopen the picker.',
      );
      expect(match, findsOneWidget);
      expect(hidden, findsNothing);

      state.value = state.value.copyWith(selectedGroup: 'vpn-2');
      await tester.pumpAndSettle();
      expect(notice, findsOneWidget);
      expect(input().text, ' Amsterdam ');
      expect(input().selection, const TextSelection.collapsed(offset: 3));
      expect(match, findsOneWidget);
      expect(hidden, findsNothing);

      state.value = state.value.copyWith(selectedGroup: 'vpn-1');
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      expect(input().text, ' Amsterdam ');
      expect(input().selection, const TextSelection.collapsed(offset: 3));
      expect(match, findsOneWidget);
      expect(hidden, findsNothing);

      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      expect(hidden, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('busy online nodes never turn into details actions', (
    tester,
  ) async {
    final state = ValueNotifier(_tunnel(busy: true));
    addTearDown(state.dispose);
    final selected = <String>[];
    final details = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              DashboardRouteSlivers(
                listenable: state,
                stateOf: () => state.value,
                onSelect: selected.add,
                onDetails: details.add,
                onManage: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('🇳🇱 Amsterdam')));
    expect(selected, isEmpty);
    expect(details, isEmpty);
    for (final tunnel in [TunnelStatus.connecting, TunnelStatus.stopping]) {
      state.value = _tunnel().copyWith(tunnel: tunnel, busy: true);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('🇳🇱 Amsterdam')));
      expect(selected, isEmpty);
      expect(details, isEmpty);
    }
    state.value = _tunnel();
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('🇳🇱 Amsterdam')));
    expect(selected, ['🇳🇱 Amsterdam']);
    expect(details, isEmpty);
  });

  testWidgets('pending route keeps confirmed selection on failure', (
    tester,
  ) async {
    final state = ValueNotifier(_tunnel());
    addTearDown(state.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              DashboardRouteSlivers(
                listenable: state,
                stateOf: () => state.value,
                onSelect: (tag) => state.value = state.value.copyWith(
                  busy: true,
                  highlightedNode: tag,
                ),
                onDetails: (_) {},
                onManage: () {},
              ),
            ],
          ),
        ),
      ),
    );
    ExpressiveRouteRow row(String tag) => tester.widget<ExpressiveRouteRow>(
      find.descendant(
        of: find.byKey(ValueKey(tag)),
        matching: find.byType(ExpressiveRouteRow),
      ),
    );
    const amsterdam = '🇳🇱 Amsterdam';
    const auto = 'vpn-1-auto';
    await tester.tap(find.byKey(const ValueKey(amsterdam)));
    await tester.pump();
    expect(row(auto).selected, isTrue);
    expect(row(amsterdam).pending, isTrue);
    expect(row(amsterdam).selected, isFalse);
    state.value = state.value.copyWith(busy: false);
    await tester.pumpAndSettle();
    expect(row(auto).selected, isTrue);
    expect(row(amsterdam).pending, isFalse);
    expect(row(amsterdam).selected, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mass latency updates do not reorder visible nodes', (
    tester,
  ) async {
    final state = ValueNotifier(_tunnel());
    addTearDown(state.dispose);
    var testing = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              DashboardRouteSlivers(
                listenable: state,
                stateOf: () => state.value,
                onSelect: (_) {},
                onDetails: (_) {},
                onManage: () {},
                onLatency: () {},
                isLatencyRunning: () => testing,
              ),
            ],
          ),
        ),
      ),
    );
    final tallinn = find.byKey(const ValueKey('🇪🇪 Tallinn'));
    final amsterdam = find.byKey(const ValueKey('🇳🇱 Amsterdam'));
    expect(
      tester.getTopLeft(tallinn).dy,
      lessThan(tester.getTopLeft(amsterdam).dy),
    );
    state.value = _tunnel().copyWith(
      delayByDirection: const {
        'vpn-1': {'🇳🇱 Amsterdam': 1, '🇪🇪 Tallinn': 27},
      },
    );
    await tester.pump();
    expect(
      tester.getTopLeft(tallinn).dy,
      lessThan(tester.getTopLeft(amsterdam).dy),
    );
    testing = false;
    state.value = state.value.copyWith(pingBatchGen: 1);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(amsterdam).dy,
      lessThan(tester.getTopLeft(tallinn).dy),
    );
  });

  test('balanced pools have no single winner; hold is not fastest', () {
    final balanced = DashboardRoutes(_tunnel(balanced: true));
    expect(balanced.winnerOf('vpn-1-auto'), isNull);
    expect(balanced.automaticTitle('vpn-1-auto'), 'Auto-select');
    final held = DashboardRoutes(_tunnel(held: true));
    expect(held.winnerOf('vpn-1-auto'), '🇪🇪 Tallinn');
    expect(held.automaticTitle('vpn-1-auto'), 'Auto-select');
  });

  testWidgets('route picker never returns a tag from a changed direction', (
    tester,
  ) async {
    final state = ValueNotifier(_tunnel());
    addTearDown(state.dispose);
    String? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async =>
                  chosen = await showExpressiveBottomSheet<String>(
                    context: context,
                    builder: (_) => DashboardRoutePicker(
                      listenable: state,
                      stateOf: () => state.value,
                    ),
                  ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    state.value = _tunnel().copyWith(selectedGroup: 'vpn-2');
    await tester.pumpAndSettle();
    expect(
      find.text('Direction changed. Close and reopen the picker.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('🇳🇱 Amsterdam')));
    await tester.pumpAndSettle();
    expect(chosen, isNull);
    expect(find.byType(DashboardRoutePicker), findsOneWidget);
  });

  testWidgets('large route sheet remains lazy and reflows above the IME', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tags = [
      for (var i = 0; i < 1000; i++) 'Route ${i.toString().padLeft(4, "0")}',
    ];
    final state = ValueNotifier(
      _tunnel().copyWith(
        nodes: tags,
        activeInGroup: tags.first,
        sortMode: NodeSortMode.defaultOrder,
      ),
    );
    addTearDown(state.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: const TextScaler.linear(1.7),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showExpressiveBottomSheet<String>(
                context: context,
                builder: (_) => DashboardRoutePicker(
                  listenable: state,
                  stateOf: () => state.value,
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byType(ExpressiveRouteRow).evaluate().length, lessThan(100));
    await tester.tap(find.byTooltip('Search'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0999');
    await tester.pumpAndSettle();
    final pick = find.byKey(const ValueKey('Route 0999'));
    final scroll = find.descendant(
      of: find.byType(DashboardRoutePicker),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    await tester.scrollUntilVisible(pick, 80, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(pick.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Russian route picker asks to choose a server at 320 dp / 1.7×', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
    await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
    addTearDown(LocaleController.I.resetForTesting);

    final state = ValueNotifier(_tunnel());
    addTearDown(state.dispose);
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
              nodeName: 'Tallinn',
              automatic: true,
              latency: 27,
              onSelect: () => showExpressiveBottomSheet<String>(
                context: context,
                builder: (_) => DashboardRoutePicker(
                  listenable: state,
                  stateOf: () => state.value,
                  onLatency: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('active-route-card')));
    await tester.pumpAndSettle();
    final picker = find.byType(DashboardRoutePicker);
    expect(picker, findsOneWidget);
    // This legacy menu action scrolls to an already-selected node; it must
    // not supply the title of a sheet that chooses a different node.
    expect(getLocalText.s('Select server'), 'Показать выбранный сервер');
    final title = find.descendant(
      of: picker,
      matching: find.text('Выбрать сервер'),
    );
    expect(title, findsOneWidget);
    expect(tester.getRect(title).left, greaterThanOrEqualTo(0));
    expect(tester.getRect(title).right, lessThanOrEqualTo(320));
    expect(
      find.descendant(
        of: picker,
        matching: find.text('Показать выбранный сервер'),
      ),
      findsNothing,
    );
    for (final label in ['Search', 'Test latency']) {
      final action = find.descendant(
        of: picker,
        matching: find.byTooltip(getLocalText.s(label)),
      );
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.getSize(action).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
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
