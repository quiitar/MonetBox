import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/theme_feedback.dart';
import '../services/changelog_history.dart';
import '../services/haptic_service.dart';
import '../services/l10n/locale_controller.dart';
import '../services/version_info.dart';
import '../ui/motion/expressive_motion.dart';
import '../ui/theme/theme_feedback_scope.dart';
import '../widgets/expressive/expressive_widgets.dart';
import '../widgets/safe_bottom.dart';

/// Entry point shared by About and Updates; history is offline and does not
/// call UpdateChecker, change channels or fetch release data.
class ChangelogEntry extends StatelessWidget {
  const ChangelogEntry({super.key});

  @override
  Widget build(BuildContext context) => ExpressivePressable(
    feedbackAction: ThemeFeedbackAction.settingsGeneric,
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    onTap: () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            ChangelogScreen(installedVersion: VersionInfo.I.version),
      ),
    ),
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            const Icon(Icons.history_rounded),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    getLocalText.s('Changelog'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    getLocalText.s('Browse release history offline'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    ),
  );
}

class ChangelogScreen extends StatefulWidget {
  const ChangelogScreen({
    super.key,
    required this.installedVersion,
    this.loadHistory = loadBundledReleaseHistory,
  });

  final String installedVersion;
  final Future<ReleaseHistory> Function() loadHistory;

  @override
  State<ChangelogScreen> createState() => _ChangelogScreenState();
}

class _ChangelogScreenState extends State<ChangelogScreen> {
  late Future<ReleaseHistory> _history = widget.loadHistory();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ExpressiveTopBar(title: Text(getLocalText.s('Changelog'))),
    body: FutureBuilder<ReleaseHistory>(
      future: _history,
      builder: (context, snapshot) {
        final shown = _history;
        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.hasError) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24).withSafeBottom(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    getLocalText.s('Release history could not be opened.'),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: () {
                      if (!identical(_history, shown)) return;
                      ThemeFeedbackScope.recordAccepted(
                        context,
                        ThemeFeedbackAction.settingsGeneric,
                        stock: ThemeFeedbackStockCues.materialTap,
                        legacyMaterialTap: true,
                      );
                      final next = widget.loadHistory();
                      setState(() {
                        _history = next;
                      });
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(getLocalText.s('Try again')),
                    style: TextButton.styleFrom(
                      enableFeedback:
                          ThemeFeedbackScope.maybeOf(context) == null
                          ? null
                          : false,
                      minimumSize: const Size(48, 48),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final history = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done ||
            history == null) {
          // Local asset read is typically one frame. Keep this state static
          // rather than starting an indeterminate animation.
          return Center(child: Text(getLocalText.s('Loading…')));
        }
        return _ChangelogDocument(
          history: history,
          installedVersion: widget.installedVersion,
        );
      },
    ),
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 12),
        child: FilledButton(
          key: const ValueKey('changelog-done'),
          onPressed: () {
            if (!Navigator.of(context).canPop()) return;
            ThemeFeedbackScope.recordAccepted(
              context,
              ThemeFeedbackAction.settingsGeneric,
              stock: ThemeFeedbackStockCues.materialTap,
              legacyMaterialTap: true,
            );
            Navigator.of(context).maybePop();
          },
          style: FilledButton.styleFrom(
            enableFeedback: ThemeFeedbackScope.maybeOf(context) == null
                ? null
                : false,
            minimumSize: const Size.fromHeight(56),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          child: Text(getLocalText.s('Got it'), textAlign: TextAlign.center),
        ),
      ),
    ),
  );
}

class _ChangelogDocument extends StatefulWidget {
  const _ChangelogDocument({
    required this.history,
    required this.installedVersion,
  });

  final ReleaseHistory history;
  final String installedVersion;

  @override
  State<_ChangelogDocument> createState() => _ChangelogDocumentState();
}

class _ChangelogDocumentState extends State<_ChangelogDocument> {
  late ChangelogRelease _release = widget.history.initial(
    widget.installedVersion,
  );
  final _collapsed = <String>{};
  final _allEntries = <String>{};
  late final _lastEditionByBase = <String, ChangelogRelease>{
    _release.version.base: _release,
  };

  void _selectBase(String base) {
    if (_release.version.base == base) return;
    _select(_lastEditionByBase[base] ?? widget.history.editions(base).last);
  }

  void _select(ChangelogRelease release) {
    if (release.version.tag == _release.version.tag) return;
    final binding = ThemeFeedbackScope.recordAccepted(
      context,
      ThemeFeedbackAction.changelogVersion,
      stock: ThemeFeedbackStockCues.selection,
    );
    if (!binding.owned) HapticService.I.onSelection();
    setState(() {
      _release = release;
      _lastEditionByBase[release.version.base] = release;
    });
  }

  @override
  Widget build(BuildContext context) {
    final installed = widget.history.find(widget.installedVersion);
    final editions = widget.history.editions(_release.version.base);
    final currentIsInstalled = installed?.version.tag == _release.version.tag;
    final locale = LocaleController.I.effectiveTag;
    final colors = Theme.of(context).colorScheme;
    return ListView(
      key: const ValueKey('changelog-document'),
      // Scaffold reserves the persistent acknowledgement button and its safe area.
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16).withSafeBottom(context),
      children: [
        _VersionHero(release: _release, installed: currentIsInstalled),
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(
            getLocalText.s('Versions'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ),
        const SizedBox(height: 6),
        _ChoiceStrip(
          key: const ValueKey('changelog-versions'),
          choices: [
            for (final base in widget.history.bases)
              _ReleaseChoice(
                id: base,
                label: base,
                description: getLocalText.s('Version %s', base),
                select: () => _selectBase(base),
              ),
          ],
          selected: _release.version.base,
          keyPrefix: 'changelog-version-',
        ),
        if (editions.length > 1) ...[
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text(
              getLocalText.s('Revisions'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          const SizedBox(height: 6),
          _ChoiceStrip(
            key: ValueKey('changelog-editions-${_release.version.base}'),
            choices: [
              for (final edition in editions)
                _ReleaseChoice(
                  id: edition.version.tag,
                  label:
                      edition.version.revisionLabel ??
                      _channelText(ReleaseChannel.stable),
                  description: getLocalText.s(
                    'Version %s',
                    edition.version.tag,
                  ),
                  supportingLabel:
                      editions
                              .where(
                                (other) =>
                                    other.version.revisionLabel ==
                                    edition.version.revisionLabel,
                              )
                              .length >
                          1
                      ? _channelText(edition.version.channel)
                      : null,
                  select: () => _select(edition),
                ),
            ],
            selected: _release.version.tag,
            keyPrefix: 'changelog-edition-',
          ),
        ],
        const SizedBox(height: 12),
        if (installed == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              key: const ValueKey('changelog-installed-not-included'),
              getLocalText.s(
                'Notes for the installed version are not included in this offline archive.',
              ),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        if (_release.upstream)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              key: const ValueKey('changelog-upstream-archive'),
              getLocalText.s(
                'Archived upstream release. These notes describe the original project before MonetBox.',
              ),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        for (final section in _release.sections) ...[
          _SectionCard(
            key: ValueKey(
              'changelog-section-${_release.version.tag}-${section.category.name}',
            ),
            releaseTag: _release.version.tag,
            section: section,
            locale: locale,
            expanded: !_collapsed.contains(
              '${_release.version.tag}/${section.category.name}',
            ),
            showAll: _allEntries.contains(
              '${_release.version.tag}/${section.category.name}',
            ),
            onToggle: () {
              ThemeFeedbackScope.recordAccepted(
                context,
                ThemeFeedbackAction.settingsGeneric,
                stock: ThemeFeedbackStockCues.materialTap,
                legacyMaterialTap: true,
              );
              final key = '${_release.version.tag}/${section.category.name}';
              setState(() {
                if (!_collapsed.add(key)) _collapsed.remove(key);
              });
            },
            onShowAll: () {
              ThemeFeedbackScope.recordAccepted(
                context,
                ThemeFeedbackAction.settingsGeneric,
                stock: ThemeFeedbackStockCues.materialTap,
                legacyMaterialTap: true,
              );
              final key = '${_release.version.tag}/${section.category.name}';
              setState(() {
                if (!_allEntries.add(key)) _allEntries.remove(key);
              });
            },
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

String _channelText(ReleaseChannel channel) => switch (channel) {
  ReleaseChannel.stable => getLocalText.s('Stable'),
  ReleaseChannel.beta => getLocalText.s('Beta'),
  ReleaseChannel.rc => getLocalText.s('Release candidate'),
};

class _VersionHero extends StatelessWidget {
  const _VersionHero({required this.release, required this.installed});
  final ChangelogRelease release;
  final bool installed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
        final narrow = constraints.maxWidth < 320 || largeText;
        // Keep the illustrated badge secondary on short, enlarged-text
        // layouts. The full version tag remains in the textual heading.
        final numberStyle =
            (narrow ? theme.textTheme.titleMedium : theme.textTheme.titleLarge)
                ?.copyWith(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                );
        final painter = TextPainter(
          text: TextSpan(text: release.version.base, style: numberStyle),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final badgeSize = math
            .max(84.0, painter.width + 28)
            .clamp(0.0, math.min(narrow ? 104.0 : 146.0, constraints.maxWidth))
            .toDouble();
        final fits = painter.width + 24 <= badgeSize;
        painter.dispose();
        final badge = ExcludeSemantics(
          child: RepaintBoundary(
            child: SizedBox.square(
              dimension: badgeSize,
              child: CustomPaint(
                painter: _CookiePainter(colors.primaryContainer),
                child: Center(
                  child: fits
                      ? Text(
                          release.version.base,
                          textDirection: TextDirection.ltr,
                          style: numberStyle,
                        )
                      : Icon(
                          Icons.history_rounded,
                          color: colors.onPrimaryContainer,
                          size: 44,
                        ),
                ),
              ),
            ),
          ),
        );
        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                getLocalText.s("What's new"),
                key: const ValueKey('changelog-hero-title'),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              getLocalText.s('Version %s', release.version.tag),
              key: const ValueKey('changelog-selected-tag'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _StatusBadge(label: _channelText(release.version.channel)),
                if (installed)
                  _StatusBadge(
                    label: getLocalText.s('Installed'),
                    strong: false,
                  ),
              ],
            ),
            if (release.date case final date?) ...[
              const SizedBox(height: 6),
              Text(
                MaterialLocalizations.of(context).formatMediumDate(date),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        );
        final compact = largeText || constraints.maxWidth - badgeSize < 156;
        return compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [badge, const SizedBox(height: 12), details],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  badge,
                  const SizedBox(width: 16),
                  Expanded(child: details),
                ],
              );
      },
    );
  }
}

class _CookiePainter extends CustomPainter {
  const _CookiePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2;
    final center = size.center(Offset.zero);
    final path = Path();
    const samples = 128;
    for (var i = 0; i <= samples; i++) {
      final angle = -math.pi / 2 + i * 2 * math.pi / samples;
      final r = radius * (.92 + .08 * math.cos(8 * angle));
      final p = center + Offset(math.cos(angle), math.sin(angle)) * r;
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_CookiePainter oldDelegate) => oldDelegate.color != color;
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, this.strong = true});
  final String label;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: strong ? cs.primaryContainer : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: strong ? cs.onPrimaryContainer : cs.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _ReleaseChoice {
  const _ReleaseChoice({
    required this.id,
    required this.label,
    required this.description,
    this.supportingLabel,
    required this.select,
  });
  final String id;
  final String label;
  final String description;
  final String? supportingLabel;
  final VoidCallback select;
}

class _ChoiceStrip extends StatefulWidget {
  const _ChoiceStrip({
    super.key,
    required this.choices,
    required this.selected,
    required this.keyPrefix,
  });
  final List<_ReleaseChoice> choices;
  final String selected;
  final String keyPrefix;

  @override
  State<_ChoiceStrip> createState() => _ChoiceStripState();
}

class _ChoiceStripState extends State<_ChoiceStrip> {
  // Stable identities, focus and hit targets while selection moves.
  final _choiceKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _revealSelected();
  }

  @override
  void didUpdateWidget(_ChoiceStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) _revealSelected();
  }

  void _revealSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = _choiceKeys[widget.selected]?.currentContext;
      final render = context?.findRenderObject();
      if (context == null || render == null || !render.attached) return;
      // Scroll only this horizontal strip, not the parent release document.
      final scroll = Scrollable.maybeOf(context);
      if (scroll == null) return;
      scroll.position.ensureVisible(
        render,
        alignment: .5,
        duration: ExpressiveMotion.duration(
          context,
          ExpressiveMotion.quickSpatial,
        ),
        curve: ExpressiveMotion.spatialCurve,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (index, choice) in widget.choices.indexed) ...[
            if (index > 0) const SizedBox(width: 4),
            KeyedSubtree(
              key: ValueKey('${widget.keyPrefix}${choice.id}'),
              child: Semantics(
                key: _choiceKeys.putIfAbsent(choice.id, () => GlobalKey()),
                button: true,
                selected: choice.id == widget.selected,
                label: choice.description,
                onTap: choice.select,
                excludeSemantics: true,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(ExpressiveMotion.reduce(context)),
                  tween: Tween(end: choice.id == widget.selected ? 28.0 : 12.0),
                  duration: ExpressiveMotion.duration(
                    context,
                    ExpressiveMotion.quickSpatial,
                  ),
                  curve: ExpressiveMotion.spatialCurve,
                  // Geometry animates; the readable color pair changes atomically.
                  builder: (context, radius, child) => ExpressivePressable(
                    onTap: choice.select,
                    enableFeedback:
                        false, // Accepted version change owns feedback.
                    feedbackManagedByOwner: true,
                    surfaceAnimationDuration: Duration.zero,
                    color: choice.id == widget.selected
                        ? colors.primary
                        : colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(radius),
                    child: child!,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: 48,
                      minWidth: 60,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            choice.label,
                            textDirection: TextDirection.ltr,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: choice.id == widget.selected
                                      ? colors.onPrimary
                                      : colors.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          if (choice.supportingLabel case final label?)
                            Text(
                              label,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: choice.id == widget.selected
                                        ? colors.onPrimary
                                        : colors.onSurface,
                                  ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

(String, IconData) _category(ChangelogCategory category) => switch (category) {
  ChangelogCategory.interface => (
    getLocalText.s('User interface'),
    Icons.dashboard_outlined,
  ),
  ChangelogCategory.setup => (
    getLocalText.s('First launch and appearance'),
    Icons.tune_rounded,
  ),
  ChangelogCategory.servers => (
    getLocalText.s('Subscriptions and device profile'),
    Icons.dns_outlined,
  ),
  ChangelogCategory.updates => (
    getLocalText.s('Updates'),
    Icons.system_update_alt_rounded,
  ),
  ChangelogCategory.reliability => (
    getLocalText.s('Reliability'),
    Icons.verified_outlined,
  ),
  ChangelogCategory.newFeatures => (getLocalText.s('Added'), Icons.add_rounded),
  ChangelogCategory.improvements => (
    getLocalText.s('Improvements'),
    Icons.trending_up_rounded,
  ),
  ChangelogCategory.fixes => (getLocalText.s('Fixes'), Icons.build_outlined),
};

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    super.key,
    required this.releaseTag,
    required this.section,
    required this.locale,
    required this.expanded,
    required this.showAll,
    required this.onToggle,
    required this.onShowAll,
  });

  final String releaseTag;
  final ChangelogSection section;
  final String locale;
  final bool expanded;
  final bool showAll;
  final VoidCallback onToggle;
  final VoidCallback onShowAll;

  String get _id => '$releaseTag-${section.category.name}';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final (heading, icon) = _category(section.category);
    final count = section.entries.length;
    final shown = math.min(count, 2);
    final initialEntries = section.entries.take(shown).toList();
    final remaining = section.entries.skip(shown).toList();
    Widget note(ChangelogNote note, int index) => Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: expressiveIslandRadius(
            index,
            count + (remaining.isEmpty ? 0 : 1),
          ),
          color: colors.surfaceContainerLow,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            note.textFor(locale),
            key: ValueKey('changelog-note-$_id-$index'),
            style: theme.textTheme.bodyLarge?.copyWith(color: colors.onSurface),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          header: true,
          button: true,
          expanded: expanded,
          label:
              '$heading, ${count == 1 ? getLocalText.s('1 change') : getLocalText.plural('%d changes', count)}',
          onTap: onToggle,
          excludeSemantics: true,
          child: ExpressivePressable(
            key: ValueKey('changelog-category-$_id'),
            feedbackManagedByOwner: true,
            onTap: onToggle,
            borderRadius: BorderRadius.circular(16),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: SizedBox.square(
                      dimension: 40,
                      child: Icon(icon, color: colors.onSecondaryContainer),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      heading,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$count',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    key: ValueKey(ExpressiveMotion.reduce(context)),
                    turns: expanded ? .5 : 0,
                    duration: ExpressiveMotion.duration(
                      context,
                      ExpressiveMotion.quickSpatial,
                    ),
                    curve: ExpressiveMotion.spatialCurve,
                    child: Icon(
                      Icons.expand_more_rounded,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ExpressiveExpansion(
          expanded: expanded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 4),
              for (final (i, entry) in initialEntries.indexed) note(entry, i),
              if (remaining.isNotEmpty)
                ExpressiveExpansion(
                  expanded: showAll,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, entry) in remaining.indexed)
                        note(entry, shown + i),
                    ],
                  ),
                ),
              if (remaining.isNotEmpty)
                ExpressivePressable(
                  key: ValueKey('changelog-more-$_id'),
                  feedbackManagedByOwner: true,
                  onTap: onShowAll,
                  color: colors.surfaceContainerLow,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(6),
                    bottom: Radius.circular(24),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            showAll
                                ? getLocalText.s('Show fewer changes')
                                : remaining.length == 1
                                ? getLocalText.s('1 more change')
                                : getLocalText.plural(
                                    '%d more changes',
                                    remaining.length,
                                  ),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AnimatedRotation(
                          key: ValueKey(ExpressiveMotion.reduce(context)),
                          turns: showAll ? .5 : 0,
                          duration: ExpressiveMotion.duration(
                            context,
                            ExpressiveMotion.quickSpatial,
                          ),
                          child: Icon(
                            Icons.expand_more_rounded,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
