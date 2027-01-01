part of 'settings_hub_screen.dart';

// Layout only: these surfaces consume the original settings descriptors.
// Search and the classic/Signal navigation still render their original rows.
List<Widget> _settingsLanding(
  BuildContext context, {
  required _SettingsSection daily,
  required _SettingsSection general,
  required _SettingsSection support,
  required SettingsReleaseFooter updates,
}) {
  final design = ClientDesign.of(context);
  return switch (design) {
    HomeDesign.editorial => [
      _SettingsIndex(section: daily),
      _SettingsIndex(section: general, leading: updates),
      _SettingsIndex(section: support),
    ],
    HomeDesign.instrument => [
      _SettingsReleasePlate(design: design, updates: updates),
      for (final section in [daily, general, support])
        _SettingsModuleSection(design: design, section: section),
    ],
    HomeDesign.mosaic => [
      // Always use the actual Appearance destination as the lead module.
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: _SettingsDesignLink(
          key: daily.links.first.key,
          link: daily.links.first,
          design: design,
          feature: true,
        ),
      ),
      _SettingsModuleGrid(design: design, links: daily.links.skip(1).toList()),
      _SettingsModuleSection(design: design, section: general),
      _SettingsReleasePlate(design: design, updates: updates),
      _SettingsModuleSection(design: design, section: support),
    ],
    _ => [
      // The old connection rows remain indexed by search, not duplicated in
      // the daily landing. This is the original Default and Signal tree.
      ...daily.widgets,
      BlockTitle(general.title),
      Block(rowTint: _settingsRowTint, children: [updates, ...general.links]),
      ...support.widgets,
    ],
  };
}

List<Widget> _settingsDesignSection(
  BuildContext context,
  _SettingsSection section,
) => switch (ClientDesign.of(context)) {
  HomeDesign.editorial => [_SettingsIndex(section: section)],
  HomeDesign.instrument || HomeDesign.mosaic => [
    _SettingsModuleSection(design: ClientDesign.of(context), section: section),
  ],
  _ => section.widgets,
};

class _SettingsSectionLabel extends StatelessWidget {
  const _SettingsSectionLabel(this.title, {required this.editorial});
  final String title;
  final bool editorial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, editorial ? 22 : 14, 16, 8),
      child: Semantics(
        header: true,
        child: Text(
          editorial ? title.toUpperCase() : title,
          semanticsLabel: title,
          style:
              (editorial
                      ? theme.textTheme.labelLarge
                      : theme.textTheme.titleSmall)
                  ?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: editorial ? .7 : 0,
                  ),
        ),
      ),
    );
  }
}

class _SettingsIndex extends StatelessWidget {
  const _SettingsIndex({required this.section, this.leading});
  final _SettingsSection section;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rows = <Widget>[
      ?leading,
      for (final link in section.links)
        _SettingsDesignLink(
          key: link.key,
          link: link,
          design: HomeDesign.editorial,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsSectionLabel(section.title, editorial: true),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final row in rows) ...[
                row,
                Divider(height: 1, thickness: 1, color: cs.outlineVariant),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsReleasePlate extends StatelessWidget {
  const _SettingsReleasePlate({required this.design, required this.updates});
  final HomeDesign design;
  final SettingsReleaseFooter updates;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final panel = design == HomeDesign.instrument;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      child: Material(
        color: cs.surfaceContainerHigh,
        animationDuration: Duration.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(panel ? 12 : 22),
          side: panel ? BorderSide(color: cs.outlineVariant) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: const EdgeInsets.all(4), child: updates),
      ),
    );
  }
}

class _SettingsModuleSection extends StatelessWidget {
  const _SettingsModuleSection({required this.design, required this.section});
  final HomeDesign design;
  final _SettingsSection section;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SettingsSectionLabel(section.title, editorial: false),
      _SettingsModuleGrid(design: design, links: section.links),
    ],
  );
}

({double height, bool fits}) _settingsLabelMeasurement(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  int? maxLines,
}) {
  if (text.isEmpty) return (height: 0, fits: true);
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
    maxLines: maxLines,
  )..layout(maxWidth: width.clamp(1.0, double.infinity));
  final value = (
    height: painter.height.ceilToDouble(),
    fits:
        !painter.didExceedMaxLines &&
        painter.minIntrinsicWidth.ceilToDouble() <= width,
  );
  painter.dispose();
  return value;
}

TextStyle _settingsModuleTitle(ThemeData theme, {bool feature = false}) =>
    (feature ? theme.textTheme.headlineSmall : theme.textTheme.titleMedium)
        ?.copyWith(fontWeight: FontWeight.w700, height: 1.18) ??
    const TextStyle(fontWeight: FontWeight.w700, height: 1.18);

TextStyle _settingsModuleDetail(ThemeData theme) =>
    theme.textTheme.bodySmall?.copyWith(height: 1.3) ??
    const TextStyle(fontSize: 12, height: 1.3);

class _SettingsModuleGrid extends StatelessWidget {
  const _SettingsModuleGrid({required this.design, required this.links});
  final HomeDesign design;
  final List<_SettingsLink> links;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: LayoutBuilder(
      builder: (context, bounds) {
        final theme = Theme.of(context);
        const gap = 8.0;
        final tileWidth = (bounds.maxWidth - gap) / 2;
        final paired =
            bounds.maxWidth >= 326 &&
            MediaQuery.textScalerOf(context).scale(16) <= 21;
        // Measure the actual unshortened title and secondary label for the
        // current locale/font. If either column cannot fit, use real rows.
        double? tileHeight(_SettingsLink link) {
          if (!paired) return null;
          final available = tileWidth - 28;
          final title = _settingsLabelMeasurement(
            context,
            link.title,
            _settingsModuleTitle(theme),
            available,
            maxLines: 3,
          );
          final detail = _settingsLabelMeasurement(
            context,
            link.subtitle ?? '',
            _settingsModuleDetail(theme),
            available,
            maxLines: 4,
          );
          if (!title.fits || !detail.fits) return null;
          return (28 +
                  26 +
                  12 +
                  title.height +
                  (detail.height > 0 ? 6 + detail.height : 0))
              .clamp(124.0, double.infinity);
        }

        Widget cell(int index, {double? height}) => _SettingsDesignLink(
          key: links[index].key,
          link: links[index],
          design: design,
          tile: height != null,
          minimumHeight: height ?? 60,
          alternate: index.isOdd,
        );
        final rows = <Widget>[];
        for (var index = 0; index < links.length;) {
          final first = tileHeight(links[index]);
          final second = index + 1 < links.length
              ? tileHeight(links[index + 1])
              : null;
          if (rows.isNotEmpty) rows.add(const SizedBox(height: gap));
          if (first != null && second != null) {
            final height = first > second ? first : second;
            rows.add(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cell(index, height: height)),
                  const SizedBox(width: gap),
                  Expanded(child: cell(index + 1, height: height)),
                ],
              ),
            );
            index += 2;
          } else {
            rows.add(cell(index++));
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    ),
  );
}

class _SettingsDesignLink extends StatelessWidget {
  const _SettingsDesignLink({
    super.key,
    required this.link,
    required this.design,
    this.tile = false,
    this.feature = false,
    this.minimumHeight = 60,
    this.alternate = false,
  });
  final _SettingsLink link;
  final HomeDesign design;
  final bool tile;
  final bool feature;
  final double minimumHeight;
  final bool alternate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final atlas = design == HomeDesign.editorial;
    final panel = design == HomeDesign.instrument;
    final (background, ink, muted) = atlas
        ? (Colors.transparent, cs.onSurface, cs.onSurfaceVariant)
        : panel
        ? (cs.surfaceContainerLow, cs.onSurface, cs.onSurfaceVariant)
        : feature
        ? (cs.primaryContainer, cs.onPrimaryContainer, cs.onPrimaryContainer)
        : alternate
        ? (cs.tertiaryContainer, cs.onTertiaryContainer, cs.onTertiaryContainer)
        : (
            cs.secondaryContainer,
            cs.onSecondaryContainer,
            cs.onSecondaryContainer,
          );
    final shape = RoundedRectangleBorder(
      borderRadius: atlas
          ? BorderRadius.zero
          : panel
          ? BorderRadius.circular(14)
          : feature
          ? const BorderRadiusDirectional.only(
              topStart: Radius.circular(30),
              topEnd: Radius.circular(30),
              bottomStart: Radius.circular(30),
              bottomEnd: Radius.circular(10),
            )
          : BorderRadius.circular(22),
      side: panel ? BorderSide(color: cs.outlineVariant) : BorderSide.none,
    );
    final iconColor = panel
        ? cs.primary
        : atlas
        ? cs.onSurface
        : ink;
    Widget leading({double size = 22}) => ExcludeSemantics(
      child: atlas
          ? Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(link.icon, color: iconColor, size: size),
            )
          : Icon(link.icon, color: iconColor, size: size),
    );
    final trailing =
        link.indicator ??
        ExcludeSemantics(
          child: Icon(Icons.chevron_right_rounded, color: muted, size: 20),
        );
    final body = LayoutBuilder(
      builder: (context, limits) {
        final largeType = MediaQuery.textScalerOf(context).scale(16) > 22;
        final fullFeature = feature && limits.maxWidth >= 245 && !largeType;
        final titleStyle = _settingsModuleTitle(
          theme,
          feature: fullFeature,
        ).copyWith(color: ink);
        final detailStyle = _settingsModuleDetail(theme).copyWith(color: muted);
        Widget titleLabel() => LayoutBuilder(
          builder: (context, textBounds) {
            final name = link.aliasId == null
                ? link.title
                : ExpressiveThemeExtension.of(context).labelForWidth(
                    context,
                    link.aliasId!,
                    link.title,
                    titleStyle,
                    textBounds.maxWidth,
                  );
            return Text(
              name,
              style: titleStyle,
              semanticsLabel: name == link.title ? null : link.title,
            );
          },
        );
        Widget detailLabel(String subtitle) =>
            Text(subtitle, style: detailStyle);
        Widget labels() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            titleLabel(),
            if (link.subtitle case final subtitle?) ...[
              const SizedBox(height: 4),
              detailLabel(subtitle),
            ],
          ],
        );
        if (fullFeature) {
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 116),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: labels()),
                    const SizedBox(width: 14),
                    leading(size: 36),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${getLocalText.s('Color palette')} · ${getLocalText.s('Interface design')}',
                        style: detailStyle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    trailing,
                  ],
                ),
              ],
            ),
          );
        }
        if (tile) {
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: minimumHeight - 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [leading(size: 24), const Spacer(), trailing],
                    ),
                    const SizedBox(height: 10),
                    titleLabel(),
                  ],
                ),
                if (link.subtitle case final subtitle?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: detailLabel(subtitle),
                  ),
              ],
            ),
          );
        }
        // Drop the decorative icon on narrow large-text rows, exactly where
        // the original Settings landing prioritized the full readable label.
        final showLeading = !(limits.maxWidth < 344 && largeType);
        final available =
            limits.maxWidth - 28 - (showLeading ? (atlas ? 48 : 36) : 0);
        final inline =
            _settingsLabelMeasurement(
              context,
              link.title,
              titleStyle,
              available,
            ).fits &&
            _settingsLabelMeasurement(
              context,
              link.subtitle ?? '',
              detailStyle,
              available,
            ).fits;
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: inline
              ? Row(
                  children: [
                    if (showLeading) ...[leading(), const SizedBox(width: 12)],
                    Expanded(child: labels()),
                    const SizedBox(width: 8),
                    trailing,
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (showLeading) leading(),
                        const Spacer(),
                        trailing,
                      ],
                    ),
                    const SizedBox(height: 4),
                    labels(),
                  ],
                ),
        );
      },
    );
    return Semantics(
      button: true,
      enabled: link.onTap != null,
      child: ExpressivePressable(
        onTap: link.activationFor(context),
        feedbackManagedByOwner: true,
        color: background,
        customBorder: shape,
        padding: atlas
            ? const EdgeInsets.symmetric(horizontal: 2, vertical: 8)
            : const EdgeInsets.all(14),
        child: link.onTap == null ? Opacity(opacity: .5, child: body) : body,
      ),
    );
  }
}
