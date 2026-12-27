// Offline release notes are presentation data, not an OTA feed.
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

enum ReleaseChannel { beta, rc, stable }

enum ChangelogCategory {
  interface,
  setup,
  servers,
  updates,
  reliability,
  newFeatures,
  improvements,
  fixes,
}

/// Canonical release tags and their actual revision numbers. Stable has no
/// revision: do not invent v1 for a final release or a missing prerelease.
class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion._(
    this.major,
    this.minor,
    this.patch,
    this.channel,
    this.revision,
  );

  final int major;
  final int minor;
  final int patch;
  final ReleaseChannel channel;
  final int? revision;

  static final _pattern = RegExp(
    r'^v?(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-(rc|beta)\.([1-9][0-9]*))?$',
  );

  static ReleaseVersion? parse(String input) {
    final match = _pattern.firstMatch(input.trim());
    if (match == null) return null;
    final major = int.tryParse(match.group(1)!);
    final minor = int.tryParse(match.group(2)!);
    final patch = int.tryParse(match.group(3)!);
    final revision = int.tryParse(match.group(5) ?? '');
    if (major == null ||
        minor == null ||
        patch == null ||
        (match.group(4) != null && revision == null)) {
      return null;
    }
    final channel = switch (match.group(4)) {
      'rc' => ReleaseChannel.rc,
      'beta' => ReleaseChannel.beta,
      _ => ReleaseChannel.stable,
    };
    return ReleaseVersion._(major, minor, patch, channel, revision);
  }

  String get base => '$major.$minor.$patch';
  String get tag =>
      'v$base${revision == null ? '' : '-${channel.name}.$revision'}';
  String? get revisionLabel => revision == null ? null : 'v$revision';

  @override
  int compareTo(ReleaseVersion other) {
    for (final pair in [
      (major, other.major),
      (minor, other.minor),
      (patch, other.patch),
      (channel.index, other.channel.index),
      (revision ?? 0, other.revision ?? 0),
    ]) {
      final c = pair.$1.compareTo(pair.$2);
      if (c != 0) return c;
    }
    return 0;
  }
}

class ChangelogNote {
  ChangelogNote._(Map<String, String> translations)
    : _translations = Map.unmodifiable(translations);
  final Map<String, String> _translations;

  String textFor(String locale) {
    final language = locale.toLowerCase().split(RegExp('[-_]')).first;
    return _translations[language] ?? _translations['en']!;
  }

  factory ChangelogNote._parse(Object? value) {
    if (value is! Map ||
        value['en'] is! String ||
        (value['en'] as String).trim().isEmpty) {
      throw const FormatException('Release note needs English source text');
    }
    return ChangelogNote._({
      for (final key in ['en', 'ru', 'zh'])
        if (value[key] is String && (value[key] as String).trim().isNotEmpty)
          key: (value[key] as String).trim(),
    });
  }
}

class ChangelogSection {
  ChangelogSection._(this.category, List<ChangelogNote> entries)
    : entries = List.unmodifiable(entries);
  final ChangelogCategory category;
  final List<ChangelogNote> entries;

  factory ChangelogSection._parse(Object? value) {
    if (value is! Map || value['entries'] is! List) {
      throw const FormatException('Invalid release section');
    }
    final category = switch (value['category']) {
      'interface' => ChangelogCategory.interface,
      'setup' => ChangelogCategory.setup,
      'servers' => ChangelogCategory.servers,
      'updates' => ChangelogCategory.updates,
      'reliability' => ChangelogCategory.reliability,
      'new' => ChangelogCategory.newFeatures,
      'improvements' => ChangelogCategory.improvements,
      'fixes' => ChangelogCategory.fixes,
      _ => throw const FormatException('Unknown release category'),
    };
    final entries = (value['entries'] as List)
        .map(ChangelogNote._parse)
        .toList();
    if (entries.isEmpty) throw const FormatException('Empty release section');
    return ChangelogSection._(category, entries);
  }
}

class ChangelogRelease {
  ChangelogRelease._(
    this.version,
    this.upstream,
    this.date,
    this.source,
    List<ChangelogSection> sections,
  ) : sections = List.unmodifiable(sections);
  final ReleaseVersion version;

  /// Previous upstream notes are not MonetBox releases.
  final bool upstream;
  final DateTime? date;
  final String source;
  final List<ChangelogSection> sections;

  factory ChangelogRelease._parse(Object? value) {
    if (value is! Map ||
        value['tag'] is! String ||
        value['upstream'] is! bool ||
        value['source'] is! String ||
        value['sections'] is! List) {
      throw const FormatException('Invalid release');
    }
    final version = ReleaseVersion.parse(value['tag'] as String);
    if (version == null) throw const FormatException('Invalid release tag');
    final rawDate = value['date'];
    DateTime? date;
    if (rawDate != null) {
      if (rawDate is! String ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(rawDate)) {
        throw const FormatException('Invalid release date');
      }
      date = DateTime.tryParse(rawDate);
      if (date == null || date.toIso8601String().split('T').first != rawDate) {
        throw const FormatException('Invalid release date');
      }
    }
    final sections = (value['sections'] as List)
        .map(ChangelogSection._parse)
        .toList();
    if (sections.isEmpty ||
        sections.map((section) => section.category).toSet().length !=
            sections.length) {
      throw const FormatException('Empty or duplicate release section');
    }
    return ChangelogRelease._(
      version,
      value['upstream'] as bool,
      date,
      value['source'] as String,
      sections,
    );
  }
}

class ReleaseHistory {
  ReleaseHistory._(List<ChangelogRelease> releases)
    : releases = List.unmodifiable(releases);
  final List<ChangelogRelease> releases;

  factory ReleaseHistory.parse(String json) {
    final data = jsonDecode(json);
    if (data is! Map || data['schema'] != 1 || data['releases'] is! List) {
      throw const FormatException('Invalid changelog schema');
    }
    final releases =
        (data['releases'] as List).map(ChangelogRelease._parse).toList()
          ..sort((a, b) => b.version.compareTo(a.version));
    if (releases.isEmpty ||
        releases.map((release) => release.version.tag).toSet().length !=
            releases.length) {
      throw const FormatException('Empty or duplicate release archive');
    }
    return ReleaseHistory._(releases);
  }

  List<String> get bases => releases
      .map((release) => release.version.base)
      .toSet()
      .toList(growable: false);

  List<ChangelogRelease> editions(String base) => releases
      .where((release) => release.version.base == base)
      .toList()
      .reversed
      .toList(growable: false);

  ChangelogRelease? find(String installed) {
    final tag = ReleaseVersion.parse(installed)?.tag;
    if (tag == null) return null;
    return releases.where((release) => release.version.tag == tag).firstOrNull;
  }

  ChangelogRelease initial(String installed) =>
      find(installed) ??
      releases
          .where(
            (release) =>
                release.version.channel == ReleaseChannel.stable &&
                !release.upstream,
          )
          .firstOrNull ??
      releases
          .where((release) => release.version.channel == ReleaseChannel.stable)
          .firstOrNull ??
      releases.first;
}

Future<ReleaseHistory> loadBundledReleaseHistory() async =>
    ReleaseHistory.parse(await rootBundle.loadString('assets/changelog.json'));
