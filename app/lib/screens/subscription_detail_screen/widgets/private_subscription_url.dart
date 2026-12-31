import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/expressive/expressive_widgets.dart';

/// The link is only rendered after an explicit reveal; copying never reveals it.
class PrivateSubscriptionUrl extends StatefulWidget {
  const PrivateSubscriptionUrl({
    super.key,
    required this.sourceId,
    required this.url,
    this.onCopy,
    this.onEdit,
  });

  final String sourceId;
  final String url;
  final VoidCallback? onCopy;
  final VoidCallback? onEdit;

  @override
  State<PrivateSubscriptionUrl> createState() => _PrivateSubscriptionUrlState();
}

class _PrivateSubscriptionUrlState extends State<PrivateSubscriptionUrl>
    with WidgetsBindingObserver {
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant PrivateSubscriptionUrl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sourceId != widget.sourceId || oldWidget.url != widget.url) {
      _revealed = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) _revealed = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _revealed && mounted) {
      setState(() => _revealed = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _copy() async {
    if (widget.onCopy case final callback?) {
      callback();
      return;
    }
    final url = widget.url;
    final source = widget.sourceId;
    String message;
    try {
      await Clipboard.setData(ClipboardData(text: url));
      message = getLocalText.s('URL copied');
    } catch (_) {
      message = getLocalText.s('Could not copy URL');
    }
    if (!mounted || widget.sourceId != source || widget.url != url) return;
    showExpressiveSnack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final reveal = ExpressiveIconButton(
      icon: Icon(
        _revealed ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 18,
      ),
      tooltip: _revealed
          ? getLocalText.s('Hide URL')
          : getLocalText.s('Show URL'),
      tonal: false,
      onPressed: () => setState(() => _revealed = !_revealed),
    );
    final copy = ExpressiveIconButton(
      icon: const Icon(Icons.copy, size: 16),
      tooltip: getLocalText.s('Copy URL'),
      tonal: widget.onEdit == null,
      onPressed: () => unawaited(_copy()),
    );

    if (widget.onEdit case final edit?) {
      return ListTile(
        leading: const Icon(Icons.link, size: 20),
        // l10n-exempt: 'URL' is locale-invariant.
        title: const Text('URL'),
        subtitle: Text(
          _revealed ? widget.url : getLocalText.s('Link hidden'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [reveal, copy, const Icon(Icons.edit, size: 18)],
        ),
        onTap: edit,
      );
    }

    return Row(
      children: [
        Expanded(
          child: _revealed
              ? SelectableText(widget.url, style: style, maxLines: 2)
              : Text(getLocalText.s('Link hidden'), style: style),
        ),
        reveal,
        copy,
      ],
    );
  }
}
