import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../services/l10n/locale_controller.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import 'theme_studio_services.dart';

String _catalogMessage(Object error) => switch (error) {
  StudioCommunityException(:final failure) => switch (failure) {
    StudioCommunityFailure.network => getLocalText.s(
      'Could not reach the theme catalog.',
    ),
    StudioCommunityFailure.tooLarge => getLocalText.s(
      'This catalog file is too large to open safely.',
    ),
    StudioCommunityFailure.invalidCatalog => getLocalText.s(
      'This theme catalog is invalid or unsupported.',
    ),
    StudioCommunityFailure.integrity => getLocalText.s(
      'This theme did not pass verification.',
    ),
  },
  _ => getLocalText.s('Something went wrong. Please try again.'),
};

/// The pinned catalog stays empty until the user actually chooses to browse.
/// Verification and selection do not write to the user's theme library.
class StudioCommunityScreen extends StatefulWidget {
  const StudioCommunityScreen({super.key, required this.catalog});
  final StudioCommunityActions catalog;

  @override
  State<StudioCommunityScreen> createState() => _StudioCommunityScreenState();
}

class _StudioCommunityScreenState extends State<StudioCommunityScreen> {
  StudioCommunitySnapshot? _snapshot;
  bool _loading = false;
  String? _error;

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.catalog.browse();
      if (mounted) setState(() => _snapshot = result);
    } catch (error) {
      if (mounted) setState(() => _error = _catalogMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _select(
    StudioCommunitySnapshot snapshot,
    StudioCommunityEntry item,
  ) async {
    final candidate = await Navigator.of(context).push<ThemeProfile>(
      MaterialPageRoute(
        builder: (_) => _CommunityDetail(
          catalog: widget.catalog,
          snapshot: snapshot,
          item: item,
        ),
      ),
    );
    if (candidate != null && mounted) Navigator.pop(context, candidate);
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final theme = Theme.of(context);
    return Scaffold(
      key: const ValueKey('studio-community-screen'),
      appBar: ExpressiveTopBar(title: Text(getLocalText.s('Community themes'))),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(
                16,
              ), // bottom-inset: handled — body SafeArea consumes the navigation inset.
              children: [
                Text(
                  getLocalText.s(
                    'Browse themes verified against the MonetBox catalog. Preview any theme before deciding whether to save it.',
                  ),
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  key: const ValueKey('studio-community-refresh'),
                  onPressed: _loading ? null : _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(
                    snapshot == null
                        ? getLocalText.s('Browse catalog')
                        : getLocalText.s('Refresh'),
                  ),
                ),
                if (_loading) ...[
                  const SizedBox(height: 8),
                  Text(getLocalText.s('Loading…')),
                ],
                if (_error case final error?) ...[
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                  if (snapshot != null)
                    Text(getLocalText.s('Showing the last verified catalog.')),
                ],
                if (snapshot case final pinned?) ...[
                  const SizedBox(height: 14),
                  if (pinned.isPreview)
                    Text(
                      getLocalText.s('Preview catalog'),
                      style: theme.textTheme.labelLarge,
                    ),
                  if (pinned.entries.isEmpty)
                    Text(getLocalText.s('No themes in this catalog yet.')),
                  for (final item in pinned.entries)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ExpressivePressable(
                        key: ValueKey('studio-community-item-${item.id}'),
                        color: theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(20),
                        padding: const EdgeInsets.all(14),
                        onTap: () => _select(pinned, item),
                        child: Row(
                          children: [
                            Icon(
                              Icons.palette_outlined,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  Text(
                                    item.author,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommunityDetail extends StatefulWidget {
  const _CommunityDetail({
    required this.catalog,
    required this.snapshot,
    required this.item,
  });
  final StudioCommunityActions catalog;
  final StudioCommunitySnapshot snapshot;
  final StudioCommunityEntry item;

  @override
  State<_CommunityDetail> createState() => _CommunityDetailState();
}

class _CommunityDetailState extends State<_CommunityDetail> {
  ImageProvider? _image;
  bool _loadingPreview = false;
  bool _reviewing = false;
  String? _error;

  Future<void> _preview() async {
    if (_loadingPreview || _reviewing) return;
    setState(() {
      _loadingPreview = true;
      _error = null;
    });
    try {
      final image = await widget.catalog.fetchPreview(
        widget.snapshot,
        widget.item,
      );
      if (mounted) setState(() => _image = image);
    } catch (error) {
      if (mounted) setState(() => _error = _catalogMessage(error));
    } finally {
      if (mounted) setState(() => _loadingPreview = false);
    }
  }

  Future<void> _review() async {
    if (_loadingPreview || _reviewing) return;
    setState(() {
      _reviewing = true;
      _error = null;
    });
    try {
      final profile = await widget.catalog.fetchTheme(
        widget.snapshot,
        widget.item,
      );
      if (mounted) Navigator.pop(context, profile);
    } catch (error) {
      if (mounted) setState(() => _error = _catalogMessage(error));
    } finally {
      if (mounted) setState(() => _reviewing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: ExpressiveTopBar(title: Text(getLocalText.s('Community theme'))),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(
                16,
              ), // bottom-inset: handled — body SafeArea consumes the navigation inset.
              children: [
                Text(item.name, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(getLocalText.s('Catalog author: %s', item.author)),
                Text(getLocalText.s('License: %s', item.license)),
                Text(getLocalText.s('Theme format: v%d', item.profileVersion)),
                Text(getLocalText.s('Source: MonetBox community catalog')),
                const SizedBox(height: 16),
                if (_image case final image?)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image(
                      image: image,
                      fit: BoxFit.contain,
                      errorBuilder: (context, _, _) =>
                          Text(getLocalText.s('Preview image is unavailable.')),
                    ),
                  )
                else
                  OutlinedButton.icon(
                    key: const ValueKey('studio-community-preview-image'),
                    onPressed: _loadingPreview || _reviewing ? null : _preview,
                    icon: const Icon(Icons.image_outlined),
                    label: Text(getLocalText.s('Load preview image')),
                  ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const ValueKey('studio-community-review'),
                  onPressed: _loadingPreview || _reviewing ? null : _review,
                  icon: const Icon(Icons.preview_outlined),
                  label: Text(getLocalText.s('Review theme')),
                ),
                if (_loadingPreview || _reviewing)
                  Text(getLocalText.s('Loading…')),
                if (_error case final error?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  getLocalText.s(
                    'Review opens an unsaved draft. It never applies a theme.',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
