import '../../controllers/subscription_controller.dart';
import '../../models/server_list.dart';
import '../../models/ui_msg.dart';
import '../../services/subscription/input_helpers.dart';

const happAdapterId = 'happ-android';

/// A recommendation, not an automatic adapter switch.
///
/// Only the existing parser's typed, explicit plain-text provider diagnostic
/// counts. HTTP errors, URLs, generic raw messages and arbitrary HTML/JSON are
/// intentionally excluded. The provider body is untrusted; never execute it
/// or derive a URL, identity, redirect policy or adapter ID from its contents.
bool recommendHappAdapter(SubscriptionEntry entry) {
  final list = entry.list;
  final status = entry.status;
  if (list is! SubscriptionServers ||
      list.lastUpdateStatus != UpdateStatus.failed ||
      list.payloadId == happAdapterId ||
      entry.nodeCount != 0 ||
      isFileSubscription(list.url) ||
      status is! SubStatusZeroNodes) {
    return false;
  }
  final hint = status.hint;
  const prefix = 'Server returned a plain message (not a subscription): "';
  if (hint == null || !hint.startsWith(prefix) || !hint.endsWith('"')) {
    return false;
  }
  final message = hint
      .substring(prefix.length, hint.length - 1)
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(RegExp(r'[.!?]+$'), '');
  return const {
    'happ only',
    'only happ is supported',
    'only happ client is supported',
    'this subscription is only available in happ',
    'this subscription only works with happ',
    'this subscription works only with happ',
    'поддерживается только happ',
    'поддерживается только клиент happ',
    'подписка работает только в happ',
    'эта подписка доступна только в happ',
  }.contains(message);
}
