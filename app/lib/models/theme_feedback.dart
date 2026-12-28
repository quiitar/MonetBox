import 'theme_appearance.dart';

/// Stable categories for user-initiated UI feedback. A fallback is an action
/// in this registry, not a way to interpret arbitrary strings or widget IDs.
enum ThemeFeedbackGroup {
  navigation,
  home,
  servers,
  settings,
  studio,
  overlays,
  common;

  ThemeFeedbackAction get genericAction => switch (this) {
    navigation => ThemeFeedbackAction.navGeneric,
    home => ThemeFeedbackAction.homeGeneric,
    servers => ThemeFeedbackAction.serversGeneric,
    settings => ThemeFeedbackAction.settingsGeneric,
    studio => ThemeFeedbackAction.studioGeneric,
    overlays => ThemeFeedbackAction.overlaysGeneric,
    common => ThemeFeedbackAction.commonGeneric,
  };
}

/// Legacy baseline descriptor, not a permission to emit feedback.
/// Framework-owned behavior depends on the actual widget/platform. The
/// dispatcher must supply that owner's stock cue, preserving existing defaults.
enum ThemeFeedbackStock {
  framework,
  silent,
  selection,
  lightImpact,
  mediumImpact,
}

/// Every ID describes an accepted user interaction. Terminal IDs are a
/// separate opt-in class: emit only on a real, user-initiated completion, never
/// on render, a background/auto reconnect, or an arbitrary model event.
/// Unmapped controls use the generic action in their owning group.
/// These are registry capabilities, not a claim that every widget is wired yet.
enum ThemeFeedbackAction {
  navGeneric('nav.generic', ThemeFeedbackGroup.navigation),
  navHome(
    'nav.home',
    ThemeFeedbackGroup.navigation,
    ThemeFeedbackStock.selection,
  ),
  navServers(
    'nav.servers',
    ThemeFeedbackGroup.navigation,
    ThemeFeedbackStock.selection,
  ),
  navSettings(
    'nav.settings',
    ThemeFeedbackGroup.navigation,
    ThemeFeedbackStock.selection,
  ),

  navRoutes(
    'nav.routes',
    ThemeFeedbackGroup.navigation,
    ThemeFeedbackStock.selection,
  ),

  homeGeneric('home.generic', ThemeFeedbackGroup.home),
  homeConnect(
    'home.connect',
    ThemeFeedbackGroup.home,
    ThemeFeedbackStock.mediumImpact,
  ),
  homeCancel(
    'home.cancel',
    ThemeFeedbackGroup.home,
    ThemeFeedbackStock.mediumImpact,
  ),
  homeDisconnect(
    'home.disconnect',
    ThemeFeedbackGroup.home,
    ThemeFeedbackStock.mediumImpact,
  ),
  homeStop(
    'home.stop',
    ThemeFeedbackGroup.home,
    ThemeFeedbackStock.mediumImpact,
  ),
  homeConnected(
    'home.connected',
    ThemeFeedbackGroup.home,
    ThemeFeedbackStock.lightImpact,
    true,
  ),
  homeDisconnected(
    'home.disconnected',
    ThemeFeedbackGroup.home,
    ThemeFeedbackStock.lightImpact,
    true,
  ),
  homeRoutePicker('home.routePicker', ThemeFeedbackGroup.home),
  homeSelectRoute(
    'home.selectRoute',
    ThemeFeedbackGroup.home,
    ThemeFeedbackStock.selection,
  ),
  homePingTest('home.pingTest', ThemeFeedbackGroup.home),
  homeRoutingMode(
    'home.routingMode',
    ThemeFeedbackGroup.home,
    ThemeFeedbackStock.selection,
  ),
  homeTrafficDetails('home.trafficDetails', ThemeFeedbackGroup.home),
  homeConnectionTools('home.connectionTools', ThemeFeedbackGroup.home),

  serversGeneric('servers.generic', ThemeFeedbackGroup.servers),
  serversNodesTab(
    'servers.nodesTab',
    ThemeFeedbackGroup.servers,
    ThemeFeedbackStock.selection,
  ),
  serversSourcesTab(
    'servers.sourcesTab',
    ThemeFeedbackGroup.servers,
    ThemeFeedbackStock.selection,
  ),
  serversSearch('servers.search', ThemeFeedbackGroup.servers),
  serversFilter('servers.filter', ThemeFeedbackGroup.servers),
  sourceAdd('source.add', ThemeFeedbackGroup.servers),
  sourceImportLink('source.importLink', ThemeFeedbackGroup.servers),
  sourceImportClipboard('source.importClipboard', ThemeFeedbackGroup.servers),
  sourceImportQr('source.importQr', ThemeFeedbackGroup.servers),
  sourceRefreshOne('source.refreshOne', ThemeFeedbackGroup.servers),
  sourceRefreshAll('source.refreshAll', ThemeFeedbackGroup.servers),
  sourceToggle('source.toggle', ThemeFeedbackGroup.servers),
  sourceDetail(
    'source.detail',
    ThemeFeedbackGroup.servers,
    ThemeFeedbackStock.selection,
  ),
  sourceMenu('source.menu', ThemeFeedbackGroup.servers),
  sourceEdit('source.edit', ThemeFeedbackGroup.servers),
  sourceReorder('source.reorder', ThemeFeedbackGroup.servers),
  nodeSelect(
    'node.select',
    ThemeFeedbackGroup.servers,
    ThemeFeedbackStock.selection,
  ),
  nodeAutoSelect('node.autoSelect', ThemeFeedbackGroup.servers),
  nodeDetail('node.detail', ThemeFeedbackGroup.servers),
  nodePing('node.ping', ThemeFeedbackGroup.servers),
  nodePingAll('node.pingAll', ThemeFeedbackGroup.servers),
  nodeMenu('node.menu', ThemeFeedbackGroup.servers),

  settingsGeneric('settings.generic', ThemeFeedbackGroup.settings),
  settingsAppearance(
    'settings.appearance',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  settingsStudio(
    'settings.studio',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  settingsDevice(
    'settings.device',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  settingsAdapters(
    'settings.adapters',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  settingsConnection(
    'settings.connection',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  settingsRouting(
    'settings.routing',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  settingsAdvanced(
    'settings.advanced',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  settingsDiagnostics('settings.diagnostics', ThemeFeedbackGroup.settings),
  settingsAppearanceMode(
    'settings.appearanceMode',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  settingsAccent(
    'settings.accent',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  settingsDynamicColor(
    'settings.dynamicColor',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  settingsUpdateChannel('settings.updateChannel', ThemeFeedbackGroup.settings),
  deviceCopyHwid('device.copyHwid', ThemeFeedbackGroup.settings),
  deviceImportHwid('device.importHwid', ThemeFeedbackGroup.settings),
  deviceRegenerateHwid('device.regenerateHwid', ThemeFeedbackGroup.settings),
  deviceHeadersExpand(
    'device.headersExpand',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  adaptersRefresh('adapters.refresh', ThemeFeedbackGroup.settings),
  adaptersSelect(
    'adapters.select',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),
  adaptersDetail('adapters.detail', ThemeFeedbackGroup.settings),
  changelogVersion(
    'changelog.version',
    ThemeFeedbackGroup.settings,
    ThemeFeedbackStock.selection,
  ),

  studioGeneric('studio.generic', ThemeFeedbackGroup.studio),
  studioCreate('studio.create', ThemeFeedbackGroup.studio),
  studioImport('studio.import', ThemeFeedbackGroup.studio),
  studioExport('studio.export', ThemeFeedbackGroup.studio),
  studioApply('studio.apply', ThemeFeedbackGroup.studio),
  studioSave('studio.save', ThemeFeedbackGroup.studio),
  studioReset('studio.reset', ThemeFeedbackGroup.studio),
  studioUndo('studio.undo', ThemeFeedbackGroup.studio),
  studioRedo('studio.redo', ThemeFeedbackGroup.studio),
  studioPreview('studio.preview', ThemeFeedbackGroup.studio),
  studioCompare('studio.compare', ThemeFeedbackGroup.studio),
  studioSelectTheme('studio.selectTheme', ThemeFeedbackGroup.studio),
  studioSelectComponent('studio.selectComponent', ThemeFeedbackGroup.studio),
  studioEditField('studio.editField', ThemeFeedbackGroup.studio),
  studioBrowseCommunity('studio.browseCommunity', ThemeFeedbackGroup.studio),

  overlaysGeneric('overlays.generic', ThemeFeedbackGroup.overlays),
  overlaysSheetOpen('overlays.sheetOpen', ThemeFeedbackGroup.overlays),
  overlaysSheetDismiss('overlays.sheetDismiss', ThemeFeedbackGroup.overlays),
  overlaysSheetTab('overlays.sheetTab', ThemeFeedbackGroup.overlays),
  overlaysMenuSelect('overlays.menuSelect', ThemeFeedbackGroup.overlays),
  overlaysDialogCancel('overlays.dialogCancel', ThemeFeedbackGroup.overlays),

  commonGeneric('common.generic', ThemeFeedbackGroup.common),
  commonTap('common.tap', ThemeFeedbackGroup.common),
  commonLongPress('common.longPress', ThemeFeedbackGroup.common),
  commonSwitch('common.switch', ThemeFeedbackGroup.common),
  commonRadio('common.radio', ThemeFeedbackGroup.common),
  commonCheckbox('common.checkbox', ThemeFeedbackGroup.common),
  // Only an accepted slider edit, not continuous pointer updates.
  commonSlider('common.slider', ThemeFeedbackGroup.common),
  commonExpand('common.expand', ThemeFeedbackGroup.common),
  commonBack('common.back', ThemeFeedbackGroup.common),
  commonCopy('common.copy', ThemeFeedbackGroup.common),
  commonPicker('common.picker', ThemeFeedbackGroup.common),
  commonMenu('common.menu', ThemeFeedbackGroup.common),
  commonSubmit('common.submit', ThemeFeedbackGroup.common);

  const ThemeFeedbackAction(
    this.wireName,
    this.group, [
    this.stock = ThemeFeedbackStock.framework,
    this.requiresUserInitiatedCompletion = false,
  ]);

  final String wireName;
  final ThemeFeedbackGroup group;
  final ThemeFeedbackStock stock;
  final bool requiresUserInitiatedCompletion;

  static ThemeFeedbackAction fromWire(String value) => values.firstWhere(
    (action) => action.wireName == value,
    orElse: () =>
        throw const ThemeProfileFormatException('feedback: unsupported action'),
  );
}

enum ThemeFeedbackSoundMode { off, system, builtIn, clip }

enum ThemeFeedbackEarcon { tick, pop, confirm, soft }

enum ThemeFeedbackHapticMode { off, system, preset, pattern }

enum ThemeFeedbackHapticPreset {
  selection,
  lightImpact,
  mediumImpact,
  heavyImpact,
}

final _digest = RegExp(r'^[0-9a-f]{64}$');

void _checkDigest(String digest) => ThemeWire.require(
  digest.length == 64 && _digest.firstMatch(digest)?.end == digest.length,
  'feedback: invalid clip digest',
);

/// A null sound axis means inheritance. Explicit off is different.
/// System means the platform-standard interaction effect, without a portable
/// volume override or a bypass of local/system sound settings.
final class ThemeFeedbackSound {
  const ThemeFeedbackSound.off() : this._(ThemeFeedbackSoundMode.off);
  const ThemeFeedbackSound.system() : this._(ThemeFeedbackSoundMode.system);

  factory ThemeFeedbackSound.builtIn(
    ThemeFeedbackEarcon earcon, {
    required int volumePermille,
  }) {
    ThemeWire.bounded(volumePermille, 0, 1000, 'feedback volumePermille');
    return ThemeFeedbackSound._(
      ThemeFeedbackSoundMode.builtIn,
      earcon: earcon,
      volumePermille: volumePermille,
    );
  }

  factory ThemeFeedbackSound.clip(
    String sha256, {
    required int volumePermille,
  }) {
    _checkDigest(sha256);
    ThemeWire.bounded(volumePermille, 0, 1000, 'feedback volumePermille');
    return ThemeFeedbackSound._(
      ThemeFeedbackSoundMode.clip,
      sha256: sha256,
      volumePermille: volumePermille,
    );
  }

  const ThemeFeedbackSound._(
    this.mode, {
    this.earcon,
    this.sha256,
    this.volumePermille,
  });

  final ThemeFeedbackSoundMode mode;
  final ThemeFeedbackEarcon? earcon;
  final String? sha256;
  final int? volumePermille;

  factory ThemeFeedbackSound.fromJson(Map<String, Object?> json) {
    final mode = ThemeWire.enumValue(
      json['mode'],
      ThemeFeedbackSoundMode.values,
      'feedback sound mode',
    );
    ThemeWire.keys(json, {
      'mode',
      if (mode == ThemeFeedbackSoundMode.builtIn) 'earcon',
      if (mode == ThemeFeedbackSoundMode.clip) 'sha256',
      if (mode == ThemeFeedbackSoundMode.builtIn ||
          mode == ThemeFeedbackSoundMode.clip)
        'volumePermille',
    }, field: 'feedback sound');
    return switch (mode) {
      ThemeFeedbackSoundMode.off => const ThemeFeedbackSound.off(),
      ThemeFeedbackSoundMode.system => const ThemeFeedbackSound.system(),
      ThemeFeedbackSoundMode.builtIn => ThemeFeedbackSound.builtIn(
        ThemeWire.enumValue(
          json['earcon'],
          ThemeFeedbackEarcon.values,
          'feedback earcon',
        ),
        volumePermille: ThemeWire.bounded(
          json['volumePermille'],
          0,
          1000,
          'feedback volumePermille',
        ),
      ),
      ThemeFeedbackSoundMode.clip => ThemeFeedbackSound.clip(
        ThemeWire.string(json['sha256'], 'feedback sha256'),
        volumePermille: ThemeWire.bounded(
          json['volumePermille'],
          0,
          1000,
          'feedback volumePermille',
        ),
      ),
    };
  }

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    if (earcon != null) 'earcon': earcon!.name,
    if (sha256 != null) 'sha256': sha256,
    if (volumePermille != null) 'volumePermille': volumePermille,
  };

  @override
  bool operator ==(Object other) =>
      other is ThemeFeedbackSound &&
      mode == other.mode &&
      earcon == other.earcon &&
      sha256 == other.sha256 &&
      volumePermille == other.volumePermille;
  @override
  int get hashCode => Object.hash(mode, earcon, sha256, volumePermille);
}

/// A bounded, intentional single pulse and its following silence (if any).
/// Duration includes all pulse and gap milliseconds; no repeats.
final class ThemeFeedbackPulse {
  factory ThemeFeedbackPulse({
    required int durationMs,
    required int gapAfterMs,
    required int amplitudePermille,
  }) {
    ThemeWire.bounded(
      durationMs,
      1,
      ThemeFeedbackHaptic.maxPatternMs,
      'feedback pulse duration',
    );
    ThemeWire.bounded(
      gapAfterMs,
      0,
      ThemeFeedbackHaptic.maxPatternMs,
      'feedback pulse gap',
    );
    ThemeWire.bounded(amplitudePermille, 1, 1000, 'feedback pulse amplitude');
    return ThemeFeedbackPulse._(durationMs, gapAfterMs, amplitudePermille);
  }

  const ThemeFeedbackPulse._(
    this.durationMs,
    this.gapAfterMs,
    this.amplitudePermille,
  );

  final int durationMs;
  final int gapAfterMs;
  final int amplitudePermille;

  factory ThemeFeedbackPulse.fromJson(Map<String, Object?> json) {
    ThemeWire.keys(json, const {
      'durationMs',
      'gapAfterMs',
      'amplitudePermille',
    }, field: 'feedback pulse');
    return ThemeFeedbackPulse(
      durationMs: ThemeWire.bounded(
        json['durationMs'],
        1,
        ThemeFeedbackHaptic.maxPatternMs,
        'feedback pulse duration',
      ),
      gapAfterMs: ThemeWire.bounded(
        json['gapAfterMs'],
        0,
        ThemeFeedbackHaptic.maxPatternMs,
        'feedback pulse gap',
      ),
      amplitudePermille: ThemeWire.bounded(
        json['amplitudePermille'],
        1,
        1000,
        'feedback pulse amplitude',
      ),
    );
  }

  Map<String, Object?> toJson() => {
    'durationMs': durationMs,
    'gapAfterMs': gapAfterMs,
    'amplitudePermille': amplitudePermille,
  };

  @override
  bool operator ==(Object other) =>
      other is ThemeFeedbackPulse &&
      durationMs == other.durationMs &&
      gapAfterMs == other.gapAfterMs &&
      amplitudePermille == other.amplitudePermille;
  @override
  int get hashCode => Object.hash(durationMs, gapAfterMs, amplitudePermille);
}

/// A null haptic axis means inherit; off explicitly suppresses that axis.
/// A platform preset or pattern never overrides device haptic availability.
final class ThemeFeedbackHaptic {
  const ThemeFeedbackHaptic.off() : this._(ThemeFeedbackHapticMode.off);
  const ThemeFeedbackHaptic.system() : this._(ThemeFeedbackHapticMode.system);
  const ThemeFeedbackHaptic.preset(ThemeFeedbackHapticPreset preset)
    : this._(ThemeFeedbackHapticMode.preset, preset: preset);

  factory ThemeFeedbackHaptic.pattern(List<ThemeFeedbackPulse> pulses) {
    ThemeWire.require(
      pulses.isNotEmpty && pulses.length <= maxPulses,
      'feedback: invalid pulse count',
    );
    var total = 0;
    for (var i = 0; i < pulses.length; i++) {
      final pulse = pulses[i];
      ThemeWire.require(
        i == pulses.length - 1 ? pulse.gapAfterMs == 0 : pulse.gapAfterMs > 0,
        'feedback: invalid pulse gap',
      );
      total += pulse.durationMs + pulse.gapAfterMs;
    }
    ThemeWire.require(
      total <= maxPatternMs,
      'feedback: pattern exceeds duration',
    );
    return ThemeFeedbackHaptic._(
      ThemeFeedbackHapticMode.pattern,
      pulses: List.unmodifiable(pulses),
    );
  }

  const ThemeFeedbackHaptic._(this.mode, {this.preset, this.pulses = const []});

  static const maxPulses = 3;
  static const maxPatternMs = 180;
  final ThemeFeedbackHapticMode mode;
  final ThemeFeedbackHapticPreset? preset;
  final List<ThemeFeedbackPulse> pulses;

  factory ThemeFeedbackHaptic.fromJson(Map<String, Object?> json) {
    final mode = ThemeWire.enumValue(
      json['mode'],
      ThemeFeedbackHapticMode.values,
      'feedback haptic mode',
    );
    ThemeWire.keys(json, {
      'mode',
      if (mode == ThemeFeedbackHapticMode.preset) 'preset',
      if (mode == ThemeFeedbackHapticMode.pattern) 'pulses',
    }, field: 'feedback haptic');
    switch (mode) {
      case ThemeFeedbackHapticMode.off:
        return const ThemeFeedbackHaptic.off();
      case ThemeFeedbackHapticMode.system:
        return const ThemeFeedbackHaptic.system();
      case ThemeFeedbackHapticMode.preset:
        return ThemeFeedbackHaptic.preset(
          ThemeWire.enumValue(
            json['preset'],
            ThemeFeedbackHapticPreset.values,
            'feedback haptic preset',
          ),
        );
      case ThemeFeedbackHapticMode.pattern:
        final raw = ThemeWire.object(json['pulses'], 'feedback pulses');
        ThemeWire.require(
          raw.isNotEmpty && raw.length <= maxPulses,
          'feedback: invalid pulse count',
        );
        ThemeWire.keys(raw, {
          for (var i = 1; i <= raw.length; i++) 'p$i',
        }, field: 'feedback pulses');
        return ThemeFeedbackHaptic.pattern([
          for (var i = 1; i <= raw.length; i++)
            ThemeFeedbackPulse.fromJson(
              ThemeWire.object(raw['p$i'], 'feedback pulse'),
            ),
        ]);
    }
  }

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    if (preset != null) 'preset': preset!.name,
    if (mode == ThemeFeedbackHapticMode.pattern)
      'pulses': {
        for (var i = 0; i < pulses.length; i++) 'p${i + 1}': pulses[i].toJson(),
      },
  };

  @override
  bool operator ==(Object other) {
    if (other is! ThemeFeedbackHaptic ||
        mode != other.mode ||
        preset != other.preset ||
        pulses.length != other.pulses.length) {
      return false;
    }
    for (var i = 0; i < pulses.length; i++) {
      if (pulses[i] != other.pulses[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(mode, preset, Object.hashAll(pulses));
}

/// Two independently inherited axes. An empty defaults object is legitimate;
/// an empty per-group/action object is noncanonical and rejected on the wire.
final class ThemeFeedbackCue {
  const ThemeFeedbackCue({this.sound, this.haptic});

  final ThemeFeedbackSound? sound;
  final ThemeFeedbackHaptic? haptic;

  bool get isEmpty => sound == null && haptic == null;
  bool get isComplete => sound != null && haptic != null;

  factory ThemeFeedbackCue.fromJson(Map<String, Object?> json) {
    ThemeWire.keys(
      json,
      const {},
      optional: const {'sound', 'haptic'},
      field: 'feedback cue',
    );
    return ThemeFeedbackCue(
      sound: json.containsKey('sound')
          ? ThemeFeedbackSound.fromJson(
              ThemeWire.object(json['sound'], 'feedback sound'),
            )
          : null,
      haptic: json.containsKey('haptic')
          ? ThemeFeedbackHaptic.fromJson(
              ThemeWire.object(json['haptic'], 'feedback haptic'),
            )
          : null,
    );
  }

  Map<String, Object?> toJson() => {
    if (sound != null) 'sound': sound!.toJson(),
    if (haptic != null) 'haptic': haptic!.toJson(),
  };

  ThemeFeedbackCue withSound(ThemeFeedbackSound? value) =>
      ThemeFeedbackCue(sound: value, haptic: haptic);
  ThemeFeedbackCue withHaptic(ThemeFeedbackHaptic? value) =>
      ThemeFeedbackCue(sound: sound, haptic: value);

  @override
  bool operator ==(Object other) =>
      other is ThemeFeedbackCue &&
      sound == other.sound &&
      haptic == other.haptic;
  @override
  int get hashCode => Object.hash(sound, haptic);
}

/// Canonical short PCM WAV descriptor, not proof of actual RIFF/hash integrity.
/// The separate portable-media codec must decode and verify both before use.
/// No file names, URLs, paths, metadata or decoder parameters are portable.
final class ThemeFeedbackClip {
  factory ThemeFeedbackClip({
    required String mimeType,
    required int bytes,
    required String sha256,
    required int sampleCount,
    required String data,
  }) {
    ThemeWire.require(mimeType == wavMimeType, 'feedback: WAV only');
    ThemeWire.bounded(
      sampleCount,
      minSamples,
      maxSamples,
      'feedback clip samples',
    );
    ThemeWire.require(
      bytes == headerBytes + 2 * sampleCount,
      'feedback: invalid clip size',
    );
    _checkDigest(sha256);
    final encodedLength = 4 * ((bytes + 2) ~/ 3);
    ThemeWire.require(
      data.length == encodedLength &&
          _base64.firstMatch(data)?.end == data.length,
      'feedback: invalid clip base64 alphabet or size',
    );
    final padding = (3 - bytes % 3) % 3;
    ThemeWire.require(
      padding == 0
          ? !data.endsWith('=')
          : padding == 1
          ? data.endsWith('=') && !data.endsWith('==')
          : data.endsWith('=='),
      'feedback: invalid clip base64 padding',
    );
    if (padding != 0) {
      final value = _alphabet.indexOf(data[data.length - padding - 1]);
      final mask = padding == 1 ? 3 : 15;
      ThemeWire.require(
        value >= 0 && (value & mask) == 0,
        'feedback: noncanonical clip base64 pad bits',
      );
    }
    return ThemeFeedbackClip._(mimeType, bytes, sha256, sampleCount, data);
  }

  const ThemeFeedbackClip._(
    this.mimeType,
    this.bytes,
    this.sha256,
    this.sampleCount,
    this.data,
  );

  static const wavMimeType = 'audio/wav';
  static const sampleRate = 24000;
  static const channels = 1;
  static const bitsPerSample = 16;
  static const headerBytes = 44;
  static const minSamples = 480;
  static const maxSamples = 12000;
  static const maxBytes = headerBytes + 2 * maxSamples;
  static final _base64 = RegExp(r'^[A-Za-z0-9+/]+={0,2}$');
  static const _alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

  final String mimeType;
  final int bytes;
  final String sha256;
  final int sampleCount;
  final String data;

  factory ThemeFeedbackClip.fromJson(Map<String, Object?> json) {
    ThemeWire.keys(json, const {
      'mimeType',
      'bytes',
      'sha256',
      'sampleCount',
      'data',
    }, field: 'feedback clip');
    return ThemeFeedbackClip(
      mimeType: ThemeWire.string(json['mimeType'], 'feedback mimeType'),
      bytes: ThemeWire.bounded(
        json['bytes'],
        headerBytes + 2 * minSamples,
        maxBytes,
        'feedback clip bytes',
      ),
      sha256: ThemeWire.string(json['sha256'], 'feedback sha256'),
      sampleCount: ThemeWire.bounded(
        json['sampleCount'],
        minSamples,
        maxSamples,
        'feedback clip samples',
      ),
      data: ThemeWire.string(json['data'], 'feedback clip data'),
    );
  }

  Map<String, Object?> toJson() => {
    'mimeType': mimeType,
    'bytes': bytes,
    'sha256': sha256,
    'sampleCount': sampleCount,
    'data': data,
  };

  @override
  bool operator ==(Object other) =>
      other is ThemeFeedbackClip &&
      mimeType == other.mimeType &&
      bytes == other.bytes &&
      sha256 == other.sha256 &&
      sampleCount == other.sampleCount &&
      data == other.data;
  @override
  int get hashCode => Object.hash(mimeType, bytes, sha256, sampleCount, data);
}

bool _equalMap<K, V>(Map<K, V> a, Map<K, V> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
int _mapHash<K, V>(Map<K, V> map) => Object.hashAllUnordered(
  map.entries.map((entry) => Object.hash(entry.key, entry.value)),
);

/// Strict sparse v3 feedback data. No trust/activation, system overrides,
/// permissions or device settings live in this portable value.
final class ThemeFeedback {
  factory ThemeFeedback({
    ThemeFeedbackCue defaults = const ThemeFeedbackCue(),
    Map<ThemeFeedbackGroup, ThemeFeedbackCue> groups = const {},
    Map<ThemeFeedbackAction, ThemeFeedbackCue> actions = const {},
    Map<String, ThemeFeedbackClip> clips = const {},
  }) {
    ThemeWire.require(clips.length <= maxClips, 'feedback: too many clips');
    var total = 0;
    for (final entry in clips.entries) {
      ThemeWire.require(
        entry.key == entry.value.sha256,
        'feedback: clip digest key mismatch',
      );
      total += entry.value.bytes;
    }
    ThemeWire.require(
      total <= maxTotalClipBytes,
      'feedback: too many audio bytes',
    );
    for (final cue in [...groups.values, ...actions.values]) {
      ThemeWire.require(!cue.isEmpty, 'feedback: empty override');
    }
    for (final cue in [defaults, ...groups.values, ...actions.values]) {
      final hash = cue.sound?.sha256;
      ThemeWire.require(
        hash == null || clips.containsKey(hash),
        'feedback: missing referenced clip',
      );
    }
    return ThemeFeedback._(
      defaults,
      Map.unmodifiable(groups),
      Map.unmodifiable(actions),
      Map.unmodifiable(clips),
    );
  }

  const ThemeFeedback._(this.defaults, this.groups, this.actions, this.clips);

  static const empty = ThemeFeedback._(ThemeFeedbackCue(), {}, {}, {});
  static const maxClips = 24;
  static const maxTotalClipBytes = 512 * 1024;

  final ThemeFeedbackCue defaults;
  final Map<ThemeFeedbackGroup, ThemeFeedbackCue> groups;
  final Map<ThemeFeedbackAction, ThemeFeedbackCue> actions;
  final Map<String, ThemeFeedbackClip> clips;

  bool get isEmpty =>
      defaults.isEmpty && groups.isEmpty && actions.isEmpty && clips.isEmpty;

  factory ThemeFeedback.fromJson(Map<String, Object?> json) {
    ThemeWire.keys(json, const {
      'defaults',
      'groups',
      'actions',
      'clips',
    }, field: 'feedback');
    final rawGroups = ThemeWire.object(json['groups'], 'feedback groups');
    final rawActions = ThemeWire.object(json['actions'], 'feedback actions');
    final rawClips = ThemeWire.object(json['clips'], 'feedback clips');
    ThemeWire.require(
      rawGroups.length <= ThemeFeedbackGroup.values.length &&
          rawActions.length <= ThemeFeedbackAction.values.length &&
          rawClips.length <= maxClips,
      'feedback: too many entries',
    );
    return ThemeFeedback(
      defaults: ThemeFeedbackCue.fromJson(
        ThemeWire.object(json['defaults'], 'feedback defaults'),
      ),
      groups: {
        for (final entry in rawGroups.entries)
          ThemeWire.enumValue(
            entry.key,
            ThemeFeedbackGroup.values,
            'feedback group',
          ): ThemeFeedbackCue.fromJson(
            ThemeWire.object(entry.value, 'feedback group cue'),
          ),
      },
      actions: {
        for (final entry in rawActions.entries)
          ThemeFeedbackAction.fromWire(entry.key): ThemeFeedbackCue.fromJson(
            ThemeWire.object(entry.value, 'feedback action cue'),
          ),
      },
      clips: {
        for (final entry in rawClips.entries)
          entry.key: ThemeFeedbackClip.fromJson(
            ThemeWire.object(entry.value, 'feedback clip'),
          ),
      },
    );
  }

  Map<String, Object?> toJson() => {
    'defaults': defaults.toJson(),
    'groups': {
      for (final entry in groups.entries) entry.key.name: entry.value.toJson(),
    },
    'actions': {
      for (final entry in actions.entries)
        entry.key.wireName: entry.value.toJson(),
    },
    'clips': {
      for (final entry in clips.entries) entry.key: entry.value.toJson(),
    },
  };

  /// Resolve only declarative overrides. The dispatcher supplies the complete
  /// stock result for the actual accepted interaction. Capability, local
  /// trust, DND and hardware policies still apply after resolution. Safety
  /// events, consent and explicit audition use separate owner paths.
  ThemeFeedbackCue resolve(
    ThemeFeedbackAction action, {
    required ThemeFeedbackCue stock,
  }) {
    ThemeWire.require(stock.isComplete, 'feedback: incomplete stock cue');
    final group = groups[action.group];
    final specific = actions[action];
    return ThemeFeedbackCue(
      sound: specific?.sound ?? group?.sound ?? defaults.sound ?? stock.sound,
      haptic:
          specific?.haptic ?? group?.haptic ?? defaults.haptic ?? stock.haptic,
    );
  }

  ThemeFeedback withDefaults(ThemeFeedbackCue value) => ThemeFeedback(
    defaults: value,
    groups: groups,
    actions: actions,
    clips: clips,
  );

  ThemeFeedback withGroup(ThemeFeedbackGroup id, ThemeFeedbackCue? value) {
    final next = Map<ThemeFeedbackGroup, ThemeFeedbackCue>.of(groups);
    if (value == null || value.isEmpty) {
      next.remove(id);
    } else {
      next[id] = value;
    }
    return ThemeFeedback(
      defaults: defaults,
      groups: next,
      actions: actions,
      clips: clips,
    );
  }

  ThemeFeedback withAction(ThemeFeedbackAction id, ThemeFeedbackCue? value) {
    final next = Map<ThemeFeedbackAction, ThemeFeedbackCue>.of(actions);
    if (value == null || value.isEmpty) {
      next.remove(id);
    } else {
      next[id] = value;
    }
    return ThemeFeedback(
      defaults: defaults,
      groups: groups,
      actions: next,
      clips: clips,
    );
  }

  ThemeFeedback withClip(ThemeFeedbackClip clip) {
    final existing = clips[clip.sha256];
    ThemeWire.require(
      existing == null || existing == clip,
      'feedback: conflicting clip descriptor',
    );
    return ThemeFeedback(
      defaults: defaults,
      groups: groups,
      actions: actions,
      clips: {...clips, clip.sha256: clip},
    );
  }

  /// Refuse removal until the editor resets all matching sound overrides.
  ThemeFeedback withoutClip(String sha256) {
    _checkDigest(sha256);
    final next = Map<String, ThemeFeedbackClip>.of(clips)..remove(sha256);
    return ThemeFeedback(
      defaults: defaults,
      groups: groups,
      actions: actions,
      clips: next,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThemeFeedback &&
      defaults == other.defaults &&
      _equalMap(groups, other.groups) &&
      _equalMap(actions, other.actions) &&
      _equalMap(clips, other.clips);
  @override
  int get hashCode => Object.hash(
    defaults,
    _mapHash(groups),
    _mapHash(actions),
    _mapHash(clips),
  );
}
