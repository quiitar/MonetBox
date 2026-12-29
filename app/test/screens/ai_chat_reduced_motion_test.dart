import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/ai_chat/ai_chat_thinking.dart';

void main() {
  testWidgets('Support AI chat thinking respects system reduced motion', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        builder: (context, navigator) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: navigator!,
        ),
        home: const Scaffold(body: AiChatThinking(status: 'Working')),
      ),
    );
    final indicator = find.byType(AiChatThinking);
    List<double> alpha() => t
        .widgetList<Container>(
          find.descendant(
            of: indicator,
            matching: find.byWidgetPredicate(
              (w) => w is Container && w.decoration is BoxDecoration,
            ),
          ),
        )
        .map((w) => (w.decoration as BoxDecoration).color!.a)
        .toList();
    final before = alpha();
    await t.pump(const Duration(milliseconds: 300));
    final after = alpha();
    debugPrint(
      'A11Y2 motion disableAnimations=true before=$before after=$after',
    );
    expect(before.length, 3);
    await t.pumpWidget(const SizedBox.shrink());
    expect(
      after,
      before,
      reason: 'Decorative pulsing must remain static under reduced motion',
    );
  });
}
