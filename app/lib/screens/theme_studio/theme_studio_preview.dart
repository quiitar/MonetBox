import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../services/l10n/locale_controller.dart';
import '../../ui/app_brand.dart';
import '../../ui/motion/expressive_motion.dart';
import '../../ui/theme/expressive_theme_extension.dart';
import '../../ui/theme/theme_labels.dart';
import '../../widgets/blocks.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import '../home/widgets/expressive_dashboard.dart';
import '../home/widgets/expressive_home_tabs.dart';
import '../routes_workspace_screen.dart';
import '../subscriptions_screen/widgets/subscription_meters.dart';
import 'theme_studio_services.dart';
import 'theme_studio_quiet.dart';
import 'theme_studio_feedback_binding.dart';

String studioVariantLabel(StudioVariant variant) => switch (variant) {
  StudioVariant.light => getLocalText.s('Light'),
  StudioVariant.dark => getLocalText.s('Dark'),
  StudioVariant.amoled => getLocalText.s('AMOLED black'),
};

/// Shared selector above the genuine sample. Wrap respects full system text
/// scaling and does not squeeze mode names into an ellipsis.
class StudioVariantPicker extends StatelessWidget {
  const StudioVariantPicker({
    super.key,
    required this.variant,
    required this.onChanged,
    this.trailing,
  });
  final StudioVariant variant;
  final ValueChanged<StudioVariant> onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final compact =
        MediaQuery.sizeOf(context).width < 360 &&
        MediaQuery.textScalerOf(context).scale(16) > 22;
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final v in StudioVariant.values)
          StudioChoicePill(
            key: ValueKey('studio-variant-${v.name}'),
            selected: variant == v,
            label: Text(
              compact && v == StudioVariant.amoled
                  ? 'AMOLED' // l10n-exempt: invariant display technology name
                  : studioVariantLabel(v),
              semanticsLabel: studioVariantLabel(v),
            ),
            onTap: variant == v ? null : () => onChanged(v),
          ),
        ?trailing,
      ],
    );
  }
}

enum _DemoConnection { idle, connecting, connected, disconnecting }

/// Actual shared widgets, only fictional local state. No HomeScreen,
/// SubscriptionController, AutoUpdater, UrlLauncher, or real tunnel callback
/// is created by this widget. Active gestures exercise the real press,
/// morph, selection and progress components.
class StudioSpecimen extends StatefulWidget {
  const StudioSpecimen({
    super.key,
    required this.profile,
    required this.preview,
    required this.page,
    required this.onPageChanged,
    this.onInspect,
    this.motionStage,
    this.onFeedbackInspect,
  });

  final ThemeProfile profile;
  final StudioPreview preview;
  final int page;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<String>? onInspect;
  final ThemeMotionGroup? motionStage;
  final ValueChanged<ThemeFeedbackAction>? onFeedbackInspect;

  @override
  State<StudioSpecimen> createState() => _StudioSpecimenState();
}

class _StudioSpecimenState extends State<StudioSpecimen> {
  _DemoConnection _connection = _DemoConnection.idle;
  Timer? _transition;
  Timer? _pingTimer;
  bool _pinging = false;
  bool _appearanceSwitch = true;
  bool _sourceEnabled = true;
  bool _expanded = false;
  bool _showSources = true;
  int _reorderPulse = 0;
  int _route = 0;
  final _order = <int>[0, 1];
  final _date = DateTime.utc(2026, 12, 27);

  @override
  void dispose() {
    _transition?.cancel();
    _pingTimer?.cancel();
    super.dispose();
  }

  bool get _reduced =>
      MediaQuery.disableAnimationsOf(context) ||
      widget.profile.appearance.motion == ThemeMotion.off;

  void _selectFeedback(ThemeFeedbackAction action, VoidCallback fallback) {
    final select = widget.onFeedbackInspect;
    if (select != null) {
      select(action);
    } else {
      fallback();
    }
  }

  void _toggle() {
    _transition?.cancel();
    final target = switch (_connection) {
      _DemoConnection.idle ||
      _DemoConnection.disconnecting => _DemoConnection.connected,
      _DemoConnection.connecting ||
      _DemoConnection.connected => _DemoConnection.idle,
    };
    if (_reduced || _connection == _DemoConnection.connecting) {
      setState(() => _connection = target);
      return;
    }
    setState(() {
      _connection = target == _DemoConnection.connected
          ? _DemoConnection.connecting
          : _DemoConnection.disconnecting;
    });
    _transition = Timer(const Duration(milliseconds: 620), () {
      if (mounted) setState(() => _connection = target);
    });
  }

  void _ping() {
    _pingTimer?.cancel();
    if (_reduced || _pinging) {
      setState(() => _pinging = false);
      return;
    }
    setState(() => _pinging = true);
    _pingTimer = Timer(const Duration(milliseconds: 580), () {
      if (mounted) setState(() => _pinging = false);
    });
  }

  Future<void> _demoSheet(BuildContext context) =>
      showExpressiveBottomSheet<void>(
        context: context,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              // bottom-inset: handled — shared modal supplies SafeArea.
              16,
              8,
              16,
              16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  getLocalText.s('Add servers'),
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                Text(getLocalText.s('Demo data. No VPN connection.')),
                const SizedBox(height: 16),
                FilledButton.tonal(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(getLocalText.s('Close')),
                ),
              ],
            ),
          ),
        ),
      );

  // The fake routes use the live card's built-in icon, so the preview
  // looks the same even on devices without an emoji flag render table.
  String _name(int i) =>
      i == 0 ? getLocalText.s('Amsterdam') : getLocalText.s('Frankfurt');
  String get _subscription => getLocalText.s('Example subscription');

  String _status() => switch (_connection) {
    _DemoConnection.idle => getLocalText.s('Disconnected'),
    _DemoConnection.connecting => getLocalText.s('Connecting…'),
    _DemoConnection.connected => getLocalText.s('Connected'),
    _DemoConnection.disconnecting => getLocalText.s('Stopping…'),
  };
  String _action() => switch (_connection) {
    _DemoConnection.idle => getLocalText.s('Connect'),
    _DemoConnection.connecting => getLocalText.s('Cancel'),
    _DemoConnection.connected => getLocalText.s('Disconnect'),
    _DemoConnection.disconnecting => getLocalText.s('Connect'),
  };

  Widget _home(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final connected = _connection == _DemoConnection.connected;
    final transitioning =
        _connection == _DemoConnection.connecting ||
        _connection == _DemoConnection.disconnecting;
    return Padding(
      key: const ValueKey('studio-preview-home'),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ExpressiveVpnButton(
              key: const ValueKey('studio-demo-connect'),
              label: _action(),
              aliasId: switch (_connection) {
                _DemoConnection.idle => ThemeLabelId.homeConnectAlias,
                _DemoConnection.connected => ThemeLabelId.homeDisconnectAlias,
                _ => null,
              },
              icon: connected
                  ? Icons.verified_user_outlined
                  : transitioning
                  ? Icons.stop_circle_outlined
                  : Icons.power_settings_new_rounded,
              active: connected,
              transitioning: transitioning,
              disconnecting: _connection == _DemoConnection.disconnecting,
              size: 150,
              onPressed: () =>
                  _selectFeedback(ThemeFeedbackAction.homeConnect, _toggle),
            ),
          ),
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(
              _status(),
              textAlign: TextAlign.center,
              style: text.titleMedium,
            ),
          ),
          if (connected) ...[
            const SizedBox(height: 4),
            Center(
              child: Text(
                '00:12',
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ],
          const SizedBox(height: 16),
          ActiveRouteCard(
            nodeName: _name(_route),
            subscriptionName: _subscription,
            latency: _route == 0 ? 23 : 41,
            testing: _pinging,
            automatic: false,
            showLatency: true,
            onSelect: () {
              if (widget.onFeedbackInspect case final select?) {
                select(ThemeFeedbackAction.homeRoutePicker);
                return;
              }
              if (widget.onInspect != null) {
                widget.onInspect!('routeCard');
              } else {
                widget.onPageChanged(1);
              }
            },
            onPing: () =>
                _selectFeedback(ThemeFeedbackAction.homePingTest, _ping),
          ),
        ],
      ),
    );
  }

  Widget _servers(BuildContext context) {
    final theme = Theme.of(context);
    final style = ExpressiveThemeExtension.of(context);
    const source = ThemeComponentId.sourceCard;
    final sourceGap = style.component(source)?.gapDp?.toDouble() ?? 4;
    return Padding(
      key: const ValueKey('studio-preview-servers'),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _serverModePicker(context),
          if (_showSources)
            ExpressivePressable(
              key: const ValueKey('studio-demo-source-card'),
              component: source,
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
              onTap: widget.onFeedbackInspect != null
                  ? () => widget.onFeedbackInspect!(
                      ThemeFeedbackAction.sourceDetail,
                    )
                  : widget.onInspect == null
                  ? null
                  : () => widget.onInspect!('sourceCard'),
              child: Padding(
                key: const ValueKey('studio-demo-source-padding'),
                // The live SubscriptionEntryTile uses these same limits:
                // compact insets scale safely until a source-specific
                // override replaces them, never the surrounding page padding.
                padding: EdgeInsets.fromLTRB(
                  style.padding(14, max: 24, component: source),
                  style.verticalPadding(4, max: 24, component: source),
                  style.padding(8, max: 24, component: source),
                  style.verticalPadding(4, max: 24, component: source),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _subscription,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        Switch(
                          value: _sourceEnabled,
                          onChanged: (v) => _selectFeedback(
                            ThemeFeedbackAction.sourceToggle,
                            () => setState(() => _sourceEnabled = v),
                          ),
                        ),
                      ],
                    ),
                    SubscriptionMeters(
                      uploadBytes: 2 * 1024 * 1024 * 1024,
                      downloadBytes: 8 * 1024 * 1024 * 1024,
                      totalBytes: 50 * 1024 * 1024 * 1024,
                      expiry: _date.add(const Duration(days: 45)),
                      now: _date,
                      enabled: _sourceEnabled,
                    ),
                    SizedBox(
                      key: const ValueKey('studio-demo-source-gap'),
                      height: sourceGap,
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton.icon(
                            key: const ValueKey('studio-demo-refresh'),
                            onPressed: () => _selectFeedback(
                              ThemeFeedbackAction.sourceRefreshOne,
                              _ping,
                            ),
                            icon: ExpressiveRotatingIcon(
                              active: _pinging,
                              child: const Icon(Icons.refresh_rounded),
                            ),
                            label: ThemeActionLabel(
                              canonical: getLocalText.s('Refresh'),
                              id: ThemeLabelId.sourceRefreshAlias,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (!_showSources) ...[
            BlockTitle(getLocalText.s('Servers')),
            ReorderableListView.builder(
              key: const ValueKey('studio-demo-reorder'),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _order.length,
              onReorderItem: (oldIndex, newIndex) => setState(() {
                _order.insert(newIndex, _order.removeAt(oldIndex));
              }),
              itemBuilder: (context, index) {
                final i = _order[index];
                final duration = ExpressiveMotion.duration(
                  context,
                  ExpressiveMotion.quickSpatial,
                  group: ThemeMotionGroup.reorder,
                );
                return Padding(
                  key: ValueKey('studio-demo-node-$i'),
                  padding: const EdgeInsets.only(bottom: 3),
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(_reorderPulse),
                    tween: Tween(
                      begin: _reorderPulse == 0 || duration == Duration.zero
                          ? 0
                          : (index == 0 ? 8 : -8) *
                                ExpressiveMotion.intensity(
                                  context,
                                  ThemeMotionGroup.reorder,
                                ),
                      end: 0,
                    ),
                    duration: duration,
                    curve: ExpressiveMotion.spatialCurveFor(
                      context,
                      ThemeMotionGroup.reorder,
                    ),
                    builder: (_, offset, child) => Transform.translate(
                      offset: Offset(0, offset),
                      child: child,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: ExpressiveRouteRow(
                            name: _name(i),
                            selected: _route == i,
                            subtitle: _subscription,
                            latency: i == 0 ? 23 : 41,
                            testing: _pinging,
                            borderRadius: expressiveIslandRadius(
                              index,
                              _order.length,
                            ),
                            onTap: () => _selectFeedback(
                              ThemeFeedbackAction.nodeSelect,
                              () => setState(() => _route = i),
                            ),
                            onLongPress: widget.onInspect == null
                                ? null
                                : () => widget.onInspect!('nodeRow'),
                          ),
                        ),
                        ReorderableDragStartListener(
                          index: index,
                          child: Tooltip(
                            message: getLocalText.s('Change order'),
                            child: const SizedBox.square(
                              dimension: 48,
                              child: Icon(Icons.drag_handle_rounded),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _serverModePicker(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(
        // RawChip measures its label using dry layout. Keep the builder
        // outside the Chip so that measurement never evaluates a live child.
        builder: (context, box) => Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final (source, id, label) in [
              (false, ThemeLabelId.serversTabNodes, getLocalText.s('Nodes')),
              (true, ThemeLabelId.serversTabSources, getLocalText.s('Sources')),
            ])
              StudioChoicePill(
                selected: _showSources == source,
                onTap: _showSources == source
                    ? null
                    : () => setState(() {
                        _showSources = source;
                        _reorderPulse = 0;
                      }),
                label: Text(
                  ExpressiveThemeExtension.of(context).labelForWidth(
                    context,
                    id,
                    label,
                    theme.textTheme.labelLarge,
                    (box.maxWidth - 64).clamp(0, double.infinity).toDouble(),
                  ),
                  semanticsLabel: label,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _routes(BuildContext context) => RoutesWorkspaceContent(
    key: const ValueKey('studio-preview-routes'),
    modeLabel: getLocalText.s('VPN only'),
    feedbackManagedByOwner: true,
    onOpen: (target) => _selectFeedback(
      target == RoutesWorkspaceTarget.apps
          ? ThemeFeedbackAction.settingsConnection
          : ThemeFeedbackAction.settingsRouting,
      () => widget.onInspect?.call('island'),
    ),
  );

  Widget _settings(BuildContext context) => Column(
    key: const ValueKey('studio-preview-settings'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BlockTitle(getLocalText.s('General')),
      Block(
        children: [
          BlockRow(
            title: getLocalText.s('Appearance'),
            aliasId: ThemeLabelId.settingsAppearance,
            leading: const Icon(Icons.palette_outlined),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _selectFeedback(
              ThemeFeedbackAction.settingsAppearance,
              () => widget.onInspect?.call('appearance'),
            ),
          ),
          BlockRow(
            title: getLocalText.s('Theme Studio'),
            aliasId: ThemeLabelId.settingsStudio,
            leading: const Icon(Icons.dashboard_customize_outlined),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _selectFeedback(
              ThemeFeedbackAction.settingsStudio,
              () => widget.onInspect?.call('typography'),
            ),
          ),
          BlockSwitchRow(
            title: getLocalText.s('Allow rotation'),
            value: _appearanceSwitch,
            onChanged: (v) => _selectFeedback(
              ThemeFeedbackAction.commonSwitch,
              () => setState(() => _appearanceSwitch = v),
            ),
          ),
          BlockRow(
            title: getLocalText.s('For advanced users'),
            leading: const Icon(Icons.tune_rounded),
            trailing: AnimatedRotation(
              key: const ValueKey('studio-demo-expand-chevron'),
              turns: _expanded ? .5 : 0,
              duration: ExpressiveMotion.duration(
                context,
                ExpressiveMotion.quickSpatial,
                group: ThemeMotionGroup.expand,
              ),
              curve: ExpressiveMotion.spatialCurveFor(
                context,
                ThemeMotionGroup.expand,
              ),
              child: const Icon(Icons.expand_more_rounded),
            ),
            onTap: () => _selectFeedback(
              ThemeFeedbackAction.commonExpand,
              () => setState(() => _expanded = !_expanded),
            ),
          ),
          ExpressiveExpansion(
            expanded: _expanded,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(getLocalText.s('Routing and DNS')),
            ),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Card(
          key: const ValueKey('studio-demo-card'),
          child: ExpressivePressable(
            key: const ValueKey('studio-demo-snack'),
            onTap: () => _selectFeedback(
              ThemeFeedbackAction.commonTap,
              () => showExpressiveSnack(
                context,
                getLocalText.s('Preview notification. No settings changed.'),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  const Icon(Icons.notifications_none_rounded),
                  const SizedBox(width: 10),
                  Expanded(child: Text(getLocalText.s('Show demo toast'))),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  void _replay(BuildContext context, ThemeMotionGroup group) {
    switch (group) {
      case ThemeMotionGroup.press:
        // The replay control is itself the real ExpressivePressable.
        break;
      case ThemeMotionGroup.hero:
        if (widget.page != 0) widget.onPageChanged(0);
        _toggle();
      case ThemeMotionGroup.nav:
        widget.onPageChanged((widget.page + 1) % 4);
      case ThemeMotionGroup.sheets:
        unawaited(_demoSheet(context));
      case ThemeMotionGroup.expand:
        if (widget.page != 3) widget.onPageChanged(3);
        setState(() => _expanded = !_expanded);
      case ThemeMotionGroup.reorder:
        if (widget.page != 1) widget.onPageChanged(1);
        setState(() {
          _showSources = false;
          _reorderPulse++;
          _order.insert(0, _order.removeLast());
        });
      case ThemeMotionGroup.refresh:
        if (widget.page != 1) widget.onPageChanged(1);
        setState(() => _showSources = true);
        _ping();
    }
  }

  Widget _replayControl(BuildContext context, ThemeMotionGroup group) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: ExpressivePressable(
        key: const ValueKey('studio-motion-replay'),
        color: theme.colorScheme.secondaryContainer,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        onTap: () => _replay(context, group),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(
                Icons.replay_rounded,
                color: theme.colorScheme.onSecondaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  getLocalText.s('Replay action'),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themedBody = Builder(
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        final header = ExpressiveTopBar(
          automaticallyImplyLeading: false,
          title: Text(switch (widget.page) {
            0 => kAppName,
            1 => getLocalText.s('Servers'),
            2 => getLocalText.s('Routes'),
            _ => getLocalText.s('Settings'),
          }),
          actions: [
            if (widget.page == 1)
              ExpressiveIconButton(
                key: const ValueKey('studio-demo-add'),
                tooltip: getLocalText.s('Add servers'),
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _selectFeedback(
                  ThemeFeedbackAction.sourceAdd,
                  () => unawaited(_demoSheet(context)),
                ),
              ),
          ],
        );
        final chrome = MediaQuery.removePadding(
          context: context,
          removeTop: true,
          removeBottom: true,
          child: header,
        );
        final content = Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.motionStage case final group?)
                _replayControl(context, group),
              if (widget.page == 1)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: TextButton.icon(
                    key: const ValueKey('studio-demo-add-label'),
                    onPressed: () => _selectFeedback(
                      ThemeFeedbackAction.sourceAdd,
                      () => unawaited(_demoSheet(context)),
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: ThemeActionLabel(
                      canonical: getLocalText.s('Add servers'),
                      id: ThemeLabelId.sourceAddAlias,
                    ),
                  ),
                ),
              switch (widget.page) {
                0 => _home(context),
                1 => _servers(context),
                2 => _routes(context),
                _ => _settings(context),
              },
            ],
          ),
        );
        // A specimen wires the same dock as Home, but no live controllers.
        final dock = ExpressiveBottomDock(
          index: widget.page,
          onSelect: (page) => _selectFeedback(
            [
              ThemeFeedbackAction.navHome,
              ThemeFeedbackAction.navServers,
              ThemeFeedbackAction.navRoutes,
              ThemeFeedbackAction.navSettings,
            ][page],
            () => widget.onPageChanged(page),
          ),
          showUnreadBadge: false,
          includeRoutes: true,
        );
        return Material(
          key: const ValueKey('studio-preview-surface'),
          color: widget.preview.decorate == null
              ? cs.surface
              : Colors.transparent,
          child: LayoutBuilder(
            builder: (context, box) {
              final key = ValueKey('studio-preview-scroll-${widget.page}');
              // Very narrow landscape or unusually large text must never
              // squeeze two toolbars around a zero-height live sample.
              // Scroll all chrome in that case while keeping the same
              // interactive components, rather than reducing text scale.
              // Keep the genuine dock in reach on a normal phone.
              // Only short/landscape viewports scroll the entire specimen.
              final compact =
                  box.maxHeight < 250 ||
                  (box.maxHeight < 300 &&
                      MediaQuery.textScalerOf(context).scale(16) > 24);
              if (compact) {
                return SingleChildScrollView(
                  key: key,
                  child: Column(children: [chrome, content, dock]),
                );
              }
              return Column(
                children: [
                  chrome,
                  Expanded(
                    child: SingleChildScrollView(key: key, child: content),
                  ),
                  dock,
                ],
              );
            },
          ),
        );
      },
    );
    return Theme(
      data: widget.preview.theme,
      child: StudioQuiet(
        child: ScaffoldMessenger(
          // Toast auditions stay on the themed specimen. They must not go
          // through the app or editor's outer ScaffoldMessenger.
          child: Scaffold(
            backgroundColor: Colors.transparent,
            resizeToAvoidBottomInset: false,
            body: widget.preview.decorate?.call(themedBody) ?? themedBody,
          ),
        ),
      ),
    );
  }
}
