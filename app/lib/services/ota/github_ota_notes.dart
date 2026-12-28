/// A bounded text-only excerpt of the selected release's own GitHub body.
/// Do not render remote HTML, Markdown links, images or external resources.
class GitHubOtaNotes {
  GitHubOtaNotes._(this._localized);

  final Map<String, String> _localized;
  static const _maxBodyLength = 64 * 1024;
  static const _languages = {
    'English': 'en',
    'Русский': 'ru',
    '简体中文': 'zh',
  };

  String? forLanguage(String language) => _localized[language];

  static GitHubOtaNotes? parse(Object? raw, {required String tag}) {
    if (raw is! String || raw.length > _maxBodyLength) return null;
    final body = raw.replaceAll('\r\n', '\n').trim();
    if (body.split('\n').first != '# MonetBox $tag') return null;
    final blocks = RegExp(
      r'<details(?: open)?>\s*<summary>(English|Русский|简体中文)</summary>\s*([\s\S]*?)</details>',
    ).allMatches(body);
    final localized = <String, String>{};
    final seen = <String>{};
    for (final block in blocks) {
      final language = _languages[block.group(1)]!;
      if (!seen.add(language)) return null;
      final content = block.group(2)!;
      if (content.contains('<details') || content.contains('<summary')) {
        return null;
      }
      final bullets = <String>[];
      for (final line in content.split('\n')) {
        final item = line.trim();
        if (!item.startsWith('- ') ||
            item.length > 1200 ||
            item.contains(RegExp(r'[<>\[\]]'))) {
          continue;
        }
        final text = item.substring(2).replaceAll('**', '').replaceAll('`', '');
        if (text.isNotEmpty) bullets.add('• $text');
        if (bullets.length == 12) break;
      }
      if (bullets.isNotEmpty) localized[language] = bullets.join('\n\n');
    }
    return localized.isEmpty
        ? null
        : GitHubOtaNotes._(Map.unmodifiable(localized));
  }
}
