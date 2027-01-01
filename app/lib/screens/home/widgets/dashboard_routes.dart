import 'package:flutter/material.dart';

import '../../../models/direction.dart' show UrltestMode;
import '../../../models/home_state.dart';
import '../../../models/home_design.dart';
import '../../../models/theme_feedback.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../ui/theme/client_design.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import 'expressive_dashboard.dart';
import '../../subscriptions_screen/widgets/server_workspace_chrome.dart';

// A parked pane keeps its scroll/query state but does not process every ping.
final Listenable _parkedRouteUpdates = Listenable.merge(const <Listenable>[]);

double _routeListInset(HomeDesign design) => switch (design) {
  HomeDesign.editorial => 16,
  HomeDesign.obsidian => 8,
  HomeDesign.compact => 12,
  HomeDesign.prism => 18,
  HomeDesign.mosaic => 14,
  _ => 16,
};

/// The quick picker uses the exact current selector's members, not every
/// subscription concatenated together. It must not manufacture a URLTest
/// group, guess a winner, or select a tag outside the running configuration.
class DashboardRoutes {
  DashboardRoutes(this.state, {List<String>? orderedTags})
    : _orderedTags = orderedTags;

  final HomeState state;
  final List<String>? _orderedTags;

  static bool hasAvailable(HomeState state) {
    final routes = DashboardRoutes(state);
    if (state.tunnelUp && state.selectedGroup != null) {
      return state.nodes.any(routes._visibleOnlineTag);
    }
    return state.activeModel.byTag.values.any((node) => !node.isControl);
  }

  bool _visibleOnlineTag(String tag) =>
      tag == '${state.selectedGroup}-auto' ||
      isAutomatic(tag) ||
      !state.isSystemControlTag(tag);

  bool isAutomatic(String tag) =>
      (state.groupOf(tag)?.type.toLowerCase().contains('urltest') ??
      (state.activeModel[tag]?.type == 'urltest'));

  bool get canSwitch =>
      state.tunnelUp && !state.busy && state.selectedGroup != null;

  late final List<String> tags = () {
    if (state.tunnelUp && state.selectedGroup != null) {
      return [
        for (final tag in _orderedTags ?? state.sortedNodes)
          if (_visibleOnlineTag(tag)) tag,
      ];
    }
    return [
      for (final node in state.activeModel.byTag.values)
        if (!node.isControl) node.tag,
    ];
  }();

  /// Put the direction's own automatic choice before the regular nodes. No
  /// generic «fastest» label for a hold, failover or balanced pool.
  late final String? featuredAuto = () {
    final directionAuto = '${state.selectedGroup}-auto';
    if (tags.contains(directionAuto) && isAutomatic(directionAuto)) {
      return directionAuto;
    }
    return tags.where(isAutomatic).firstOrNull;
  }();

  late final List<String> regular = [
    for (final tag in tags)
      if (tag != featuredAuto) tag,
  ];

  String name(String tag) => state.groupLabelOf(tag);
  String automaticTitle(String tag) {
    final mode = UrltestMode.ofBody(state.activeModel[tag]?.raw);
    return mode == UrltestMode.fastest
        ? getLocalText.s('Auto-select (fastest)')
        : getLocalText.s('Auto-select');
  }

  String? winnerOf(String tag) =>
      UrltestMode.ofBody(state.activeModel[tag]?.raw) == UrltestMode.balancer
      ? null
      : state.urltestNowOf(tag);
  String _delaySource(String tag) {
    final winner = winnerOf(tag);
    return winner != null && state.delayOf(winner) != null ? winner : tag;
  }

  int? delayOf(String tag) => state.delayOf(_delaySource(tag));

  bool delayIsApproximate(String tag) =>
      state.delayIsForeign(_delaySource(tag));

  bool matches(String tag, String query) {
    if (query.isEmpty) return true;
    return [
      name(tag),
      if (isAutomatic(tag)) automaticTitle(tag),
      if (winnerOf(tag) case final winner?) name(winner),
    ].any((label) => label.toLowerCase().contains(query));
  }

  bool testing(String tag) {
    final winner = winnerOf(tag);
    return state.pingBusy[tag] == '…' ||
        (winner != null && state.pingBusy[winner] == '…');
  }

  Widget row({
    BuildContext? context,
    required String tag,
    required BorderRadius radius,
    required VoidCallback? onTap,
    VoidCallback? onLongPress,
    VoidCallback? onDetails,
    bool pending = false,
    bool featured = false,
    bool showDetails = false,
    bool workspacePresentation = false,
    ThemeFeedbackAction? feedbackAction,
    bool feedbackManagedByOwner = false,
    ThemeFeedbackAction? feedbackLongPressAction,
  }) {
    final winner = winnerOf(tag);
    final design = context == null
        ? HomeDesign.standard
        : ClientDesign.of(context);
    final workspaceDesign =
        workspacePresentation && hasServerWorkspaceDesign(design)
        ? design
        : HomeDesign.standard;
    final flat =
        (!featured || workspaceDesign == HomeDesign.editorial) &&
        (design == HomeDesign.editorial || design == HomeDesign.obsidian);
    final gap = switch (design) {
      HomeDesign.editorial || HomeDesign.obsidian => 0.0,
      HomeDesign.compact => 2.0,
      HomeDesign.instrument => 6.0,
      HomeDesign.mosaic => 4.0,
      HomeDesign.prism => 8.0,
      _ => 3.0,
    };
    final shape = !workspaceDesign.isLegacy && context != null
        ? serverRecordRadius(context, workspaceDesign)
        : design.isLegacy || featured
        ? radius
        : BorderRadius.circular(switch (design) {
            HomeDesign.editorial || HomeDesign.obsidian => 0,
            HomeDesign.compact => 10,
            HomeDesign.instrument => 18,
            HomeDesign.mosaic => 16,
            HomeDesign.prism => 12,
            _ => 24,
          });
    Widget content = ExpressiveRouteRow(
      name: featured ? automaticTitle(tag) : name(tag),
      subtitle: winner != null
          ? name(winner)
          : featured && tag != '${state.selectedGroup}-auto'
          ? name(tag)
          : null,
      selected: state.activeInGroup == tag,
      automatic: isAutomatic(tag),
      latency: delayOf(tag),
      testing: testing(tag),
      showDetails: showDetails,
      pending: pending,
      onDetails: onDetails,
      approximate: delayIsApproximate(tag),
      borderRadius: shape,
      workspaceDesign: workspaceDesign,
      workspaceFeatured: featured,
      onTap: onTap,
      onLongPress: onLongPress,
      feedbackAction: feedbackAction,
      feedbackManagedByOwner: feedbackManagedByOwner,
      feedbackLongPressAction: feedbackLongPressAction,
    );
    if (flat && context != null) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      // Preserve the row's selected/pending state and contrast logic; the
      // unselected table uses the surrounding surface where ink is readable.
      final surfaceReadable = [colors.onSurface, colors.onSurfaceVariant].every(
        (ink) => ExpressiveMotion.contrastRatio(colors.surface, ink) >= 4.5,
      );
      if (surfaceReadable) {
        content = Theme(
          data: theme.copyWith(
            colorScheme: colors.copyWith(surfaceContainerLow: colors.surface),
          ),
          child: content,
        );
      }
      content = DecoratedBox(
        position: workspaceDesign.isLegacy
            ? DecorationPosition.background
            : DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.outlineVariant)),
        ),
        child: content,
      );
    }
    return Padding(
      key: ValueKey(tag),
      padding: EdgeInsets.only(bottom: gap),
      child: content,
    );
  }
}

/// Preserve positions during a batch (or when manual resort is disabled).
/// Membership remains live; removed nodes disappear and new ones append.
class _RouteOrder {
  List<String>? _last;
  String? _group;
  (NodeSortMode, int, bool, bool, String?)? _sortKey;
  bool _wasRunning = false;

  List<String>? update(HomeState state, bool running) {
    if (!state.tunnelUp || state.selectedGroup == null) {
      _last = null;
      _group = null;
      _sortKey = null;
      _wasRunning = false;
      return null;
    }
    final key = (
      state.sortMode,
      state.pingBatchGen,
      state.pinDirect,
      state.pinAuto,
      state.activeInGroup,
    );
    final existing = _last;
    if (_group == state.selectedGroup &&
        existing != null &&
        (running ||
            (!_wasRunning &&
                state.sortMode == NodeSortMode.latencyAsc &&
                !state.resortOnManualPing &&
                _sortKey == key))) {
      final known = existing.toSet();
      _last = [
        ...existing.where(state.nodeSet.contains),
        ...state.nodes.where((tag) => !known.contains(tag)),
      ];
    } else {
      _last = state.sortedNodes;
    }
    _group = state.selectedGroup;
    _sortKey = key;
    _wasRunning = running;
    return _last;
  }
}

/// Routes remain lazy even for large feeds.
class DashboardRouteSlivers extends StatefulWidget {
  const DashboardRouteSlivers({
    super.key,
    required this.listenable,
    required this.stateOf,
    required this.onSelect,
    required this.onDetails,
    required this.onManage,
    this.onLatency,
    this.isLatencyRunning,
    this.selectionFeedbackManagedByOwner = false,
  });

  final Listenable listenable;
  final HomeState Function() stateOf;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onDetails;
  final VoidCallback onManage;
  final VoidCallback? onLatency;
  final bool Function()? isLatencyRunning;
  final bool selectionFeedbackManagedByOwner;

  @override
  State<DashboardRouteSlivers> createState() => _DashboardRouteSliversState();
}

class _DashboardRouteSliversState extends State<DashboardRouteSlivers> {
  bool _search = false;
  String _query = '';
  final _order = _RouteOrder();
  String? _pendingTag;
  String? _pendingGroup;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TickerMode.valuesOf(context).enabled
          ? widget.listenable
          : _parkedRouteUpdates,
      builder: (context, _) {
        final state = widget.stateOf();
        final testing = widget.isLatencyRunning?.call() ?? false;
        final routes = DashboardRoutes(
          state,
          orderedTags: _order.update(state, testing),
        );
        if (!state.busy || _pendingGroup != state.selectedGroup) {
          _pendingTag = null;
          _pendingGroup = null;
        }
        if (routes.tags.isEmpty) {
          // The search field is removed with the list. Reopening it must
          // not retain an invisible old query.
          _search = false;
          _query = '';
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Semantics(
                liveRegion: true,
                child: Text(getLocalText.s('No nodes available')),
              ),
            ),
          );
        }
        final auto = routes.featuredAuto;
        final showAuto = auto != null && routes.matches(auto, _query);
        final regular = _query.isEmpty
            ? routes.regular
            : routes.regular
                  .where((tag) => routes.matches(tag, _query))
                  .toList(growable: false);
        final canTest =
            testing ||
            (!routes.state.showingNetworks &&
                !routes.state.busy &&
                routes.state.nodes.isNotEmpty);
        // A connected row keeps its role when busy; details remain separate.
        final offline =
            !state.tunnelUp &&
            !state.busy &&
            state.tunnel != TunnelStatus.connecting &&
            state.tunnel != TunnelStatus.stopping;
        VoidCallback? onTap(String tag) {
          if (offline) {
            return () {
              ThemeFeedbackScope.recordAccepted(
                context,
                ThemeFeedbackAction.nodeDetail,
                stock: ThemeFeedbackStockCues.materialTap,
                legacyMaterialTap: true,
              );
              widget.onDetails(tag);
            };
          }
          if (!routes.canSwitch) return null;
          return () {
            final latest = DashboardRoutes(widget.stateOf());
            if (!latest.canSwitch ||
                latest.state.selectedGroup != state.selectedGroup ||
                !latest.tags.contains(tag)) {
              return;
            }
            if (!widget.selectionFeedbackManagedByOwner) {
              ThemeFeedbackScope.recordAccepted(
                context,
                latest.isAutomatic(tag)
                    ? ThemeFeedbackAction.nodeAutoSelect
                    : ThemeFeedbackAction.nodeSelect,
                stock: ThemeFeedbackStockCues.materialTap,
                legacyMaterialTap: true,
              );
            }
            if (state.activeInGroup != tag) {
              setState(() {
                _pendingTag = tag;
                _pendingGroup = state.selectedGroup;
              });
            }
            widget.onSelect(tag);
          };
        }

        bool pending(String tag) =>
            state.busy && state.activeInGroup != tag && _pendingTag == tag;
        final regularIndices = {
          for (var i = 0; i < regular.length; i++) regular[i]: i,
        };
        final design = ClientDesign.of(context);
        final renewed = hasServerWorkspaceDesign(design);
        final inset = _routeListInset(design);
        final shortPult =
            design == HomeDesign.instrument &&
            MediaQuery.sizeOf(context).height < 420 &&
            MediaQuery.sizeOf(context).width >= 600 &&
            !_search;
        final separateSearch =
            renewed && routes.tags.length > 1 && !_search && !shortPult;
        void toggleSearch() => setState(() {
          if (_search) FocusManager.instance.primaryFocus?.unfocus();
          _search = !_search;
          _query = '';
        });
        final actions = <Widget>[
          if ((routes.tags.length > 1 || _search) && !separateSearch)
            ExpressiveIconButton(
              key: shortPult
                  ? const ValueKey('servers-node-search-trigger')
                  : null,
              feedbackAction: ThemeFeedbackAction.serversSearch,
              tonal: _search,
              tooltip: _search
                  ? getLocalText.s('Close search')
                  : getLocalText.s('Search'),
              icon: Icon(_search ? Icons.close : Icons.search),
              onPressed: toggleSearch,
            ),
          if (routes.state.tunnelUp && widget.onLatency != null)
            ExpressiveIconButton(
              feedbackAction: ThemeFeedbackAction.nodePingAll,
              tonal: testing,
              tooltip: testing
                  ? getLocalText.s('Cancel latency test')
                  : getLocalText.s('Test latency'),
              icon: Icon(
                testing ? Icons.stop_circle_outlined : Icons.speed_rounded,
              ),
              onPressed: canTest ? widget.onLatency : null,
            ),
          ExpressiveIconButton(
            feedbackAction: ThemeFeedbackAction.homeConnectionTools,
            tonal: false,
            tooltip: getLocalText.s('Connection tools'),
            icon: const Icon(Icons.tune),
            onPressed: widget.onManage,
          ),
        ];
        ServerWorkspaceMetrics metrics() => ServerWorkspaceMetrics(
          key: const ValueKey('servers-node-metrics'),
          firstLabel: getLocalText.s('Nodes'),
          firstCount: routes.tags.length,
          secondLabel: getLocalText.s('Auto groups'),
          secondCount: routes.tags.where(routes.isAutomatic).length,
        );
        return SliverPadding(
          padding: EdgeInsetsDirectional.fromSTEB(inset, 0, inset, 14),
          sliver: SliverMainAxisGroup(
            slivers: [
              if (design == HomeDesign.instrument && !_search)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: shortPult
                        ? Row(
                            children: [
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: metrics(),
                                ),
                              ),
                              const SizedBox(width: 4),
                              ...actions,
                            ],
                          )
                        : metrics(),
                  ),
                ),
              if (!shortPult)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: renewed
                        ? ServerWorkspaceHeading(
                            design: design,
                            title: getLocalText.s('Nodes'),
                            count: regular.length + (showAuto ? 1 : 0),
                            actions: actions,
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    getLocalText.s('Nodes'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                              ...actions,
                            ],
                          ),
                  ),
                ),
              if (!routes.state.tunnelUp || state.selectedGroup != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      state.tunnelUp && state.selectedGroup != null
                          ? routes.name(state.selectedGroup!)
                          : getLocalText.s('Connect to change servers'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              if (separateSearch)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ServerWorkspaceSearchTrigger(
                      key: const ValueKey('servers-node-search-trigger'),
                      design: design,
                      onPressed: toggleSearch,
                    ),
                  ),
                ),
              if (_search)
                SliverToBoxAdapter(
                  key: const ValueKey('servers-node-search-field'),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _RouteSearchField(
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                ),
              if (!showAuto && regular.isEmpty)
                const SliverToBoxAdapter(child: _NoRouteMatches()),
              if (showAuto)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: routes.row(
                      context: context,
                      tag: auto,
                      workspacePresentation: true,
                      featured: true,
                      radius: BorderRadius.circular(24),
                      onTap: onTap(auto),
                      feedbackManagedByOwner: true,
                      feedbackLongPressAction: ThemeFeedbackAction.nodeDetail,
                      showDetails: offline,
                      pending: pending(auto),
                      onDetails: offline ? null : () => widget.onDetails(auto),
                      onLongPress: () => widget.onDetails(auto),
                    ),
                  ),
                ),
              SliverList.builder(
                itemCount: regular.length,
                findChildIndexCallback: (key) =>
                    key is ValueKey<String> ? regularIndices[key.value] : null,
                itemBuilder: (context, i) {
                  final tag = regular[i];
                  return routes.row(
                    context: context,
                    tag: tag,
                    workspacePresentation: true,
                    radius: expressiveIslandRadius(i, regular.length),
                    onTap: onTap(tag),
                    feedbackManagedByOwner: true,
                    feedbackLongPressAction: ThemeFeedbackAction.nodeDetail,
                    showDetails: offline,
                    pending: pending(tag),
                    onDetails: offline ? null : () => widget.onDetails(tag),
                    onLongPress: () => widget.onDetails(tag),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class DashboardRoutePicker extends StatefulWidget {
  const DashboardRoutePicker({
    super.key,
    required this.listenable,
    required this.stateOf,
    this.onLatency,
    this.isLatencyRunning,
    this.onPickFeedback,
  });

  final Listenable listenable;
  final HomeState Function() stateOf;
  final VoidCallback? onLatency;
  final bool Function()? isLatencyRunning;
  final ValueChanged<ThemeFeedbackBinding>? onPickFeedback;

  @override
  State<DashboardRoutePicker> createState() => _DashboardRoutePickerState();
}

class _DashboardRoutePickerState extends State<DashboardRoutePicker> {
  late final _groupAtOpen = widget.stateOf().selectedGroup;
  bool _search = false;
  String _query = '';
  final _order = _RouteOrder();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.listenable,
      builder: (context, _) {
        final state = widget.stateOf();
        final testing = widget.isLatencyRunning?.call() ?? false;
        final routes = DashboardRoutes(
          state,
          orderedTags: _order.update(state, testing),
        );
        final canTest =
            testing ||
            (!state.showingNetworks && !state.busy && state.nodes.isNotEmpty);
        final auto = routes.featuredAuto;
        final showAuto = auto != null && routes.matches(auto, _query);
        final others = routes.regular
            .where((tag) => routes.matches(tag, _query))
            .toList(growable: false);
        final directionChanged = state.selectedGroup != _groupAtOpen;
        VoidCallback? onPick(String tag) =>
            routes.canSwitch && !directionChanged
            ? () {
                final latest = DashboardRoutes(widget.stateOf());
                if (!latest.canSwitch ||
                    latest.state.selectedGroup != _groupAtOpen ||
                    !latest.tags.contains(tag)) {
                  return;
                }
                final binding = ThemeFeedbackScope.recordAccepted(
                  context,
                  ThemeFeedbackAction.homeSelectRoute,
                  stock: widget.onPickFeedback == null
                      ? ThemeFeedbackStockCues.materialTap
                      : ThemeFeedbackStockCues.selectionWithClick,
                  legacyMaterialTap: true,
                );
                widget.onPickFeedback?.call(binding);
                Navigator.pop(context, tag);
              }
            : null;
        final otherIndices = {
          for (var i = 0; i < others.length; i++) others[i]: i,
        };
        // The shared modal owns IME and SafeArea constraints. Short results
        // shrink-wrap; long results scroll within the available space.
        return CustomScrollView(
          shrinkWrap: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(
              child: ExpressiveTopBar(
                title: Text(getLocalText.s('Choose a server')),
                automaticallyImplyLeading: false,
                actions: [
                  ExpressiveIconButton(
                    feedbackAction: ThemeFeedbackAction.homeGeneric,
                    tooltip: _search
                        ? getLocalText.s('Close search')
                        : getLocalText.s('Search'),
                    icon: Icon(_search ? Icons.close : Icons.search),
                    onPressed: () => setState(() {
                      if (_search) {
                        FocusManager.instance.primaryFocus?.unfocus();
                      }
                      _search = !_search;
                      _query = '';
                    }),
                  ),
                  if (state.tunnelUp && widget.onLatency != null)
                    ExpressiveIconButton(
                      feedbackAction: ThemeFeedbackAction.homePingTest,
                      tonal: testing,
                      tooltip: testing
                          ? getLocalText.s('Cancel latency test')
                          : getLocalText.s('Test latency'),
                      icon: Icon(
                        testing
                            ? Icons.stop_circle_outlined
                            : Icons.speed_rounded,
                      ),
                      onPressed: canTest && !directionChanged
                          ? widget.onLatency
                          : null,
                    ),
                ],
              ),
            ),
            if (directionChanged)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                sliver: SliverToBoxAdapter(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      getLocalText.s(
                        'Direction changed. Close and reopen the picker.',
                      ),
                    ),
                  ),
                ),
              ),
            if (_search)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _RouteSearchField(
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
              ),
            if (!showAuto && others.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: _NoRouteMatches(),
                ),
              ),
            if (showAuto)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 9),
                sliver: SliverToBoxAdapter(
                  child: routes.row(
                    context: context,
                    tag: auto,
                    featured: true,
                    radius: BorderRadius.circular(24),
                    onTap: onPick(auto),
                    feedbackManagedByOwner: true,
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              sliver: SliverList.builder(
                itemCount: others.length,
                findChildIndexCallback: (key) =>
                    key is ValueKey<String> ? otherIndices[key.value] : null,
                itemBuilder: (context, i) {
                  final tag = others[i];
                  return routes.row(
                    context: context,
                    tag: tag,
                    radius: expressiveIslandRadius(i, others.length),
                    onTap: onPick(tag),
                    feedbackManagedByOwner: true,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RouteSearchField extends StatefulWidget {
  const _RouteSearchField({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  State<_RouteSearchField> createState() => _RouteSearchFieldState();
}

class _RouteSearchFieldState extends State<_RouteSearchField> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    autofocus: true,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: getLocalText.s('Search'),
      prefixIcon: const Icon(Icons.search),
      suffixIcon: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _text,
        builder: (context, value, _) => value.text.isEmpty
            ? const SizedBox.shrink()
            : IconButton(
                tooltip: getLocalText.s('Clear'),
                icon: const Icon(Icons.close),
                onPressed: () {
                  _text.clear();
                  widget.onChanged('');
                },
              ),
      ),
      filled: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide.none,
      ),
    ),
    onChanged: (value) => widget.onChanged(value.trim().toLowerCase()),
  );
}

class _NoRouteMatches extends StatelessWidget {
  const _NoRouteMatches();

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      child: Text(
        getLocalText.s('No matches'),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}
