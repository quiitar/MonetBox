import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/ota/github_ota_release.dart';

void main() {
  const tag = 'v2.28.0';
  const base = 'https://github.com/quiitar/MonetBox/releases';
  final sha = List.filled(64, 'a').join();
  Map<String, Object?> asset(String name, {String? url, Object? digest}) => {
    'name': name,
    'state': 'uploaded',
    'size': 2048,
    'browser_download_url': url ?? '$base/download/$tag/$name',
    'digest': digest,
  };
  Map<String, Object?> payload(List<Object?> assets) => {
    'tag_name': tag,
    'html_url': '$base/tag/$tag',
    'draft': false,
    'prerelease': false,
    'assets': assets,
  };

  test('selects the preferred verified compatible ABI, then universal', () {
    final release = GitHubOtaRelease.parse(
      payload([
        asset('LxBox-$tag-universal.apk', digest: 'sha256:$sha'),
        asset('LxBox-$tag-arm64-v8a.apk', digest: 'sha256:$sha'),
        asset('LxBox-$tag-armeabi-v7a.apk', digest: 'sha256:$sha'),
      ]),
    )!;
    expect(release.selectAsset(['arm64-v8a', 'armeabi-v7a'])?.abi, 'arm64-v8a');
    expect(release.selectAsset(['x86_64'])?.abi, 'universal');
    expect(release.selectAsset(['x86']), isNull);
  });

  test('rejects mismatched repositories and pre-release metadata', () {
    expect(
      GitHubOtaRelease.parse({
        ...payload([]),
        'html_url': 'https://github.com/Leadaxe/LxBox/releases/tag/$tag',
      }),
      isNull,
    );
    expect(
      GitHubOtaRelease.parse({...payload([]), 'prerelease': true}),
      isNull,
    );
    expect(GitHubOtaRelease.parse({...payload([]), 'draft': true}), isNull);
  });

  test('ignores forged cross-origin, wrong tag and malformed digest APKs', () {
    final release = GitHubOtaRelease.parse(
      payload([
        asset(
          'LxBox-$tag-arm64-v8a.apk',
          url: 'https://github.com.example/$tag.apk',
          digest: 'sha256:$sha',
        ),
        asset('LxBox-v2.27.1-universal.apk', digest: 'sha256:$sha'),
        asset('LxBox-$tag-universal.apk', digest: 'sha256:not-a-hash'),
      ]),
    )!;
    expect(release.selectAsset(['arm64-v8a']), isNull);
  });

  test(
    'accepts a legacy asset only when canonical checksums.txt is available',
    () {
      final apk = asset('LxBox-$tag-arm64-v8a.apk');
      final unverified = GitHubOtaRelease.parse(payload([apk]))!;
      expect(unverified.selectAsset(['arm64-v8a']), isNull);

      final release = GitHubOtaRelease.parse(
        payload([apk, asset('checksums.txt')]),
      )!;
      expect(
        release.selectAsset(['arm64-v8a'])?.name,
        'LxBox-$tag-arm64-v8a.apk',
      );
      expect(release.checksums?.host, 'github.com');
      expect(
        GitHubOtaRelease.parse(
          payload([
            apk,
            asset('checksums.txt', url: 'https://example.com/checksums.txt'),
          ]),
        )!.selectAsset(['arm64-v8a']),
        isNull,
      );
    },
  );

  test('checksum matches the exact filename and rejects ambiguous entries', () {
    const name = 'LxBox-v2.28.0-arm64-v8a.apk';
    expect(checksumForAsset('$sha  $name\n$sha *other.apk\n', name), sha);
    expect(checksumForAsset('$sha  $name\n$sha  $name\n', name), isNull);
    expect(checksumForAsset('$sha  elsewhere/$name\n', name), isNull);
  });

  test('orders stable and hotfix tags without offering a rollback', () {
    expect(isNewerGitHubOtaTag('v2.28.0-hotfix1', '2.28.0'), isTrue);
    expect(isNewerGitHubOtaTag('v2.28.0', '2.28.0-rc.2'), isTrue);
    expect(isNewerGitHubOtaTag('v2.28.0', '2.28.0-rc.2-dev.9'), isTrue);
    expect(isNewerGitHubOtaTag('v2.28.0-hotfix1', '2.28.0-hotfix1-dev.9'), isFalse);
    expect(isNewerGitHubOtaTag('v2.28.0-hotfix2', '2.28.0-hotfix1-dev.9'), isTrue);
    expect(isNewerGitHubOtaTag('v2.28.0', '2.28.0-hotfix2'), isFalse);
    expect(isNewerGitHubOtaTag('v2.28.0', '2.28.0-dev.2'), isFalse);
    expect(isNewerGitHubOtaTag('v2.28.0-rc.1', '2.27.0'), isFalse);
    expect(isNewerGitHubOtaTag('v2.28.0', '0.0.0-dev-abc123'), isTrue);
  });
}
