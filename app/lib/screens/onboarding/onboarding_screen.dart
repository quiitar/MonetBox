import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../main.dart';
import '../../services/haptic_service.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/url_launcher.dart';
import '../../ui/app_brand.dart';
import '../../ui/motion/expressive_motion.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import 'onboarding_appearance.dart';

/// Device-local presentation only. The owner applies appearance on completion
/// and invokes the existing importer and device-profile routes. The import
/// result describes saved sources, never that a VPN connection was tested.
///
/// The full-screen, staged layout takes inspiration from Rooni's GPLv3 Zefir
/// onboarding (Onboarding.kt at 4bf5f5a9f2211ee407fafd808e7fb41a7265988e).
/// The Flutter layout, motion and MonetBox monogram are original.
class MonetBoxOnboardingScreen extends StatefulWidget {
  const MonetBoxOnboardingScreen({
    super.key,
    required this.initialDraft,
    required this.onImport,
    required this.onComplete,
    this.sources = const OnboardingSourceSummary.empty(),
    this.onPrivacy,
    this.sendHwid,
  });

  final OnboardingAppearanceDraft initialDraft;
  final Future<OnboardingSourceSummary?> Function(
    WelcomeImportIntent intent,
    TextEditingController draft,
    ThemeData preview,
  )
  onImport;
  final Future<void> Function(OnboardingAppearanceDraft? choice) onComplete;

  /// Null means the source list is temporarily unavailable, not empty.
  final OnboardingSourceSummary? sources;
  final Future<void> Function(ThemeData preview)? onPrivacy;
  final bool? sendHwid;

  @override
  State<MonetBoxOnboardingScreen> createState() =>
      _MonetBoxOnboardingScreenState();
}

/// Method selection is presentation-only; the ordinary importer owns consent,
/// parsing and persistence. Review opens saved sources without any new request.
enum WelcomeImportIntent { clipboard, link, qr, file, adapter, review }

@immutable
class OnboardingSourceSummary {
  const OnboardingSourceSummary({
    required this.sourceCount,
    required this.nodeCount,
    required this.failedCount,
  });

  const OnboardingSourceSummary.empty()
    : sourceCount = 0,
      nodeCount = 0,
      failedCount = 0;

  final int sourceCount;
  final int nodeCount;
  final int failedCount;
}

enum _Operation { importing, privacy, completing }

class _MonetBoxOnboardingScreenState extends State<MonetBoxOnboardingScreen>
    with SingleTickerProviderStateMixin {
  static const _steps = 3;
  late OnboardingAppearanceDraft _draft = widget.initialDraft;
  late OnboardingSourceSummary? _sources = widget.sources;
  bool? _hasCamera;
  bool _shortcut = false;
  bool _moreMethods = false;
  final _link = TextEditingController();
  final _sourceConfirmation = GlobalKey();
  late final _motion = AnimationController(
    vsync: this,
    value: 1,
    duration: ExpressiveMotion.quickSpatial,
  );
  int _step = 0;
  double _direction = 1;
  bool? _reduced;
  _Operation? _busy;
  bool _failed = false;
  bool _completionDelivered = false;

  bool get _blocked => _busy != null || _completionDelivered;

  @override
  void initState() {
    super.initState();
    // Hardware capability check only; no permission or live camera starts.
    unawaited(
      UrlLauncher.hasCamera().then((hasCamera) {
        if (mounted) setState(() => _hasCamera = hasCamera);
      }),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = ExpressiveMotion.reduce(context);
    if (_reduced == null && !reduce) {
      _motion.forward(from: 0);
    } else if (reduce && _reduced != reduce) {
      _motion.value = 1;
    }
    _reduced = reduce;
  }

  @override
  void didUpdateWidget(MonetBoxOnboardingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sources != oldWidget.sources) _sources = widget.sources;
  }

  @override
  void dispose() {
    _link.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _previousStep() => _go(_step == 2 && _shortcut ? 0 : _step - 1);

  void _go(int step, {bool shortcut = false}) {
    if (_blocked || step < 0 || step >= _steps || step == _step) return;
    FocusManager.instance.primaryFocus?.unfocus();
    HapticService.I.onSelection();
    setState(() {
      _direction = step > _step ? 1 : -1;
      if (_step == 0) _shortcut = shortcut;
      _step = step;
      _failed = false;
    });
    if (_reduced ?? false) {
      _motion.value = 1;
    } else {
      _motion.forward(from: 0);
    }
  }

  Future<void> _perform(
    _Operation operation,
    Future<void> Function() task,
  ) async {
    if (_blocked) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = operation;
      _failed = false;
    });
    try {
      await task();
    } catch (_) {
      // Links may include private tokens. Do not copy exception strings into
      // onboarding, telemetry, snackbars or logs.
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _import(WelcomeImportIntent intent) =>
      _perform(_Operation.importing, () async {
        final result = await widget.onImport(intent, _link, _previewTheme());
        if (result == null || !mounted) return;
        // The child owns draft clearing on actual addition; cancel and Back
        // preserve exactly what was entered there in this in-memory controller.
        final prior = _sources;
        setState(() => _sources = result);
        if (result.sourceCount == 0 ||
            (prior?.sourceCount == result.sourceCount &&
                prior?.nodeCount == result.nodeCount &&
                prior?.failedCount == result.failedCount)) {
          return;
        }
        HapticService.I.onSelection();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = _sourceConfirmation.currentContext;
          if (!mounted || target == null || _step != 2) return;
          unawaited(
            Scrollable.ensureVisible(
              target,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
              duration: ExpressiveMotion.duration(
                target,
                ExpressiveMotion.quickSpatial,
              ),
              curve: ExpressiveMotion.effectsCurve,
            ),
          );
        });
      });

  Future<void> _openPrivacy() => _perform(_Operation.privacy, () async {
    await widget.onPrivacy?.call(_previewTheme());
  });

  Future<void> _complete({required bool skip}) =>
      _perform(_Operation.completing, () async {
        await widget.onComplete(skip ? null : _draft);
        if (mounted) {
          // The owner normally removes the screen. In the brief frame before
          // removal no second completion callback should be accepted.
          setState(() => _completionDelivered = true);
        }
      });

  ThemeData _previewTheme() => themeNotifier.previewTheme(
    appearance: _draft.appearance,
    dynamicColor: _draft.dynamicColor,
    accentPreset: _draft.accentPreset,
    platformBrightness: MediaQuery.platformBrightnessOf(context),
  );

  @override
  Widget build(BuildContext context) {
    final preview = _previewTheme();
    // ThemeData interpolation can pass through unreadable foreground/background
    // pairs when brightness or wallpaper colors change. Apply the pair atomically.
    return Theme(
      data: preview,
      child: Builder(
        builder: (context) => PopScope<Object?>(
          canPop: _step == 0 && !_blocked,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _step > 0) _previousStep();
          },
          child: Scaffold(
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth >= 720 && _step == 0;
                  final compact = box.maxHeight < 460;
                  final horizontal = box.maxWidth < 360 ? 16.0 : 24.0;
                  final footer = _footer(context);
                  final body = _body(
                    context,
                    wide: wide,
                    inline: compact ? footer : null,
                  );
                  return Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 900 : 520),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          horizontal,
                          8,
                          horizontal,
                          8,
                        ),
                        child: Column(
                          children: [
                            _header(context),
                            Expanded(
                              child: ClipRect(
                                child: AnimatedBuilder(
                                  animation: _motion,
                                  child: body,
                                  builder: (context, child) {
                                    final progress = _motion.value;
                                    final sign =
                                        Directionality.of(context) ==
                                            TextDirection.rtl
                                        ? -1
                                        : 1;
                                    final spatial = ExpressiveMotion
                                        .spatialCurve
                                        .transform(progress);
                                    final effect = ExpressiveMotion.effectsCurve
                                        .transform(progress);
                                    return Opacity(
                                      opacity: .68 + .32 * effect,
                                      alwaysIncludeSemantics: true,
                                      child: Transform.translate(
                                        offset: Offset(
                                          sign *
                                              _direction *
                                              12 *
                                              (1 - spatial),
                                          0,
                                        ),
                                        transformHitTests: false,
                                        child: child,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            if (!compact) ...[
                              const SizedBox(height: 8),
                              footer,
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        if (_step > 0)
          ExpressiveIconButton(
            key: const ValueKey('onboarding-back'),
            icon: const BackButtonIcon(),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: _blocked ? null : _previousStep,
          )
        else
          const SizedBox(width: 48, height: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Semantics(
            liveRegion: true,
            label: getLocalText.s('Step %1\$d of %2\$d', _step + 1, _steps),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  for (var index = 0; index < _steps; index++) ...[
                    if (index > 0) const SizedBox(width: 5),
                    Expanded(
                      child: AnimatedContainer(
                        duration: ExpressiveMotion.duration(
                          context,
                          ExpressiveMotion.effects,
                        ),
                        height: 5,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: index <= _step
                              ? cs.primary
                              : cs.surfaceContainerHighest,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          key: const ValueKey('onboarding-skip'),
          onPressed: _blocked ? null : () => _complete(skip: true),
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
          child: Text(getLocalText.s('Skip')),
        ),
      ],
    );
  }

  Widget _body(
    BuildContext context, {
    required bool wide,
    Widget? inline,
  }) => LayoutBuilder(
    builder: (context, viewport) {
      final children = <Widget>[
        switch (_step) {
          0 => _welcome(context, wide: wide),
          1 => _appearance(context),
          _ => _source(context),
        },
        if (inline != null) ...[const SizedBox(height: 20), inline],
      ];
      return SingleChildScrollView(
        key: ValueKey('onboarding-page-$_step'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.symmetric(
          vertical: 16,
        ), // bottom-inset: handled — outer SafeArea and footer reserve the system inset.
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(0.0, viewport.maxHeight - 32),
          ),
          child: Align(
            alignment: _step == 0
                ? Alignment.center
                : AlignmentDirectional.topCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      );
    },
  );

  // Use smaller *base* display roles on a narrow, enlarged-text viewport.
  // The operating system's TextScaler remains intact for every text element.
  bool _narrowLargeText(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 360 &&
      MediaQuery.textScalerOf(context).scale(16) > 20;

  Widget _welcome(BuildContext context, {required bool wide}) {
    final narrowLargeText = _narrowLargeText(context);
    final text = Column(
      children: [
        _heading(
          context,
          title: kAppName,
          subtitle: getLocalText.s('Your route. Your rules.'),
          large: true,
        ),
        const SizedBox(height: 12),
        Text(
          getLocalText.s(
            'Choose how your app looks, add your own servers, and connect when you are ready.',
          ),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    final emblem = Center(
      child: RepaintBoundary(
        child: ExcludeSemantics(
          child: SizedBox.square(
            dimension: wide ? 192 : (narrowLargeText ? 108 : 168),
            child: CustomPaint(
              painter: _BrandEmblem(
                Theme.of(context).colorScheme.primaryContainer,
                Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
          ),
        ),
      ),
    );
    if (wide) {
      return Row(
        children: [
          Expanded(child: emblem),
          const SizedBox(width: 32),
          Expanded(child: text),
        ],
      );
    }
    return Column(
      children: [
        emblem,
        SizedBox(height: narrowLargeText ? 18 : 28),
        text,
      ],
    );
  }

  Widget _appearance(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _heading(
        context,
        title: getLocalText.s('Make it yours'),
        subtitle: getLocalText.s(
          'Your appearance is saved when you finish. You can change it later.',
        ),
      ),
      const SizedBox(height: 20),
      OnboardingAppearanceStep(
        draft: _draft,
        onChanged: (draft) {
          if (_blocked) return;
          setState(() => _draft = draft);
        },
      ),
    ],
  );

  Widget _source(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final summary = _sources;
    final ready = (summary?.nodeCount ?? 0) > 0;
    final hasSources = (summary?.sourceCount ?? 0) > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          context,
          title: getLocalText.s('Servers'),
          subtitle: getLocalText.s('Subscription or server'),
        ),
        const SizedBox(height: 16),
        if (hasSources) ...[
          Semantics(
            key: _sourceConfirmation,
            liveRegion: true,
            child: Material(
              color: ready ? cs.primaryContainer : cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(
                          ready
                              ? Icons.check_circle_outline
                              : Icons.info_outline,
                          color: ready
                              ? cs.onPrimaryContainer
                              : cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            ready
                                ? getLocalText.plural(
                                    '%d servers saved',
                                    summary?.nodeCount ?? 0,
                                  )
                                : getLocalText.s(
                                    'Source saved, no servers loaded',
                                  ),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: ready
                                      ? cs.onPrimaryContainer
                                      : cs.onSurface,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      ready
                          ? getLocalText.s('Connection has not been tested.')
                          : getLocalText.s('Review the saved source to retry.'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: ready
                            ? cs.onPrimaryContainer
                            : cs.onSurfaceVariant,
                      ),
                    ),
                    if (ready && (summary?.failedCount ?? 0) > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          getLocalText.s('Some sources need attention.'),
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: cs.onPrimaryContainer),
                        ),
                      ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        key: const ValueKey('onboarding-review-sources'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          foregroundColor: ready
                              ? cs.onPrimaryContainer
                              : cs.primary,
                        ),
                        onPressed: _blocked
                            ? null
                            : () => _import(WelcomeImportIntent.review),
                        child: Text(getLocalText.s('Review saved sources')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ] else if (summary == null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              getLocalText.s('Checking saved sources…'),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey('onboarding-review-sources'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: _blocked
                  ? null
                  : () => _import(WelcomeImportIntent.review),
              child: Text(getLocalText.s('Review saved sources')),
            ),
          ),
          const SizedBox(height: 8),
        ],
        // Existing global profile, not a separate onboarding toggle. Its
        // settings may be reviewed before any of the import methods is opened.
        ExpressivePressable(
          key: const ValueKey('onboarding-privacy'),
          onTap: widget.onPrivacy == null || _blocked ? null : _openPrivacy,
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(22),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Icon(Icons.fingerprint_rounded, color: cs.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.sendHwid == null
                            ? getLocalText.s('Device profile (HWID)')
                            : getLocalText.s('Device profile'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (widget.sendHwid != null)
                        Text(
                          widget.sendHwid!
                              ? getLocalText.s('Send HWID: On')
                              : getLocalText.s('Send HWID: Off'),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
                if (widget.onPrivacy != null)
                  const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const ValueKey('onboarding-clipboard'),
          icon: const Icon(Icons.content_paste_rounded),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 56),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            backgroundColor: hasSources ? cs.secondaryContainer : null,
            foregroundColor: hasSources ? cs.onSecondaryContainer : null,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
          ),
          onPressed: _blocked
              ? null
              : () => _import(WelcomeImportIntent.clipboard),
          label: Text(
            getLocalText.s('Paste from clipboard'),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 8),
        _importMethod(
          context,
          key: 'manual-link',
          label: getLocalText.s('Enter link manually'),
          icon: Icons.link_rounded,
          action: WelcomeImportIntent.link,
          radius: expressiveIslandRadius(0, _hasCamera == true ? 2 : 1),
        ),
        if (_hasCamera == true) ...[
          const SizedBox(height: 3),
          _importMethod(
            context,
            key: 'qr',
            label: getLocalText.s('Scan QR code'),
            icon: Icons.qr_code_scanner_rounded,
            action: WelcomeImportIntent.qr,
            radius: expressiveIslandRadius(1, 2),
          ),
        ],
        const SizedBox(height: 8),
        TextButton.icon(
          key: const ValueKey('onboarding-other-methods'),
          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: _blocked
              ? null
              : () => setState(() => _moreMethods = !_moreMethods),
          icon: AnimatedRotation(
            turns: _moreMethods ? .5 : 0,
            duration: ExpressiveMotion.duration(
              context,
              ExpressiveMotion.effects,
            ),
            child: const Icon(Icons.expand_more_rounded),
          ),
          label: Text(getLocalText.s('Other import methods')),
        ),
        ExpressiveExpansion(
          expanded: _moreMethods,
          child: Column(
            children: [
              _importMethod(
                context,
                key: 'file',
                label: getLocalText.s('Import from file…'),
                icon: Icons.upload_file_outlined,
                action: WelcomeImportIntent.file,
                radius: expressiveIslandRadius(0, 2),
              ),
              const SizedBox(height: 3),
              _importMethod(
                context,
                key: 'adapter',
                label: getLocalText.s('Community adapters'),
                icon: Icons.extension_outlined,
                action: WelcomeImportIntent.adapter,
                radius: expressiveIslandRadius(1, 2),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _importMethod(
    BuildContext context, {
    required String key,
    required String label,
    required IconData icon,
    required WelcomeImportIntent action,
    required BorderRadius radius,
  }) => ExpressivePressable(
    key: ValueKey('onboarding-$key'),
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    borderRadius: radius,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    onTap: _blocked ? null : () => _import(action),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Icon(icon),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    ),
  );

  Widget _heading(
    BuildContext context, {
    required String title,
    required String subtitle,
    bool large = false,
  }) {
    final theme = Theme.of(context);
    final narrowLargeText = _narrowLargeText(context);
    return Column(
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: narrowLargeText
                ? theme.textTheme.headlineSmall
                : large
                ? theme.textTheme.displaySmall
                : theme.textTheme.headlineMedium,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style:
              (narrowLargeText
                      ? theme.textTheme.bodyMedium
                      : theme.textTheme.bodyLarge)
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _footer(BuildContext context) {
    final theme = Theme.of(context);
    Widget primary(String key, String text, VoidCallback? action) =>
        FilledButton(
          key: ValueKey('onboarding-$key'),
          onPressed: action,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 56),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          child: Text(text, textAlign: TextAlign.center),
        );

    Widget secondary(String key, String text, VoidCallback? action) =>
        OutlinedButton(
          key: ValueKey('onboarding-$key'),
          onPressed: action,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          child: Text(text, textAlign: TextAlign.center),
        );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_failed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  getLocalText.s('Something went wrong. Please try again.'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ),
          if (_step == 0) ...[
            primary(
              'next',
              getLocalText.s('Set up'),
              _blocked ? null : () => _go(1),
            ),
            const SizedBox(height: 6),
            secondary(
              'quick-subscription',
              getLocalText.s('I already have a subscription'),
              _blocked ? null : () => _go(2, shortcut: true),
            ),
          ] else if (_step == 1) ...[
            primary(
              'next',
              getLocalText.s('Continue'),
              _blocked ? null : () => _go(2),
            ),
            const SizedBox(height: 6),
            TextButton(
              key: const ValueKey('onboarding-keep-appearance'),
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: _blocked
                  ? null
                  : () {
                      setState(() => _draft = widget.initialDraft);
                      _go(2);
                    },
              child: Text(getLocalText.s('Keep current appearance')),
            ),
          ] else if ((_sources?.sourceCount ?? 0) > 0)
            primary(
              'finish',
              getLocalText.s('Go to home'),
              _blocked ? null : () => _complete(skip: false),
            )
          else
            secondary(
              'finish',
              _sources == null
                  ? getLocalText.s('Finish setup')
                  : getLocalText.s('Skip import'),
              _blocked ? null : () => _complete(skip: false),
            ),
        ],
      ),
    );
  }
}

/// Theme-tinted version of our own MonetBox routing monogram from
/// docs/branding/monetbox.svg, on a softly scalloped expressive surface.
class _BrandEmblem extends CustomPainter {
  const _BrandEmblem(this.container, this.ink);

  final Color container;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    const samples = 64;
    const step = 2 * math.pi / samples;
    final shape = Path();
    final points = [
      for (var i = 0; i < samples; i++)
        () {
          final theta = i * step;
          final x = math.cos(theta);
          final y = math.sin(theta);
          final r = .934 + .048 * math.cos(8 * theta);
          final dr = -.384 * math.sin(8 * theta);
          return (
            point: center + Offset(r * x, r * y) * radius,
            tangent:
                Offset(dr * x - r * y, dr * y + r * x) * (radius * step / 3),
          );
        }(),
    ];
    shape.moveTo(points.first.point.dx, points.first.point.dy);
    for (var i = 0; i < samples; i++) {
      final current = points[i];
      final next = points[(i + 1) % samples];
      final a = current.point + current.tangent;
      final b = next.point - next.tangent;
      shape.cubicTo(a.dx, a.dy, b.dx, b.dy, next.point.dx, next.point.dy);
    }
    canvas.drawPath(shape..close(), Paint()..color = container);
    canvas.save();
    final scale = size.shortestSide / 108;
    canvas.translate(
      (size.width - 108 * scale) / 2,
      (size.height - 108 * scale) / 2,
    );
    canvas.scale(scale);
    final mark = Path()
      ..moveTo(33, 67)
      ..lineTo(33, 42)
      ..quadraticBezierTo(33, 34.8, 39.2, 40)
      ..lineTo(54, 53)
      ..lineTo(68.8, 40)
      ..quadraticBezierTo(75, 34.8, 75, 42)
      ..lineTo(75, 67);
    canvas.drawPath(
      mark,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final x in [33.0, 75.0]) {
      canvas.drawCircle(Offset(x, 67), 7.2, Paint()..color = ink);
      canvas.drawCircle(Offset(x, 67), 3, Paint()..color = container);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BrandEmblem oldDelegate) =>
      container != oldDelegate.container || ink != oldDelegate.ink;
}
