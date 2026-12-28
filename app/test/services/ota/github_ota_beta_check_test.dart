import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/services/install_source.dart';
import 'package:lxbox/services/ota/github_ota_release.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/update_checker.dart';
import 'package:lxbox/vpn/platform_channels.dart';

const _installed = '2.28.0-rc.3';
const _repoPath = '/repos/quiitar/MonetBox/releases';
const _betaCheckKey = 'ota_beta_last_check_at';
const _betaCacheKey = 'ota_beta_last_known_version';
const _betaDismissKey = 'ota_beta_dismissed_version';

Map<String, dynamic> _release(
  String tag, {
  bool draft = false,
  bool prerelease = true,
  String? url,
  String? published = '2026-12-27T06:00:00Z',
  bool verified = true,
  String abi = 'arm64-v8a',
}) {
  final name = 'LxBox-$tag-$abi.apk';
  return {
    'tag_name': tag,
    'name': tag,
    'html_url': url ?? githubOtaReleasePage(tag),
    'draft': draft,
    'prerelease': prerelease,
    'published_at': published,
    'assets': [
      {
        'name': name,
        'size': 2048,
        'state': 'uploaded',
        'browser_download_url': '$githubOtaReleases/download/$tag/$name',
        if (verified) 'digest': 'sha256:${'a' * 64}',
      },
    ],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<Uri> log;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('monetbox_beta_ota_');
    messenger.setMockMethodCallHandler(channel, (_) async => tmp.path);
    SettingsStorage.resetCacheForTesting();
    InstallSourceResolver.setForTest(InstallSource.github);
    UpdateChecker.I.latest.value = null;
    log = [];
  });

  tearDown(() async {
    await SettingsStorage.settleSavesForTesting();
    UpdateChecker.I.latest.value = null;
    InstallSourceResolver.resetForTest();
    SettingsStorage.resetCacheForTesting();
    messenger.setMockMethodCallHandler(channel, null);
    await tmp.delete(recursive: true);
  });

  Future<T> withNet<T>(
    Future<T> Function() body,
    Object Function(Uri) response, {
    int status = 200,
  }) => http.runWithClient(
    body,
    () => MockClient((req) async {
      log.add(req.url);
      return http.Response(jsonEncode(response(req.url)), status);
    }),
  );

  test('beta opt-in sees a verified stable even without any RC', () async {
    await SettingsStorage.setVar('ota_receive_beta', 'true');
    final result = await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: '2.27.3-dev.9'),
      (_) => [_release('v2.27.4', prerelease: false)],
    );
    expect(result.kind, UpdateCheckKind.newer);
    expect(result.info?.tag, 'v2.27.4');
    expect(result.info?.ota?.canDownload, isTrue);
  });

  test('dev.14 sees Station RC1 only after opting in to GitHub beta', () async {
    const local = '2.27.3-dev.14';
    const candidate = 'v2.27.4-rc.1';
    const stable = 'v2.27.3';
    const abiChannel = MethodChannel(PlatformChannels.otaInstaller);
    final checker = UpdateChecker.I;
    // GitHub release metadata contains exact asset names and digests, not APK
    // signing certificates. Signature verification remains a separate Android
    // gate before installation; these are synthetic response fixtures.
    final beta = _release(candidate)
      ..['assets'] = [
        for (final abi in ['arm64-v8a', 'armeabi-v7a', 'x86_64', 'universal'])
          (_release(candidate, abi: abi)['assets'] as List).single,
        {
          'name': 'checksums.txt',
          'size': 392,
          'state': 'uploaded',
          'browser_download_url':
              '$githubOtaReleases/download/$candidate/checksums.txt',
        },
      ];
    messenger.setMockMethodCallHandler(abiChannel, (call) async {
      expect(call.method, 'supportedAbis');
      return ['arm64-v8a', 'armeabi-v7a'];
    });
    try {
      expect(await checker.betaUpdatesEnabled(localVersion: local), isFalse);
      final defaultCheck = await withNet(
        () => checker.forceCheck(localVersion: local),
        (_) => _release(stable, prerelease: false),
      );
      expect(log.single, Uri.parse(githubOtaLatestApi));
      expect(defaultCheck.kind, UpdateCheckKind.upToDate);
      expect(defaultCheck.checkedTag, stable);
      expect(checker.latest.value, isNull);

      log.clear();
      await withNet(
        () => checker.setBetaUpdatesEnabled(localVersion: local, enabled: true),
        (_) => throw StateError('channel toggle must not access the network'),
      );
      expect(log, isEmpty);
      expect(await checker.betaUpdatesEnabled(localVersion: local), isTrue);
      final offered = await withNet(
        () => checker.forceCheck(localVersion: local),
        (_) => [_release(stable, prerelease: false), beta],
      );
      expect(log.single.host, 'api.github.com');
      expect(log.single.path, _repoPath);
      expect(log.single.queryParameters, {'per_page': '100', 'page': '1'});
      expect(isNewerGitHubOtaBetaTag(candidate, local), isTrue);
      expect(isNewerGitHubOtaTag(candidate, local), isFalse);
      expect(offered.kind, UpdateCheckKind.newer);
      expect(offered.info?.tag, candidate);
      final release = offered.info!.ota!;
      expect(release.canDownload, isTrue);
      expect(release.versionName, '2.27.4-rc.1');
      expect(
        release.checksums,
        Uri.parse('$githubOtaReleases/download/$candidate/checksums.txt'),
      );
      final apk = release.selectAsset(['arm64-v8a', 'armeabi-v7a'])!;
      expect(apk.name, 'LxBox-v2.27.4-rc.1-arm64-v8a.apk');
      expect(apk.sha256, 'a' * 64);

      log.clear();
      await withNet(
        () =>
            checker.setBetaUpdatesEnabled(localVersion: local, enabled: false),
        (_) => throw StateError('channel toggle must not access the network'),
      );
      expect(log, isEmpty);
      expect(checker.latest.value, isNull);
      final stableOnly = await withNet(
        () => checker.forceCheck(localVersion: local),
        (_) => _release(stable, prerelease: false),
      );
      expect(log.single, Uri.parse(githubOtaLatestApi));
      expect(stableOnly.kind, UpdateCheckKind.upToDate);
      expect(stableOnly.checkedTag, stable);
    } finally {
      messenger.setMockMethodCallHandler(abiChannel, null);
    }
  });

  test('opted-in no-base dev can see a newer RC', () async {
    await SettingsStorage.setVar('ota_receive_beta', 'true');
    final result = await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: '0.0.0-dev-abc123'),
      (_) => [
        _release('v2.28.0', prerelease: false),
        _release('v2.28.1-rc.1'),
      ],
    );
    expect(result.kind, UpdateCheckKind.newer);
    expect(result.info?.tag, 'v2.28.1-rc.1');
  });

  test('combined stable tag hydrates status only and shares stable dismissal', () async {
    final checker = UpdateChecker.I;
    final result = await withNet(
      () => checker.forceCheck(localVersion: _installed),
      (_) => [_release('v2.28.0', prerelease: false)],
    );
    expect(result.info?.tag, 'v2.28.0');
    checker.latest.value = null;
    await checker.hydrate(localVersion: _installed);
    expect(checker.latest.value?.tag, 'v2.28.0');
    expect(checker.latest.value?.ota, isNull);
    await checker.dismissCurrent();
    expect(await SettingsStorage.getDismissedUpdateVersion(), 'v2.28.0');
    await checker.hydrate(localVersion: _installed);
    expect(checker.latest.value, isNull);
  });

  test('newer incompatible RC cannot hide compatible stable APK', () async {
    const abiChannel = MethodChannel(PlatformChannels.otaInstaller);
    messenger.setMockMethodCallHandler(abiChannel, (call) async {
      expect(call.method, 'supportedAbis');
      return ['arm64-v8a', 'armeabi-v7a'];
    });
    try {
      final result = await withNet(
        () => UpdateChecker.I.forceCheck(localVersion: _installed),
        (_) => [
          _release('v2.28.0', prerelease: false),
          _release('v2.29.0-rc.1', abi: 'x86_64'),
        ],
      );
      expect(result.kind, UpdateCheckKind.newer);
      expect(result.info?.tag, 'v2.28.0');
    } finally {
      messenger.setMockMethodCallHandler(abiChannel, null);
    }
  });

  test('combined feed ranks final above RC and then higher base RC', () async {
    final finalResult = await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: _installed),
      (_) => [
        _release('v2.28.0-rc.49'),
        _release('v2.28.0', prerelease: false),
      ],
    );
    expect(finalResult.info?.tag, 'v2.28.0');
    final rcResult = await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: _installed),
      (_) => [
        _release('v2.28.0', prerelease: false),
        _release('v2.28.1-rc.1'),
      ],
    );
    expect(rcResult.info?.tag, 'v2.28.1-rc.1');
  });

  test(
    'RC feed chooses the highest numeric published, verified beta tag',
    () async {
      final result = await withNet(
        () => UpdateChecker.I.forceCheck(localVersion: _installed),
        (_) => [
          _release('v2.28.0-rc.9', published: '2026-12-27T08:00:00Z'),
          _release('v2.28.0-rc.10', published: '2026-12-26T08:00:00Z'),
          _release('v2.28.0-rc.2'),
          _release('v9.0.0', prerelease: false, verified: false),
          _release('v9.0.0-dev.1'),
          _release('v9.0.0-rc.50'),
          _release('v9.0.0-rc.0'),
          _release('v9.0.0-rc.01'),
          _release('v9.0.0-rc.11', draft: true),
          _release('v9.0.0-rc.12', prerelease: false),
          _release('v9.0.0-rc.13', published: null),
          _release(
            'v9.0.0-rc.14',
            url: 'https://github.com/other/project/releases/tag/v9.0.0-rc.14',
          ),
          _release('v9.0.0-rc.15', verified: false),
        ],
      );
      expect(log.single.host, 'api.github.com');
      expect(log.single.path, _repoPath);
      expect(log.single.queryParameters, {'per_page': '100', 'page': '1'});
      expect(result.kind, UpdateCheckKind.newer);
      expect(result.info?.tag, 'v2.28.0-rc.10');
      expect(
        result.info?.ota?.selectAsset(['arm64-v8a'])?.name,
        'LxBox-v2.28.0-rc.10-arm64-v8a.apk',
      );
    },
  );

  test(
    'RC feed follows canonical pages rather than trusting publication order',
    () async {
      final first = [
        _release('v2.28.0-rc.11'),
        ...List.generate(99, (_) => _release('v2.28.0', prerelease: false, verified: false)),
      ];
      final result = await withNet(
        () => UpdateChecker.I.forceCheck(localVersion: _installed),
        (uri) => uri.queryParameters['page'] == '1'
            ? first
            : [_release('v2.29.0-rc.1')],
      );
      expect(log.map((uri) => uri.path), [_repoPath, _repoPath]);
      expect(log.map((uri) => uri.queryParameters['page']), ['1', '2']);
      expect(result.kind, UpdateCheckKind.newer);
      expect(result.info?.tag, 'v2.29.0-rc.1');
    },
  );

  test('RC grammar follows versionCode bounds and excludes dev/stable', () {
    for (final tag in ['v0.0.0-rc.1', 'v2.28.0-rc.9', 'v213.99.99-rc.49']) {
      expect(isGitHubOtaBetaTag(tag), isTrue, reason: tag);
      expect(isGitHubOtaBetaVersion(tag.substring(1)), isTrue);
    }
    for (final tag in [
      'v2.28.0-rc.0',
      'v2.28.0-rc.50',
      'v2.28.0-rc.01',
      'v214.0.0-rc.1',
      'v2.100.0-rc.1',
      'v2.0.100-rc.1',
      'v02.28.0-rc.1',
      'v2.28.0-rc.1-dev.3',
      'v2.28.0',
      'v2.28.0-rc.1\n',
      '2.28.0-rc.1',
      'v2.28.0-hotfix1',
    ]) {
      expect(isGitHubOtaBetaTag(tag), isFalse, reason: tag);
    }
    expect(isNewerGitHubOtaBetaTag('v2.28.0-rc.10', '2.28.0-rc.9'), isTrue);
    expect(isNewerGitHubOtaBetaTag('v2.28.0-rc.9', '2.28.0-rc.10'), isFalse);
    expect(isNewerGitHubOtaBetaTag('v2.28.0-rc.2', '2.28.0'), isFalse);
  });

  test(
    'beta APK parser is opt-in and rejects forged or unverifiable assets',
    () {
      const tag = 'v2.28.0-rc.4';
      final good = _release(tag);
      expect(GitHubOtaRelease.parse(good), isNull);
      expect(
        GitHubOtaRelease.parse(good, beta: true)?.versionName,
        '2.28.0-rc.4',
      );
      final goodAsset = (good['assets'] as List).single as Map;
      for (final invalid in [
        {...goodAsset, 'browser_download_url': 'https://other.invalid/app.apk'},
        {...goodAsset, 'digest': 'sha256:wrong'},
        {...goodAsset, 'name': 'LxBox-v2.28.0-rc.5-arm64-v8a.apk'},
        {...goodAsset, 'size': 0},
      ]) {
        expect(
          GitHubOtaRelease.parse({
            ...good,
            'assets': [invalid],
          }, beta: true),
          isNull,
        );
      }
      expect(
        GitHubOtaRelease.parse({
          ...good,
          'assets': [goodAsset, goodAsset],
        }, beta: true),
        isNull,
      );
    },
  );

  test('RC feed never downgrades or offers equal RCs', () async {
    for (final tag in ['v2.28.0-rc.3', 'v2.28.0-rc.2', 'v2.27.9-rc.49']) {
      final result = await withNet(
        () => UpdateChecker.I.forceCheck(localVersion: _installed),
        (_) => [_release(tag)],
      );
      expect(result.kind, UpdateCheckKind.upToDate, reason: tag);
      expect(UpdateChecker.I.latest.value, isNull);
    }
  });

  test(
    'no verified stable or beta is a successful empty check',
    () async {
      final stableDate = DateTime.utc(2026, 12, 26);
      await SettingsStorage.setLastUpdateCheck(stableDate);
      await SettingsStorage.setLastKnownVersion('$githubOtaRepository:v9.0.0');
      final result = await withNet(
        () => UpdateChecker.I.forceCheck(localVersion: _installed),
        (_) => [
          _release('v9.0.0', prerelease: false, verified: false),
          _release('v2.28.0-rc.4', verified: false),
        ],
      );
      expect(log.single.path, _repoPath);
      expect(result.kind, UpdateCheckKind.noRelease);
      expect(result.beta, isTrue);
      expect(UpdateChecker.I.latest.value, isNull);
      expect(await SettingsStorage.getLastUpdateCheck(), stableDate);
      expect(
        await SettingsStorage.getLastKnownVersion(),
        '$githubOtaRepository:v9.0.0',
      );
      expect(
        DateTime.tryParse(await SettingsStorage.getVar(_betaCheckKey, '')),
        isNotNull,
      );
      expect(await SettingsStorage.getVar(_betaCacheKey, ''), '');
    },
  );

  test(
    'beta cache, dismissal and hydration stay separate from stable',
    () async {
      const stableTag = 'v9.0.0';
      await SettingsStorage.setLastKnownVersion(
        '$githubOtaRepository:$stableTag',
      );
      await SettingsStorage.setDismissedUpdateVersion('v9.1.0');
      await UpdateChecker.I.hydrate(localVersion: _installed);
      expect(UpdateChecker.I.latest.value, isNull);
      await withNet(
        () => UpdateChecker.I.forceCheck(localVersion: _installed),
        (_) => [_release('v2.28.0-rc.4')],
      );
      expect(
        await SettingsStorage.getLastKnownVersion(),
        '$githubOtaRepository:$stableTag',
      );
      UpdateChecker.I.latest.value = null;
      await UpdateChecker.I.hydrate(localVersion: _installed);
      expect(UpdateChecker.I.latest.value?.tag, 'v2.28.0-rc.4');
      expect(
        UpdateChecker.I.latest.value?.ota,
        isNull,
        reason: 'cache cannot authorize APKs',
      );
      await UpdateChecker.I.dismissCurrent();
      expect(await SettingsStorage.getVar(_betaDismissKey, ''), 'v2.28.0-rc.4');
      expect(await UpdateChecker.I.isDismissed('v2.28.0-rc.4'), isTrue);
      expect(await SettingsStorage.getDismissedUpdateVersion(), 'v9.1.0');
      await UpdateChecker.I.hydrate(localVersion: _installed);
      expect(UpdateChecker.I.latest.value, isNull);
      await UpdateChecker.I.hydrate(localVersion: '2.28.0');
      expect(UpdateChecker.I.latest.value?.tag, stableTag);
    },
  );

  test('beta auto check honors opt in and independent throttle', () async {
    await SettingsStorage.setLastUpdateCheck(DateTime.now().toUtc());
    await withNet(
      () => UpdateChecker.I.maybeCheck(localVersion: _installed),
      (_) => [_release('v2.28.0-rc.4')],
    );
    expect(log, isEmpty);
    await SettingsStorage.setAutoCheckUpdates(true);
    await withNet(
      () => UpdateChecker.I.maybeCheck(localVersion: _installed),
      (_) => [_release('v2.28.0-rc.4')],
    );
    expect(log.single.path, _repoPath);
    final checked = await SettingsStorage.getVar(_betaCheckKey, '');
    expect(DateTime.tryParse(checked), isNotNull);
    await withNet(
      () => UpdateChecker.I.maybeCheck(localVersion: _installed),
      (_) => [_release('v2.28.0-rc.5')],
    );
    expect(log, hasLength(1));
    expect(await SettingsStorage.getVar(_betaCheckKey, ''), checked);
  });

  test(
    'failed beta API checks do not fall back or write a success timestamp',
    () async {
      for (final status in [403, 404, 503]) {
        final result = await withNet(
          () => UpdateChecker.I.forceCheck(localVersion: _installed),
          (_) => [],
          status: status,
        );
        expect(result.kind, UpdateCheckKind.failed);
        expect(log.last.path, _repoPath);
        expect(await SettingsStorage.getVar(_betaCheckKey, ''), '');
      }
      expect(log, hasLength(3));
    },
  );

  test(
    'failed beta refresh retains status but revokes stale APK metadata',
    () async {
      await withNet(
        () => UpdateChecker.I.forceCheck(localVersion: _installed),
        (_) => [_release('v2.28.0-rc.4')],
      );
      expect(UpdateChecker.I.latest.value?.ota?.canDownload, isTrue);
      final previous = await SettingsStorage.getVar(_betaCheckKey, '');
      final failed = await withNet(
        () => UpdateChecker.I.forceCheck(localVersion: _installed),
        (_) => [],
        status: 503,
      );
      expect(failed.kind, UpdateCheckKind.failed);
      expect(UpdateChecker.I.latest.value?.tag, 'v2.28.0-rc.4');
      expect(UpdateChecker.I.latest.value?.ota, isNull);
      expect(await SettingsStorage.getVar(_betaCheckKey, ''), previous);
    },
  );

  test('ignoring the displayed RC never dismisses a newer unseen RC', () async {
    await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: _installed),
      (_) => [_release('v2.28.0-rc.4')],
    );
    final displayed = UpdateChecker.I.latest.value!;
    await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: _installed),
      (_) => [_release('v2.28.0-rc.5')],
    );
    await UpdateChecker.I.dismissTag(displayed.tag);
    expect(await UpdateChecker.I.isDismissed('v2.28.0-rc.4'), isTrue);
    expect(await UpdateChecker.I.isDismissed('v2.28.0-rc.5'), isFalse);
    expect(UpdateChecker.I.latest.value?.tag, 'v2.28.0-rc.5');
  });

  test('dev and store RC version names never query beta feed', () async {
    final devResult = await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: '2.28.0-rc.3-dev.1'),
      (_) => _release('v2.29.0', prerelease: false),
    );
    expect(log.single.path, '$_repoPath/latest');
    expect(devResult.kind, UpdateCheckKind.newer);
    log.clear();
    InstallSourceResolver.setForTest(InstallSource.play);
    await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: _installed),
      (_) => _release('v2.29.0', prerelease: false),
    );
    expect(log.single.path, '/repos/Leadaxe/LxBox/releases/latest');
  });
  test('stable GitHub install opts in to newer RCs as well', () async {
    await SettingsStorage.setVar('ota_receive_beta', 'true');
    final result = await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: '2.28.0'),
      (_) => [_release('v2.28.0-rc.49'), _release('v2.28.1-rc.1')],
    );
    expect(log.single.path, _repoPath);
    expect(result.kind, UpdateCheckKind.newer);
    expect(result.info?.tag, 'v2.28.1-rc.1');
    expect(isNewerGitHubOtaBetaTag('v2.28.0-rc.49', '2.28.0'), isFalse);
    expect(isNewerGitHubOtaBetaTag('v2.28.1-rc.1', '2.28.0-hotfix1'), isTrue);
  });

  test('RC user can opt out to stable without downgrading', () async {
    await SettingsStorage.setVar('ota_receive_beta', 'false');
    final result = await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: _installed),
      (_) => _release('v2.28.0', prerelease: false),
    );
    expect(log.single.path, '$_repoPath/latest');
    expect(result.kind, UpdateCheckKind.newer);
    expect(result.info?.tag, 'v2.28.0');
  });

  test('store channel ignores an imported beta preference', () async {
    await SettingsStorage.setVar('ota_receive_beta', 'true');
    InstallSourceResolver.setForTest(InstallSource.play);
    await withNet(
      () => UpdateChecker.I.forceCheck(localVersion: _installed),
      (_) => _release('v2.29.0', prerelease: false),
    );
    expect(log.single.path, '/repos/Leadaxe/LxBox/releases/latest');
  });
  test('explicit channel preference is persisted without HTTP', () async {
    final checker = UpdateChecker.I;
    expect(await checker.betaUpdatesEnabled(localVersion: _installed), isTrue);
    expect(await checker.betaUpdatesEnabled(localVersion: '2.28.0'), isFalse);
    expect(
      await checker.betaUpdatesEnabled(localVersion: '2.28.0-dev.1'),
      isFalse,
    );
    final before = checker.channelChanges.value;
    await withNet(
      () =>
          checker.setBetaUpdatesEnabled(localVersion: '2.28.0', enabled: true),
      (_) => [],
    );
    expect(log, isEmpty);
    expect(await SettingsStorage.getVar('ota_receive_beta', ''), 'true');
    expect(checker.channelChanges.value, before + 1);
    expect(await checker.betaUpdatesEnabled(localVersion: '2.28.1'), isTrue);
    InstallSourceResolver.setForTest(InstallSource.fdroid);
    expect(await checker.betaUpdatesEnabled(localVersion: _installed), isFalse);
  });

  test('late RC response cannot replace stable after channel switch', () async {
    final checker = UpdateChecker.I;
    final arrived = Completer<void>();
    final delayed = Completer<http.Response>();
    await http.runWithClient(
      () async {
        final old = checker.forceCheck(localVersion: _installed);
        await arrived.future;
        await checker.setBetaUpdatesEnabled(
          localVersion: _installed,
          enabled: false,
        );
        expect(checker.latest.value, isNull);
        final stable = await checker.forceCheck(localVersion: _installed);
        expect(stable.kind, UpdateCheckKind.newer);
        expect(stable.info?.tag, 'v2.28.0');
        delayed.complete(
          http.Response(jsonEncode([_release('v2.28.1-rc.1')]), 200),
        );
        expect((await old).kind, UpdateCheckKind.skipped);
        expect(checker.latest.value?.tag, 'v2.28.0');
        expect(await SettingsStorage.getVar(_betaCacheKey, ''), '');
      },
      () => MockClient((req) async {
        if (req.url.path == _repoPath) {
          arrived.complete();
          return delayed.future;
        }
        return http.Response(
          jsonEncode(_release('v2.28.0', prerelease: false, verified: false)),
          200,
        );
      }),
    );
  });
  test('synchronous channel listener cannot return a revoked offer', () async {
    final checker = UpdateChecker.I;
    Future<void>? changed;
    void listener() {
      if (checker.latest.value?.ota != null && changed == null) {
        changed = checker.setBetaUpdatesEnabled(
          localVersion: _installed,
          enabled: false,
        );
      }
    }
    checker.latest.addListener(listener);
    try {
      final result = await withNet(
        () => checker.forceCheck(localVersion: _installed),
        (_) => [_release('v2.28.1-rc.1')],
      );
      await changed;
      expect(result.kind, UpdateCheckKind.skipped);
      expect(checker.latest.value, isNull);
    } finally {
      checker.latest.removeListener(listener);
    }
  });

  test(
    'failed preference save restores the previous effective channel',
    () async {
      final checker = UpdateChecker.I;
      await SettingsStorage.setVar('ota_receive_beta', 'false');
      final before = checker.channelChanges.value;
      SettingsStorage.saveObserver = (_) =>
          throw StateError('injected save failure');
      try {
        await expectLater(
          checker.setBetaUpdatesEnabled(
            localVersion: _installed,
            enabled: true,
          ),
          throwsStateError,
        );
        expect(
          await checker.betaUpdatesEnabled(localVersion: _installed),
          isFalse,
        );
        expect(checker.channelChanges.value, before);
        expect(log, isEmpty);
      } finally {
        SettingsStorage.saveObserver = null;
      }
    },
  );

  test(
    'workspace replacement invalidates pending checks and old APK metadata',
    () async {
      final checker = UpdateChecker.I;
      await SettingsStorage.setVar('ota_receive_beta', 'false');
      await withNet(
        () => checker.forceCheck(localVersion: _installed),
        (_) => _release('v2.28.0', prerelease: false),
      );
      final offer = checker.latest.value!.ota!;
      expect(checker.isCurrentOffer(offer), isTrue);
      final arrived = Completer<void>();
      final delayed = Completer<http.Response>();
      await http.runWithClient(
        () async {
          final old = checker.forceCheck(localVersion: _installed);
          await arrived.future;
          await SettingsStorage.setVar('ota_receive_beta', 'true');
          SettingsStorage.nativePrefsGeneration.value++;
          expect(checker.isCurrentOffer(offer), isFalse);
          await checker.hydrate(localVersion: _installed);
          expect(checker.latest.value, isNull);
          delayed.complete(
            http.Response(
              jsonEncode(_release('v2.28.2', prerelease: false)),
              200,
            ),
          );
          expect((await old).kind, UpdateCheckKind.skipped);
          expect(checker.latest.value, isNull);
        },
        () => MockClient((req) async {
          arrived.complete();
          return delayed.future;
        }),
      );
    },
  );
}
