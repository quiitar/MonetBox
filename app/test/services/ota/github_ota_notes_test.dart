import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/ota/github_ota_notes.dart';

void main() {
  const tag = 'v2.27.4';
  const body = '''
# MonetBox v2.27.4

<details open>
<summary>English</summary>

- **Stable update.** Ready.
- [External guide](https://example.invalid)

</details>
<details open>
<summary>Русский</summary>

- **Обновление.** Всё готово.
- ![image](https://example.invalid/img.png)
- <iframe src="https://example.invalid"></iframe>

</details>
<details open>
<summary>简体中文</summary>

- **更新。** 准备就绪。

</details>
''';

  test('selected canonical release notes are localized plain text', () {
    final notes = GitHubOtaNotes.parse(body, tag: tag)!;
    expect(notes.forLanguage('en'), '• Stable update. Ready.');
    expect(notes.forLanguage('ru'), '• Обновление. Всё готово.');
    expect(notes.forLanguage('zh'), '• 更新。 准备就绪。');
    expect(notes.forLanguage('fr'), isNull);
  });

  test('mismatched or unsafe notes cannot replace verified update metadata', () {
    expect(GitHubOtaNotes.parse(body, tag: 'v2.27.3'), isNull);
    expect(GitHubOtaNotes.parse('x' * 70000, tag: tag), isNull);
    expect(GitHubOtaNotes.parse(body.replaceAll('</details>', ''), tag: tag), isNull);
    expect(GitHubOtaNotes.parse('$body\n$body', tag: tag), isNull);
    expect(GitHubOtaNotes.parse(null, tag: tag), isNull);
  });
}
