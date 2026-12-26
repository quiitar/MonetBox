import 'package:flutter/material.dart';

import '../../services/l10n/locale_controller.dart';
import '../../services/payloads/catalog.dart';

class PayloadCatalogScreen extends StatefulWidget {
  const PayloadCatalogScreen({
    super.key,
    this.loadCatalog,
    this.refreshCatalog,
    this.onUse,
  });

  final Future<PayloadCatalog> Function()? loadCatalog;
  final Future<PayloadCatalog> Function()? refreshCatalog;
  final ValueChanged<String>? onUse;

  @override
  State<PayloadCatalogScreen> createState() => _PayloadCatalogScreenState();
}

class _PayloadCatalogScreenState extends State<PayloadCatalogScreen> {
  PayloadCatalog? _catalog;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load(refresh: false);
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
      if (mounted) setState(() => _catalog = data);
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

  void _showDetails(CommunityPayload adapter) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              adapter.name,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text('${adapter.author} · ${adapter.version}'),
            const SizedBox(height: 24),
            Text(
              getLocalText.s('Request header templates'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final (name, value) in adapter.headerTemplates.entries.map(
              (item) => (item.key, item.value),
            ))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SelectableText(
                  '$name: $value',
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
              ),
            const SizedBox(height: 20),
            Text(
              getLocalText.s('Supported links'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final scheme in adapter.schemes)
              SelectableText(scheme == 'happ' ? 'happ://add/' : '$scheme://'),
            if (widget.onUse != null) ...[
              const SizedBox(height: 24),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.add_link),
                label: Text(getLocalText.s('Use this adapter')),
                onPressed: () {
                  Navigator.pop(context);
                  widget.onUse!(adapter.id);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final catalog = _catalog;
    final date = catalog?.updatedAt?.toLocal();
    final list = catalog?.payloads.values.toList()
      ?..sort((a, b) => a.name.compareTo(b.name));
    return Scaffold(
      appBar: AppBar(title: Text(getLocalText.s('Community adapters'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            color: colors.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.extension_outlined,
                    color: colors.onSecondaryContainer,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    catalog != null
                        ? _source(catalog.source)
                        : getLocalText.s('Community catalog'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                  if (catalog != null)
                    Text(
                      getLocalText.s(
                        'Catalog format %d',
                        PayloadCatalog.schemaVersion,
                      ),
                    ),
                  if (date != null)
                    Text(
                      MaterialLocalizations.of(context).formatFullDate(date),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    key: const ValueKey('catalog-refresh'),
                    onPressed: _busy ? null : () => _load(refresh: true),
                    icon: const Icon(Icons.refresh),
                    label: Text(getLocalText.s('Update catalog')),
                  ),
                ],
              ),
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_failed)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                getLocalText.s('Could not update the community catalog'),
                style: TextStyle(color: colors.error),
              ),
            ),
          for (final adapter in list ?? const <CommunityPayload>[])
            Card(
              color: colors.surfaceContainerLow,
              child: ListTile(
                key: ValueKey('catalog-adapter-${adapter.id}'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                leading: CircleAvatar(
                  backgroundColor: colors.tertiaryContainer,
                  foregroundColor: colors.onTertiaryContainer,
                  child: const Icon(Icons.extension),
                ),
                title: Text(adapter.name, style: theme.textTheme.titleMedium),
                subtitle: Text('${adapter.author} · ${adapter.version}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showDetails(adapter),
              ),
            ),
        ],
      ),
    );
  }
}
