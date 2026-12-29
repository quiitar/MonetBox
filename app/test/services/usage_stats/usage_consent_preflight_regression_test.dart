import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/usage_stats/usage_identity.dart';
import 'package:lxbox/services/usage_stats/usage_sender.dart';

void main() {
  for (final withdraw in [true, false]) {
    test(
      withdraw
          ? 'withdrawal during async report preparation cancels post and never restores ID'
          : 'tightening routing policy during report preparation cancels stale transport',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'usage-preflight-audit-',
        );
        try {
          final store = UsageStatsStore(dir);
          final entered = Completer<void>();
          final release = Completer<void>();
          final posts = <String>[];
          final sender = UsageSender(
            store: () async => store,
            resolvePath: (_) async => const UsagePath.plain(),
            period: (_, _) async => [],
            report: (days, id, re, now) async {
              entered.complete();
              await release.future;
              return {'p': 'm', 'id': id};
            },
            post: (path, api, body) async {
              posts.add(body);
              return const UsageAnswer(200, '{"ok":true,"next":1}');
            },
            claim: (_) async => true,
            release: (_) async {},
            schedule: (_, _, _) async {},
            roaming: () async => false,
            markOnceSent: () async {},
            checkOnChange: false,
          );
          await sender.setOnlyTunnel(false);
          final original = await sender.setShare(true);
          final checking = sender.check();
          await entered.future.timeout(const Duration(seconds: 5));
          if (withdraw) {
            await sender.setShare(false);
            expect((await store.read()).share, false);
            expect((await store.read()).id, isNull);
          } else {
            await sender.setOnlyTunnel(true);
            expect((await store.read()).onlyTunnel, true);
          }
          release.complete();
          await checking;
          final after = await store.read();
          expect(
            posts,
            isEmpty,
            reason: 'privacy consent or transport policy changed before transmission',
          );
          expect(after.share, !withdraw);
          expect(after.id, withdraw ? isNull : original.id);
          if (!withdraw) expect(after.onlyTunnel, true);
        } finally {
          await dir.delete(recursive: true);
        }
      },
    );
  }
}
