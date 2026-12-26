import 'package:flutter/material.dart';

import '../../models/server_list.dart';
import '../../services/haptic_service.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/payloads/catalog.dart';
import '../../services/payloads/device_profile.dart';
import '../../services/payloads/request_headers.dart';
import '../../services/subscription/subscription_identity.dart';
import '../../widgets/expressive/expressive_theme.dart';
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

class _DeviceIdentityScreenState extends State<DeviceIdentityScreen> {
  late var _profile = widget.initialProfile;
  Future<Map<String, String>>? _headers;
  bool _expanded = false;
  bool _saving = false;

  void _report(String error) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(error)));

  Future<void> _save(SubscriptionIdentityOverride next) async {
    if (_saving || next == _profile) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(next);
      if (!mounted) return;
      HapticService.I.onSelection();
      setState(() {
        _profile = next;
        _headers = _expanded ? widget.loadHeaders() : null;
      });
    } on Exception {
      if (mounted) _report(getLocalText.s('Could not save the device profile'));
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

  Future<void> _copy() async {
    try {
      final profile = await widget.loadTransferProfile?.call() ?? _profile;
      if (mounted) await copyDeviceProfile(context, profile);
    } on Exception {
      if (mounted) _report(getLocalText.s('Could not copy the device profile'));
    }
  }

  Future<void> _paste() async {
    final profile = await pasteDeviceProfile(context);
    if (mounted && profile != null) await _save(profile);
  }

  Future<void> _regenerate() async {
    if (await confirmNewDeviceHwid(context) && mounted) {
      await _save(_profile.copyWith(hwid: generateDeviceHwid()));
    }
  }

  Widget _field(
    String label,
    String value,
    String? defaultValue,
    SubscriptionIdentityOverride Function(String) update,
  ) {
    return ListTile(
      title: Text(label),
      subtitle: Text(
        value.isEmpty
            ? defaultValue?.takeNonEmpty ?? getLocalText.s('Default')
            : value,
      ),
      trailing: const Icon(Icons.edit_outlined),
      onTap: _saving ? null : () => _edit(label, value, defaultValue, update),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(getLocalText.s('Device identity'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            color: colors.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.fingerprint,
                    color: colors.onPrimaryContainer,
                    size: 31,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.subscriptionName ??
                        getLocalText.s('Global device profile'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // l10n-exempt: HTTP header name shared by every locale.
                  const Text('x-hwid'),
                  SelectableText(
                    _profile.hwid.isEmpty
                        ? getLocalText.s('No identifier')
                        : _profile.hwid,
                    key: const ValueKey('device-current-hwid'),
                    style: metricStyle(
                      theme.textTheme.titleMedium,
                    )?.copyWith(fontFamily: 'monospace'),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _saving || _profile.hwid.isEmpty
                            ? null
                            : _copy,
                        label: Text(getLocalText.s('Copy device profile')),
                        icon: const Icon(Icons.copy_outlined),
                      ),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _paste,
                        label: Text(getLocalText.s('Import device profile')),
                        icon: const Icon(Icons.content_paste_outlined),
                      ),
                      TextButton.icon(
                        onPressed: _saving ? null : _regenerate,
                        label: Text(getLocalText.s('Regenerate')),
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_saving) const LinearProgressIndicator(),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(getLocalText.s('Send HWID')),
                  value: _profile.sendHwid,
                  onChanged: _saving
                      ? null
                      : (value) => _save(
                          _profile.copyWith(
                            sendHwid: value,
                            hwid: value && _profile.hwid.isEmpty
                                ? generateDeviceHwid()
                                : _profile.hwid,
                          ),
                        ),
                ),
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
          ),
          Card(
            child: ExpansionTile(
              key: const ValueKey('device-request-headers'),
              title: Text(getLocalText.s('Actual request headers')),
              onExpansionChanged: (open) => setState(() {
                _expanded = open;
                if (open) _headers = widget.loadHeaders();
              }),
              children: [
                FutureBuilder<Map<String, String>>(
                  future: _headers,
                  builder: (context, state) {
                    if (state.hasError) {
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          getLocalText.s('Could not show request headers'),
                        ),
                      );
                    }
                    if (!state.hasData) return const LinearProgressIndicator();
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: SelectableText(
                          state.data!.entries
                              .map((item) => '${item.key}: ${item.value}')
                              .join('\n'),
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

extension on String {
  String? get takeNonEmpty => isEmpty ? null : this;
}
