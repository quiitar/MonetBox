/// The trusted GitHub distribution for builds of this fork. Store installs
/// keep their store channel; inherited upstream manifests are not OTA sources.
const githubOtaRepository = 'quiitar/MonetBox';
const githubOtaReleases = 'https://github.com/$githubOtaRepository/releases';
const githubOtaLatestApi =
    'https://api.github.com/repos/$githubOtaRepository/releases/latest';
const githubOtaBetaApi =
    'https://api.github.com/repos/$githubOtaRepository/releases';
const githubOtaFallbackManifest =
    'https://raw.githubusercontent.com/$githubOtaRepository/main/docs/latest.json';

const _maxApkBytes = 300 * 1024 * 1024;
const maxOtaChecksumBytes = 64 * 1024;
const _bundleAbis = {'arm64-v8a', 'armeabi-v7a', 'x86_64'};
// Stable tags use the same canonical version-code component bounds as RCs.
final _stableTag = RegExp(
  r'^v(0|[1-9]\d{0,2})\.(0|[1-9]\d?)\.(0|[1-9]\d?)(?:-hotfix([1-9]\d?))?$',
);
final _noBaseDev = RegExp(r'^0\.0\.0-dev(?:-[a-fA-F0-9]+)?$');
String _baseInstallVersion(String local) => _noBaseDev.hasMatch(local)
    ? '0.0.0'
    : local.replaceFirst(RegExp(r'-dev\.\d+$'), '');

final _hash = RegExp(r'^[a-fA-F0-9]{64}$');

String githubOtaReleasePage(String tag) => '$githubOtaReleases/tag/$tag';

bool isGitHubOtaStableTag(String tag) {
  final match = _stableTag.firstMatch(tag);
  if (match == null || match.end != tag.length) return false;
  final major = int.parse(match.group(1)!);
  final hotfix = int.parse(match.group(4) ?? '0');
  return major <= 213 && hotfix <= 48;
}

// Match the RC stage and Android component bounds in scripts/version-code.sh.
// Canonical release tags have no leading-zero aliases or extra suffixes.
final _betaVersion = RegExp(
  r'^v?(0|[1-9]\d*)\.(0|[1-9]\d?)\.(0|[1-9]\d?)-rc\.([1-9]\d?)$',
);

List<int>? _betaParts(String raw) {
  final match = _betaVersion.firstMatch(raw);
  if (match == null || match.end != raw.length) return null;
  final major = int.tryParse(match.group(1)!);
  final minor = int.tryParse(match.group(2)!);
  final patch = int.tryParse(match.group(3)!);
  final rc = int.tryParse(match.group(4)!);
  if (major == null ||
      minor == null ||
      patch == null ||
      rc == null ||
      major > 213 ||
      minor > 99 ||
      patch > 99 ||
      rc < 1 ||
      rc > 49) {
    return null;
  }
  return [major, minor, patch, rc];
}

/// Installed GitHub builds on the RC track, not dev or stable builds.
bool isGitHubOtaBetaVersion(String version) => _betaParts(version) != null;

bool isGitHubOtaBetaTag(String tag) =>
    tag.startsWith('v') && isGitHubOtaBetaVersion(tag);

/// Compare RCs against the installed version, including a stable/hotfix
/// install that explicitly opts in. A same-base RC never replaces a final
/// build: its Android versionCode is lower. Dev artifacts inherit the code of
/// their base tag. The native installer still independently verifies the APK.
bool isNewerGitHubOtaBetaTag(String remote, String local) {
  if (!isGitHubOtaBetaTag(remote)) return false;
  final offered = _betaParts(remote)!;
  final base = _baseInstallVersion(local);
  final rc = _betaParts(base);
  if (rc != null) {
    for (var i = 0; i < offered.length; i++) {
      if (offered[i] != rc[i]) return offered[i] > rc[i];
    }
    return false;
  }
  final stable = RegExp(
    r'^v?(0|[1-9]\d{0,2})\.(0|[1-9]\d?)\.(0|[1-9]\d?)(?:-hotfix([1-9]\d?))?$',
  ).firstMatch(base);
  if (stable == null || stable.end != base.length) return false;
  final installed = [for (var i = 1; i <= 3; i++) int.parse(stable.group(i)!)];
  if (installed[0] > 213 || int.parse(stable.group(4) ?? '0') > 48) {
    return false;
  }
  for (var i = 0; i < installed.length; i++) {
    if (offered[i] != installed[i]) return offered[i] > installed[i];
  }
  return false;
}

/// Stable and hotfix tags are offered on the stable feed, never RCs. The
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
  final installed = version(_baseInstallVersion(local));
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
  static GitHubOtaRelease? parse(
    Map<String, dynamic> json, {
    bool beta = false,
  }) {
    final tag = json['tag_name'];
    if (tag is! String ||
        !(beta ? isGitHubOtaBetaTag(tag) : isGitHubOtaStableTag(tag)) ||
        json['draft'] != false ||
        json['prerelease'] != beta ||
        json['html_url'] != githubOtaReleasePage(tag)) {
      return null;
    }
    if (beta) {
      final published = json['published_at'];
      if (published is! String || DateTime.tryParse(published) == null) {
        return null;
      }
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
    final release = GitHubOtaRelease._(
      tag,
      checksums,
      Map.unmodifiable(assets),
    );
    // A beta notification should lead to a usable APK, not just an empty tag.
    return beta && !release.canDownload ? null : release;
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
