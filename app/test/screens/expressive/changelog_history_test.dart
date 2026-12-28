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
        'v2.27.4',
        reason: 'unknown versions default to the newest included stable notes',
      );
      expect(history.bases, ['2.27.4', '2.27.3', '2.27.2', '2.27.1', '2.27.0']);
    },
  );

  test(
    'Studio stable notes and the real beta release retain distinct tags',
    () {
      final stable = history.find('2.27.4');
      expect(stable, isNotNull);
      expect(stable!.version.channel, ReleaseChannel.stable);
      expect(stable.version.revisionLabel, isNull);
      expect(stable.upstream, isFalse);
      expect(stable.source, 'docs/releases/v2.27.4.md');
      expect(history.initial('2.27.4'), same(stable));
      expect(history.editions('2.27.4').map((r) => r.version.tag), [
        'v2.27.4-rc.1',
        'v2.27.4',
      ]);
      final candidate = history.find('2.27.4-rc.1');
      expect(candidate, isNotNull);
      expect(candidate!.version.channel, ReleaseChannel.rc);
      expect(candidate.version.revisionLabel, 'v1');
      expect(candidate.upstream, isFalse);
      expect(candidate.source, 'docs/releases/v2.27.4-rc.1.md');
      expect(history.initial('2.27.4-rc.1'), same(candidate));
      expect(history.find('2.27.4-rc.2'), isNull);
    },
  );

  test('published beta notes parse for the exact tag in all languages', () {
    final body = File('../RELEASE_NOTES.md').readAsStringSync();
    expect(body, File('../docs/releases/v2.27.4-rc.1.md').readAsStringSync());
    final notes = GitHubOtaNotes.parse(body, tag: 'v2.27.4-rc.1');
    expect(notes, isNotNull);
    expect(notes!.forLanguage('en'), contains('Station navigation'));
    expect(notes.forLanguage('ru'), contains('Докбар «Станция»'));
    expect(notes.forLanguage('zh'), contains('站点式导航栏'));
    expect(GitHubOtaNotes.parse(body, tag: 'v2.27.4'), isNull);
  });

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
