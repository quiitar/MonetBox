import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/server_list.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/payloads/catalog.dart';
import '../../services/payloads/device_profile.dart';
import '../../services/payloads/request_redirects.dart';
import '../../ui/motion/expressive_motion.dart';
import '../../widgets/expressive/expressive_widgets.dart';

Future<bool> confirmPayloadRedirect(BuildContext context, Uri origin) async {
  if (!context.mounted ||
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
    return false;
  }
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(getLocalText.s('Trust subscription redirect?')),
          content: Text(
            getLocalText.s(
              'Allow this subscription to send its device headers to %s?',
              origin.origin,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(getLocalText.s('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(getLocalText.s('Trust')),
            ),
          ],
        ),
      ) ??
      false;
}

Future<bool> confirmNewDeviceHwid(
  BuildContext context, {
  bool initial = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(getLocalText.s('Generate a new HWID?')),
        content: Text(
          getLocalText.s(
            'A new HWID may occupy another device slot in your subscription.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(getLocalText.s('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              initial
                  ? getLocalText.s('Generate')
                  : getLocalText.s('Regenerate'),
            ),
          ),
        ],
      ),
    ) ??
    false;

Future<void> copyDeviceProfile(
  BuildContext context,
  SubscriptionIdentityOverride profile, {
  bool showFeedback = true,
}) async {
  await Clipboard.setData(ClipboardData(text: exportDeviceProfile(profile)));
  if (context.mounted && showFeedback) {
    showExpressiveSnack(context, getLocalText.s('Device profile copied'));
  }
}

Future<SubscriptionIdentityOverride?> pasteDeviceProfile(
  BuildContext context,
) async {
  final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
  try {
    return importDeviceProfile(text);
  } on FormatException {
    if (context.mounted) {
      showExpressiveSnack(
        context,
        getLocalText.s('Clipboard does not contain a valid device profile'),
      );
    }
    return null;
  }
}

class PayloadFormResult {
  const PayloadFormResult(this.url, this.payloadId, this.createAutoGroup);
  final String? url;
  final String? payloadId;
  final bool createAutoGroup;
}

Future<PayloadFormResult?> showPayloadForm(
  BuildContext context, {
  String? initialUrl,
  String? selectedId,
  String? scheme,
  bool editAdapter = false,
}) async {
  final PayloadCatalog catalog;
  try {
    catalog = await PayloadCatalogStore.instance.load();
  } on Exception {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(getLocalText.s('Could not open the community catalog')),
        ),
      );
    }
    return null;
  }
  if (!context.mounted) return null;
  return showExpressiveBottomSheet<PayloadFormResult>(
    context: context,
    builder: (_) => _PayloadForm(
      catalog: catalog,
      initialUrl: initialUrl,
      selectedId: selectedId,
      scheme: scheme,
      editAdapter: editAdapter,
    ),
  );
}

class _PayloadForm extends StatefulWidget {
  const _PayloadForm({
    required this.catalog,
    required this.initialUrl,
    required this.selectedId,
    required this.scheme,
    required this.editAdapter,
  });
  final PayloadCatalog catalog;
  final String? initialUrl;
  final String? selectedId;
  final String? scheme;
  final bool editAdapter;

  @override
  State<_PayloadForm> createState() => _PayloadFormState();
}

class _PayloadFormState extends State<_PayloadForm> {
  late final _url = TextEditingController(text: widget.initialUrl);
  late PayloadCatalog _catalog = widget.catalog;
  String? _selected;
  String? _error;
  bool _refreshing = false;
  bool _createAutoGroup = true;
  String? _urlError;

  static const _noAdapter = '';

  @override
  void initState() {
    super.initState();
    final matching = _catalog.payloads.values
        .where((p) => p.schemes.contains(widget.scheme))
        .toList();
    _selected =
        widget.selectedId ??
        (matching.length == 1
            ? matching.single.id
            : matching.any((p) => p.id == 'happ-android')
            ? 'happ-android'
            : null);
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      final catalog = await PayloadCatalogStore.instance.refresh();
      if (!mounted) return;
      setState(() => _catalog = catalog);
    } on Exception {
      if (!mounted) return;
      setState(
        () => _error = getLocalText.s('Could not update the community catalog'),
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  void _save() {
    final url = _url.text.trim();
    if (!widget.editAdapter) {
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !isSubscriptionHttpUri(uri) ||
          url.codeUnits.any((c) => c <= 32 || c == 127)) {
        setState(() => _urlError = getLocalText.s('Invalid subscription URL'));
        return;
      }
    }
    Navigator.pop(
      context,
      PayloadFormResult(
        widget.editAdapter ? null : url,
        _selected,
        !widget.editAdapter && _createAutoGroup,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final choices = _catalog.payloads.values.toList()
      ..sort((a, b) {
        final aMatches = a.schemes.contains(widget.scheme);
        final bMatches = b.schemes.contains(widget.scheme);
        return aMatches == bMatches
            ? a.name.compareTo(b.name)
            : aMatches
            ? -1
            : 1;
      });
    final colors = Theme.of(context).colorScheme;
    final active = _selected != null;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        // bottom-inset: handled — the shared modal supplies SafeArea.
        16,
        0,
        16,
        16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  getLocalText.s('Community adapters'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              ExpressiveIconButton(
                onPressed: _refreshing ? null : _refresh,
                tooltip: getLocalText.s('Update catalog'),
                icon: ExpressiveRotatingIcon(
                  active: _refreshing,
                  child: const Icon(Icons.refresh_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!widget.editAdapter) ...[
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: getLocalText.s('Subscription URL'),
                errorText: _urlError,
              ),
            ),
            const SizedBox(height: 12),
          ],
          AnimatedContainer(
            duration: ExpressiveMotion.duration(
              context,
              ExpressiveMotion.spatial,
            ),
            curve: ExpressiveMotion.spatialCurve,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(active ? 26 : 14),
            ),
            child: Material(
              color: active
                  ? colors.secondaryContainer
                  : colors.surfaceContainerHigh,
              animationDuration: ExpressiveMotion.duration(
                context,
                ExpressiveMotion.effects,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selected ?? _noAdapter,
                    isExpanded: true,
                    icon: AnimatedSwitcher(
                      duration: ExpressiveMotion.duration(
                        context,
                        ExpressiveMotion.effects,
                      ),
                      child: active
                          ? const Icon(
                              Icons.check_rounded,
                              key: ValueKey('chosen'),
                            )
                          : const Icon(
                              Icons.expand_more_rounded,
                              key: ValueKey('not-chosen'),
                            ),
                    ),
                    onChanged: (id) => setState(
                      () => _selected = id == _noAdapter ? null : id,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: _noAdapter,
                        child: Text(getLocalText.s('Default')),
                      ),
                      if (_selected != null &&
                          !_catalog.payloads.containsKey(_selected))
                        DropdownMenuItem(
                          value: _selected,
                          child: Text(_selected!),
                        ),
                      for (final payload in choices)
                        DropdownMenuItem(
                          value: payload.id,
                          child: Text(payload.name),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (!widget.editAdapter)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(getLocalText.s('Create a fastest-server group')),
              value: _createAutoGroup,
              onChanged: (value) =>
                  setState(() => _createAutoGroup = value ?? false),
            ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: colors.error)),
          const SizedBox(height: 8),
          OverflowBar(
            spacing: 8,
            overflowSpacing: 4,
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(getLocalText.s('Cancel')),
              ),
              FilledButton(
                onPressed: _save,
                child: Text(
                  widget.editAdapter
                      ? getLocalText.s('Save')
                      : getLocalText.s('Add'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
