/// The trusted GitHub distribution for builds of this fork. Store installs
/// keep their store channel; inherited upstream manifests are not OTA sources.
const githubOtaRepository = 'quiitar/MonetBox';
const githubOtaReleases = 'https://github.com/$githubOtaRepository/releases';
const githubOtaLatestApi =
    'https://api.github.com/repos/$githubOtaRepository/releases/latest';
const githubOtaFallbackManifest =
    'https://raw.githubusercontent.com/$githubOtaRepository/main/docs/latest.json';

const _maxApkBytes = 300 * 1024 * 1024;
const maxOtaChecksumBytes = 64 * 1024;
const _bundleAbis = {'arm64-v8a', 'armeabi-v7a', 'x86_64'};
final _stableTag = RegExp(r'^v\d+\.\d+\.\d+(?:-hotfix[1-9]\d*)?$');
final _hash = RegExp(r'^[a-fA-F0-9]{64}$');

String githubOtaReleasePage(String tag) => '$githubOtaReleases/tag/$tag';

bool isGitHubOtaStableTag(String tag) => _stableTag.hasMatch(tag);

/// Stable and hotfix tags are offered to GitHub installs, never RCs. The
/// native installer independently checks the APK's actual Android versionCode.
bool isNewerGitHubOtaTag(String remote, String local) {
  if (!isGitHubOtaStableTag(remote)) return false;
  List<int>? version(String raw) {
    final match = RegExp(
      r'^v?(\d+)\.(\d+)\.(\d+)(?:-(hotfix|rc\.|dev\.)(\d+))?$',
    ).firstMatch(raw);
    if (match == null) return null;
    int? part(int i) => int.tryParse(match.group(i) ?? '0');
    final sequence = part(5);
    final major = part(1);
    final minor = part(2);
    final patch = part(3);
    if (major == null || minor == null || patch == null || sequence == null) {
      return null;
    }
    final stage = switch (match.group(4)) {
      'hotfix' => 2,
      'rc.' => 0,
      _ => 1,
    };
    return [major, minor, patch, stage, stage == 1 ? 0 : sequence];
  }

  final offered = version(remote);
  final noBaseTag = RegExp(r'^0\.0\.0-dev(?:-[a-fA-F0-9]+)?$');
  final installed = version(noBaseTag.hasMatch(local) ? '0.0.0' : local);
  if (offered == null || installed == null) return false;
  for (var index = 0; index < offered.length; index++) {
    if (offered[index] != installed[index]) {
      return offered[index] > installed[index];
    }
  }
  return false;
}

/// Only [GitHubOtaRelease.parse] can create downloadable assets. Size is
/// verified again while streaming their contents into the app's private cache.
class GitHubOtaAsset {
  const GitHubOtaAsset._(this.name, this.abi, this.uri, this.size, this.sha256);

  final String name;
  final String abi;
  final Uri uri;
  final int size;
  final String? sha256;
}

class GitHubOtaRelease {
  GitHubOtaRelease._(this.tag, this.checksums, this._assets);

  final String tag;
  final Uri? checksums;
  final Map<String, GitHubOtaAsset> _assets;
  String get versionName => tag.substring(1);

  bool get canDownload =>
      _assets.values.any((asset) => asset.sha256 != null || checksums != null);

  /// Latest published release payload from the canonical fork's GitHub API.
  /// Incoming metadata can name only the exact CI artefact for this tag.
  static GitHubOtaRelease? parse(Map<String, dynamic> json) {
    final tag = json['tag_name'];
    if (tag is! String ||
        !isGitHubOtaStableTag(tag) ||
        json['draft'] != false ||
        json['prerelease'] != false ||
        json['html_url'] != githubOtaReleasePage(tag)) {
      return null;
    }
    final prefix = '$githubOtaReleases/download/$tag';
    final assets = <String, GitHubOtaAsset>{};
    final seen = <String>{};
    Uri? checksums;
    final rawAssets = json['assets'];
    if (rawAssets is List) {
      for (final raw in rawAssets) {
        if (raw is! Map || raw['state'] != 'uploaded') continue;
        final name = raw['name'];
        final size = raw['size'];
        if (name is! String || size is! int || size <= 0) continue;
        if (raw['browser_download_url'] != '$prefix/$name') continue;
        if (name == 'checksums.txt') {
          if (size <= maxOtaChecksumBytes && seen.add(name)) {
            checksums = Uri.parse('$prefix/$name');
          } else {
            checksums = null;
          }
          continue;
        }
        if (size > _maxApkBytes) continue;
        final variants = [..._bundleAbis, 'universal'];
        final abi = variants.where((abi) => name == 'LxBox-$tag-$abi.apk');
        if (abi.isEmpty) continue;
        final variant = abi.single;
        if (!seen.add(name)) {
          assets.remove(variant);
          continue;
        }
        final digest = raw['digest'];
        String? sha;
        if (digest != null) {
          if (digest is! String || !digest.startsWith('sha256:')) continue;
          sha = digest.substring('sha256:'.length);
          if (!_hash.hasMatch(sha)) continue;
        }
        assets[variant] = GitHubOtaAsset._(
          name,
          variant,
          Uri.parse('$prefix/$name'),
          size,
          sha?.toLowerCase(),
        );
      }
    }
    return GitHubOtaRelease._(tag, checksums, Map.unmodifiable(assets));
  }

  bool owns(GitHubOtaAsset asset) => identical(_assets[asset.abi], asset);

  GitHubOtaAsset? selectAsset(Iterable<String> supportedAbis) {
    var compatible = false;
    GitHubOtaAsset? verified(String abi) {
      final asset = _assets[abi];
      return asset != null && (asset.sha256 != null || checksums != null)
          ? asset
          : null;
    }

    for (final abi in supportedAbis) {
      if (!_bundleAbis.contains(abi)) continue;
      compatible = true;
      final asset = verified(abi);
      if (asset != null) return asset;
    }
    return compatible ? verified('universal') : null;
  }
}

/// `sha256sum` output; only one complete line for the exact APK filename is
/// accepted. Never select a digest from a sidecar path or from another ABI.
String? checksumForAsset(String text, String name) {
  final linePattern = RegExp(r'^([a-fA-F0-9]{64}) [ *](.+)$');
  String? hash;
  for (final raw in text.split('\n')) {
    final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
    final match = linePattern.firstMatch(line);
    if (match == null || match.group(2) != name) continue;
    if (hash != null) return null;
    hash = match.group(1)!.toLowerCase();
  }
  return hash;
}
