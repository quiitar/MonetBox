import 'package:flutter/material.dart';

import '../../../models/direction.dart' show UrltestMode;
import '../../../models/home_state.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import 'expressive_dashboard.dart';

/// The quick picker uses the exact current selector's members, not every
/// subscription concatenated together. It must not manufacture a URLTest
/// group, guess a winner, or select a tag outside the running configuration.
class DashboardRoutes {
  DashboardRoutes(this.state);

  final HomeState state;

  bool isAutomatic(String tag) =>
      (state.groupOf(tag)?.type.toLowerCase().contains('urltest') ??
      (state.activeModel[tag]?.type == 'urltest'));

  bool get canSwitch =>
      state.tunnelUp && !state.busy && state.selectedGroup != null;

  late final List<String> tags = () {
    if (state.tunnelUp && state.selectedGroup != null) {
      final directionAuto = '${state.selectedGroup}-auto';
      return [
        for (final tag in state.sortedNodes)
          if (tag == directionAuto ||
              isAutomatic(tag) ||
              !state.isSystemControlTag(tag))
            tag,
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
    required String tag,
    required BorderRadius radius,
    required VoidCallback? onTap,
    VoidCallback? onLongPress,
    bool featured = false,
    bool showDetails = false,
  }) {
    final winner = winnerOf(tag);
    return Padding(
      key: ValueKey(tag),
      padding: const EdgeInsets.only(bottom: 3),
      child: ExpressiveRouteRow(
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
        approximate: delayIsApproximate(tag),
        borderRadius: radius,
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    );
  }
}

/// Nodes are slivers below subscription cards: even a large feed does not
/// build every row when entering Servers.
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
  });

  final Listenable listenable;
  final HomeState Function() stateOf;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onDetails;
  final VoidCallback onManage;
  final VoidCallback? onLatency;
  final bool Function()? isLatencyRunning;

  @override
  State<DashboardRouteSlivers> createState() => _DashboardRouteSliversState();
}

class _DashboardRouteSliversState extends State<DashboardRouteSlivers> {
  bool _search = false;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.listenable,
      builder: (context, _) {
        final routes = DashboardRoutes(widget.stateOf());
        if (routes.tags.isEmpty) return const SliverToBoxAdapter();
        final auto = routes.featuredAuto;
        final showAuto = auto != null && routes.matches(auto, _query);
        final regular = _query.isEmpty
            ? routes.regular
            : routes.regular
                  .where((tag) => routes.matches(tag, _query))
                  .toList(growable: false);
        final testing = widget.isLatencyRunning?.call() ?? false;
        final canTest =
            testing ||
            (!routes.state.showingNetworks &&
                !routes.state.busy &&
                routes.state.nodes.isNotEmpty);
        VoidCallback onTap(String tag) => routes.canSwitch
            ? () => widget.onSelect(tag)
            : () => widget.onDetails(tag);
        return SliverPadding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 14),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            getLocalText.s('Nodes'),
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      if (routes.tags.length > 1 || _search)
                        ExpressiveIconButton(
                          tonal: _search,
                          tooltip: _search
                              ? getLocalText.s('Close search')
                              : getLocalText.s('Search'),
                          icon: Icon(_search ? Icons.close : Icons.search),
                          onPressed: () => setState(() {
                            _search = !_search;
                            _query = '';
                          }),
                        ),
                      if (routes.state.tunnelUp && widget.onLatency != null)
                        ExpressiveIconButton(
                          tonal: testing,
                          tooltip: testing
                              ? getLocalText.s('Cancel latency test')
                              : getLocalText.s('Test latency'),
                          icon: Icon(
                            testing
                                ? Icons.stop_circle_outlined
                                : Icons.speed_rounded,
                          ),
                          onPressed: canTest ? widget.onLatency : null,
                        ),
                      ExpressiveIconButton(
                        tonal: false,
                        tooltip: getLocalText.s('Connection tools'),
                        icon: const Icon(Icons.tune),
                        onPressed: widget.onManage,
                      ),
                    ],
                  ),
                ),
              ),
              if (!routes.state.tunnelUp)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      getLocalText.s('Connect to change servers'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              if (_search)
                SliverToBoxAdapter(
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
                      tag: auto,
                      featured: true,
                      radius: BorderRadius.circular(24),
                      onTap: onTap(auto),
                      showDetails: !routes.canSwitch,
                      onLongPress: () => widget.onDetails(auto),
                    ),
                  ),
                ),
              SliverList.builder(
                itemCount: regular.length,
                itemBuilder: (context, i) {
                  final tag = regular[i];
                  return routes.row(
                    tag: tag,
                    radius: expressiveIslandRadius(i, regular.length),
                    onTap: onTap(tag),
                    showDetails: !routes.canSwitch,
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
  });

  final Listenable listenable;
  final HomeState Function() stateOf;

  @override
  State<DashboardRoutePicker> createState() => _DashboardRoutePickerState();
}

class _DashboardRoutePickerState extends State<DashboardRoutePicker> {
  bool _search = false;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.listenable,
      builder: (context, _) {
        final routes = DashboardRoutes(widget.stateOf());
        final auto = routes.featuredAuto;
        final showAuto = auto != null && routes.matches(auto, _query);
        final others = routes.regular
            .where((tag) => routes.matches(tag, _query))
            .toList(growable: false);
        VoidCallback? onPick(String tag) =>
            routes.canSwitch ? () => Navigator.pop(context, tag) : null;
        return SizedBox(
          height: MediaQuery.sizeOf(context).height * .75,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: ExpressiveTopBar(
                  title: Text(getLocalText.s('Select server')),
                  automaticallyImplyLeading: false,
                  actions: [
                    ExpressiveIconButton(
                      tooltip: _search
                          ? getLocalText.s('Close search')
                          : getLocalText.s('Search'),
                      icon: Icon(_search ? Icons.close : Icons.search),
                      onPressed: () => setState(() {
                        _search = !_search;
                        _query = '';
                      }),
                    ),
                  ],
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
                      tag: auto,
                      featured: true,
                      radius: BorderRadius.circular(24),
                      onTap: onPick(auto),
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                sliver: SliverList.builder(
                  itemCount: others.length,
                  itemBuilder: (context, i) {
                    final tag = others[i];
                    return routes.row(
                      tag: tag,
                      radius: expressiveIslandRadius(i, others.length),
                      onTap: onPick(tag),
                    );
                  },
                ),
              ),
            ],
          ),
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
