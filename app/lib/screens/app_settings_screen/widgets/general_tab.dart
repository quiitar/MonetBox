import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../services/l10n/locale_controller.dart';
import '../../../services/settings_storage.dart';
import '../../../widgets/template_var_list.dart';
import 'update_status_row.dart';
import 'usage_stats_block.dart';

/// §707 итер. 9 — кнопка уведомления VPN → её ключ секции `native_prefs`
/// (JSON-истина, зеркало `boxvpn_boot` пишет SettingsStorage).
const Map<String, String> kNotificationButtonPrefKeys = {
  'stop': NativePrefsKeys.notificationStop,
  'restart': NativePrefsKeys.notificationRestart,
  'send': NativePrefsKeys.notificationSend,
  'ping': NativePrefsKeys.notificationPing,
};

/// Кнопки уведомления из хранилища (дефолт — все включены).
Future<Map<String, bool>> loadNotificationButtons() async => {
      for (final e in kNotificationButtonPrefKeys.entries)
        e.key: await SettingsStorage.getNativeBool(e.value),
    };

/// Записать кнопку уведомления: JSON + зеркало, уведомление обновляет натив.
Future<void> saveNotificationButton(String button, bool enabled) async {
  final key = kNotificationButtonPrefKeys[button];
  if (key == null) return;
  await SettingsStorage.setNativeBool(key, enabled);
}

/// General tab для App Settings.
///
/// Stateless — все значения и callback'и приходят от
/// `_AppSettingsScreenState`, который остаётся source-of-truth и делает
/// setState + side-effect внутри каждого callback'а. Поведение идентично
/// инлайн-версии (parent rebuild'ит этот widget на каждый setState).
class GeneralTab extends StatelessWidget {
  const GeneralTab({
    super.key,
    required this.loaded,
    required this.autoStart,
    required this.autoCheckUpdates,
    required this.autoPing,
    required this.pingConcurrency,
    required this.nodeBudget,
    required this.haptic,
    required this.autoReloadOnChange,
    required this.padding,
    required this.onAutoStartChanged,
    required this.onAutoCheckUpdatesChanged,
    required this.onAutoPingChanged,
    required this.onPingConcurrencyChanged,
    required this.onNodeBudgetChanged,
    required this.onHapticChanged,
    required this.onAutoReloadOnChangeChanged,
    required this.onAddQuickSettingsTile,
    required this.onOpenBackup,
    required this.region,
    required this.detectedRegion,
    required this.onEditRegion,
    this.notificationButtons = const {},
    this.onNotificationButtonChanged,
  });

  final bool loaded;
  final bool autoStart;
  final bool autoCheckUpdates;
  final bool autoPing;

  /// §713 — параллельность проверки серверов (`ping_options.concurrency`).
  final int pingConcurrency;

  /// Бюджет узлов приложения (`node_budget`).
  final int nodeBudget;
  final bool haptic;

  /// §338 — автоперезапуск VPN при любом изменении конфига (жизнь без плашек).
  final bool autoReloadOnChange;
  final EdgeInsets padding;

  final ValueChanged<bool> onAutoStartChanged;
  final ValueChanged<bool> onAutoCheckUpdatesChanged;
  final ValueChanged<bool> onAutoPingChanged;

  /// §713 — `null` = сброс к дефолту.
  final ValueChanged<int?> onPingConcurrencyChanged;

  /// Бюджет узлов — `null` = сброс к дефолту.
  final ValueChanged<int?> onNodeBudgetChanged;
  final ValueChanged<bool> onHapticChanged;
  final ValueChanged<bool> onAutoReloadOnChangeChanged;
  final VoidCallback onAddQuickSettingsTile;
  final VoidCallback onOpenBackup;

  /// §425 — регион использования: `auto` | `none` | код страны.
  final String region;

  /// §425 — автоопределённая страна (`''` — не определилась).
  final String detectedRegion;
  final VoidCallback onEditRegion;

  /// §707 итер. 8 — кнопки уведомления VPN; ключа нет — кнопка включена.
  final Map<String, bool> notificationButtons;
  final void Function(String button, bool enabled)? onNotificationButtonChanged;

  Widget _notificationButton(
    String button,
    IconData icon,
    String title, {
    String? subtitle,
  }) =>
      SwitchListTile(
        key: ValueKey('notification-button-$button'),
        secondary: Icon(icon),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        value: notificationButtons[button] ?? true,
        onChanged: loaded && onNotificationButtonChanged != null
            ? (v) => onNotificationButtonChanged!(button, v)
            : null,
      );

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: padding,
      children: [
        // §425 — регион использования: общая настройка, потребители — пулы
        // WARP (loc.<cc>), дальше региональные дефолты правил.
        SettingsIsland(
          title: getLocalText.s("Region"),
          children: [
            ListTile(
              leading: const Icon(Icons.public_outlined),
              title: Text(getLocalText.s("Usage region")),
              subtitle: Text(regionLabel(region, detectedRegion)),
              trailing: const Icon(Icons.edit_outlined),
              onTap: loaded ? onEditRegion : null,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                getLocalText.s("The country you use the app in. Drives region-specific defaults: today the WARP SNI pool, later routing rule presets. Auto = country of the mobile network, then of the device locale."),
                style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        SettingsIsland(
          title: getLocalText.s("Behavior"),
          children: [
            SwitchListTile(
              title: Text(getLocalText.s("Auto-start on boot")),
              subtitle: Text(getLocalText.s("Start VPN when device turns on")),
              secondary: const Icon(Icons.power_settings_new),
              value: autoStart,
              onChanged: loaded ? onAutoStartChanged : null,
            ),
            // §338 — автоприменение изменений конфига к живому туннелю. Настройка
            // не про подписки: источник изменения любой (узел, detour, DNS,
            // routing, per-app), поэтому живёт в Behavior, а не в Subscriptions.
            SwitchListTile(
              title: Text(getLocalText.s("Auto-restart VPN on settings change")),
              subtitle: Text(getLocalText.s("Apply every config change to the running tunnel by itself, so no banner is left to tap. Each apply drops the tunnel for about 3 seconds and kills open connections.")),
              secondary: const Icon(Icons.restart_alt),
              value: autoReloadOnChange,
              onChanged: loaded ? onAutoReloadOnChangeChanged : null,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                getLocalText.s("While this is on, the per-subscription \"On update\" setting is hidden — everything is applied immediately. Turning it off brings each subscription's own choice back."),
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        SettingsIsland(
          title: getLocalText.s("Quick connect"),
          children: [
            ListTile(
              leading: const Icon(Icons.dashboard_customize_outlined),
              title: Text(getLocalText.s("Quick Settings tile")),
              subtitle: Text(getLocalText.s("Add to status-bar shade for one-tap toggle. Android 13+ shows a system prompt; on older versions edit the shade manually.")),
              trailing: TextButton(
                onPressed: onAddQuickSettingsTile,
                child: Text(getLocalText.s("Add")),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.touch_app_outlined),
              title: Text(getLocalText.s("Home-screen shortcut")),
              subtitle: Text(getLocalText.s("Long-press the MonetBox icon on your home screen → \"Connect\" when the VPN is off, \"Disconnect\" when it is on. Android 11 and newer.")),
            ),
            ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: Text(getLocalText.s("VPN notification buttons")),
            ),
            _notificationButton('stop', Icons.stop_outlined, getLocalText.s("Stop")),
            _notificationButton('restart', Icons.refresh, getLocalText.s("Restart")),
            _notificationButton(
              'send',
              Icons.content_paste,
              getLocalText.s("Send"),
              subtitle: getLocalText.s("Appears only while a Tailscale node has Allow Taildrop."),
            ),
            _notificationButton(
              'ping',
              Icons.network_ping,
              getLocalText.s("Ping"),
              subtitle: getLocalText.s(
                "Android displays up to 3 buttons. Ping needs a connected proxy route and a free slot; switch off another button if needed.",
              ),
            ),
          ],
        ),
        SettingsIsland(
          title: getLocalText.s("Updates"),
          children: [
            SwitchListTile(
              title: Text(getLocalText.s("Check for updates on launch")),
              subtitle: Text(getLocalText.s("Checks GitHub once a day. Tap the message to open the in-app updater or your app store. Later hides it until the next launch, Ignore skips this version.")),
              secondary: const Icon(Icons.system_update_alt),
              value: autoCheckUpdates,
              onChanged: loaded ? onAutoCheckUpdatesChanged : null,
            ),
            const UpdateStatusRow(),
          ],
        ),
        const UsageStatsBlock(),
        SettingsIsland(
          title: getLocalText.s("Feedback"),
          children: [
            SwitchListTile(
              title: Text(getLocalText.s("Auto-ping after connect")),
              subtitle: Text(getLocalText.s("Ping nodes of active group 5s after VPN starts (once per connect)")),
              secondary: const Icon(Icons.network_ping),
              value: autoPing,
              onChanged: loaded ? onAutoPingChanged : null,
            ),
            PingConcurrencyTile(
              enabled: loaded,
              value: pingConcurrency,
              onChanged: onPingConcurrencyChanged,
            ),
            NodeBudgetTile(
              enabled: loaded,
              value: nodeBudget,
              onChanged: onNodeBudgetChanged,
            ),
            SwitchListTile(
              title: Text(getLocalText.s("Haptic feedback")),
              subtitle: Text(getLocalText.s("Vibrate on connect, disconnect and errors. Respects system \"Touch feedback\" setting")),
              secondary: const Icon(Icons.vibration),
              value: haptic,
              onChanged: loaded ? onHapticChanged : null,
            ),
          ],
        ),
        SettingsIsland(
          title: getLocalText.s("Backup & restore"),
          children: [
            ListTile(
              leading: const Icon(Icons.import_export),
              title: Text(getLocalText.s("Backup & restore")),
              subtitle: Text(getLocalText.s("Export subscriptions, routing setup and preferences as JSON.")),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenBackup,
            ),
          ],
        ),
      ],
    );
  }

  /// §425 — подпись значения региона для плитки и диалога.
  static String regionLabel(String region, String detected) {
    if (region == 'none') return getLocalText.s("Not set");
    if (region == 'auto') {
      return detected.isEmpty
          ? getLocalText.s("Auto · country not detected")
          : getLocalText.s("Auto · %s", detected.toUpperCase());
    }
    return region.toUpperCase();
  }
}

/// §713 — строка «Parallel checks»: числовое поле + сброс к дефолту.
/// Значение фиксируется по Enter и по потере фокуса; пустое поле = дефолт,
/// выход за диапазон приводится к границе.
class PingConcurrencyTile extends StatefulWidget {
  const PingConcurrencyTile({
    super.key,
    required this.enabled,
    required this.value,
    required this.onChanged,
  });

  final bool enabled;
  final int value;
  final ValueChanged<int?> onChanged;

  @override
  State<PingConcurrencyTile> createState() => _PingConcurrencyTileState();
}

class _PingConcurrencyTileState extends State<PingConcurrencyTile> {
  late final TextEditingController _ctl = TextEditingController(
    text: '${widget.value}',
  );
  final _focus = FocusNode();
  final _fieldKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit(_ctl.text);
    });
  }

  @override
  void didUpdateWidget(PingConcurrencyTile old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !_focus.hasFocus) {
      _ctl.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctl.dispose();
    super.dispose();
  }

  void _commit(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      widget.onChanged(null);
      _ctl.text = '${SettingsStorage.pingConcurrencyDefault}';
      return;
    }
    final parsed = int.tryParse(text);
    if (parsed == null) {
      _ctl.text = '${widget.value}';
      return;
    }
    final clamped = parsed.clamp(
      SettingsStorage.pingConcurrencyMin,
      SettingsStorage.pingConcurrencyMax,
    );
    _ctl.text = '$clamped';
    if (clamped != widget.value) widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) => _NumericSettingTile(
    tileKey: const ValueKey('ping-concurrency'),
    fieldKey: _fieldKey,
    icon: Icons.stacked_line_chart,
    title: getLocalText.s("Parallel checks"),
    subtitle: getLocalText.s(
      "How many servers the ping and Test servers measure at once. Fewer requests look quieter to the network, more finish faster. Range %1\$d..%2\$d, default %3\$d",
      SettingsStorage.pingConcurrencyMin,
      SettingsStorage.pingConcurrencyMax,
      SettingsStorage.pingConcurrencyDefault,
    ),
    value: widget.value,
    baseFieldWidth: 56,
    controller: _ctl,
    focusNode: _focus,
    enabled: widget.enabled,
    onSubmitted: _commit,
    onReset:
        widget.enabled && widget.value != SettingsStorage.pingConcurrencyDefault
        ? () {
            _ctl.text = '${SettingsStorage.pingConcurrencyDefault}';
            widget.onChanged(null);
          }
        : null,
  );
}

/// Строка «Node budget»: общий лимит узлов приложения, числовое поле + сброс
/// к дефолту (образец — [PingConcurrencyTile]). Пустое поле = дефолт, ниже
/// минимума → минимум, верхнего потолка нет.
class NodeBudgetTile extends StatefulWidget {
  const NodeBudgetTile({
    super.key,
    required this.enabled,
    required this.value,
    required this.onChanged,
  });

  final bool enabled;
  final int value;
  final ValueChanged<int?> onChanged;

  @override
  State<NodeBudgetTile> createState() => _NodeBudgetTileState();
}

class _NodeBudgetTileState extends State<NodeBudgetTile> {
  late final TextEditingController _ctl = TextEditingController(
    text: '${widget.value}',
  );
  final _focus = FocusNode();
  final _fieldKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit(_ctl.text);
    });
  }

  @override
  void didUpdateWidget(NodeBudgetTile old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !_focus.hasFocus) {
      _ctl.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctl.dispose();
    super.dispose();
  }

  void _commit(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      widget.onChanged(null);
      _ctl.text = '${SettingsStorage.nodeBudgetDefault}';
      return;
    }
    final parsed = int.tryParse(text);
    if (parsed == null) {
      _ctl.text = '${widget.value}';
      return;
    }
    final clamped = parsed < SettingsStorage.nodeBudgetMin
        ? SettingsStorage.nodeBudgetMin
        : parsed;
    _ctl.text = '$clamped';
    if (clamped != widget.value) widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) => _NumericSettingTile(
    tileKey: const ValueKey('node-budget'),
    fieldKey: _fieldKey,
    icon: Icons.dns_outlined,
    title: getLocalText.s("Node budget"),
    subtitle: getLocalText.s(
      "Above %d the app may freeze or be killed by the system",
      SettingsStorage.nodeBudgetDefault,
    ),
    warning: true,
    value: widget.value,
    baseFieldWidth: 72,
    controller: _ctl,
    focusNode: _focus,
    enabled: widget.enabled,
    onSubmitted: _commit,
    onReset: widget.enabled && widget.value != SettingsStorage.nodeBudgetDefault
        ? () {
            _ctl.text = '${SettingsStorage.nodeBudgetDefault}';
            widget.onChanged(null);
          }
        : null,
  );
}

/// The two inline numeric editors keep their label and warning readable when
/// a phone window or enlarged type cannot fit the original trailing controls.
class _NumericSettingTile extends StatelessWidget {
  const _NumericSettingTile({
    required this.tileKey,
    required this.fieldKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.baseFieldWidth,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onSubmitted,
    required this.onReset,
    this.warning = false,
  });

  final Key tileKey;
  final Key fieldKey;
  final IconData icon;
  final String title;
  final String subtitle;
  final int value;
  final double baseFieldWidth;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onSubmitted;
  final VoidCallback? onReset;
  final bool warning;

  double _measure(
    BuildContext context,
    String text,
    TextStyle? style, {
    bool minimum = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    try {
      return minimum ? painter.minIntrinsicWidth : painter.width;
    } finally {
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final theme = Theme.of(context);
      final tiles = ListTileTheme.of(context);
      final direction = Directionality.of(context);
      final titleStyle =
          tiles.titleTextStyle ??
          (theme.useMaterial3
              ? theme.textTheme.bodyLarge
              : theme.textTheme.titleMedium);
      final subtitleStyle =
          tiles.subtitleTextStyle ?? theme.textTheme.bodyMedium;
      final inputStyle = theme.useMaterial3
          ? theme.textTheme.bodyLarge
          : theme.textTheme.titleMedium;
      final inputPadding =
          theme.inputDecorationTheme.contentPadding ??
          const EdgeInsets.symmetric(horizontal: 12);
      // In addition to content padding, InputDecorator reserves an input gap
      // on each side. Leave room for those gaps and the editing caret.
      final fieldWidth = math
          .max(
            baseFieldWidth,
            _measure(context, '$value', inputStyle) +
                inputPadding.resolve(direction).horizontal +
                12,
          )
          .ceilToDouble();
      final labelWidth = math
          .max(
            96.0,
            math.max(
              _measure(context, title, titleStyle, minimum: true),
              _measure(context, subtitle, subtitleStyle, minimum: true) +
                  (warning ? 18 : 0),
            ),
          )
          .ceilToDouble();
      final tilePadding =
          tiles.contentPadding ??
          (theme.useMaterial3
              ? const EdgeInsetsDirectional.only(start: 16, end: 24)
              : const EdgeInsets.symmetric(horizontal: 16));
      final leadingWidth = math.max(
        tiles.minLeadingWidth ?? (theme.useMaterial3 ? 24.0 : 40.0),
        IconTheme.of(context).size ?? 24.0,
      );
      final gap = math.max(
        0.0,
        (tiles.horizontalTitleGap ?? 16) +
            (tiles.visualDensity ?? theme.visualDensity).horizontal * 2,
      );
      final stacked =
          bounds.maxWidth <
          tilePadding.resolve(direction).horizontal +
              leadingWidth +
              gap * 2 +
              labelWidth +
              fieldWidth +
              48;

      final details = warning
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 2, end: 4),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    size: 14,
                    color: theme.colorScheme.error,
                  ),
                ),
                Expanded(child: Text(subtitle)),
              ],
            )
          : Text(subtitle);
      final field = TextField(
        key: fieldKey,
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        decoration: const InputDecoration(
          isDense: true,
          border: OutlineInputBorder(),
        ),
        onSubmitted: onSubmitted,
      );
      final reset = IconButton(
        tooltip: getLocalText.s("Reset to default"),
        icon: const Icon(Icons.restart_alt),
        style: stacked
            ? IconButton.styleFrom(
                minimumSize: const Size.square(48),
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.padded,
              )
            : null,
        onPressed: onReset,
      );
      Widget editor() => Row(
        mainAxisSize: stacked ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (stacked)
            Expanded(child: field)
          else
            SizedBox(width: fieldWidth, child: field),
          reset,
        ],
      );
      return ListTile(
        key: tileKey,
        leading: stacked ? null : Icon(icon),
        title: Text(title),
        subtitle: stacked
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [details, const SizedBox(height: 8), editor()],
              )
            : details,
        trailing: stacked ? null : editor(),
      );
    },
  );
}
