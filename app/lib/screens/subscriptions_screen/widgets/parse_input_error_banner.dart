import 'package:flutter/material.dart';

import '../../../models/ui_msg.dart';
import '../../../widgets/expressive/expressive_widgets.dart';
import '../../subscription_detail_screen/widgets/node_warnings_sheet.dart';

/// §500 — ошибка вставки под полем Servers: базовая фраза; причины из
/// `dropped[]` — в шторке уведомлений (тап по строке открывает снова).
class ParseInputErrorBanner extends StatelessWidget {
  const ParseInputErrorBanner(this.error, {super.key, this.foreground});

  final UiMsg error;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = TextStyle(color: foreground ?? theme.colorScheme.error);

    if (error is! ParseInputRejectedMsg ||
        !(error as ParseInputRejectedMsg).hasDropped) {
      return Text(error.render(), style: style);
    }

    final msg = error as ParseInputRejectedMsg;
    return ExpressivePressable(
      onTap: () => showNodeWarningsSheet(
        context,
        msg.dropped,
        sourceLabel: msg.sourceLabel,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(msg.render(), style: style),
        ),
      ),
    );
  }
}
