import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../models/server_list.dart';
import '../../models/theme_feedback.dart';
import '../../services/haptic_service.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/payloads/catalog.dart';
import '../../services/payloads/device_profile.dart';
import '../../services/payloads/request_headers.dart';
import '../../services/subscription/subscription_identity.dart';
import '../../services/theme_studio/theme_feedback_dispatcher.dart'
    show ThemeFeedbackActivation, ThemeFeedbackDispatcher;
import '../../ui/motion/expressive_motion.dart';
import '../../ui/theme/theme_feedback_scope.dart';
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

/// Device transfer/edit is asynchronous. Keep the original Material click
/// for unowned actions, but deliver a custom cue only after real success and
/// only within the still-current, visible local activation. Confirmation
/// dialogs are a fresh accepted input; re-arm only the same profile/route.
final class _DeviceFeedbackIntent {
  _DeviceFeedbackIntent._(
    this.action,
    this.stock,
    this.scope,
    this.activation,
    this.approved,
    this.ownerRoute,
  );

  final ThemeFeedbackAction action;
  final ThemeFeedbackCue stock;
  final ThemeFeedbackScope? scope;
  final Object? activation;
  final bool approved;
  final ModalRoute<dynamic>? ownerRoute;
  Object? _routeToken;
  int? _generation;
  bool _owned = true;
  bool _legacyHapticAllowed = false;
  ThemeFeedbackActivation? _receipt;

  static _DeviceFeedbackIntent begin(
    BuildContext context,
    ThemeFeedbackAction action,
    ThemeFeedbackCue stock,
  ) {
    final scope = ThemeFeedbackScope.maybeOf(context);
    ThemeFeedbackDispatcher? dispatcher;
    var legacyClick = false;
    if (scope != null && !scope.silent) {
      try {
        scope.refresh!(context);
        final candidate = scope.dispatcher!;
        if (candidate.session.visible) {
          dispatcher = candidate;
          // With no approved proposal, stock sound and haptic are independent.
          // A muted success haptic must not move the ordinary Material click
          // into a delayed native delivery or drop it with an expired receipt.
          final custom =
              candidate.session.activeProposal != null &&
              candidate.ownsAction(action, stock: stock);
          legacyClick =
              !custom && candidate.session.environment.soundMasterEnabled;
        }
      } catch (_) {
        dispatcher = null;
        legacyClick = false;
        scope.dispatcher?.cancelPending();
      }
    }
    if (scope != null) {
      try {
        if (legacyClick) {
          unawaited(Feedback.forTap(context).catchError((Object _) {}));
        } else {
          // Preserve the accepted accessibility event without a duplicate
          // click on custom, silent or denied paths.
          context.findRenderObject()?.sendSemanticsEvent(
            const TapSemanticEvent(),
          );
        }
      } catch (_) {
        // Feedback must never block the actual device action.
      }
    }
    final session = dispatcher?.session;
    final intent = _DeviceFeedbackIntent._(
      action,
      stock,
      scope,
      session?.activationToken,
      session?.approved ?? false,
      ModalRoute.of(context),
    );
    if (dispatcher != null) intent._arm(dispatcher);
    return intent;
  }

  void _arm(ThemeFeedbackDispatcher dispatcher) {
    final session = dispatcher.session;
    _routeToken = session.routeToken;
    _generation = dispatcher.generation;
    _legacyHapticAllowed = session.environment.hapticMasterEnabled;
    try {
      _owned =
          session.activeProposal != null &&
          dispatcher.ownsAction(action, stock: stock);
      // Mint the one-shot receipt now, never at the I/O result. Its monotonic
      // deadline is enforced again in dispatch and native delivery.
      _receipt = _owned ? dispatcher.begin(action, stock: stock) : null;
    } catch (_) {
      dispatcher.cancelPending();
      _generation = null;
      _receipt = null;
    }
  }

  ThemeFeedbackDispatcher? _current(
    BuildContext context, {
    required bool confirming,
  }) {
    if (!context.mounted ||
        scope == null ||
        scope!.silent ||
        !identical(ModalRoute.of(context), ownerRoute)) {
      return null;
    }
    final current = ThemeFeedbackScope.maybeOf(context);
    final dispatcher = current?.dispatcher;
    if (dispatcher == null || !identical(dispatcher, scope!.dispatcher)) {
      return null;
    }
    try {
      current!.refresh!(context);
      final session = dispatcher.session;
      if (!session.visible ||
          session.activationToken != activation ||
          session.approved != approved) {
        return null;
      }
      // A genuine confirmation returns to the same owning ModalRoute; that
      // route may acquire a fresh surface token after the dialog is popped.
      if (!confirming &&
          (session.routeToken != _routeToken ||
              dispatcher.generation != _generation)) {
        return null;
      }
      return dispatcher;
    } catch (_) {
      dispatcher.cancelPending();
      return null;
    }
  }

  void afterConfirmation(BuildContext context) {
    if (scope == null) return;
    final dispatcher = _current(context, confirming: true);
    if (dispatcher == null) {
      _generation = null;
      _receipt = null;
      return;
    }
    // The returned affirmative input is fresh; re-arm before onSave, not
    // after it, so a slow write cannot resurrect the user's earlier gesture.
    _arm(dispatcher);
  }

  void complete(BuildContext context, VoidCallback legacyHaptic) {
    if (!context.mounted) return;
    if (scope == null) {
      if (ThemeFeedbackScope.maybeOf(context) == null) legacyHaptic();
      return;
    }
    final dispatcher = _current(context, confirming: false);
    if (dispatcher == null) return;
    if (!_owned) {
      if (_legacyHapticAllowed) legacyHaptic();
      return;
    }
    final receipt = _receipt;
    _receipt = null;
    if (receipt != null) unawaited(dispatcher.dispatch(receipt));
  }
}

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
    if (_busy) return;
    final intent = _DeviceFeedbackIntent.begin(
      context,
      ThemeFeedbackAction.settingsGeneric,
      ThemeFeedbackStockCues.selectionWithClick,
    );
    Future<void> commit(SubscriptionIdentityOverride next) async {
      if (!mounted || next == _profile) return;
      intent.afterConfirmation(context);
      if (await _save(next) && mounted) {
        intent.complete(context, HapticService.I.onSelection);
      }
    }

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
      await commit(update(result));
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
    if (result != null && mounted) await commit(update(result));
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
    final copying = transfer == _ProfileTransfer.copy;
    final intent = _DeviceFeedbackIntent.begin(
      context,
      copying
          ? ThemeFeedbackAction.deviceCopyHwid
          : ThemeFeedbackAction.deviceImportHwid,
      copying
          ? ThemeFeedbackCue(
              sound: ThemeFeedbackStockCues.materialTap.sound,
              haptic: ThemeFeedbackStockCues.lightImpact.haptic,
            )
          : ThemeFeedbackStockCues.selectionWithClick,
    );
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
        intent.complete(context, HapticService.I.onFetchSuccess);
      } else {
        final profile = await pasteDeviceProfile(context);
        if (!mounted || profile == null) return;
        // Import retains the existing wire behavior: an imported profile
        // sends HWID. Ask before changing it without exposing clipboard data.
        final changed = profile != _profile;
        if (changed && !await _confirmImport()) return;
        if (!mounted) return;
        intent.afterConfirmation(context);
        final saved = await _save(profile);
        if (!mounted || !saved) return;
        if (changed) intent.complete(context, HapticService.I.onSelection);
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
    final intent = _DeviceFeedbackIntent.begin(
      context,
      ThemeFeedbackAction.deviceRegenerateHwid,
      ThemeFeedbackStockCues.selectionWithClick,
    );
    setState(() => _regenerationPending = true);
    try {
      final confirmed = await confirmNewDeviceHwid(
        context,
        initial: _profile.hwid.isEmpty,
      );
      if (confirmed && mounted) {
        intent.afterConfirmation(context);
        final saved = await _save(
          _profile.copyWith(hwid: generateDeviceHwid()),
        );
        if (saved && mounted) {
          intent.complete(context, HapticService.I.onSelection);
        }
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
      feedbackManagedByOwner: true,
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
      animationDuration: Duration.zero,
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
                color: colors.surfaceContainerLow,
                // Feedback decorates the field; keep its content/background
                // pairing stable at every frame instead of tweening both.
                border: Border.all(
                  color: _highlighted ? colors.primary : Colors.transparent,
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'x-hwid', // l10n-exempt: HTTP header name shared by every locale.
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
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
                      textDirection: TextDirection.ltr,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.w500,
                        color: colors.onSurface,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final copy = _profile.hwid.isEmpty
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
                      );
                final importAction = _ProfileAction(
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
                );
                // Reserve the longest real label, including confirmation and
                // pending states, to keep tap targets in place after copying.
                final half = (constraints.maxWidth - 8) / 2;
                final requiredWidth = _measureProfileLabels(context).$1 + 45;
                if (half < requiredWidth) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [copy, const SizedBox(height: 8), importAction],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: copy),
                    const SizedBox(width: 8),
                    Expanded(child: importAction),
                  ],
                );
              },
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
                    enableFeedback: ThemeFeedbackScope.maybeOf(context) == null
                        ? null
                        : false,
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
      animationDuration: Duration.zero,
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
              feedbackManagedByOwner: true,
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
              onTap: () {
                ThemeFeedbackScope.recordAccepted(
                  context,
                  ThemeFeedbackAction.deviceHeadersExpand,
                  stock: ThemeFeedbackStockCues.materialTap,
                  legacyMaterialTap: true,
                );
                setState(() {
                  _expanded = !_expanded;
                  if (_expanded) _headers = widget.loadHeaders();
                });
              },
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
              enableFeedback: ThemeFeedbackScope.maybeOf(context) == null
                  ? null
                  : false,
              onChanged: _busy
                  ? null
                  : (value) {
                      if (_busy || value == _profile.sendHwid) return;
                      final intent = _DeviceFeedbackIntent.begin(
                        context,
                        ThemeFeedbackAction.settingsGeneric,
                        ThemeFeedbackStockCues.selectionWithClick,
                      );
                      unawaited(
                        _save(
                          _profile.copyWith(
                            sendHwid: value,
                            hwid: value && _profile.hwid.isEmpty
                                ? generateDeviceHwid()
                                : _profile.hwid,
                          ),
                        ).then((saved) {
                          if (saved && context.mounted) {
                            intent.complete(
                              context,
                              HapticService.I.onSelection,
                            );
                          }
                        }),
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

/// Measure the real translated action states at the user's full text scale.
/// Both buttons reserve the maximum wrapped height so brief feedback never
/// rearranges the neighboring control.
(double, double) _measureProfileLabels(
  BuildContext context, {
  double maxWidth = double.infinity,
}) {
  final style = Theme.of(context).textTheme.labelLarge;
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
  );
  var width = 0.0;
  var height = 0.0;
  try {
    for (final label in [
      getLocalText.s('Generate'),
      getLocalText.s('Copy'),
      getLocalText.s('Copied'),
      getLocalText.s('Loading…'),
      getLocalText.s(1, 'Import'),
      getLocalText.s('Imported'),
    ]) {
      painter.text = TextSpan(text: label, style: style);
      painter.layout(maxWidth: maxWidth);
      if (painter.width > width) width = painter.width;
      if (painter.height > height) height = painter.height;
    }
    return (width.ceilToDouble(), height.ceilToDouble());
  } finally {
    painter.dispose();
  }
}

/// Layout, not text shrink, makes the device actions fit.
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
          feedbackManagedByOwner: true,
          borderRadius: BorderRadius.circular(999),
          // State ink and its background are changed together.
          surfaceAnimationDuration: Duration.zero,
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
                      constraints.maxWidth <
                      _measureProfileLabels(context).$1 + 24;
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
                  final textWidth = (constraints.maxWidth - (compact ? 0 : 23))
                      .clamp(1.0, double.infinity)
                      .toDouble();
                  final metrics = _measureProfileLabels(
                    context,
                    maxWidth: textWidth,
                  );
                  final text = SizedBox(
                    width: metrics.$1,
                    height: metrics.$2,
                    child: Center(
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
                          textAlign: TextAlign.center,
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
