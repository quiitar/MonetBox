import 'package:flutter/material.dart';

import '../../../controllers/subscription_controller.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/motion/expressive_motion.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import 'parse_input_error_banner.dart';

/// The picker selects a presentation flow, never a request/adapter policy.
enum ServerImportAction {
  clipboard,
  qr,
  adapter,
  file,
  manual,
  chain,
  group,
  folder,
  warp,
  publicServers,
  autoUpdate,
  settings,
}

class SubscriptionImportSheet extends StatefulWidget {
  const SubscriptionImportSheet({
    super.key,
    required this.controller,
    required this.draft,
    required this.onSubmit,
    required this.hasCamera,
    required this.hasPublicServers,
    required this.autoUpdateEnabled,
    this.startWithLink = false,
  });

  final SubscriptionController controller;
  final TextEditingController draft;
  final Future<bool> Function() onSubmit;
  final bool hasCamera;
  final bool hasPublicServers;
  final bool autoUpdateEnabled;
  final bool startWithLink;

  @override
  State<SubscriptionImportSheet> createState() =>
      _SubscriptionImportSheetState();
}

class _SubscriptionImportSheetState extends State<SubscriptionImportSheet> {
  late bool _link = widget.startWithLink;
  bool _submitting = false;
  bool _more = false;

  Future<void> _submit() async {
    if (_submitting ||
        widget.controller.busy ||
        widget.draft.text.trim().isEmpty) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    try {
      final success = await widget.onSubmit();
      if (success && mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _open(ServerImportAction action) => Navigator.of(context).pop(action);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final duration = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.spatial,
    );
    final Widget page = _link
        ? _linkForm(context)
        : Column(
            key: const ValueKey('server-import-methods'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                getLocalText.s('Add servers'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              _methods(),
              const SizedBox(height: 10),
              ExpressivePressable(
                borderRadius: BorderRadius.circular(20),
                color: colors.surfaceContainerHigh,
                onTap: () => setState(() => _more = !_more),
                child: ListTile(
                  leading: const Icon(Icons.more_horiz),
                  title: Text(getLocalText.s('More options')),
                  trailing: AnimatedRotation(
                    duration: duration,
                    turns: _more ? 0.5 : 0,
                    child: const Icon(Icons.expand_more),
                  ),
                ),
              ),
              ExpressiveExpansion(
                expanded: _more,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _extraMethods(),
                ),
              ),
            ],
          );
    // A zero-duration AnimatedSize retargets synchronously during layout.
    // No motion really means no layout animation, also for the first frame.
    final reduced = duration == Duration.zero;
    return SingleChildScrollView(
      key: const ValueKey('servers-import-sheet'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20), // bottom-inset: handled — always presented by showExpressiveBottomSheet.
      child: reduced
          ? page
          : AnimatedSize(
              duration: duration,
              curve: ExpressiveMotion.spatialCurve,
              alignment: AlignmentDirectional.topStart,
              child: AnimatedSwitcher(
                duration: duration,
                reverseDuration: duration,
                switchInCurve: ExpressiveMotion.spatialCurve,
                switchOutCurve: ExpressiveMotion.effectsCurve,
                layoutBuilder: (active, outgoing) => Stack(
                  children: [
                    for (final previous in outgoing)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: ExcludeSemantics(
                          child: ExcludeFocus(
                            child: IgnorePointer(child: previous),
                          ),
                        ),
                      ),
                    ?active,
                  ],
                ),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: Offset(_link ? 0.045 : -0.045, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: page,
              ),
            ),
    );
  }

  Widget _linkForm(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fieldLabel = getLocalText.s('Subscription URL or proxy link');
    return AnimatedBuilder(
      key: const ValueKey('server-import-link-form'),
      animation: widget.controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              ExpressiveIconButton(
                icon: const BackButtonIcon(),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: _submitting
                    ? null
                    : () => setState(() => _link = false),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  getLocalText.s('From link'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ExcludeSemantics(
            child: Text(
              fieldLabel,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          const SizedBox(height: 6),
          Semantics(
            label: fieldLabel,
            child: TextField(
              controller: widget.draft,
              readOnly: _submitting,
              canRequestFocus: !_submitting,
              enableSuggestions: false,
              autocorrect: false,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.link),
                filled: true,
                fillColor: colors.surfaceContainerHighest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          if (widget.controller.lastError case final error?) ...[
            const SizedBox(height: 10),
            ParseInputErrorBanner(error),
          ],
          // Submitting may be parked in a link/redirect confirmation rather
          // than performing a request. Don't keep an obscured progress ticker
          // running behind a modal or imply work before the user approves.
          if (_submitting &&
              widget.controller.busy &&
              ModalRoute.isCurrentOf(context) != false) ...[
            const SizedBox(height: 10),
            if (widget.controller.progressMessage case final progress?)
              Text(progress.render()),
            if (!ExpressiveMotion.reduce(context))
              const LinearProgressIndicator(),
          ],
          const SizedBox(height: 14),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: widget.draft,
            builder: (context, value, _) => FilledButton(
              key: const ValueKey('servers-submit-link'),
              onPressed:
                  _submitting ||
                      widget.controller.busy ||
                      value.text.trim().isEmpty
                  ? null
                  : _submit,
              child: Text(getLocalText.s('Add')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _methods() {
    return _methodGroup([
      _Method(
        key: const ValueKey('servers-link-method'),
        icon: Icons.link,
        title: getLocalText.s('From link'),
        onTap: () => setState(() => _link = true),
      ),
      _Method(
        key: const ValueKey('servers-clipboard-method'),
        icon: Icons.content_paste_rounded,
        title: getLocalText.s('Paste from clipboard'),
        onTap: () => _open(ServerImportAction.clipboard),
      ),
      if (widget.hasCamera)
        _Method(
          icon: Icons.qr_code_scanner_rounded,
          title: getLocalText.s('Scan QR code'),
          onTap: () => _open(ServerImportAction.qr),
        ),
      _Method(
        icon: Icons.extension_outlined,
        title: getLocalText.s('Community adapters'),
        onTap: () => _open(ServerImportAction.adapter),
      ),
    ]);
  }

  Widget _extraMethods() {
    return _methodGroup([
      _Method(
        icon: Icons.upload_file_outlined,
        title: getLocalText.s('Import from file…'),
        onTap: () => _open(ServerImportAction.file),
      ),
      _Method(
        icon: Icons.add_circle_outline,
        title: getLocalText.s('Add server…'),
        onTap: () => _open(ServerImportAction.manual),
      ),
      _Method(
        icon: Icons.route_outlined,
        title: getLocalText.s('Add hop chain…'),
        onTap: () => _open(ServerImportAction.chain),
      ),
      _Method(
        icon: Icons.hub_outlined,
        title: getLocalText.s('Add auto group…'),
        onTap: () => _open(ServerImportAction.group),
      ),
      _Method(
        icon: Icons.create_new_folder_outlined,
        title: getLocalText.s('New folder…'),
        onTap: () => _open(ServerImportAction.folder),
      ),
      _Method(
        icon: Icons.cloud_outlined,
        title: getLocalText.s('Get WARP'),
        onTap: () => _open(ServerImportAction.warp),
      ),
      if (widget.hasPublicServers)
        _Method(
          icon: Icons.bolt_outlined,
          title: getLocalText.s('Get Public Test Servers'),
          onTap: () => _open(ServerImportAction.publicServers),
        ),
      _Method(
        icon: widget.autoUpdateEnabled ? Icons.sync : Icons.sync_disabled,
        title: getLocalText.s('Auto-update subscriptions'),
        onTap: () => _open(ServerImportAction.autoUpdate),
        trailing: Switch(
          value: widget.autoUpdateEnabled,
          onChanged: (_) => _open(ServerImportAction.autoUpdate),
        ),
      ),
      _Method(
        icon: Icons.tune_rounded,
        title: getLocalText.s('Subscription settings…'),
        onTap: () => _open(ServerImportAction.settings),
      ),
    ]);
  }

  Widget _methodGroup(List<_Method> methods) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var index = 0; index < methods.length; index++)
        Padding(
          padding: EdgeInsets.only(bottom: index == methods.length - 1 ? 0 : 3),
          child: ExpressivePressable(
            key: methods[index].key,
            borderRadius: expressiveIslandRadius(index, methods.length),
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            onTap: methods[index].onTap,
            child: ListTile(
              leading: Icon(methods[index].icon),
              title: Text(methods[index].title),
              trailing:
                  methods[index].trailing ?? const Icon(Icons.chevron_right),
            ),
          ),
        ),
    ],
  );
}

class _Method {
  const _Method({
    this.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final Key? key;
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Widget? trailing;
}
