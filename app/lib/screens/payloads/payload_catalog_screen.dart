import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/haptic_service.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/payloads/catalog.dart';
import '../../ui/motion/expressive_motion.dart';
import '../../widgets/blocks.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import '../../widgets/safe_bottom.dart';

class PayloadCatalogScreen extends StatefulWidget {
  const PayloadCatalogScreen({
    super.key,
    this.loadCatalog,
    this.refreshCatalog,
    this.onUse,
    this.activeAdapterIds = const {},
  });

  final Future<PayloadCatalog> Function()? loadCatalog;
  final Future<PayloadCatalog> Function()? refreshCatalog;
  final ValueChanged<String>? onUse;

  /// Adapters currently applied to enabled subscriptions, not a local toggle.
  final Set<String> activeAdapterIds;

  @override
  State<PayloadCatalogScreen> createState() => _PayloadCatalogScreenState();
}

class _PayloadCatalogScreenState extends State<PayloadCatalogScreen> {
  PayloadCatalog? _catalog;
  List<CommunityPayload> _entries = const [];
  String? _expandedId;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load(refresh: false));
  }

  Future<void> _load({required bool refresh}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final store = PayloadCatalogStore.instance;
      final data = await (refresh
          ? (widget.refreshCatalog ?? store.refresh)()
          : (widget.loadCatalog ?? store.load)());
      if (!mounted) return;
      setState(() {
        _catalog = data;
        _entries = data.payloads.values.toList()
          ..sort((a, b) => a.name.compareTo(b.name));
        if (!data.payloads.containsKey(_expandedId)) _expandedId = null;
      });
    } on Exception {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _source(PayloadCatalogSource source) => switch (source) {
    PayloadCatalogSource.bundled => getLocalText.s('Built-in snapshot'),
    PayloadCatalogSource.github => getLocalText.s('Updated from GitHub'),
    PayloadCatalogSource.jsdelivr => getLocalText.s('Updated from jsDelivr'),
    PayloadCatalogSource.cached => getLocalText.s('Saved catalog'),
  };

  Widget _status(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final catalog = _catalog;
    final date = catalog?.updatedAt?.toLocal();
    final metadata = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          catalog == null
              ? getLocalText.s('Community catalog')
              : _source(catalog.source),
          style: theme.textTheme.titleMedium,
        ),
        if (catalog != null)
          Text(
            [
              getLocalText.s('Catalog format %d', PayloadCatalog.schemaVersion),
              if (date != null)
                MaterialLocalizations.of(context).formatCompactDate(date),
            ].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
      ],
    );
    final refresh = TextButton.icon(
      key: const ValueKey('catalog-refresh'),
      onPressed: _busy ? null : () => unawaited(_load(refresh: true)),
      icon: ExpressiveRotatingIcon(
        active: _busy,
        child: const Icon(Icons.refresh_rounded, size: 20),
      ),
      label: Text(getLocalText.s('Update')),
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              // Prioritize intact, readable words at larger system fonts.
              // The action becomes its own line rather than squeezing the source.
              final stacked =
                  constraints.maxWidth < 360 &&
                  MediaQuery.textScalerOf(context).scale(16) > 19;
              return stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        metadata,
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: refresh,
                        ),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: metadata),
                        const SizedBox(width: 8),
                        refresh,
                      ],
                    );
            },
          ),
          if (_failed)
            Padding(
              padding: const EdgeInsets.only(top: 5, bottom: 4),
              child: Text(
                getLocalText.s('Could not update the community catalog'),
                style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
              ),
            ),
        ],
      ),
    );
  }

  Widget _details(BuildContext context, CommunityPayload adapter) {
    final theme = Theme.of(context);
    final use = widget.onUse;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (use != null) ...[
            FilledButton.tonal(
              key: ValueKey('catalog-use-${adapter.id}'),
              onPressed: () => use(adapter.id),
              child: Text(
                getLocalText.s('Use this adapter'),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 12),
          ],
          SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  getLocalText.s('Request header templates'),
                  style: theme.textTheme.titleSmall,
                ),
                for (final item in adapter.headerTemplates.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '${item.key}: ${item.value}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  getLocalText.s('Supported links'),
                  style: theme.textTheme.titleSmall,
                ),
                for (final scheme in adapter.schemes)
                  Text(
                    scheme == 'happ'
                        ? 'happ://add/' // l10n-exempt: protocol URI prefix, not translatable
                        : '$scheme://',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _adapter(BuildContext context, int index) {
    final adapter = _entries[index];
    final colors = Theme.of(context).colorScheme;
    final expanded = _expandedId == adapter.id;
    final inUse = widget.activeAdapterIds.contains(adapter.id);
    final marked = expanded || inUse;
    final effects = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.effects,
    );
    final spatial = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.spatial,
    );
    return Padding(
      padding: EdgeInsets.only(top: index == 0 ? 0 : 3),
      child: AnimatedContainer(
        key: ValueKey(adapter.id),
        duration: spatial,
        curve: ExpressiveMotion.spatialCurve,
        decoration: BoxDecoration(
          borderRadius: marked
              ? BorderRadius.circular(24)
              : expressiveIslandRadius(index, _entries.length),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: inUse ? colors.secondaryContainer : colors.surfaceContainerLow,
          animationDuration: effects,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                expanded: expanded,
                selected: inUse,
                child: BlockRow(
                  key: ValueKey('catalog-adapter-${adapter.id}'),
                  title: adapter.name,
                  details: Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      Text(adapter.author),
                      Text(adapter.version),
                      if (inUse) Text(getLocalText.s('In use')),
                    ],
                  ),
                  leading: AnimatedSwitcher(
                    duration: effects,
                    child: inUse
                        ? Icon(
                            Icons.check_circle_rounded,
                            key: const ValueKey('in-use'),
                            size: 22,
                            color: colors.primary,
                          )
                        : Icon(
                            Icons.extension_outlined,
                            key: const ValueKey('available'),
                            size: 22,
                            color: colors.onSurfaceVariant,
                          ),
                  ),
                  trailing: AnimatedRotation(
                    duration: spatial,
                    curve: ExpressiveMotion.spatialCurve,
                    turns: expanded ? .5 : 0,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  onTap: () {
                    HapticService.I.onSelection();
                    setState(() => _expandedId = expanded ? null : adapter.id);
                  },
                ),
              ),
              ExpressiveExpansion(
                expanded: expanded,
                child: _details(context, adapter),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ExpressiveTopBar(title: Text(getLocalText.s('Community adapters'))),
    body: ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24).withSafeBottom(context),
      itemCount: _entries.length + 1,
      itemBuilder: (context, index) => index == 0
          ? Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _status(context),
            )
          : _adapter(context, index - 1),
    ),
  );
}
