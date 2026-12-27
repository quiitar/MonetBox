import 'package:flutter/material.dart';

import 'clipboard_analysis.dart';
import '../subscription_detail_screen/widgets/node_warnings_sheet.dart'
    show showNodeWarningsSheet;
import '../../services/l10n/locale_controller.dart';

/// Dialog «Unknown format» — never echo unrecognized clipboard contents.
/// Поведение 1:1 с прежней inline-версией в `_pasteFromClipboard`.
/// [title] — заголовок, когда текст пришёл не из буфера (ссылка `lxbox://`).
void showUnknownFormatDialog(
  BuildContext context,
  String text, {
  String? title,
}) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title ?? getLocalText.s("Add from clipboard")),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  getLocalText.s("Unknown format"),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(getLocalText.s('Check the link or enter it manually.')),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(getLocalText.s("OK")),
        ),
      ],
    ),
  );
}

/// Confirm-dialog «Add from clipboard» — детект + предпросмотр. Возвращает
/// `true` если юзер нажал «Add» (поведение 1:1 с прежней inline-версией).
/// [title] — заголовок для ссылки `lxbox://`; её содержимое бывает длинным, и
/// окно прокручивается.
Future<bool?> showConfirmAddDialog(
  BuildContext context,
  ClipboardAnalysis analysis, {
  String? title,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(title ?? getLocalText.s("Add from clipboard")),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            getLocalText.s("Detected: %s", analysis.title),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          if (analysis.subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              analysis.subtitle,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (analysis.privateAddress case final address?)
            _PrivateAddressReview(address),
          // §368 §8 — полный конфиг несёт больше, чем мы переносим. Молча взять
          // узлы и выбросить маршрутизацию нельзя: пользователь не должен
          // узнать о потере своих правил по факту.
          if (analysis.notImported.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              getLocalText.s(
                "Not imported: %s",
                analysis.notImported.join(', '),
              ),
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              getLocalText.s("Routing and DNS are configured in the app."),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          // §561 / задача 570 — записи, которые не станут узлами: счётчик
          // и та же шторка причин, что в сводке источника.
          if (analysis.dropped.isNotEmpty) ...[
            const SizedBox(height: 12),
            InkWell(
              key: const ValueKey('paste-dropped-row'),
              onTap: () => showNodeWarningsSheet(ctx, analysis.dropped),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_outlined,
                    size: 18,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      getLocalText.plural(
                        "%d entries will be skipped",
                        analysis.dropped.length,
                      ),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 18),
                ],
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(getLocalText.s("Cancel")),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(getLocalText.s("Add")),
        ),
      ],
    ),
  );
}

/// A token can be needed to verify exactly what was imported. Display it only
/// after an explicit reveal, and keep it out of the automatic announcement.
class _PrivateAddressReview extends StatefulWidget {
  const _PrivateAddressReview(this.address);

  final String address;

  @override
  State<_PrivateAddressReview> createState() => _PrivateAddressReviewState();
}

class _PrivateAddressReviewState extends State<_PrivateAddressReview> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton(
        key: const ValueKey('import-reveal-address'),
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () => setState(() => _revealed = !_revealed),
        child: Text(
          _revealed
              ? getLocalText.s('Hide full address')
              : getLocalText.s('Show full address'),
        ),
      ),
      if (_revealed)
        ExcludeSemantics(
          child: SelectableText(
            widget.address,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ],
  );
}
