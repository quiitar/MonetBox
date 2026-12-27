import 'dart:io';

import '../l10n/src/check_common.dart';

// §360 — парность локализованной документации.
//
// README и быстрый старт поддерживаются на EN/RU/ZH, подробные
// руководства — парами RU/EN (docs/USER_GUIDE.md ↔ docs/USER_GUIDE.ru.md). Реальный режим работы —
// «правим русский, потом переводим», поэтому расхождение выглядит так: раздел
// дописали в один язык и забыли во второй. Молча это не видно: оба файла
// валидны сами по себе, а читатель второго языка просто не знает, что раздел
// существует.
//
// Что проверяется (по разделам, а не по словам — перевод НЕ обязан совпадать
// дословно):
//
// 1. Число заголовков каждого уровня совпадает в паре. Расходится → FAIL с
//    указанием, в каком файле разделов больше и на сколько.
// 2. Порядок разделов совпадает структурно: последовательность уровней
//    (##, ###) читается как «скелет» документа. Разошёлся → FAIL: значит
//    раздел вставлен не туда или потерян.
// 3. Кодовые блоки (```) сбалансированы и их поровну — примеры кода/шаблонов
//    в переводе не теряются.
//
// Заголовки НЕ сравниваются по тексту: «## Recipes» и «## Рецепты» — норма.
//
// Ссылки НЕ сверяются намеренно. Перевод законно ведёт на другие адреса:
// внешние — на локализованную версию (MDN `/ru/` против `/en-US/`),
// внутренние — на документ своего языка, если у него появится пара. Такая
// проверка падала бы на КОРРЕКТНОЙ документации и требовала бы дописывать
// исключения при каждой новой паре. На реальном дереве она к тому же не
// находила ничего: расхождение состава ссылок ловится числом разделов.
//
// Запуск: dart run tool/docs/parity_check.dart [--strict]  (из app/)

/// Пары «переведённый файл» ↔ «оригинал». Пути относительно корня репозитория.
const _pairs = <({String en, String translation})>[
  (en: 'README.md', translation: 'README.ru.md'),
  (en: 'README.md', translation: 'README.zh-CN.md'),
  (en: 'docs/QUICK_START.md', translation: 'docs/QUICK_START.ru.md'),
  (en: 'docs/QUICK_START.md', translation: 'docs/QUICK_START.zh-CN.md'),
  (en: 'docs/USER_GUIDE.md', translation: 'docs/USER_GUIDE.ru.md'),
  (
    en: 'docs/ADVANCED_USER_GUIDE.md',
    translation: 'docs/ADVANCED_USER_GUIDE.ru.md',
  ),
  (en: 'docs/MIXINS.md', translation: 'docs/MIXINS.ru.md'),
  (en: 'docs/DONATE.md', translation: 'docs/DONATE.ru.md'),
  (en: 'docs/PRIVACY_POLICY.md', translation: 'docs/PRIVACY_POLICY.ru.md'),
  (en: 'docs/AI_POLICY.md', translation: 'docs/AI_POLICY.ru.md'),
  (en: 'docs/SECURITY.md', translation: 'docs/SECURITY.ru.md'),
  (en: 'docs/AUTOMATION.md', translation: 'docs/AUTOMATION.ru.md'),
  (en: 'docs/AI_ASSISTANT.md', translation: 'docs/AI_ASSISTANT.ru.md'),
  (en: 'docs/MIGRATION.md', translation: 'docs/MIGRATION.ru.md'),
];

void main(List<String> args) {
  ensureAppCwd();
  final strict = parseStrict(args);
  final r = CheckReporter('docs_parity', strict: strict);

  // Чекеры бегут из app/, документация лежит в корне репозитория.
  final root = Directory.current.parent.path;
  var pairsChecked = 0;

  for (final pair in _pairs) {
    final enFile = File('$root/${pair.en}');
    final translatedFile = File('$root/${pair.translation}');

    if (!enFile.existsSync() || !translatedFile.existsSync()) {
      final missing = !enFile.existsSync() ? pair.en : pair.translation;
      r.fail(
        '$missing: файл не найден (пара ${pair.en} ↔ ${pair.translation})',
      );
      continue;
    }

    pairsChecked++;
    final en = _Doc.parse(enFile.readAsStringSync(), pair.en);
    final translated = _Doc.parse(
      translatedFile.readAsStringSync(),
      pair.translation,
    );

    _compareHeadings(r, en, translated);
    _compareFences(r, en, translated);
  }

  exit(r.finish(extraRows: [MapEntry('pairs', '$pairsChecked')]));
}

/// Разобранный markdown-документ: скелет заголовков и число кодовых блоков.
class _Doc {
  _Doc(this.path, this.headings, this.fenceCount);

  final String path;

  /// Уровни заголовков по порядку появления (2 для `##`, 3 для `###`).
  /// H1 пропускается — это заголовок документа, он один.
  final List<int> headings;

  final int fenceCount;

  static final _headingRe = RegExp(r'^(#{2,6})\s+\S');

  static _Doc parse(String content, String path) {
    final headings = <int>[];
    var fences = 0;
    var inFence = false;

    for (final line in content.split('\n')) {
      // Заборы ```: внутри них markdown не действует — заголовки в примерах
      // кода не считаем.
      if (line.trimLeft().startsWith('```')) {
        fences++;
        inFence = !inFence;
        continue;
      }
      if (inFence) continue;

      final h = _headingRe.firstMatch(line);
      if (h != null) headings.add(h.group(1)!.length);
    }

    if (inFence) {
      // Незакрытый ``` — сам по себе дефект разметки: остаток файла
      // отрендерится как код.
      stdout.writeln(
        'warn: $path: незакрытый блок ``` (нечётное число заборов)',
      );
    }
    return _Doc(path, headings, fences ~/ 2);
  }
}

void _compareHeadings(CheckReporter r, _Doc en, _Doc translated) {
  if (en.headings.length != translated.headings.length) {
    final more = en.headings.length > translated.headings.length
        ? en.path
        : translated.path;
    final diff = (en.headings.length - translated.headings.length).abs();
    r.fail(
      '${en.path} ↔ ${translated.path}: разное число разделов '
      '(${en.path}: ${en.headings.length}, ${translated.path}: ${translated.headings.length}) — '
      'в $more на $diff больше. Раздел добавлен в один язык и не перенесён '
      'во второй.',
    );
    return;
  }

  // Число совпало — проверяем скелет: уровни в том же порядке.
  for (var i = 0; i < en.headings.length; i++) {
    if (en.headings[i] != translated.headings[i]) {
      r.fail(
        '${en.path} ↔ ${translated.path}: структура разделов разошлась на '
        'позиции ${i + 1} (${en.path}: H${en.headings[i]}, '
        '${translated.path}: H${translated.headings[i]}) — раздел вставлен на другом уровне '
        'вложенности.',
      );
      return; // первое расхождение сдвигает все последующие — репортим одно
    }
  }
}

void _compareFences(CheckReporter r, _Doc en, _Doc translated) {
  if (en.fenceCount != translated.fenceCount) {
    r.fail(
      '${en.path} ↔ ${translated.path}: разное число блоков кода '
      '(${en.path}: ${en.fenceCount}, ${translated.path}: ${translated.fenceCount}) — '
      'пример/схема потеряна при переводе.',
    );
  }
}
