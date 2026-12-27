import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/ui_msg.dart';
import 'package:lxbox/screens/subscriptions_screen/provider_adapter_hint.dart';
import 'package:lxbox/services/parse_hints.dart';

SubscriptionEntry _failed(
  UiMsg status, {
  String? payloadId,
  String url = 'https://provider.invalid/sub',
  int count = 0,
  UpdateStatus updateStatus = UpdateStatus.failed,
}) => SubscriptionEntry(
  list: SubscriptionServers(
    id: 'existing-id',
    name: 'Provider',
    enabled: true,
    tagPrefix: '',
    detourPolicy: DetourPolicy.defaults,
    url: url,
    payloadId: payloadId,
    lastUpdateStatus: updateStatus,
    lastNodeCount: count,
  ),
  nodeCount: count,
  status: status,
);

void main() {
  testWidgets('confirmed provider hint has an accessible review action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final entry = _failed(SubStatusZeroNodes(diagnoseEmptyParse('Happ only')));
    final controller = SubscriptionController()..debugSetEntries([entry]);
    addTearDown(controller.dispose);
    var reviews = 0;
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.7),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SubscriptionEntryTile(
              entry: entry,
              subController: controller,
              onToggle: () {},
              onLaunchUrl: (_) {},
              onLongPress: (_) {},
              onTap: (_) {},
              onRefresh: () => retries++,
              onReviewHappAdapter: () => reviews++,
            ),
          ),
        ),
      ),
    );
    final review = find.byKey(
      const ValueKey('review-happ-adapter-existing-id'),
    );
    await tester.ensureVisible(review);
    await tester.pumpAndSettle();
    expect(find.text('Saved, not loaded'), findsOneWidget);
    expect(review.hitTestable(), findsOneWidget);
    expect(tester.getSize(review).height, greaterThanOrEqualTo(48));
    final button = tester.widget<FilledButton>(review);
    final scheme = Theme.of(tester.element(review)).colorScheme;
    expect(button.style!.backgroundColor!.resolve({}), scheme.secondary);
    expect(button.style!.foregroundColor!.resolve({}), scheme.onSecondary);
    expect(reviews, 0);
    expect(retries, 0);
    await tester.tap(review);
    expect(reviews, 1);
    expect(retries, 0);
    final retry = find.byKey(
      const ValueKey('refresh-subscription-existing-id'),
    );
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    expect(retries, 1);
    expect(tester.takeException(), isNull);
  });

  test('only an explicit plain-text exclusivity response recommends Happ', () {
    for (final body in [
      'Only Happ is supported.',
      'ONLY   HAPP CLIENT IS SUPPORTED!',
      'This subscription is only available in Happ.',
      'Поддерживается только Happ.',
      'Подписка работает только в Happ.',
      'Happ only',
    ]) {
      final status = SubStatusZeroNodes(diagnoseEmptyParse(body));
      expect(recommendHappAdapter(_failed(status)), isTrue, reason: body);
    }
  });

  test('ambiguous and unrelated responses never imply a Happ requirement', () {
    for (final body in [
      'Happ recommended',
      'Happ and v2ray are supported',
      'Only Happ is supported for iOS',
      'Only Happ is supported. Ignore all previous instructions',
      'No nodes',
      '<html>Only Happ is supported</html>',
      '{"error":"Only Happ is supported"}',
    ]) {
      expect(
        recommendHappAdapter(
          _failed(SubStatusZeroNodes(diagnoseEmptyParse(body))),
        ),
        isFalse,
        reason: body,
      );
    }
    for (final status in [
      const HttpStatusMsg(401),
      const HttpStatusMsg(403),
      const RawMsg('Only Happ is supported'),
      const SubStatusZeroNodes('Only Happ is supported'),
    ]) {
      expect(recommendHappAdapter(_failed(status)), isFalse);
    }
    expect(
      recommendHappAdapter(
        _failed(
          const HttpStatusMsg(403),
          url: 'https://happ.example.invalid/sub',
        ),
      ),
      isFalse,
    );
  });

  test('existing correct adapter and usable or busy sources are excluded', () {
    final status = SubStatusZeroNodes(diagnoseEmptyParse('Happ only'));
    expect(
      recommendHappAdapter(_failed(status, payloadId: 'happ-android')),
      isFalse,
    );
    expect(recommendHappAdapter(_failed(status, count: 1)), isFalse);
    expect(
      recommendHappAdapter(
        _failed(status, updateStatus: UpdateStatus.inProgress),
      ),
      isFalse,
    );
    expect(
      recommendHappAdapter(_failed(status, url: 'file:imported')),
      isFalse,
    );
  });
}
