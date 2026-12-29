// §279 — единственный владелец пайплайна смены локали. Все пути записи
// `app_language` сходятся сюда (picker, Debug API side-effect registry,
// restore → reloadFromStorage, системная смена → didChangeLocales) —
// обходных записей нет by construction (прецедент §275).

import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show Intl;

import '../rule_name_resolver.dart';
import '../settings_storage.dart';
import '../template_loader.dart';
import 'get_local_text.dart';
import 'plural_resolver.dart';

/// §285 — глобальный доступ к natural-key локализатору (аналог `L10n.current`,
/// но без BuildContext). Работает в сервисах/контроллерах/парсерах. Пока
/// (Ф1) ARB-система жива — этот геттер существует рядом, инертно, до миграции
/// call-site'ов на следующих фазах.
GetLocalText get getLocalText => LocaleController.I.text;

class LocaleController extends ChangeNotifier with WidgetsBindingObserver {
  static final LocaleController I = LocaleController();

  static const supportedTags = ['en', 'ru', 'zh'];
  static const supportedLocales = [
    Locale('en'),
    Locale('ru'),
    Locale('zh'),
  ];

  /// 'system' | 'en' | 'ru' | 'zh' (зеркало var `app_language`).
  String setting = 'system';

  Locale? _lastApplied;
  int _generation = 0;

  bool _isCurrent(int generation, Locale loc) =>
      generation == _generation && effective == loc;

  // §285 — natural-key локализатор активной локали. Eager-инициализация
  // fallback-инстансом (dict=null → печатает английский ключ): доступен из
  // getLocalText ДО первой загрузки словаря (как L10n.current с английским).
  // Переприсваивается в _applyLocale после загрузки assets/l10n/<tag>/ui.json.
  GetLocalText _text = GetLocalText(null, const EnPluralResolver());
  GetLocalText get text => _text;

  Locale get effective => setting == 'system'
      ? _resolve(PlatformDispatcher.instance.locale)
      : Locale(setting);

  String get effectiveTag => effective.languageCode;

  static Locale _resolve(Locale device) =>
      supportedTags.contains(device.languageCode)
          ? Locale(device.languageCode)
          : const Locale('en');

  /// main()-старт: применить сохранённую настройку ДО runApp (первый кадр
  /// локализован) без прогрева шаблона — init ниже по main() сам грузит
  /// template под effectiveTag — и без notify (слушателей ещё нет).
  ///
  /// Словарь `_text` прогревается ЗДЕСЬ (а не только в _applyLocale): при
  /// холодном старте с сохранённым 'ru' ни один пайплайн (set/reload/
  /// didChangeLocales) не срабатывает, поэтому без этого первый кадр печатал
  /// английский ключ (fallback dict=null), пока юзер не переключал язык
  /// вручную. `await` в main() держит первый кадр до готовности словаря.
  /// best-effort: сбой загрузки → _text остаётся fallback'ом (английский
  /// ключ), запуск не блокируется. Template/relocalize сюда не тянем — их
  /// грузит init ниже по main() (первый TemplateLoader.load), notify не нужен
  /// (слушателей ещё нет).
  Future<void> bootstrap(String stored) async {
    final generation = ++_generation;
    setting = stored;
    final loc = effective;
    GetLocalText next = _fallback(loc.languageCode);
    try {
      next = await _buildGetLocalText(loc.languageCode);
    } catch (_) {}
    if (!_isCurrent(generation, loc)) return;
    _lastApplied = loc;
    Intl.defaultLocale = loc.toLanguageTag();
    _text = next;
  }

  /// Регистрируется в main(): WidgetsBinding.instance.addObserver(I).
  /// При setting=='system' смена языка устройства без этого перештамповывала
  /// бы native-поверхности, но не Flutter-UI (MaterialApp.locale перечитывается
  /// только в build, которого не случалось бы).
  @override
  void didChangeLocales(List<Locale>? locales) {
    if (setting != 'system') return;
    final now = effective;
    // Тот же пайплайн минус персист (настройка не менялась — язык устройства).
    if (now != _lastApplied) unawaited(_applyLocale(now, ++_generation));
  }

  /// Сброс к состоянию свежего процесса — между тест-файлами в общей сборке.
  @visibleForTesting
  void resetForTesting() {
    ++_generation;
    setting = 'system';
    _lastApplied = null;
    _text = GetLocalText(null, const EnPluralResolver());
    Intl.defaultLocale = null;
  }

  Future<void> set(String v) async {
    final generation = ++_generation;
    setting = SettingsStorage.appLanguageValues.contains(v) ? v : 'system';
    final loc = effective;
    // JSON-var + best-effort native mirror. A superseded persistence callback
    // does not start a new locale pipeline for the wrong selection.
    await SettingsStorage.setAppLanguage(setting);
    if (_isCurrent(generation, loc)) await _applyLocale(loc, generation);
  }

  /// After restoring settings, do not overwrite a newer explicit selection
  /// with a delayed read of storage.
  Future<void> reloadFromStorage() async {
    final before = _generation;
    final stored = await SettingsStorage.getAppLanguage();
    if (before != _generation) return;
    if (stored == setting && _lastApplied == effective) return;
    setting = stored;
    await _applyLocale(effective, ++_generation);
  }

  Future<void> _applyLocale(Locale loc, int generation) async {
    GetLocalText next = _fallback(loc.languageCode);
    try {
      next = await _buildGetLocalText(loc.languageCode);
    } catch (_) {}
    if (!_isCurrent(generation, loc)) return;
    try {
      await TemplateLoader.reload(loc.languageCode);
      if (!_isCurrent(generation, loc)) return;
      await SettingsStorage.flushToDisk();
    } catch (_) {}
    // Publish the fully loaded latest language only. The previous request may
    // have finished after this one, but cannot alter UI or display mirrors.
    if (!_isCurrent(generation, loc)) return;
    _lastApplied = loc;
    Intl.defaultLocale = loc.toLanguageTag();
    _text = next;
    try {
      RuleNameResolver.I.relocalize(TemplateLoader.cachedOrNull(loc.languageCode));
    } catch (_) {}
    notifyListeners();
  }

  static PluralResolver _resolver(String tag) => switch (tag) {
        'ru' => const RuPluralResolver(),
        'zh' => const ZhPluralResolver(),
        _ => const EnPluralResolver(),
      };

  static GetLocalText _fallback(String tag) => GetLocalText(null, _resolver(tag));

  /// §285 — собрать GetLocalText для [tag]: resolver по языку + словарь из
  /// `assets/l10n/<tag>/ui.json`. Для 'en' (и любого отсутствующего файла) словарь
  /// = null → чистый fallback на английский ключ (английский базовый и живёт в
  /// коде — отдельного словаря для него нет by design).
  /// Бросить может (нет ассета / битый JSON) — вызывается под общим try
  /// _applyLocale, где сбой не блокирует переключение языка.
  static Future<GetLocalText> _buildGetLocalText(String tag) async {
    final resolver = _resolver(tag);
    if (tag == 'en') return GetLocalText(null, resolver);
    try {
      final raw = await rootBundle.loadString('assets/l10n/$tag/ui.json');
      final dict = jsonDecode(raw) as Map<String, dynamic>;
      return GetLocalText(dict, resolver);
    } on FlutterError {
      // Ассета нет в бандле → fallback-локализатор (английский ключ).
      return GetLocalText(null, resolver);
    }
  }
}
