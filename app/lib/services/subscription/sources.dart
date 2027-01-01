import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart' show IOClient;

import '../../models/node_spec.dart';
import '../../models/node_warning.dart';
import '../../models/server_list.dart';
import '../../models/subscription_meta.dart';
import '../../models/ui_msg.dart';
import '../error_humanize.dart';
import '../parser/body_decoder.dart';
import '../parser/engine/decoders.dart' show decodeUtf8Lenient;
import '../app_log.dart';
import '../parser/parse_all.dart';
import '../parser/text_lines.dart';
import '../url_mask.dart';
import '../usage_stats/usage_sender.dart' show resolveUsagePath, usagePathClient;
import '../utf8_decode.dart';
import 'http_cache.dart';
import 'subscription_identity.dart';
import 'input_helpers.dart' show isFileSubscription;
import '../payloads/request_headers.dart';
import '../payloads/request_redirects.dart';

/// Источник подписки/узлов (§3.1 спеки 026). Sealed — топ-функция `fetch`
/// делает exhaustive switch.
sealed class SubscriptionSource {
  const SubscriptionSource();
}

final class UrlSource extends SubscriptionSource {
  final String url;

  /// §289 — per-subscription слепок идентичности. `null` → фетч использует
  /// глобальный `SubscriptionIdentity` (режим Default). Не-null → ТОЛЬКО эти
  /// значения (режим Custom), глобальные игнорируются.
  final SubscriptionIdentityOverride? identity;
  final String? payloadId;
  final List<String> trustedRedirectOrigins;
  final ConfirmSubscriptionRedirect? confirmRedirect;

  final Duration timeout;
  const UrlSource(
    this.url, {
    this.identity,
    this.payloadId,
    this.trustedRedirectOrigins = const [],
    this.confirmRedirect,
    // Короткий таймаут на попытку. Fetch делает 3 попытки с exp backoff
    // (1s, 3s): 9+1+9+3+9 ≈ 31s worst case (см. `_fetch`); в режиме Proxy
    // при поднятом подключении ещё одна, через свой прокси (≤ 9s).
    this.timeout = const Duration(seconds: 9),
  });
}

final class FileSource extends SubscriptionSource {
  final File file;
  const FileSource(this.file);
}

final class ClipboardSource extends SubscriptionSource {
  final String contents;
  const ClipboardSource(this.contents);
}

final class InlineSource extends SubscriptionSource {
  final String body;
  const InlineSource(this.body);
}

final class QrSource extends SubscriptionSource {
  final String content;
  const QrSource(this.content);
}

class FetchResult {
  final String body;
  final SubscriptionMeta? meta;
  final Map<String, String> headers;
  final List<String> trustedRedirectOrigins;
  /// Ephemeral provenance of a network response. Never stored in the URL-based
  /// offline cache or used for logging. The validator is only eligible after
  /// the controller successfully accepts this response.
  final String? requestKey;
  final String? revalidationTag;
  final int? globalProfileRevision;

  /// A 304 carries a replay of this exact previously accepted entry state,
  /// not a free-standing network body that other entries may apply.
  final String? revalidatedStateKey;

  bool get profileStillCurrent => globalProfileRevision == null ||
      globalProfileRevision == SubscriptionIdentity.revision;

  const FetchResult(this.body,
      [this.meta, this.headers = const {}, this.trustedRedirectOrigins = const [],
      this.requestKey, this.revalidationTag, this.globalProfileRevision,
      this.revalidatedStateKey]);
}

class ParseResult {
  final List<NodeSpec> nodes;
  final SubscriptionMeta? meta;
  final DecodedBody decoded;
  final String rawBody;
  final Map<String, String> headers;

  /// §506 — ПРИЧИНЫ отбраковки записей тела (`parseAll(dropped:)`). Раньше
  /// `parseFromSource` звал `parseAll` без этого аргумента, и на прод-пути
  /// подписки причины не собирались вовсе: их видел только конформанс-раннер
  /// корпуса. Из-за этого «0 серверов» приходило к пользователю без слова о
  /// том, почему, — даже когда причина у разбора была.
  final List<NodeWarning> dropped;

  const ParseResult(this.nodes, this.decoded,
      [this.meta,
      this.rawBody = '',
      this.headers = const {},
      this.dropped = const []]);
}

/// Fetch + decode + parse — верхнеуровневый pipeline одного источника (§3.1).
///
/// Мержит HTTP-заголовки с inline псевдо-заголовками (`# profile-title: …`
/// в начале тела) — некоторые провайдеры кладут метаданные в комменты,
/// а не в HTTP-headers. HTTP первичны, inline как fallback.
///
/// §652 C — две половины: [fetchRaw] (сеть, ретраи — ожидание I/O на main)
/// и [parseFetched] (счёт). Контроллер подписок зовёт их порознь и разбирает
/// тело подписки в отдельном isolate.
Future<ParseResult> parseFromSource(SubscriptionSource source,
        {http.Client? client}) async =>
    parseFetched(await fetchRaw(source, client: client));

/// §603 — разбор уже полученного ответа (тело + HTTP-заголовки) без сети.
/// Для повторного разбора снапшота файловой подписки и для записей с тем же
/// URL в одном проходе автообновления: ответ первого фетча разбирается для
/// каждой записи заново (свои import-правила). [FetchResult.meta] не читается
/// — метаданные заново собираются из заголовков.
///
/// [decoded] — тело, уже декодированное вызывающим (воркер разбора делит
/// большой список ссылок до `parseAll`, §772); `null` — декодируется здесь.
ParseResult parseFetched(FetchResult fetch, {DecodedBody? decoded}) {
  final inline = _inlineHeaders(fetch.body);
  // inline под капотом, HTTP поверх — HTTP первичны.
  final merged = <String, String>{...inline, ...fetch.headers};
  final meta = _metaFromHeaders(merged);
  final body = decoded ?? decode(fetch.body);
  // §302 — import-rules здесь НЕ применяются: они работают над готовым
  // JSON узла (`NodeSpec.emit`), а не над текстом тела, и применяются в
  // контроллере уже после парсинга. Так одно правило работает для всех
  // форматов подписки (URI-строки / Xray-JSON / INI).
  // §506 — причины собираются и на прод-пути: см. [ParseResult.dropped].
  final dropped = <NodeWarning>[];
  final nodes = parseAll(body, dropped: dropped);
  return ParseResult(nodes, body, meta, fetch.body, fetch.headers, dropped);
}

// §219 — паттерн на module-level: раньше `_commentPrefixRe` компилился на
// КАЖДОЙ итерации цикла разбора комментариев.
final _commentPrefixRe = RegExp(r'^(#+|//|;)\s*');

/// Извлекает `# key: value` из первых строк-комментариев тела подписки.
/// Поддерживает `#`, `//`, `;` как префиксы, стопается на первой не-comment
/// не-пустой строке. Дальше неё документ не читается ([lazyLines]).
Map<String, String> _inlineHeaders(String body) {
  final out = <String, String>{};
  for (final raw in lazyLines(body)) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final isComment = line.startsWith('#') ||
        line.startsWith('//') ||
        line.startsWith(';');
    if (!isComment) break; // первая нормальная строка — секция комментов кончилась
    // Сносим префикс-коммент, оставляем содержимое.
    final stripped = line.replaceFirst(_commentPrefixRe, '');
    final colon = stripped.indexOf(':');
    if (colon <= 0) continue;
    final key = stripped.substring(0, colon).trim().toLowerCase();
    final value = stripped.substring(colon + 1).trim();
    if (key.isEmpty || value.isEmpty) continue;
    // Только «подписочные» ключи — не захватывать произвольные комменты.
    // content-disposition используется как fallback для имени подписки
    // (см. _metaFromHeaders).
    if (const {
      'profile-title',
      'profile-update-interval',
      'profile-web-page-url',
      'support-url',
      'subscription-userinfo',
      'content-disposition',
      // §648 — описание подписки (легенда к эмодзи и т.п.).
      'announce',
    }.contains(key)) {
      out[key] = value;
    }
  }
  return out;
}

/// Backoff'ы между ретраями `_fetch`. Прод-значения; тесты подменяют на
/// нулевые (`fetchBackoffsForTesting`), иначе каждый ретрай-кейс спал бы
/// 1s+3s и в параллельном suite (§101) сдвигался к таймауту → flaky.
const _prodFetchBackoffs = [Duration(seconds: 1), Duration(seconds: 3)];
List<Duration>? _fetchBackoffsOverride;

/// Только для тестов: подменить backoff'ы ретраев. `null` возвращает
/// прод-поведение. Вызывать в `setUp`/`tearDown`.
set fetchBackoffsForTesting(List<Duration>? value) =>
    _fetchBackoffsOverride = value;

/// A subscription URL or response can contain private credentials. Network
/// exceptions are not display strings: keep only understood error categories.
UiMsg subscriptionFetchError(Object? error) {
  if (error is SubscriptionRedirectBlocked) {
    final origin = Uri.tryParse(error.origin);
    if (origin != null && isSubscriptionHttpUri(origin)) {
      return RawMsg(SubscriptionRedirectBlocked(origin.origin).toString());
    }
    return RawMsg(const SubscriptionRedirectRejected().toString());
  }
  if (error is SubscriptionRedirectRejected) {
    return RawMsg(error.toString());
  }
  if (error is TimeoutException || error is FormatException) {
    return humanizeError(error!);
  }
  if (error is HttpException) {
    final match = RegExp(r'^HTTP (\d{3})(?: |$)').firstMatch(error.message);
    if (match != null) return HttpStatusMsg(int.parse(match.group(1)!));
    if (error.message == 'Invalid subscription URL') {
      return const ErrMsg(ErrKey.invalidSubscription);
    }
  }
  if (error is HandshakeException || error is TlsException) {
    return const RawMsg('TLS connection failed');
  }
  return const ErrMsg(ErrKey.noConnection);
}

/// Прямой HTTP GET без декода/парса. Для UI «Source» — показать живой
/// ответ сервера как есть; сетевая половина [parseFromSource] (§652 C).
/// Не пишет в кэш.
Future<FetchResult> fetchRaw(SubscriptionSource source,
    {http.Client? client, FetchResult? validatedSnapshot,
    String? validatedStateKey}) async {
  // §219 — закрываем ТОЛЬКО самосозданный клиент (инжектированный извне
  // закрывает владелец): иначе `http.Client()` течёт на каждый fetch.
  final owned = client == null;
  final c = client ?? http.Client();
  try {
    return await _fetch(source, c, validatedSnapshot: validatedSnapshot,
        validatedStateKey: validatedStateKey);
  } finally {
    if (owned) c.close();
  }
}

/// §603 — ответ источника подписки для вкладки Source. Онлайн — живой GET
/// ([fetchRaw]); файловая (`file:`) — снапшот из [HttpCache]: адреса для
/// запроса у неё нет. Снапшота нет → пустое тело.
Future<FetchResult> fetchSourceSnapshot(String url,
    {SubscriptionIdentityOverride? identity,
    String? payloadId,
    List<String> trustedRedirectOrigins = const [],
    http.Client? client}) async {
  if (isFileSubscription(url)) {
    return FetchResult(await HttpCache.loadBody(url) ?? '', null,
        await HttpCache.loadHeaders(url) ?? const {});
  }
  return fetchRaw(UrlSource(url, identity: identity, payloadId: payloadId,
      trustedRedirectOrigins: trustedRedirectOrigins), client: client);
}

/// Тело ответа как текст. Без `charset` в Content-Type пакет http читает байты
/// как latin1, и флаги с кириллицей в именах узлов портятся; подписки пишут в
/// UTF-8. Байты, которые UTF-8 не являются, читаются как раньше.
@visibleForTesting
String subscriptionBodyText(http.Response resp) {
  final type = resp.headers['content-type'] ?? '';
  if (type.toLowerCase().contains('charset=')) return resp.body;
  return utf8DecodeOrNull(resp.bodyBytes) ?? resp.body;
}

/// Прямой путь не дал ответа: таймаут, соединение, DNS, TLS. Ответ с кодом
/// HTTP и петля перенаправлений сюда не относятся — сервер достижим.
bool _isNetworkFailure(Object? e) => switch (e) {
      TimeoutException() || SocketException() || TlsException() => true,
      http.ClientException(message: final m) => !m.startsWith('Redirect'),
      _ => false,
    };

/// Одна запасная попытка через собственный локальный прокси приложения. В
/// режиме Proxy туннеля нет, и запрос приложения идёт мимо VPN; прокси ведёт
/// его через узел. `null` — попытки не было или она не удалась: наружу уходит
/// исходная ошибка [direct].
///
/// Путь — тот же, что у статистики ([resolveUsagePath]): подключение выключено
/// или прокси только SOCKS — `null`, есть туннель — обычный трафик (`viaProxy`
/// == false). На поиск пути и сам запрос вместе — не дольше [limit].
Future<http.Response?> _getViaOwnProxy(
  Uri target,
  Map<String, String> headers, {
  required Duration limit,
  required Object? direct,
  required Set<String> trustedOrigins,
  ConfirmSubscriptionRedirect? confirmRedirect,
  void Function()? assertCurrent,
}) async {
  final spent = Stopwatch()..start();
  final where = maskSubscriptionUrl('$target');
  String text(Object? e) => subscriptionFetchError(e).renderEn();
  http.Client? client;
  try {
    final path = await resolveUsagePath(true).timeout(limit);
    if (path == null || !path.viaProxy) return null;
    AppLog.I.warning('Direct fetch failed for $where: ${text(direct)} — '
        "trying through the app's own proxy (${path.proxy})");
    client = IOClient(usagePathClient(path));
    final resp = await getSubscriptionWithRedirects(client, target, headers,
        timeout: limit - spent.elapsed, trustedOrigins: trustedOrigins,
        confirmRedirect: confirmRedirect, assertCurrent: assertCurrent);
    // A GET without Range/validators must not accept a partial response or an
    // unsolicited 304 as the subscription body.
    if (resp.statusCode >= 400 || resp.statusCode == 206 ||
        resp.statusCode == 304) {
      throw HttpException('HTTP ${resp.statusCode}');
    }
    AppLog.I.info("Fetch through the app's own proxy succeeded for $where");
    return resp;
  } on SubscriptionRequestSuperseded {
    rethrow;
  } on SubscriptionRedirectBlocked {
    rethrow;
  } on SubscriptionRedirectRejected {
    rethrow;
  } catch (e) {
    // Клиента ещё нет — не узнали путь: попытки не было.
    if (client != null) {
      AppLog.I.warning(
          "Fetch through the app's own proxy failed for $where: ${text(e)}");
    }
    return null;
  } finally {
    client?.close();
  }
}

/// A profile changed before a request or retry was sent. The controller
/// releases its own fetching marker rather than recording a provider failure.
class SubscriptionRequestSuperseded implements Exception {
  const SubscriptionRequestSuperseded();
}

String _requestKey(Uri target, Map<String, String> headers, String? payloadId,
    SubscriptionIdentityOverride? identity, Set<String> trustedOrigins,
    int? globalRevision) {
  final canonical = <String, String>{
    for (final entry in headers.entries) entry.key.toLowerCase(): entry.value,
  };
  final names = canonical.keys.toList()..sort();
  // Hash all actual request headers, including Basic authorization, in memory.
  // Never reuse validators on merely a matching URL or catalog adapter ID.
  return sha256.convert(utf8.encode(jsonEncode([
    target.toString(),
    payloadId,
    identity == null,
    globalRevision,
    for (final name in names) [name, canonical[name]],
    trustedOrigins.toList()..sort(),
  ]))).toString();
}

/// Only the currently effective request may apply an asynchronous response.
/// Local/prefetched fixtures without network provenance keep their old path.
Future<bool> matchesSubscriptionRequest(UrlSource source, FetchResult result) async {
  if (result.requestKey == null) return true;
  if (!result.profileStillCurrent) return false;
  try {
    final revision = source.identity == null ? SubscriptionIdentity.revision : null;
    final target = Uri.parse(source.url);
    final headers = <String, String>{
      ...await resolveSubscriptionIdentityHeaders(source.identity, source.payloadId),
      ...basicAuthHeader(target),
    };
    return result.profileStillCurrent &&
        result.requestKey == _requestKey(target, headers, source.payloadId,
            source.identity, source.trustedRedirectOrigins.toSet(), revision);
  } catch (_) {
    return false;
  }
}

// Quoted, ASCII-only ETags; bounded and no controls or list syntax outside
// the quoted token. Unsupported validators simply cause a normal full fetch.
final _entityTag = RegExp(r'^(?:W/)?"[!#-~]*"$');

String? _responseTag(Map<String, String> headers, Map<String, String> request) {
  final tag = headers['etag'];
  if (tag == null || tag.length > 512 ||
      _entityTag.matchAsPrefix(tag)?.end != tag.length) {
    return null;
  }
  final cacheControl = (headers['cache-control'] ?? '').toLowerCase();
  if (RegExp(r'(^|[,;\s])no-store($|[,;\s=])').hasMatch(cacheControl)) return null;
  final sent = request.keys.map((name) => name.toLowerCase()).toSet();
  final vary = (headers['vary'] ?? '').toLowerCase().split(',');
  if (vary.any((name) => name.trim().isNotEmpty && !sent.contains(name.trim()))) {
    return null;
  }
  return tag;
}

Future<FetchResult> _fetch(SubscriptionSource source, http.Client client,
    {FetchResult? validatedSnapshot, String? validatedStateKey}) async {
  switch (source) {
    case UrlSource(
        url: final u,
        identity: final id,
        timeout: final t,
        :final payloadId,
        :final trustedRedirectOrigins,
        :final confirmRedirect,
      ):
      final globalRevision = id == null ? SubscriptionIdentity.revision : null;
      void assertCurrent() {
        if (globalRevision != null &&
            globalRevision != SubscriptionIdentity.revision) {
          throw const SubscriptionRequestSuperseded();
        }
      }
      final profileHeaders = await resolveSubscriptionIdentityHeaders(id, payloadId);
      // A catalog read can yield while the user changes a Default profile.
      assertCurrent();
      final target = Uri.parse(u);
      final trustedOrigins = trustedRedirectOrigins.toSet();
      // Учётные данные из userinfo в текст ошибки не попадают: он уходит в
      // лог и на экран.
      final shown = maskSubscriptionUrl(u);
      final reqHeaders = <String, String>{
        ...profileHeaders,
        ...basicAuthHeader(target),
      };
      // 3 попытки с exp backoff (1s, 3s) — worst case ~31s (9+1+9+3+9).
      // Retry нужен для transient'ов мобильной сети (DNS fail, RST сразу
      // после TCP-open, DDoS-guard challenge, 5xx). 4xx — permanent,
      // не ретраим (auth fail, removed subscription).
      Object? lastErr;
      var answered = false; // сервер хоть раз ответил кодом HTTP
      String requestKey() => _requestKey(target, reqHeaders, payloadId, id,
          trustedOrigins, globalRevision);
      final previous = validatedSnapshot;
      var candidate = target.scheme == 'https' &&
              previous != null &&
              validatedStateKey != null &&
              previous.profileStillCurrent &&
              previous.requestKey == requestKey() &&
              previous.revalidationTag != null
          ? previous
          : null;

      FetchResult result(http.Response resp, {required bool direct}) => FetchResult(
          subscriptionBodyText(resp),
          _metaFromHeaders(resp.headers),
          Map<String, String>.unmodifiable(resp.headers),
          List.unmodifiable(trustedOrigins),
          requestKey(),
          direct && target.scheme == 'https' && resp.statusCode == 200
              ? _responseTag(resp.headers, reqHeaders)
              : null,
          globalRevision);
      final backoffs = _fetchBackoffsOverride ?? _prodFetchBackoffs;
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          assertCurrent();
          var redirected = false;
          if (candidate?.requestKey != requestKey()) candidate = null;
          final snapshot = candidate;
          final request = <String, String>{
            ...reqHeaders,
            if (snapshot != null) 'If-None-Match': snapshot.revalidationTag!,
          };
          final resp = await getSubscriptionWithRedirects(client, target, request,
              timeout: t, trustedOrigins: trustedOrigins,
              confirmRedirect: confirmRedirect, assertCurrent: assertCurrent,
              onRedirect: () {
                redirected = true;
                // A failed redirect may have altered the trusted-origin set;
                // subsequent attempts must use ordinary requests.
                candidate = null;
              });
          if (resp.statusCode == 304) {
            final returnedTag = resp.headers['etag'];
            if (snapshot != null && !redirected && resp.bodyBytes.isEmpty &&
                (returnedTag == null || returnedTag == snapshot.revalidationTag)) {
              final headers = <String, String>{
                ...snapshot.headers,
                for (final header in resp.headers.entries)
                  if (!const {
                    'content-length', 'content-range', 'content-encoding',
                    'transfer-encoding', 'connection',
                  }.contains(header.key))
                    header.key: header.value,
              };
              return FetchResult(snapshot.body, _metaFromHeaders(headers),
                  Map.unmodifiable(headers), List.unmodifiable(trustedOrigins),
                  requestKey(), _responseTag(headers, reqHeaders), globalRevision,
                  validatedStateKey);
            }
            // Inconsistent 304: at most one unconditional retry, within the
            // existing attempt budget. Never manufacture an empty response.
            if (snapshot != null) {
              candidate = null;
              answered = true;
              lastErr = HttpException('HTTP 304 for $shown');
              continue;
            }
            throw HttpException('HTTP 304 for $shown');
          }
          if (resp.statusCode == 206) {
            throw HttpException('HTTP 206 for $shown');
          }
          if (resp.statusCode >= 400 && resp.statusCode < 500) {
            throw HttpException('HTTP ${resp.statusCode} for $shown');
          }
          if (resp.statusCode >= 500) {
            throw HttpException('HTTP ${resp.statusCode} for $shown');
          }
          return result(resp, direct: !redirected);
        } on SubscriptionRequestSuperseded {
          rethrow;
        } on SubscriptionRedirectBlocked {
          rethrow;
        } on SubscriptionRedirectRejected {
          rethrow;
        } on HttpException catch (e) {
          lastErr = e;
          answered = true;
          // 4xx permanent — не ретраим.
          if (e.message.contains(RegExp(r'HTTP (?:4\d\d|206|304)\b'))) rethrow;
          if (attempt < backoffs.length) {
            await Future<void>.delayed(backoffs[attempt]);
          }
        } catch (e) {
          lastErr = e;
          if (attempt < backoffs.length) {
            await Future<void>.delayed(backoffs[attempt]);
          }
        }
      }
      if (!answered && _isNetworkFailure(lastErr)) {
        assertCurrent();
        // A different network path is not a validated direct cache.
        final resp = await _getViaOwnProxy(target, reqHeaders,
            limit: t, direct: lastErr, trustedOrigins: trustedOrigins,
            confirmRedirect: confirmRedirect, assertCurrent: assertCurrent);
        if (resp != null) return result(resp, direct: false);
      }
      throw lastErr ?? Exception('fetch failed');
    case FileSource(file: final f):
      return FetchResult(await f.readAsString());
    case ClipboardSource(contents: final c):
      return FetchResult(c);
    case InlineSource(body: final b):
      return FetchResult(b);
    case QrSource(content: final c):
      return FetchResult(c);
  }
}

/// Учётные данные из userinfo адреса (`https://user:pass@host/…`) заголовком
/// `Authorization: Basic` (контракт 1.1.176: так отдаёт подписку узел
/// TrustTunnel). Пустая карта — userinfo в адресе нет.
///
/// Заголовок ставится явно, а не оставляется HTTP-клиенту: клиент `dart:io`
/// кодирует userinfo как написано, вместе с percent-экранированием, и пароль
/// с `@`, `:` или `%` уходил бы на сервер искажённым; клиент-подмена в тестах
/// и вовсе ничего не ставит.
Map<String, String> basicAuthHeader(Uri uri) {
  final info = uri.userInfo;
  if (info.isEmpty) return const {};
  final colon = info.indexOf(':');
  String plain(String s) {
    try {
      return Uri.decodeComponent(s);
    } catch (_) {
      return s;
    }
  }

  final user = plain(colon < 0 ? info : info.substring(0, colon));
  final pass = colon < 0 ? '' : plain(info.substring(colon + 1));
  return {
    'Authorization': 'Basic ${base64.encode(utf8.encode('$user:$pass'))}',
  };
}

/// §650 — значение заголовка вида `base64:…`, расшифрованное в UTF-8.
/// `null` — нет префикса `base64:` или base64 битый. Общий декодер для
/// разбора `profile-title` и показа заголовков на вкладке Source.
String? decodeBase64HeaderValue(String raw) {
  const prefix = 'base64:';
  if (!raw.startsWith(prefix)) return null;
  try {
    return decodeUtf8Lenient(base64.decode(raw.substring(prefix.length)));
  } catch (_) {
    return null;
  }
}

/// Некоторые сервера (Liberty и др.) отдают title как
/// `base64:TGliZXJ0eSBWUE4g...`. Декодируем если есть префикс.
String? _decodeBase64Title(String? raw) {
  if (raw == null) return null;
  return decodeBase64HeaderValue(raw) ?? raw;
}

/// §648 — предел длины описания подписки, в графемах.
const kAnnounceMaxGraphemes = 2000;

final _crlfRe = RegExp(r'\r\n?');
final _manyNewlinesRe = RegExp(r'\n{3,}');

/// §648 — заголовок `announce`: `base64:…` (UTF-8) или открытый текст.
/// Нормализация: `\r\n` → `\n`, обрезка краёв, больше двух переводов строки
/// подряд → два, не длиннее [kAnnounceMaxGraphemes] графем. Пустой результат
/// и битый base64 — `null` (битый — с предупреждением в AppLog).
String? parseAnnounceHeader(String? raw) {
  if (raw == null) return null;
  var text = raw.trim();
  const prefix = 'base64:';
  if (text.startsWith(prefix)) {
    try {
      text = decodeUtf8Lenient(base64.decode(text.substring(prefix.length)));
    } catch (_) {
      AppLog.I.warning('[subscription] announce: broken base64');
      return null;
    }
  }
  text = text
      .replaceAll(_crlfRe, '\n')
      .trim()
      .replaceAll(_manyNewlinesRe, '\n\n');
  if (text.isEmpty) return null;
  final chars = text.characters;
  if (chars.length > kAnnounceMaxGraphemes) {
    text = chars.take(kAnnounceMaxGraphemes).toString().trimRight();
  }
  return text;
}

/// Достаёт имя файла из `Content-Disposition` (RFC 6266). Порядок:
/// `filename*=UTF-8''<percent-encoded>` (RFC 5987, юникод) → `filename="…"`
/// → `filename=…`. Используется как fallback для `profile-title`, когда
/// провайдер не ставит кастомный заголовок, но стандартную админку (Marzban,
/// 3x-ui, XrayR) — ставит. Расширение `.txt/.yaml/.yml/.json/.conf`
/// срезаем — это имя подписки, не файла.
String? _parseContentDispositionFilename(String? header) {
  if (header == null || header.isEmpty) return null;
  String? name;
  // RFC 5987: filename*=UTF-8''<percent-encoded> — приоритетнее.
  final ext = RegExp(
    r"filename\*\s*=\s*(?:UTF-8|utf-8)''([^;]+)",
    caseSensitive: false,
  ).firstMatch(header);
  if (ext != null) {
    try {
      final decoded = Uri.decodeComponent(ext.group(1)!.trim());
      if (decoded.isNotEmpty) name = decoded;
    } catch (_) {/* fallthrough */}
  }
  if (name == null) {
    final m = RegExp(
      r'filename\s*=\s*("([^"]*)"|([^;]+))',
      caseSensitive: false,
    ).firstMatch(header);
    if (m != null) {
      final raw = (m.group(2) ?? m.group(3) ?? '').trim();
      if (raw.isNotEmpty) name = raw;
    }
  }
  if (name == null) return null;
  var out = name;
  // Срезаем расширения типичных подписочных файлов. §219 — lowercase один раз
  // до цикла (было .toLowerCase() на каждой из 5 итераций).
  final outLower = out.toLowerCase();
  for (final e in const ['.txt', '.yaml', '.yml', '.json', '.conf']) {
    if (outLower.endsWith(e)) {
      out = out.substring(0, out.length - e.length);
      break;
    }
  }
  out = out.trim();
  return out.isEmpty ? null : out;
}

/// §603 — `profile-update-interval`: целое ≥ 0 (часы), иначе `null`
/// (заголовок игнорируется). 0 — «по серверу», состояние обратимое.
int? parseUpdateIntervalHeader(String? raw) {
  final n = int.tryParse((raw ?? '').trim());
  return n == null || n < 0 ? null : n;
}

/// §685 — интервал по умолчанию, когда подписка в режиме «As subscription»,
/// а сервер `profile-update-interval` не прислал.
const int kDefaultSubscriptionUpdateIntervalHours = 24;

/// §129/§603/§685 — настройка интервала после успешного фетча. Выбор
/// пользователя (`-1`, `0` = «As subscription», `> 0`) заголовок сервера не
/// перезаписывает; серверное значение живёт в `meta.updateIntervalHours`.
/// `< -1` пользователь выставить не может — это отрицательное значение,
/// принятое от сервера до §603; лечим в «As subscription».
int nextUpdateIntervalHours(int current) => current < -1 ? 0 : current;

/// §685 — действующий интервал: его читают автообновление, GC отметок и UI.
///   `setting == 0` («As subscription») — серверное значение (`0` = сервер
///   отключил автообновление), без заголовка — 24 ч;
///   иначе `setting` (`-1` = «Don't auto-update», `> 0` = выбор пользователя).
int effectiveUpdateIntervalHours(int setting, int? server) {
  if (setting != 0) return setting;
  return server ?? kDefaultSubscriptionUpdateIntervalHours;
}

SubscriptionMeta? _metaFromHeaders(Map<String, String> h) {
  // §219 — строим lower-map ОДИН раз: раньше get() линейно сканировал h.keys
  // с .toLowerCase() на каждом, и звался 6 раз → O(n×6). Ключи выше по стеку
  // уже уникальны; при коллизии регистра берём первое вхождение.
  final hLower = <String, String>{};
  for (final e in h.entries) {
    hLower.putIfAbsent(e.key.toLowerCase(), () => e.value);
  }
  String? get(String key) => hLower[key.toLowerCase()];

  final userInfo = get('subscription-userinfo');
  // Fallback-цепочка для имени: profile-title → content-disposition.
  // profile-title первичен — провайдер явно обозначил имя подписки.
  // content-disposition — стандартный HTTP header, который многие админки
  // (Marzban/3x-ui/XrayR) ставят автоматически, но без кастомного
  // profile-title.
  final title = _decodeBase64Title(get('profile-title')) ??
      _parseContentDispositionFilename(get('content-disposition'));
  final webPage = get('profile-web-page-url');
  final support = get('support-url');
  final updateIntervalRaw = get('profile-update-interval');
  // §648 — HTTP-заголовок приоритетнее ключа из комментариев тела: слияние
  // в [parseFetched] кладёт HTTP поверх inline.
  final announce = parseAnnounceHeader(get('announce'));

  if (userInfo == null &&
      title == null &&
      webPage == null &&
      support == null &&
      updateIntervalRaw == null &&
      announce == null) {
    return null;
  }

  int upload = 0, download = 0, total = 0;
  int? expire;
  if (userInfo != null) {
    for (final p in userInfo.split(';')) {
      final kv = p.trim().split('=');
      if (kv.length != 2) continue;
      final parsed = int.tryParse(kv[1].trim());
      // upload/download/total: дефолт 0 (нет трафика). expire: §219 — null при
      // непарсимом значении, НЕ 0 (0 = реальный timestamp эпохи 1970-01-01,
      // а не «нет срока»).
      final n = parsed ?? 0;
      switch (kv[0].trim()) {
        case 'upload':
          upload = n;
        case 'download':
          download = n;
        case 'total':
          total = n;
        case 'expire':
          expire = parsed;
      }
    }
  }
  // §603 — отрицательное значение сервера не принимаем: в контроллере `< 0`
  // означает «не обновлять» и сервер его больше не переубедил бы.
  final updateHours = parseUpdateIntervalHeader(updateIntervalRaw);

  return SubscriptionMeta(
    uploadBytes: upload,
    downloadBytes: download,
    totalBytes: total,
    expireTimestamp: validSubscriptionExpiry(expire),
    supportUrl: support,
    webPageUrl: webPage,
    profileTitle: title,
    updateIntervalHours: updateHours,
    announce: announce,
  );
}
