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
  int? delayOf(String tag) {
    final winner = winnerOf(tag);
    return (winner == null ? null : state.delayOf(winner)) ??
        state.delayOf(tag);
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
        approximate: state.delayIsForeign(winner ?? tag),
        borderRadius: radius,
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    );
  }
}

/// Nodes are slivers below subscription cards: even a large feed does not
/// build every row when entering Servers.
class DashboardRouteSlivers extends StatelessWidget {
  const DashboardRouteSlivers({
    super.key,
    required this.listenable,
    required this.stateOf,
    required this.onSelect,
    required this.onDetails,
    required this.onManage,
  });

  final Listenable listenable;
  final HomeState Function() stateOf;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onDetails;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final routes = DashboardRoutes(stateOf());
        if (routes.tags.isEmpty) return const SliverToBoxAdapter();
        final auto = routes.featuredAuto;
        VoidCallback? onTap(String tag) =>
            routes.canSwitch ? () => onSelect(tag) : () => onDetails(tag);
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
                        child: Text(
                          getLocalText.s('Nodes'),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      ExpressiveIconButton(
                        tooltip: getLocalText.s('Connection tools'),
                        icon: const Icon(Icons.tune),
                        onPressed: onManage,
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
              if (auto != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: routes.row(
                      tag: auto,
                      featured: true,
                      radius: BorderRadius.circular(24),
                      onTap: onTap(auto),
                      showDetails: !routes.canSwitch,
                      onLongPress: () => onDetails(auto),
                    ),
                  ),
                ),
              SliverList.builder(
                itemCount: routes.regular.length,
                itemBuilder: (context, i) {
                  final tag = routes.regular[i];
                  return routes.row(
                    tag: tag,
                    radius: expressiveIslandRadius(i, routes.regular.length),
                    onTap: onTap(tag),
                    showDetails: !routes.canSwitch,
                    onLongPress: () => onDetails(tag),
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
        bool matches(String tag) =>
            _query.isEmpty ||
            routes.name(tag).toLowerCase().contains(_query) ||
            (routes.winnerOf(tag)?.toLowerCase().contains(_query) ?? false);
        final showAuto =
            auto != null &&
            (matches(auto) ||
                routes.automaticTitle(auto).toLowerCase().contains(_query));
        final others = routes.regular.where(matches).toList(growable: false);
        VoidCallback? onPick(String tag) =>
            routes.canSwitch ? () => Navigator.pop(context, tag) : null;
        return SizedBox(
          height: MediaQuery.sizeOf(context).height * .75,
          child: CustomScrollView(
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
                    child: TextField(
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: getLocalText.s('Search'),
                        prefixIcon: const Icon(Icons.search),
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (value) => setState(() {
                        _query = value.trim().toLowerCase();
                      }),
                    ),
                  ),
                ),
              if (!showAuto && others.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(getLocalText.s('No matches')),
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
