import 'dart:async';

import 'package:flutter/material.dart';

import '../../../services/relative_time.dart';
import '../../../services/settings_storage.dart';
import '../../../services/update_checker.dart';
import '../../../services/version_info.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/updates/release_update_actions.dart';

/// "Last check: …" + Check now-кнопка под Updates-toggle. Подписан на
/// `UpdateChecker.latest` чтобы при успешном fetch'е результат сразу
/// отрендерился.
class UpdateStatusRow extends StatefulWidget {
  const UpdateStatusRow({super.key});

  @override
  State<UpdateStatusRow> createState() => _UpdateStatusRowState();
}

class _UpdateStatusRowState extends State<UpdateStatusRow> {
  DateTime? _lastCheck;
  bool _checking = false;
  String? _resultLine;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLastCheck());
  }

  Future<void> _loadLastCheck() async {
    final dt = await SettingsStorage.getLastUpdateCheck();
    if (mounted) setState(() => _lastCheck = dt);
  }

  Future<void> _checkNow() async {
    setState(() {
      _checking = true;
      _resultLine = null;
    });
    final result = await UpdateChecker.I.forceCheck(
      localVersion: VersionInfo.I.version,
    );
    final dt = await SettingsStorage.getLastUpdateCheck();
    if (!mounted) return;
    // §279 — screen-local transient render (mounted-гейт выше): строка живёт
    // до следующего чека, смену локали не переживает сознательно.
    setState(() {
      _checking = false;
      _lastCheck = dt;
      switch (result.kind) {
        case UpdateCheckKind.newer:
          _resultLine = getLocalText.s(1, "%s available", result.info!.tag);
        case UpdateCheckKind.upToDate:
          _resultLine = getLocalText.s("You're up to date");
        case UpdateCheckKind.noRelease:
          _resultLine = getLocalText.s(
            "No stable GitHub release has been published",
          );
        case UpdateCheckKind.failed:
          _resultLine = getLocalText.s(
            "Check failed: %s",
            result.message ?? '',
          );
        case UpdateCheckKind.skipped:
          _resultLine = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lastCheckText = _lastCheck == null
        ? getLocalText.s("Last check: never")
        : getLocalText.s(
            "Last check: %s",
            relativeTime(DateTime.now(), _lastCheck!),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: ValueListenableBuilder<UpdateInfo?>(
        valueListenable: UpdateChecker.I.latest,
        builder: (context, info, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _resultLine ??
                  (info == null
                      ? lastCheckText
                      : getLocalText.s("%s available", info.tag)),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (_checking)
              if (!MediaQuery.disableAnimationsOf(context))
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                Text(getLocalText.s("Checking…"))
            else
              TextButton(
                onPressed: _checkNow,
                child: Text(getLocalText.s("Check now")),
              ),
            if (info != null) ReleaseUpdateActions(info: info),
          ],
        ),
      ),
    );
  }
}
