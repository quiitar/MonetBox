import 'dart:async';

import 'package:flutter/material.dart';

import '../../../controllers/home_controller.dart';
import '../../../controllers/subscription_controller.dart';
import '../../../models/home_state.dart';
import '../../../models/home_design.dart';
import '../../../models/theme_feedback.dart';
import '../../../services/format_utils.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../services/settings_storage.dart';
import '../../../services/traffic_profiler.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../ui/theme/client_design.dart';
import '../../../ui/theme/expressive_theme_extension.dart';
import '../../../widgets/expressive/expressive_theme.dart';
import '../../stats_screen.dart';

/// Полоса трафика под статус-чипом на главном экране: ↑/↓ накопленный объём за
/// сессию или текущая скорость (§800), число активных соединений,
/// global-recording индикатор профайлера (§044) и uptime.
/// §800 — короткий тап по левой части (↑/↓) переключает объём ↔ скорость
/// (режим сохраняется); короткий тап по правой части (соединения, серверы,
/// время — всё правее ↓) и долгий по всей полосе открывают [StatsScreen]
/// (Overview).
///
/// Перерисовывается на `TrafficProfiler.I` (recording-флаг) через внутренний
/// `AnimatedBuilder`; трафик/uptime приходят из переданного [state].
class TrafficBar extends StatefulWidget {
  const TrafficBar({
    super.key,
    required this.state,
    required this.controller,
    this.subController,
    this.showDetails = true,
    this.signal = false,
  });

  final HomeState state;
  final HomeController controller;
  final bool showDetails;
  final bool signal;

  // §262 — прокидывается в StatsScreen → Live-таб для навигационных кнопок
  // DNS-health листа. null → кнопки навигации не показываются.
  final SubscriptionController? subController;

  @override
  State<TrafficBar> createState() => _TrafficBarState();
}

class _TrafficBarState extends State<TrafficBar> {
  /// §800 — `true`: ↑/↓ показывают скорость, `false`: объём (по умолчанию).
  bool _showSpeed = false;

  @override
  void initState() {
    super.initState();
    unawaited(
      SettingsStorage.getHomeShowSpeed().then((v) {
        if (mounted && v != _showSpeed) setState(() => _showSpeed = v);
      }),
    );
  }

  void _toggleMode() {
    setState(() => _showSpeed = !_showSpeed);
    unawaited(SettingsStorage.setHomeShowSpeed(_showSpeed));
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final controller = widget.controller;
    final subController = widget.subController;
    final cs = Theme.of(context).colorScheme;
    final compact = !widget.showDetails;
    final scoped = ThemeFeedbackScope.maybeOf(context, listen: true) != null;
    bool visible() =>
        mounted &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.of(context)?.isCurrent != false;
    void toggleMode() {
      if (!visible()) return;
      // Changing the readout is not opening its details. It inherits the
      // Home controls cue, without masquerading as a navigation action.
      ThemeFeedbackScope.recordAccepted(
        context,
        ThemeFeedbackAction.homeGeneric,
        stock: compact
            ? ThemeFeedbackStockCues.materialTap
            : ThemeFeedbackStockCues.silent,
        legacyMaterialTap: compact && scoped,
      );
      _toggleMode();
    }

    final uptime = state.connectedSince != null
        ? formatDuration(
            DateTime.now().difference(state.connectedSince!),
            daysRollup: true,
          )
        : '';
    void openStats({bool longPress = false}) {
      if (!visible()) return;
      ThemeFeedbackScope.recordAccepted(
        context,
        ThemeFeedbackAction.homeTrafficDetails,
        stock: !compact
            ? ThemeFeedbackStockCues.silent
            : longPress
            ? ThemeFeedbackStockCues.materialLongPress
            : ThemeFeedbackStockCues.materialTap,
        legacyMaterialTap: compact && scoped && !longPress,
        legacyMaterialLongPress: compact && scoped && longPress,
      );
      // §288 — вкладка Per-app удалена; всегда открываем Overview.
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StatsScreen(
            configRaw: controller.state.activeConfigRaw, // §311 — срез ядра
            initialTab: StatsTab.overview,
            subController: subController,
            homeController: controller,
          ),
        ),
      );
    }

    if (!widget.showDetails) {
      final traffic = state.traffic;
      final download = _showSpeed
          ? traffic.downloadSpeedFormatted
          : formatBytes(traffic.downloadTotal, spaced: true);
      final upload = _showSpeed
          ? traffic.uploadSpeedFormatted
          : formatBytes(traffic.uploadTotal, spaced: true);
      final mode = _showSpeed
          ? getLocalText.s('Transfer rate')
          : getLocalText.s('Session total');
      final nextMode = _showSpeed
          ? getLocalText.s('Show session total')
          : getLocalText.s('Show transfer rate');
      final downloadLabel = getLocalText.s('Download');
      final uploadLabel = getLocalText.s('Upload');
      final theme = Theme.of(context);
      final design = ClientDesign.of(context);
      if (!widget.signal && !design.isLegacy) {
        return AnimatedBuilder(
          animation: TrafficProfiler.I,
          builder: (_, _) => _ClientTrafficReadout(
            design: design,
            showSpeed: _showSpeed,
            download: download,
            upload: upload,
            downloadLabel: downloadLabel,
            uploadLabel: uploadLabel,
            mode: mode,
            nextMode: nextMode,
            recording: TrafficProfiler.I.isGlobalRecording,
            enableFeedback: !scoped,
            onToggleMode: toggleMode,
            onStats: () => openStats(),
            onLongPress: () => openStats(longPress: true),
          ),
        );
      }
      return AnimatedBuilder(
        animation: TrafficProfiler.I,
        builder: (context, _) => Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: widget.signal ? 488 : 344),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: mode,
                      value:
                          '$downloadLabel: $download · $uploadLabel: $upload',
                      hint: nextMode,
                      child: InkWell(
                        key: const ValueKey('traffic-bar-mode-zone'),
                        enableFeedback: !scoped,
                        onTap: toggleMode,
                        onLongPress: () => openStats(longPress: true),
                        child: ExcludeSemantics(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: widget.signal ? 4 : 10,
                              vertical: 8,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: widget.signal
                                  ? CrossAxisAlignment.start
                                  : CrossAxisAlignment.center,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        mode,
                                        style:
                                            (widget.signal
                                                    ? theme.textTheme.labelLarge
                                                    : theme
                                                          .textTheme
                                                          .labelMedium)
                                                ?.copyWith(
                                                  color: cs.onSurfaceVariant,
                                                ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.swap_vert_rounded,
                                      size: 15,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                                if (widget.signal) const SizedBox(height: 8),
                                LayoutBuilder(
                                  builder: (context, limits) {
                                    final scaledSize =
                                        MediaQuery.textScalerOf(context).scale(
                                          (widget.signal
                                                      ? theme
                                                            .textTheme
                                                            .headlineSmall
                                                      : theme
                                                            .textTheme
                                                            .titleMedium)
                                                  ?.fontSize ??
                                              16,
                                        );
                                    final stacked =
                                        limits.maxWidth <
                                            (widget.signal ? 248 : 170) ||
                                        scaledSize > (widget.signal ? 30 : 22);
                                    final down = _compactMetric(
                                      context,
                                      Icons.arrow_downward,
                                      download,
                                      stacked: stacked,
                                      signal: widget.signal,
                                    );
                                    final up = _compactMetric(
                                      context,
                                      Icons.arrow_upward,
                                      upload,
                                      stacked: stacked,
                                      signal: widget.signal,
                                    );
                                    return stacked
                                        ? Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              down,
                                              const SizedBox(height: 2),
                                              up,
                                            ],
                                          )
                                        : Row(
                                            children: [
                                              Expanded(child: down),
                                              const SizedBox(width: 8),
                                              Expanded(child: up),
                                            ],
                                          );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 1,
                    height: 28,
                    child: ColoredBox(color: cs.outlineVariant),
                  ),
                  IconButton(
                    key: const ValueKey('traffic-bar-stats-zone'),
                    tooltip: getLocalText.s('Statistics'),
                    enableFeedback: !scoped,
                    onPressed: () => openStats(),
                    icon: Icon(
                      TrafficProfiler.I.isGlobalRecording
                          ? Icons.podcasts
                          : Icons.bar_chart_outlined,
                      size: 22,
                      color: TrafficProfiler.I.isGlobalRecording
                          ? cs.error
                          : cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // §800 — полоса делится на две зоны короткого тапа: левая (отступ + ↑/↓)
    // переключает режим, правая (всё правее ↓ до края) открывает Statistics.
    // Отступы полосы разнесены по зонам, вид не меняется.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => openStats(longPress: true),
      child: AnimatedBuilder(
        animation: TrafficProfiler.I,
        builder: (_, _) {
          final profiler = TrafficProfiler.I;
          return Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: GestureDetector(
                    key: const ValueKey('traffic-bar-mode-zone'),
                    behavior: HitTestBehavior.opaque,
                    onTap: toggleMode,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: AlignmentDirectional.centerStart,
                      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          _chip(
                            context,
                            Icons.arrow_upward,
                            _showSpeed
                                ? state.traffic.uploadSpeedFormatted
                                : state.traffic.uploadFormatted,
                            cs.primary,
                          ),
                          _chip(
                            context,
                            Icons.arrow_downward,
                            _showSpeed
                                ? state.traffic.downloadSpeedFormatted
                                : state.traffic.downloadFormatted,
                            cs.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    key: const ValueKey('traffic-bar-stats-zone'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => openStats(),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: AlignmentDirectional.centerEnd,
                      padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          if (state.traffic.activeConnections > 0) ...[
                            // §194 — РАЗДЕЛЬНО: connectionsIn = соединения
                            // приложений (трафик-трекер ядра = то, что в списке
                            // на Stats); connectionsOut = физические соединения
                            // наружу к серверам (route-менеджер). Раньше
                            // показывали сумму «13», путавшую с числом активных
                            // в списке на Stats (≈connectionsIn).
                            _chip(
                              context,
                              Icons.link,
                              '${state.traffic.connectionsIn}',
                              cs.secondary,
                            ),
                            _chip(
                              context,
                              Icons.dns_outlined,
                              '${state.traffic.connectionsOut}',
                              cs.secondary,
                            ),
                          ],
                          if (profiler.isGlobalRecording) ...[
                            _chip(context, Icons.podcasts, 'Live', cs.error),
                          ],
                          if (uptime.isNotEmpty)
                            Text(
                              uptime,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: cs.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static Widget _compactMetric(
    BuildContext context,
    IconData direction,
    String value, {
    bool stacked = false,
    bool signal = false,
  }) {
    final theme = Theme.of(context);
    final icon = Icon(
      direction,
      size: signal ? 20 : 16,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final number = Text(
      value,
      style:
          metricStyle(
            signal
                ? theme.textTheme.headlineSmall
                : theme.textTheme.titleMedium,
          )?.copyWith(
            color: theme.colorScheme.onSurface,
            fontWeight: signal ? FontWeight.w600 : FontWeight.w500,
          ),
      textAlign: stacked ? TextAlign.end : TextAlign.center,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 34),
      child: stacked
          ? Row(
              children: [
                icon,
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: number,
                  ),
                ),
              ],
            )
          : Center(
              child: Wrap(
                spacing: 5,
                runSpacing: 4,
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [icon, number],
              ),
            ),
    );
  }

  static Widget _chip(
    BuildContext context,
    IconData icon,
    String label,
    Color color,
  ) {
    return Wrap(
      spacing: 3,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Icon(icon, size: 14, color: color),
        Text(
          label,
          style: metricStyle(
            Theme.of(context).textTheme.labelLarge,
          )?.copyWith(color: color),
        ),
      ],
    );
  }
}

/// Two real readouts share the existing volume/speed action; statistics keeps
/// its independent destination. The decorative surfaces never invent a
/// history, sampled graph or network measurement.
class _ClientTrafficReadout extends StatelessWidget {
  const _ClientTrafficReadout({
    required this.design,
    required this.showSpeed,
    required this.download,
    required this.upload,
    required this.downloadLabel,
    required this.uploadLabel,
    required this.mode,
    required this.nextMode,
    required this.recording,
    required this.enableFeedback,
    required this.onToggleMode,
    required this.onStats,
    required this.onLongPress,
  });

  final HomeDesign design;
  final bool showSpeed;
  final String download;
  final String upload;
  final String downloadLabel;
  final String uploadLabel;
  final String mode;
  final String nextMode;
  final bool recording;
  final bool enableFeedback;
  final VoidCallback onToggleMode;
  final VoidCallback onStats;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final forma = design == HomeDesign.mosaic || design == HomeDesign.obsidian;
    final instrument =
        design == HomeDesign.instrument || design == HomeDesign.prism;
    final metricPadding = forma ? 13.0 : 7.0;
    final metricValueStyle = metricStyle(
      instrument ? theme.textTheme.titleLarge : theme.textTheme.headlineSmall,
    )?.copyWith(fontWeight: FontWeight.w600);
    final modeRadius = BorderRadius.circular(
      forma
          ? 22
          : instrument
          ? 14
          : 6,
    );

    Widget metric({
      required bool receiving,
      required String label,
      required String value,
    }) {
      final Color tone = !forma
          ? Colors.transparent
          : receiving
          ? cs.secondaryContainer
          : cs.tertiaryContainer;
      final ink = !forma
          ? cs.onSurface
          : receiving
          ? cs.onSecondaryContainer
          : cs.onTertiaryContainer;
      final smallInk = forma ? ink : cs.onSurfaceVariant;
      return DecoratedBox(
        key: ValueKey(
          'traffic-${receiving ? 'download' : 'upload'}-${design.name}',
        ),
        decoration: BoxDecoration(
          color: tone,
          borderRadius: BorderRadius.circular(forma ? 20 : 2),
        ),
        child: Padding(
          padding: EdgeInsets.all(metricPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    receiving ? Icons.arrow_downward : Icons.arrow_upward,
                    size: 18,
                    color: smallInk,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: smallInk,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(value, style: metricValueStyle?.copyWith(color: ink)),
            ],
          ),
        ),
      );
    }

    final Widget modeZone = Semantics(
      button: true,
      label: mode,
      value: '$downloadLabel: $download · $uploadLabel: $upload',
      hint: nextMode,
      child: Material(
        color: instrument ? cs.surfaceContainerHigh : Colors.transparent,
        borderRadius: modeRadius,
        clipBehavior: instrument ? Clip.antiAlias : Clip.none,
        child: InkWell(
          key: const ValueKey('traffic-bar-mode-zone'),
          borderRadius: modeRadius,
          enableFeedback: enableFeedback,
          onTap: onToggleMode,
          onLongPress: onLongPress,
          child: ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.all(
                instrument
                    ? 12
                    : forma
                    ? 8
                    : 6,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          mode,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.swap_vert_rounded,
                        color: cs.onSurfaceVariant,
                        size: 18,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, limits) {
                      final stacked =
                          limits.maxWidth < 318 ||
                          MediaQuery.textScalerOf(context).scale(16) > 22 ||
                          [
                            // Live speeds straddle the rounded KB/s and MB/s
                            // boundaries. Reserve the largest ordinary
                            // one-decimal reading instead of jumping per tick.
                            if (showSpeed) formatSpeed(1024 * 1024 * 1024 - 1),
                            download,
                            upload,
                          ].any(
                            (value) => !ExpressiveThemeExtension.labelFits(
                              context,
                              value,
                              metricValueStyle,
                              (limits.maxWidth - 8) / 2 - metricPadding * 2,
                              maxLines: 2,
                            ),
                          );
                      final down = metric(
                        receiving: true,
                        label: downloadLabel,
                        value: download,
                      );
                      final up = metric(
                        receiving: false,
                        label: uploadLabel,
                        value: upload,
                      );
                      return stacked
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [down, const SizedBox(height: 8), up],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: down),
                                const SizedBox(width: 8),
                                Expanded(child: up),
                              ],
                            );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final statsLabel = getLocalText.s('Statistics');
    final statsRadius = BorderRadius.circular(
      forma
          ? 20
          : instrument
          ? 12
          : 5,
    );
    final statsZone = Semantics(
      button: true,
      label: statsLabel,
      child: Material(
        color: forma
            ? cs.surfaceContainerHighest
            : instrument
            ? cs.surfaceContainerHigh
            : Colors.transparent,
        borderRadius: statsRadius,
        child: InkWell(
          key: const ValueKey('traffic-bar-stats-zone'),
          borderRadius: statsRadius,
          enableFeedback: enableFeedback,
          onTap: onStats,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Row(
                  children: [
                    Icon(
                      recording ? Icons.podcasts : Icons.bar_chart_outlined,
                      size: 22,
                      color: recording ? cs.error : cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        statsLabel,
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 20),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 488),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            modeZone,
            if (!instrument && !forma)
              Divider(height: 1, color: cs.outlineVariant),
            if (instrument || forma) const SizedBox(height: 8),
            statsZone,
          ],
        ),
      ),
    );
  }
}
