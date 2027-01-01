import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/changelog_history.dart';
import 'package:lxbox/services/ota/github_ota_notes.dart';

void main() {
  late ReleaseHistory history;
  setUpAll(() {
    history = ReleaseHistory.parse(
      File('assets/changelog.json').readAsStringSync(),
    );
  });

  test(
    'selects exact known version and does not invent archived revisions',
    () {
      final stable = history.initial('2.27.3');
      expect(stable.version.tag, 'v2.27.3');
      expect(stable.version.channel, ReleaseChannel.stable);
      expect(stable.upstream, isFalse);
      expect(history.editions(stable.version.base).map((r) => r.version.tag), [
        'v2.27.3',
      ]);
      expect(history.find('2.27.3-rc.1'), isNull);
      final previous = history.initial('2.27.0-rc.4');
      expect(previous.version.tag, 'v2.27.0-rc.4');
      expect(previous.upstream, isTrue);
      expect(history.editions('2.27.0').map((r) => r.version.revisionLabel), [
        'v3',
        'v4',
        'v5',
        'v6',
        null,
      ]);
      expect(
        history.initial('2.99.9-beta.7').version.tag,
        'v2.27.6',
        reason: 'unknown versions default to the newest included stable notes',
      );
      expect(history.bases, [
        '2.27.6',
        '2.27.5',
        '2.27.4',
        '2.27.3',
        '2.27.2',
        '2.27.1',
        '2.27.0',
      ]);
    },
  );

  test('Stable notes and real beta releases retain distinct tags', () {
    final stable = history.find('2.27.4');
    expect(stable, isNotNull);
    expect(stable!.version.channel, ReleaseChannel.stable);
    expect(stable.version.revisionLabel, isNull);
    expect(stable.upstream, isFalse);
    expect(stable.source, 'docs/releases/v2.27.4.md');
    expect(history.initial('2.27.4'), same(stable));
    expect(history.editions('2.27.4').map((r) => r.version.tag), [
      'v2.27.4-rc.1',
      'v2.27.4-rc.2',
      'v2.27.4',
    ]);
    final candidate = history.find('2.27.4-rc.1');
    expect(candidate, isNotNull);
    expect(candidate!.version.channel, ReleaseChannel.rc);
    expect(candidate.version.revisionLabel, 'v1');
    expect(candidate.upstream, isFalse);
    expect(candidate.source, 'docs/releases/v2.27.4-rc.1.md');
    expect(history.initial('2.27.4-rc.1'), same(candidate));
    final signal = history.find('2.27.4-rc.2');
    expect(signal, isNotNull);
    expect(signal!.version.channel, ReleaseChannel.rc);
    expect(signal.version.revisionLabel, 'v2');
    expect(signal.source, 'docs/releases/v2.27.4-rc.2.md');
    expect(history.initial('2.27.4-rc.2'), same(signal));
    expect(history.find('2.27.4-rc.3'), isNull);
    final latest = history.find('2.27.5-rc.1');
    expect(latest, isNotNull);
    expect(latest!.version.channel, ReleaseChannel.rc);
    expect(latest.source, 'docs/releases/v2.27.5-rc.1.md');
    expect(latest.upstream, isFalse);
    expect(history.initial('2.27.5-rc.1'), same(latest));
    final current = history.find('2.27.5');
    expect(current, isNotNull);
    expect(current!.version.channel, ReleaseChannel.stable);
    expect(current.source, 'docs/releases/v2.27.5.md');
    expect(history.initial('2.27.5'), same(current));
    expect(history.editions('2.27.5').map((r) => r.version.tag), [
      'v2.27.5-rc.1',
      'v2.27.5',
    ]);
    final ping = history.find('2.27.6-rc.1');
    expect(ping, isNotNull);
    expect(ping!.version.channel, ReleaseChannel.rc);
    expect(ping.source, 'docs/releases/v2.27.6-rc.1.md');
    expect(ping.upstream, isFalse);
    expect(history.initial('2.27.6-rc.1'), same(ping));
    expect(history.editions('2.27.6').map((r) => r.version.tag), [
      'v2.27.6-rc.1',
      'v2.27.6-rc.2',
      'v2.27.6-rc.3',
      'v2.27.6',
    ]);
    final released = history.find('2.27.6');
    expect(released, isNotNull);
    expect(released!.version.channel, ReleaseChannel.stable);
    expect(released.version.revisionLabel, isNull);
    expect(released.source, 'docs/releases/v2.27.6.md');
    expect(released.upstream, isFalse);
    expect(history.initial('2.27.6'), same(released));
    expect(history.find('2.27.6-rc.4'), isNull);
  });

  test(
    'published stable and beta notes parse for exact tags in all languages',
    () {
      final rc1 = File('../docs/releases/v2.27.4-rc.1.md').readAsStringSync();
      final notes = GitHubOtaNotes.parse(rc1, tag: 'v2.27.4-rc.1');
      expect(notes, isNotNull);
      expect(notes!.forLanguage('en'), contains('Station navigation'));
      expect(notes.forLanguage('ru'), contains('Докбар «Станция»'));
      expect(notes.forLanguage('zh'), contains('站点式导航栏'));
      expect(GitHubOtaNotes.parse(rc1, tag: 'v2.27.4'), isNull);
      final body = File('../docs/releases/v2.27.4.md').readAsStringSync();
      final stable = GitHubOtaNotes.parse(body, tag: 'v2.27.4');
      expect(stable, isNotNull);
      expect(stable!.forLanguage('en'), contains('Station navigation dock'));
      expect(stable.forLanguage('ru'), contains('докбар «Станция»'));
      expect(stable.forLanguage('zh'), contains('站点式底部导航栏'));
      final rc2 = File('../docs/releases/v2.27.4-rc.2.md').readAsStringSync();
      final signal = GitHubOtaNotes.parse(rc2, tag: 'v2.27.4-rc.2');
      expect(signal, isNotNull);
      expect(signal!.forLanguage('en'), contains('Signal'));
      expect(signal.forLanguage('ru'), contains('Сигнал'));
      expect(signal.forLanguage('zh'), contains('信号'));
      expect(GitHubOtaNotes.parse(body, tag: 'v2.27.4-rc.1'), isNull);
      expect(GitHubOtaNotes.parse(body, tag: 'v2.27.4-rc.2'), isNull);
      expect(GitHubOtaNotes.parse(rc2, tag: 'v2.27.4'), isNull);
      final rc = File('../docs/releases/v2.27.5-rc.1.md').readAsStringSync();
      final latest = GitHubOtaNotes.parse(rc, tag: 'v2.27.5-rc.1');
      expect(latest, isNotNull);
      expect(latest!.forLanguage('en'), contains('VPN permission'));
      expect(latest.forLanguage('ru'), contains('Профиль устройства (HWID)'));
      expect(latest.forLanguage('zh'), contains('Android 8'));
      expect(GitHubOtaNotes.parse(rc, tag: 'v2.27.5'), isNull);
      final previous = File('../docs/releases/v2.27.5.md').readAsStringSync();
      final newest = GitHubOtaNotes.parse(previous, tag: 'v2.27.5');
      expect(newest, isNotNull);
      expect(newest!.forLanguage('en'), contains('Privacy'));
      expect(newest.forLanguage('ru'), contains('Конфиденциальность'));
      expect(newest.forLanguage('zh'), contains('隐私'));
      expect(GitHubOtaNotes.parse(previous, tag: 'v2.27.5-rc.1'), isNull);
      final current = File('../RELEASE_NOTES.md').readAsStringSync();
      expect(current, File('../docs/releases/v2.27.6.md').readAsStringSync());
      final ping = GitHubOtaNotes.parse(
        File('../docs/releases/v2.27.6-rc.1.md').readAsStringSync(),
        tag: 'v2.27.6-rc.1',
      );
      expect(ping, isNotNull);
      expect(ping!.forLanguage('en'), contains('Notification ping'));
      expect(ping.forLanguage('ru'), contains('Пинг в уведомлении'));
      expect(ping.forLanguage('zh'), contains('通知栏延迟检测'));
      final newBeta = GitHubOtaNotes.parse(
        File('../docs/releases/v2.27.6-rc.2.md').readAsStringSync(),
        tag: 'v2.27.6-rc.2',
      );
      expect(newBeta, isNotNull);
      expect(
        newBeta!.forLanguage('en'),
        contains('Six optional interface designs'),
      );
      expect(
        newBeta.forLanguage('ru'),
        contains('шесть дополнительных дизайнов'),
      );
      expect(newBeta.forLanguage('zh'), contains('六种可选界面设计'));
      expect(GitHubOtaNotes.parse(current, tag: 'v2.27.6'), isNotNull);
      expect(GitHubOtaNotes.parse(current, tag: 'v2.27.6-rc.3'), isNull);
      expect(GitHubOtaNotes.parse(current, tag: 'v2.27.5'), isNull);
    },
  );

  test(
    'rc.3 OTA preview retains all three styles and every archived change',
    () {
      const tag = 'v2.27.6-rc.3';
      final current = File('../docs/releases/$tag.md').readAsStringSync();
      final notes = GitHubOtaNotes.parse(current, tag: tag);
      expect(notes, isNotNull);
      expect(GitHubOtaNotes.parse(current, tag: 'v2.27.6-rc.2'), isNull);
      final record = history.find(tag);
      expect(record, isNotNull);
      expect(history.initial(tag), same(record));
      expect(record!.source, 'docs/releases/$tag.md');
      final entries = record.sections.expand((s) => s.entries).toList();
      expect(entries, hasLength(17));
      for (final (language, names) in [
        ('en', ['Atlas', 'Control panel', 'Form']),
        ('ru', ['Атлас', 'Пульт', 'Форма']),
        ('zh', ['图册', '控制台', '造型']),
      ]) {
        final preview = notes!.forLanguage(language);
        expect(preview, isNotNull);
        final bullets = preview!.split('\n\n');
        expect(bullets, hasLength(12));
        for (final name in names) {
          expect(bullets.take(3).join(' '), contains(name));
        }
        for (final entry in entries) {
          expect(preview, contains(entry.textFor(language)));
        }
      }
    },
  );

  test(
    'stable OTA preview contains every archived change and all nine topics',
    () {
      const tag = 'v2.27.6';
      final current = File('../RELEASE_NOTES.md').readAsStringSync();
      expect(current, File('../docs/releases/$tag.md').readAsStringSync());
      final notes = GitHubOtaNotes.parse(current, tag: tag);
      expect(notes, isNotNull);
      expect(GitHubOtaNotes.parse(current, tag: 'v2.27.6-rc.3'), isNull);
      final record = history.find(tag);
      expect(record, isNotNull);
      expect(history.initial(tag), same(record));
      expect(record!.source, 'docs/releases/$tag.md');
      expect(record.version.channel, ReleaseChannel.stable);
      expect(record.version.revisionLabel, isNull);
      expect(record.upstream, isFalse);
      final entries = record.sections.expand((s) => s.entries).toList();
      expect(entries, hasLength(31));
      for (final (language, names) in [
        ('en', ['Atlas', 'Control panel', 'Form', 'Signal']),
        ('ru', ['Атлас', 'Пульт', 'Форма', 'Сигнал']),
        ('zh', ['图册', '控制台', '造型', '信号']),
      ]) {
        final preview = notes!.forLanguage(language);
        expect(preview, isNotNull);
        final bullets = preview!.split('\n\n');
        expect(bullets, hasLength(9));
        for (final name in names) {
          expect(bullets.first, contains(name));
        }
        for (final entry in entries) {
          expect(preview, contains(entry.textFor(language)));
        }
      }
    },
  );

  test(
    'every shipped summary has RU, EN and ZH and unknown locale falls back',
    () {
      for (final record in history.releases) {
        expect(File('../${record.source}').existsSync(), isTrue);
        for (final section in record.sections) {
          expect(section.entries, isNotEmpty);
          for (final note in section.entries) {
            final en = note.textFor('en');
            expect(en, isNotEmpty);
            expect(note.textFor('ru'), matches(RegExp('[А-Яа-яЁё]')));
            expect(note.textFor('zh-Hans-CN'), matches(RegExp('[一-龯]')));
            expect(note.textFor('de'), en);
          }
        }
      }
    },
  );

  test('validates release suffixes and sorts version numbers numerically', () {
    expect(ReleaseVersion.parse('3.2.1-beta.4')!.revisionLabel, 'v4');
    expect(ReleaseVersion.parse('3.2.1-rc.3')!.channel, ReleaseChannel.rc);
    expect(ReleaseVersion.parse('v3.2.1')!.revisionLabel, isNull);
    expect(ReleaseVersion.parse('3.2.1-rc.0'), isNull);
    expect(ReleaseVersion.parse('3.2.1-beta.3junk'), isNull);
    expect(
      ReleaseVersion.parse(
        '3.2.1',
      )!.compareTo(ReleaseVersion.parse('3.2.1-rc.9')!),
      greaterThan(0),
    );
    expect(
      ReleaseVersion.parse('3.10.1')!.compareTo(ReleaseVersion.parse('3.2.1')!),
      greaterThan(0),
    );
  });
}
