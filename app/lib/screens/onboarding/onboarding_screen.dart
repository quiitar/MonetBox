import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../main.dart';
import '../../services/haptic_service.dart';
import '../../services/l10n/locale_controller.dart';
import '../../ui/app_brand.dart';
import '../../ui/motion/expressive_motion.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import 'onboarding_appearance.dart';

/// Device-local presentation only. The owner applies appearance on completion
/// and invokes the existing importer and device-profile routes. A true import
/// result means a source was stored, never that a VPN connection was tested.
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
    this.hasSource,
    this.onPrivacy,
    this.sendHwid,
  });

  final OnboardingAppearanceDraft initialDraft;
  final Future<bool> Function(String link) onImport;
  final Future<void> Function(OnboardingAppearanceDraft? choice) onComplete;

  /// Null means that the source list is temporarily unavailable.
  final bool? hasSource;
  final Future<void> Function()? onPrivacy;
  final bool? sendHwid;

  @override
  State<MonetBoxOnboardingScreen> createState() =>
      _MonetBoxOnboardingScreenState();
}

enum _Operation { importing, privacy, completing }

class _MonetBoxOnboardingScreenState extends State<MonetBoxOnboardingScreen>
    with SingleTickerProviderStateMixin {
  static const _steps = 3;
  late OnboardingAppearanceDraft _draft = widget.initialDraft;
  late bool _hasSource = widget.hasSource ?? false;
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
    if (widget.hasSource != null && widget.hasSource != oldWidget.hasSource) {
      _hasSource = widget.hasSource!;
    }
  }

  @override
  void dispose() {
    _link.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _go(int step) {
    if (_blocked || step < 0 || step >= _steps || step == _step) return;
    FocusManager.instance.primaryFocus?.unfocus();
    HapticService.I.onSelection();
    setState(() {
      _direction = step > _step ? 1 : -1;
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

  Future<void> _import({bool useDraft = true}) => _perform(
    _Operation.importing,
    () async {
      final result = await widget.onImport(useDraft ? _link.text.trim() : '');
      if (result && mounted) {
        setState(() {
          _hasSource = true;
          if (useDraft) _link.clear();
        });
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
      }
    },
  );

  Future<void> _openPrivacy() => _perform(_Operation.privacy, () async {
    await widget.onPrivacy?.call();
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

  @override
  Widget build(BuildContext context) {
    final preview = themeNotifier.previewTheme(
      appearance: _draft.appearance,
      dynamicColor: _draft.dynamicColor,
      accentPreset: _draft.accentPreset,
      platformBrightness: MediaQuery.platformBrightnessOf(context),
    );
    return AnimatedTheme(
      data: preview,
      duration: ExpressiveMotion.duration(context, ExpressiveMotion.effects),
      curve: ExpressiveMotion.effectsCurve,
      child: Builder(
        builder: (context) => PopScope<Object?>(
          canPop: _step == 0 && !_blocked,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _step > 0) _go(_step - 1);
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
            onPressed: _blocked ? null : () => _go(_step - 1),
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

  Widget _body(BuildContext context, {required bool wide, Widget? inline}) =>
      LayoutBuilder(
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
            padding: const EdgeInsets.symmetric(vertical: 16), // bottom-inset: handled — outer SafeArea and footer reserve the system inset.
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
    final text = _heading(
      context,
      title: getLocalText.s('Welcome to %s', kAppName),
      subtitle: getLocalText.s(
        'Choose how your app looks, add your own servers, and connect when you are ready.',
      ),
      large: true,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_narrowLargeText(context)) ...[
          Center(
            child: ExcludeSemantics(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Icon(
                    Icons.link_rounded,
                    size: 32,
                    color: cs.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        _heading(
          context,
          title: getLocalText.s('Bring your own servers'),
          subtitle: getLocalText.s(
            'Add a subscription or a direct server link to get online.',
          ),
        ),
        const SizedBox(height: 20),
        if (_hasSource) ...[
          Semantics(
            key: _sourceConfirmation,
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.secondaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: cs.onSecondaryContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          getLocalText.s('Source added'),
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: cs.onSecondaryContainer),
                        ),
                        Text(
                          getLocalText.s(
                            'Saved in Servers. Connection has not been tested.',
                          ),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cs.onSecondaryContainer),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        // Identity is opt-in/out using the existing profile, not a second HWID
        // toggle. Show this before the link; never alter request headers here.
        ExpressivePressable(
          key: const ValueKey('onboarding-privacy'),
          onTap: widget.onPrivacy == null || _blocked ? null : _openPrivacy,
          color: cs.surfaceContainerLow,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.fingerprint_rounded, color: cs.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      getLocalText.s('Device profile (HWID)'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    if (widget.sendHwid != null) ...[
                      Text(
                        widget.sendHwid!
                            ? getLocalText.s('Send HWID: On')
                            : getLocalText.s('Send HWID: Off'),
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      getLocalText.s(
                        'Review Send HWID and request headers before adding a subscription.',
                      ),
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
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainer,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(
                child: Text(
                  getLocalText.s('Subscription URL or proxy link'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              const SizedBox(height: 8),
              Semantics(
                label: getLocalText.s('Subscription URL or proxy link'),
                child: TextField(
                  key: const ValueKey('onboarding-link'),
                  controller: _link,
                  readOnly: _blocked,
                  canRequestFocus: !_blocked,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  maxLines: 2,
                  minLines: 1,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.link),
                    filled: true,
                    fillColor: cs.surfaceContainerLowest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: cs.outlineVariant),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                getLocalText.s(
                  'You will review the import before saving. QR, files and community adapters are also available.',
                ),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _link,
                builder: (context, input, _) {
                  if (input.text.trim().isEmpty) return const SizedBox.shrink();
                  return Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      key: const ValueKey('onboarding-other-methods'),
                      onPressed: _blocked
                          ? null
                          : () => _import(useDraft: false),
                      child: Text(getLocalText.s('Other import methods')),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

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
          if (_step < 2)
            primary(
              'next',
              getLocalText.s('Continue'),
              _blocked ? null : () => _go(_step + 1),
            )
          else
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _link,
              builder: (context, input, _) {
                final importLabel = input.text.trim().isEmpty
                    ? getLocalText.s('Add servers')
                    : getLocalText.s('Review subscription');
                final finish = getLocalText.s('Finish setup');
                final doImport = _blocked ? null : () => _import();
                final complete = _blocked ? null : () => _complete(skip: false);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_hasSource) ...[
                      primary('finish', finish, complete),
                      const SizedBox(height: 6),
                      secondary('import', importLabel, doImport),
                    ] else ...[
                      primary('import', importLabel, doImport),
                      const SizedBox(height: 6),
                      secondary('finish', finish, complete),
                    ],
                  ],
                );
              },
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
