part of 'routes_workspace_screen.dart';

// The workspace presents settings destinations and the configured mode, not
// live traffic, an active tunnel or a computed rule count. Keep the existing
// callbacks and model ownership in RoutesWorkspaceScreen.
class _RouteDestination {
  const _RouteDestination(
    this.target,
    this.title,
    this.subtitle,
    this.icon, {
    this.feedback = ThemeFeedbackAction.settingsRouting,
  });

  final RoutesWorkspaceTarget target;
  final String title;
  final String subtitle;
  final IconData icon;
  final ThemeFeedbackAction feedback;
}

class _RoutesWorkspaceDesign extends StatelessWidget {
  const _RoutesWorkspaceDesign({
    required this.design,
    required this.modeLabel,
    required this.onOpen,
    required this.feedbackManagedByOwner,
  });

  final HomeDesign design;
  final String modeLabel;
  final ValueChanged<RoutesWorkspaceTarget> onOpen;
  final bool feedbackManagedByOwner;

  static const _mode = _RouteDestination(
    RoutesWorkspaceTarget.mode,
    'Routing mode',
    '',
    Icons.alt_route_outlined,
  );
  static const _apps = _RouteDestination(
    RoutesWorkspaceTarget.apps,
    'Split tunneling',
    'Choose which apps use the VPN',
    Icons.call_split_rounded,
    feedback: ThemeFeedbackAction.settingsConnection,
  );
  static const _links = [
    _RouteDestination(
      RoutesWorkspaceTarget.directions,
      'Directions',
      'Choose where traffic goes',
      Icons.route_outlined,
    ),
    _RouteDestination(
      RoutesWorkspaceTarget.rules,
      'Rules',
      'Manage routing rules',
      Icons.rule_rounded,
    ),
    _RouteDestination(
      RoutesWorkspaceTarget.presets,
      'Presets',
      'Use ready-made rules',
      Icons.tune_rounded,
    ),
    _RouteDestination(
      RoutesWorkspaceTarget.dns,
      'DNS',
      'Configure name resolution',
      Icons.dns_outlined,
    ),
  ];

  bool _compact(BuildContext context, double width) =>
      width < 328 && MediaQuery.textScalerOf(context).scale(16) > 22;

  Widget _heading(BuildContext context, String key) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Text(
        getLocalText.s(key),
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    _RouteDestination destination, {
    required bool compact,
    Color color = Colors.transparent,
    Color? ink,
    Color? secondaryInk,
    Color? outline,
    BorderRadiusGeometry radius = BorderRadius.zero,
    bool prominent = false,
    bool grid = false,
    int? index,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final foreground = ink ?? cs.onSurface;
    final supporting = secondaryInk ?? ink ?? cs.onSurfaceVariant;
    final title = getLocalText.s(destination.title);
    final detail = prominent ? modeLabel : getLocalText.s(destination.subtitle);
    final label = Text(
      title,
      style:
          (prominent ? theme.textTheme.labelLarge : theme.textTheme.bodyLarge)
              ?.copyWith(
                color: prominent ? supporting : foreground,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
    );
    final value = Text(
      detail,
      style: prominent
          ? theme.textTheme.headlineSmall?.copyWith(
              fontSize: compact
                  ? 24
                  : design == HomeDesign.editorial
                  ? 30
                  : 26,
              color: foreground,
              height: 1.1,
              fontWeight: FontWeight.w700,
            )
          : theme.textTheme.bodySmall?.copyWith(
              fontSize: 14,
              color: supporting,
              height: 1.32,
            ),
    );
    final icon = ExcludeSemantics(
      child: Icon(
        destination.icon,
        size: prominent ? 27 : 23,
        color: supporting,
      ),
    );
    final chevron = ExcludeSemantics(
      child: Icon(Icons.chevron_right_rounded, size: 20, color: supporting),
    );
    final copy = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        label,
        SizedBox(height: prominent ? 8 : 4),
        value,
      ],
    );
    final indexLabel = index == null || compact
        ? null
        : ExcludeSemantics(
            child: Text(
              index.toString().padLeft(2, '0'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: supporting,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
    final stacked = grid || (compact && !prominent);
    final content = stacked
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [icon, const Spacer(), chevron]),
              SizedBox(height: grid ? 12 : 8),
              copy,
            ],
          )
        : Row(
            children: [
              if (indexLabel != null) ...[indexLabel, const SizedBox(width: 8)],
              if (!compact) ...[icon, const SizedBox(width: 12)],
              Expanded(child: copy),
              const SizedBox(width: 8),
              chevron,
            ],
          );
    return ExpressivePressable(
      key: ValueKey('routes-${destination.target.name}'),
      customBorder: RoundedRectangleBorder(
        borderRadius: radius,
        side: outline == null ? BorderSide.none : BorderSide(color: outline),
      ),
      color: color,
      feedbackAction: destination.feedback,
      feedbackManagedByOwner: feedbackManagedByOwner,
      padding: EdgeInsets.symmetric(
        horizontal: design == HomeDesign.editorial ? 8 : 12,
        vertical: prominent ? 16 : 12,
      ),
      onTap: () => onOpen(destination.target),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: grid
              ? 100
              : prominent
              ? 88
              : 48,
        ),
        child: Align(
          alignment: stacked
              ? AlignmentDirectional.topStart
              : AlignmentDirectional.centerStart,
          child: content,
        ),
      ),
    );
  }

  // A neutral rail connects two real configuration destinations in the
  // instrument layout. It deliberately has no arrow, state, or gesture.
  Widget _mapConnector(Color color) => SizedBox(
    width: 22,
    child: Center(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: SizedBox(
            key: const ValueKey('routes-instrument-map-connector'),
            width: 22,
            height: 12,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 22,
                  height: 1.5,
                  child: ColoredBox(color: color),
                ),
                for (final side in [
                  Alignment.centerLeft,
                  Alignment.centerRight,
                ])
                  Align(
                    alignment: side,
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _pair(
    Widget first,
    Widget second, {
    required bool grid,
    Color? mapConnector,
  }) => grid
      ? IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: first),
              if (mapConnector != null)
                _mapConnector(mapConnector)
              else
                const SizedBox(width: 8),
              Expanded(child: second),
            ],
          ),
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 8), second],
        );

  Widget _sections(Widget connection, Widget routing, {required bool wide}) =>
      wide
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: connection),
            const SizedBox(width: 20),
            Expanded(child: routing),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [connection, const SizedBox(height: 24), routing],
        );

  Widget _atlas(
    BuildContext context, {
    required bool compact,
    required bool wide,
  }) {
    final cs = Theme.of(context).colorScheme;
    Widget rule() => Divider(height: 1, color: cs.outlineVariant);
    final connection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Connection'),
        const SizedBox(height: 8),
        rule(),
        _tile(
          context,
          _mode,
          compact: compact,
          prominent: true,
          ink: cs.onSurface,
          secondaryInk: cs.onSurfaceVariant,
        ),
        rule(),
        _tile(context, _apps, compact: compact),
        rule(),
      ],
    );
    final routing = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Routing and DNS'),
        const SizedBox(height: 8),
        Column(
          key: const ValueKey('routes-atlas-index'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, link) in _links.indexed) ...[
              rule(),
              _tile(context, link, compact: compact, index: i + 1),
            ],
            rule(),
          ],
        ),
      ],
    );
    return _sections(connection, routing, wide: wide);
  }

  Widget _instrument(
    BuildContext context, {
    required bool compact,
    required bool grid,
    required bool wide,
  }) {
    final cs = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(14);
    Widget panel(Widget child, {Key? key}) => DecoratedBox(
      key: key,
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border.all(color: cs.outlineVariant),
        borderRadius: radius,
      ),
      child: Padding(padding: const EdgeInsets.all(8), child: child),
    );
    Widget destination(_RouteDestination item, {bool asGrid = false}) => _tile(
      context,
      item,
      compact: compact,
      color: cs.surfaceContainer,
      outline: cs.outlineVariant,
      radius: BorderRadius.circular(10),
      grid: asGrid,
    );
    final connection = panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: _heading(context, 'Connection'),
          ),
          _tile(
            context,
            _mode,
            compact: compact,
            prominent: true,
            radius: BorderRadius.circular(10),
            ink: cs.primary,
            secondaryInk: cs.onSurfaceVariant,
          ),
          Divider(height: 1, color: cs.outlineVariant),
          _tile(
            context,
            _apps,
            compact: compact,
            radius: BorderRadius.circular(10),
          ),
        ],
      ),
    );
    final routing = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Routing and DNS'),
        const SizedBox(height: 8),
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _pair(
                destination(_links[0], asGrid: grid),
                destination(_links[1], asGrid: grid),
                grid: grid,
                mapConnector: cs.outline,
              ),
              const SizedBox(height: 12),
              _tile(
                context,
                _links[2],
                compact: compact,
                radius: BorderRadius.circular(10),
              ),
              Divider(height: 1, color: cs.outlineVariant),
              _tile(
                context,
                _links[3],
                compact: compact,
                radius: BorderRadius.circular(10),
              ),
            ],
          ),
          key: const ValueKey('routes-instrument-config-panel'),
        ),
      ],
    );
    return _sections(connection, routing, wide: wide);
  }

  Widget _forma(
    BuildContext context, {
    required bool compact,
    required bool grid,
    required bool wide,
  }) {
    final cs = Theme.of(context).colorScheme;
    const heroRadius = BorderRadiusDirectional.only(
      topStart: Radius.circular(30),
      topEnd: Radius.circular(30),
      bottomStart: Radius.circular(10),
      bottomEnd: Radius.circular(30),
    );
    const moduleStart = BorderRadiusDirectional.only(
      topStart: Radius.circular(22),
      topEnd: Radius.circular(9),
      bottomStart: Radius.circular(22),
      bottomEnd: Radius.circular(22),
    );
    const moduleEnd = BorderRadiusDirectional.only(
      topStart: Radius.circular(9),
      topEnd: Radius.circular(22),
      bottomStart: Radius.circular(22),
      bottomEnd: Radius.circular(22),
    );
    Widget module(int index) {
      final accent = index.isEven;
      return _tile(
        context,
        _links[index],
        compact: compact,
        grid: grid,
        radius: accent ? moduleStart : moduleEnd,
        color: accent ? cs.secondaryContainer : cs.tertiaryContainer,
        ink: accent ? cs.onSecondaryContainer : cs.onTertiaryContainer,
      );
    }

    final connection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Connection'),
        const SizedBox(height: 8),
        _tile(
          context,
          _mode,
          compact: compact,
          prominent: true,
          color: cs.primaryContainer,
          ink: cs.onPrimaryContainer,
          radius: heroRadius,
        ),
        const SizedBox(height: 8),
        _tile(
          context,
          _apps,
          compact: compact,
          color: cs.surfaceContainerHigh,
          radius: BorderRadius.circular(24),
        ),
      ],
    );
    final routing = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Routing and DNS'),
        const SizedBox(height: 8),
        Column(
          key: const ValueKey('routes-forma-modules'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _pair(module(0), module(1), grid: grid),
            const SizedBox(height: 8),
            _pair(module(2), module(3), grid: grid),
          ],
        ),
      ],
    );
    return _sections(connection, routing, wide: wide);
  }

  @override
  Widget build(BuildContext context) => Padding(
    key: ValueKey('routes-summary-${design.name}'),
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final wide = width >= 700;
        final sectionWidth = wide ? (width - 20) / 2 : width;
        final compact = _compact(
          context,
          design == HomeDesign.instrument ? sectionWidth - 16 : sectionWidth,
        );
        final grid =
            sectionWidth >= 360 &&
            MediaQuery.textScalerOf(context).scale(16) <= 21;
        return switch (design) {
          HomeDesign.editorial => _atlas(context, compact: compact, wide: wide),
          HomeDesign.instrument => _instrument(
            context,
            compact: compact,
            grid: grid,
            wide: wide,
          ),
          HomeDesign.mosaic => _forma(
            context,
            compact: compact,
            grid: grid,
            wide: wide,
          ),
          _ => throw StateError('Legacy workspace uses its existing layout'),
        };
      },
    ),
  );
}
