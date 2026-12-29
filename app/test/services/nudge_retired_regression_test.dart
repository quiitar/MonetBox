import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/nudges/nudge_service.dart';

void main() {
  test('retired donation prose cannot block or appear in eligible feed', () {
    final feed = NudgeFeed.fromJson(
      jsonDecode(File('assets/nudges.json').readAsStringSync()),
    )!;
    final retired = feed.messages.singleWhere((m) => m.id == '008-donate');
    const next = Nudge(
      id: 'useful',
      sinceVersion: '2.0.0',
      skip: false,
      minActiveHours: 0,
      minSessionMinutes: 0,
      i18n: {
        'en': NudgeContent(title: 'Useful', message: 'New feature', links: []),
      },
    );
    final candidate = NudgeFeed(messages: [retired, next]);
    final chosen = NudgeService.pick(
      feed: candidate,
      appVersion: '2.27.5',
      read: const {},
      totalActiveSeconds: 999999,
      baselineSeconds: 0,
      currentSessionSeconds: 999999,
    );
    expect(
      chosen?.id,
      'useful',
      reason: 'a cached upstream donation message references a removed control',
    );
    final service = NudgeService.I;
    service.appVersionForTesting = '2.27.5';
    addTearDown(() => service.appVersionForTesting = null);
    expect(service.isFor(retired), false);
    expect(service.isFor(next), true);
  });
}
