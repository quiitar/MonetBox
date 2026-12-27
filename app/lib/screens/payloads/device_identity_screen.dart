import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/server_list.dart';
import '../../services/haptic_service.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/payloads/catalog.dart';
import '../../services/payloads/device_profile.dart';
import '../../services/payloads/request_headers.dart';
import '../../services/subscription/subscription_identity.dart';
import '../../ui/motion/expressive_motion.dart';
import '../../widgets/blocks.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import '../../widgets/safe_bottom.dart';
import '../../widgets/user_agent_dialog.dart';
import 'payload_dialogs.dart';

class DeviceIdentityScreen extends StatefulWidget {
  const DeviceIdentityScreen({
    super.key,
    required this.initialProfile,
    required this.onSave,
    required this.loadHeaders,
    this.loadTransferProfile,
    this.fallback,
    this.subscriptionName,
  });

  factory DeviceIdentityScreen.global({Key? key}) => DeviceIdentityScreen(
    key: key,
    initialProfile: SubscriptionIdentityOverride(
      userAgent: SubscriptionIdentity.userAgentOverride,
      hwid: SubscriptionIdentity.hwid,
      sendHwid: SubscriptionIdentity.sendHwid,
      deviceOs: SubscriptionIdentity.deviceOsOverride,
      verOs: SubscriptionIdentity.verOsOverride,
      deviceModel: SubscriptionIdentity.deviceModelOverride,
    ),
    fallback: SubscriptionIdentity.exportableGlobal(),
    onSave: SubscriptionIdentity.saveProfile,
    loadHeaders: () => resolveSubscriptionIdentityHeaders(null, null),
    loadTransferProfile: () => transferableSubscriptionProfile(null, null),
  );

  final SubscriptionIdentityOverride initialProfile;
  final Future<void> Function(SubscriptionIdentityOverride) onSave;
  final Future<Map<String, String>> Function() loadHeaders;
  final Future<SubscriptionIdentityOverride> Function()? loadTransferProfile;
  final SubscriptionIdentityOverride? fallback;
  final String? subscriptionName;

  @override
  State<DeviceIdentityScreen> createState() => _DeviceIdentityScreenState();
}

enum _ProfileTransfer { copy, importProfile }

class _DeviceIdentityScreenState extends State<DeviceIdentityScreen> {
  late var _profile = widget.initialProfile;
  Future<Map<String, String>>? _headers;
  bool _expanded = false;
  bool _saving = false;
  bool _regenerationPending = false;
  _ProfileTransfer? _pendingTransfer;
  _ProfileTransfer? _completedTransfer;
  bool _highlighted = false;
  Timer? _transferTimer;
  Timer? _highlightTimer;

  bool get _busy => _saving || _pendingTransfer != null || _regenerationPending;

  @override
  void dispose() {
    _transferTimer?.cancel();
    _highlightTimer?.cancel();
    super.dispose();
  }

  void _report(String error) => showExpressiveSnack(context, error);

  Future<bool> _save(SubscriptionIdentityOverride next) async {
    if (_saving) return false;
    if (next == _profile) return true;
    setState(() => _saving = true);
    try {
      await widget.onSave(next);
      if (!mounted) return false;
      HapticService.I.onSelection();
      final hwidChanged = _profile.hwid != next.hwid;
      setState(() {
        _profile = next;
        _completedTransfer = null;
        _headers = _expanded ? widget.loadHeaders() : null;
        if (hwidChanged) _highlighted = true;
      });
      _transferTimer?.cancel();
      if (hwidChanged) {
        _highlightTimer?.cancel();
        _highlightTimer = Timer(const Duration(milliseconds: 600), () {
          if (mounted) setState(() => _highlighted = false);
        });
      }
      return true;
    } on Exception {
      if (mounted) _report(getLocalText.s('Could not save the device profile'));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(
    String label,
    String rawValue,
    String? hint,
    SubscriptionIdentityOverride Function(String) update,
  ) async {
    if (label == 'User-Agent') {
      final result = await showUserAgentDialog(
        context,
        initial: rawValue,
        hint: hint,
      );
      if (result == null || !mounted) return;
      if (!isIdentityHeaderValue(result)) {
        _report(getLocalText.s('Invalid device profile header'));
        return;
      }
      await _save(update(result));
      return;
    }
    String value = rawValue;
    String? error;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: Text(label),
          content: TextFormField(
            initialValue: rawValue,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 256,
            decoration: InputDecoration(hintText: hint, errorText: error),
            onChanged: (text) => value = text,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(getLocalText.s('Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (!isIdentityHeaderValue(value)) {
                  setDialogState(
                    () =>
                        error = getLocalText.s('Invalid device profile header'),
                  );
                } else {
                  Navigator.pop(context, value);
                }
              },
              child: Text(getLocalText.s('Save')),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) await _save(update(result));
  }

  Future<bool> _confirmImport() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(getLocalText.s('Import this device profile?')),
          content: Text(
            getLocalText.s(
              'This replaces the current profile and turns on Send HWID.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(getLocalText.s('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(getLocalText.s('Import')),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _transfer(_ProfileTransfer transfer) async {
    if (_busy) return;
    _transferTimer?.cancel();
    setState(() {
      _pendingTransfer = transfer;
      _completedTransfer = null;
    });
    try {
      if (transfer == _ProfileTransfer.copy) {
        final profile = await widget.loadTransferProfile?.call() ?? _profile;
        if (!mounted) return;
        await copyDeviceProfile(context, profile, showFeedback: false);
        if (!mounted) return;
        HapticService.I.onFetchSuccess();
      } else {
        final profile = await pasteDeviceProfile(context);
        if (!mounted || profile == null) return;
        // Import retains the existing wire behavior: an imported profile
        // sends HWID. Ask before changing it without exposing clipboard data.
        if (profile != _profile && !await _confirmImport()) return;
        if (!mounted) return;
        final saved = await _save(profile);
        if (!mounted || !saved) return;
      }
      setState(() => _completedTransfer = transfer);
      _transferTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _completedTransfer = null);
      });
    } on Exception {
      if (mounted) {
        _report(
          transfer == _ProfileTransfer.copy
              ? getLocalText.s('Could not copy the device profile')
              : getLocalText.s('Could not import the device profile'),
        );
      }
    } finally {
      if (mounted) setState(() => _pendingTransfer = null);
    }
  }

  Future<void> _regenerate() async {
    if (_busy) return;
    setState(() => _regenerationPending = true);
    try {
      final confirmed = await confirmNewDeviceHwid(
        context,
        initial: _profile.hwid.isEmpty,
      );
      if (confirmed && mounted) {
        await _save(_profile.copyWith(hwid: generateDeviceHwid()));
      }
    } finally {
      if (mounted) setState(() => _regenerationPending = false);
    }
  }

  Widget _field(
    String label,
    String value,
    String? defaultValue,
    SubscriptionIdentityOverride Function(String) update,
  ) {
    return ExpressivePressable(
      borderRadius: BorderRadius.zero,
      onTap: _busy ? null : () => _edit(label, value, defaultValue, update),
      child: ListTile(
        enabled: !_busy,
        title: Text(label),
        // The exact ID is already presented in the panel above. The row
        // remains an edit affordance, without repeating a long key.
        subtitle: label == 'x-hwid'
            ? null
            : Text(
                value.isEmpty
                    ? defaultValue?.takeNonEmpty ?? getLocalText.s('Default')
                    : value,
              ),
        trailing: const Icon(Icons.edit_outlined, size: 20),
      ),
    );
  }

  Widget _profileCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final effects = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.effects,
    );
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.subscriptionName != null) ...[
              Text(
                widget.subscriptionName!,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
            ],
            AnimatedContainer(
              duration: effects,
              curve: ExpressiveMotion.effectsCurve,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              decoration: BoxDecoration(
                color: _highlighted
                    ? colors.primaryContainer
                    : colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'x-hwid', // l10n-exempt: HTTP header name shared by every locale.
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: _highlighted
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  // Only the real identifier is selectable. The empty
                  // message can reflow naturally with larger system text.
                  if (_profile.hwid.isEmpty)
                    Text(
                      getLocalText.s('No identifier'),
                      key: const ValueKey('device-current-hwid'),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    )
                  else
                    SelectableText(
                      _profile.hwid,
                      key: const ValueKey('device-current-hwid'),
                      maxLines: 1,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.w500,
                        color: _highlighted
                            ? colors.onPrimaryContainer
                            : colors.onSurface,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _profile.hwid.isEmpty
                      ? _ProfileAction(
                          key: const ValueKey('device-generate'),
                          label: getLocalText.s('Generate'),
                          tooltip: getLocalText.s('Generate HWID'),
                          icon: Icons.add_rounded,
                          onTap: _busy ? null : _regenerate,
                          accented: true,
                        )
                      : _ProfileAction(
                          key: const ValueKey('device-copy'),
                          label: _pendingTransfer == _ProfileTransfer.copy
                              ? getLocalText.s('Loading…')
                              : _completedTransfer == _ProfileTransfer.copy
                              ? getLocalText.s('Copied')
                              : getLocalText.s('Copy'),
                          tooltip: getLocalText.s('Copy device profile'),
                          icon: _completedTransfer == _ProfileTransfer.copy
                              ? Icons.check_rounded
                              : Icons.copy_outlined,
                          onTap: _busy
                              ? null
                              : () => _transfer(_ProfileTransfer.copy),
                          pending: _pendingTransfer == _ProfileTransfer.copy,
                          confirmation:
                              _completedTransfer == _ProfileTransfer.copy
                              ? getLocalText.s('Device profile copied')
                              : null,
                          primary: true,
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ProfileAction(
                    key: const ValueKey('device-import'),
                    label: _pendingTransfer == _ProfileTransfer.importProfile
                        ? getLocalText.s('Loading…')
                        : _completedTransfer == _ProfileTransfer.importProfile
                        ? getLocalText.s('Imported')
                        : getLocalText.s(1, 'Import'),
                    tooltip: getLocalText.s('Import device profile'),
                    icon: _completedTransfer == _ProfileTransfer.importProfile
                        ? Icons.check_rounded
                        : Icons.content_paste_outlined,
                    onTap: _busy
                        ? null
                        : () => _transfer(_ProfileTransfer.importProfile),
                    pending: _pendingTransfer == _ProfileTransfer.importProfile,
                    confirmation:
                        _completedTransfer == _ProfileTransfer.importProfile
                        ? getLocalText.s('Device profile imported')
                        : null,
                  ),
                ),
              ],
            ),
            if (_profile.hwid.isNotEmpty) ...[
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _busy ? null : _regenerate,
                  label: Text(getLocalText.s('Regenerate')),
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _requestHeaders(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: _expanded,
            child: BlockRow(
              key: const ValueKey('device-request-headers'),
              title: getLocalText.s('Actual request headers'),
              leading: const Icon(Icons.code_rounded),
              trailing: AnimatedRotation(
                turns: _expanded ? .5 : 0,
                duration: ExpressiveMotion.duration(
                  context,
                  ExpressiveMotion.spatial,
                ),
                curve: ExpressiveMotion.spatialCurve,
                child: const Icon(Icons.expand_more_rounded),
              ),
              onTap: () => setState(() {
                _expanded = !_expanded;
                if (_expanded) _headers = widget.loadHeaders();
              }),
            ),
          ),
          ExpressiveExpansion(
            expanded: _expanded,
            child: FutureBuilder<Map<String, String>>(
              future: _headers,
              builder: (context, state) {
                final Widget content;
                if (state.connectionState != ConnectionState.done) {
                  // A real in-flight status, not a forever-running meter or
                  // a guessed percent. In particular, never show stale
                  // request headers while reloading after a profile edit.
                  content = Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        getLocalText.s('Loading…'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  );
                } else if (state.hasError || !state.hasData) {
                  content = Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      getLocalText.s('Could not show request headers'),
                    ),
                  );
                } else {
                  content = Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                    child: SelectableText(
                      state.data!.entries
                          .map((item) => '${item.key}: ${item.value}')
                          .join('\n'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  );
                }
                // ExpressiveExpansion owns open and close; AnimatedSize owns
                // subsequent real content-height changes after a Future resolves.
                // Reduced motion removes the height animation immediately.
                return SizedBox(
                  key: const ValueKey('device-headers-content'),
                  child: ExpressiveMotion.reduce(context)
                      ? content
                      : AnimatedSize(
                          alignment: AlignmentDirectional.topStart,
                          clipBehavior: Clip.hardEdge,
                          duration: ExpressiveMotion.quickSpatial,
                          curve: ExpressiveMotion.spatialCurve,
                          child: content,
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ExpressiveTopBar(
      title: Text(getLocalText.s('Device profile (HWID)')),
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24).withSafeBottom(context),
      children: [
        _profileCard(context),
        const SizedBox(height: 12),
        Block(
          margin: EdgeInsets.zero,
          children: [
            SwitchListTile(
              key: const ValueKey('device-send-hwid'),
              title: Text(getLocalText.s('Send HWID')),
              subtitle: Text(getLocalText.s('With subscription requests')),
              value: _profile.sendHwid,
              onChanged: _busy
                  ? null
                  : (value) {
                      HapticService.I.onSelection();
                      unawaited(
                        _save(
                          _profile.copyWith(
                            sendHwid: value,
                            hwid: value && _profile.hwid.isEmpty
                                ? generateDeviceHwid()
                                : _profile.hwid,
                          ),
                        ),
                      );
                    },
            ),
          ],
        ),
        BlockTitle(getLocalText.s('Profile fields')),
        Block(
          margin: EdgeInsets.zero,
          children: [
            _field(
              'x-hwid',
              _profile.hwid,
              null,
              (value) => _profile.copyWith(hwid: value),
            ),
            _field(
              'x-device-model',
              _profile.deviceModel,
              widget.fallback?.deviceModel,
              (value) => _profile.copyWith(deviceModel: value),
            ),
            _field(
              'x-device-os',
              _profile.deviceOs,
              widget.fallback?.deviceOs,
              (value) => _profile.copyWith(deviceOs: value),
            ),
            _field(
              'x-ver-os',
              _profile.verOs,
              widget.fallback?.verOs,
              (value) => _profile.copyWith(verOs: value),
            ),
            _field(
              'User-Agent',
              _profile.userAgent,
              widget.fallback?.userAgent,
              (value) => _profile.copyWith(userAgent: value),
            ),
          ],
        ),

        const SizedBox(height: 12),
        _requestHeaders(context),
      ],
    ),
  );
}

/// Even at large type each button occupies the same width and keeps one line.
/// Icon-over-label only at compact widths, rather than hiding or clipping text.
class _ProfileAction extends StatelessWidget {
  const _ProfileAction({
    super.key,
    required this.label,
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.pending = false,
    this.confirmation,
    this.primary = false,
    this.accented = false,
  });

  final String label;
  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;
  final bool pending;
  final String? confirmation;
  final bool primary;
  final bool accented;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.labelLarge;
    final effects = ExpressiveMotion.duration(
      context,
      ExpressiveMotion.effects,
    );
    final confirmed = confirmation != null;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        liveRegion: pending || confirmed,
        label: confirmation ?? (pending ? label : tooltip),
        child: ExpressivePressable(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          color: onTap == null
              ? colors.surfaceContainerHighest
              : confirmed || accented
              ? colors.primaryContainer
              : primary
              ? colors.secondaryContainer
              : colors.surfaceContainerHighest,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            alignment: Alignment.center,
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact =
                      constraints.maxWidth < 122 &&
                      MediaQuery.textScalerOf(context).scale(14) > 18;
                  final foreground = pending
                      ? colors.onSurfaceVariant
                      : onTap == null
                      ? colors.onSurface.withValues(alpha: .38)
                      : confirmed || accented
                      ? colors.onPrimaryContainer
                      : primary
                      ? colors.onSecondaryContainer
                      : colors.onSurface;
                  // Exit and enter occupy opposite halves of the effects
                  // window so two different glyphs/labels don't visibly ghost.
                  final leading = SizedBox.square(
                    dimension: 18,
                    child: AnimatedSwitcher(
                      duration: effects,
                      switchInCurve: Curves.linear,
                      switchOutCurve: Curves.linear,
                      transitionBuilder: (child, animation) {
                        final fade = animation.drive(
                          CurveTween(
                            curve: const Interval(
                              .48,
                              1,
                              curve: ExpressiveMotion.effectsCurve,
                            ),
                          ),
                        );
                        final isCheck =
                            child.key == const ValueKey(Icons.check_rounded);
                        return FadeTransition(
                          opacity: fade,
                          child: isCheck
                              ? ScaleTransition(
                                  scale: animation.drive(
                                    Tween(begin: .85, end: 1.0).chain(
                                      CurveTween(
                                        curve: ExpressiveMotion.spatialCurve,
                                      ),
                                    ),
                                  ),
                                  child: child,
                                )
                              : child,
                        );
                      },
                      child: Icon(
                        icon,
                        key: ValueKey(icon),
                        size: 18,
                        color: foreground,
                      ),
                    ),
                  );
                  // Both buttons reserve the same scaled line box, even
                  // when their translated labels need different fit factors.
                  final lineHeight =
                      MediaQuery.textScalerOf(context)
                          .scale(style?.fontSize ?? 14) *
                      (style?.height ?? 1.4);
                  final text = SizedBox(
                    height: lineHeight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: AnimatedSwitcher(
                        duration: effects,
                        switchInCurve: Curves.linear,
                        switchOutCurve: Curves.linear,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation.drive(
                            CurveTween(
                              curve: const Interval(
                                .48,
                                1,
                                curve: ExpressiveMotion.effectsCurve,
                              ),
                            ),
                          ),
                          child: child,
                        ),
                        child: Text(
                          label,
                          key: ValueKey(label),
                          maxLines: 1,
                          softWrap: false,
                          style: style?.copyWith(color: foreground),
                        ),
                      ),
                    ),
                  );
                  return compact
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [leading, const SizedBox(height: 2), text],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            leading,
                            const SizedBox(width: 5),
                            Flexible(child: text),
                          ],
                        );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

extension on String {
  String? get takeNonEmpty => isEmpty ? null : this;
}
