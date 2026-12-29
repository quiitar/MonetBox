import 'package:collection/collection.dart';

import '../../models/direction.dart';

/// Repair duplicate immutable tags from an older app or imported snapshot.
/// Keep the first position and prefer the configured entry to a new/default
/// entry. A custom label on the other record is kept if the chosen record
/// still has its default name. Conflicting configured records are not merged:
/// their routing properties must remain coherent.
List<String> dropDuplicateDirectionsIn(Map<String, dynamic> doc) {
  final list = doc['directions'];
  if (list is! List) return const [];
  final positions = <String, int>{};
  final kept = <Object?>[];
  final healed = <String>{};
  for (final record in list) {
    final tag = record is Map ? record['tag'] : null;
    if (tag is! String || tag.isEmpty) {
      kept.add(record);
      continue;
    }
    final index = positions[tag];
    if (index == null) {
      positions[tag] = kept.length;
      kept.add(record);
      continue;
    }
    healed.add(tag);
    final first = kept[index] as Map;
    final second = record as Map;
    final preferSecond = _rank(second) > _rank(first);
    final (chosen, other) = preferSecond ? (second, first) : (first, second);
    kept[index] = !_customLabel(chosen) && _customLabel(other)
        ? <String, dynamic>{
            ...Map<String, dynamic>.from(chosen),
            'label': Direction.normalizeLabel(
              other['label'] as String,
              chosen['detour'] == true,
            ),
          }
        : chosen;
  }
  if (healed.isNotEmpty) doc['directions'] = kept;
  return healed.toList();
}

int _rank(Map record) {
  try {
    final actual = Direction.fromJson(Map<String, dynamic>.from(record));
    final fresh = Direction(tag: actual.tag, label: actual.label);
    if (!const DeepCollectionEquality().equals(
      actual.toJson(),
      fresh.toJson(),
    )) {
      return 2;
    }
    return _customLabel(record) ? 1 : 0;
  } catch (_) {
    // A parseable record is always preferable to a malformed duplicate.
    return -1;
  }
}

bool _customLabel(Map record) {
  final label = record['label'], tag = record['tag'];
  return label is String &&
      label.trim().isNotEmpty &&
      Direction.normalizeLabel(label, false) != defaultLabelForTag('$tag');
}
