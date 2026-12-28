import 'package:flutter/material.dart';

import '../../../services/ai_chat/chat_controller.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../services/lxbox_chat/lxbox_chat.dart';

/// Preserves notification visibility when Chats lives in Settings rather
/// than in a navigation drawer. It never navigates or changes read state.
class UnreadChatBadge extends StatelessWidget {
  const UnreadChatBadge({
    super.key,
    required this.child,
    this.chat,
    this.backgroundColor,
  });

  final Widget child;
  final AiChatController? chat;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final controller = chat ?? AiChatController.I;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, LxboxChat.I]),
      child: child,
      builder: (context, child) {
        final unread =
            controller.unseenAnywhere ||
            LxboxChat.I.unseen ||
            controller.letters.unseen;
        return Semantics(
          label: unread ? getLocalText.s('Unread messages') : null,
          child: Badge(
            isLabelVisible: unread,
            smallSize: 8,
            backgroundColor:
                backgroundColor ?? Theme.of(context).colorScheme.primary,
            child: child!,
          ),
        );
      },
    );
  }
}
