/// Settings that follow the Google account to every phone signed into it
/// (workout plans, which days follow their plan, temporary days, the default
/// sets and rep range, the XP start date and the last league seen), stored
/// as rows on the sheet's `AppState` tab. Themes, widgets and the workout
/// draft stay on each phone.
library;

import 'dart:convert';

const String kSharedPlans = 'plans';
const String kSharedPlanDays = 'planDays';
const String kSharedTempDays = 'tempDays';
const String kSharedDefaults = 'defaults';
const String kSharedXpSince = 'xpSince';
const String kSharedLeague = 'league';
const String kSharedTombstones = 'exerciseTombstones';
const String kSharedDayOrder = 'dayOrder';

/// One shared setting: its value as text and when it was last changed.
class SharedItem {
  const SharedItem(this.value, this.time);

  final String value;
  final DateTime time;

  @override
  bool operator ==(Object other) =>
      other is SharedItem && other.value == value && other.time == time;

  @override
  int get hashCode => Object.hash(value, time);
}

class SharedMerge {
  const SharedMerge({required this.merged, required this.applyLocally});

  /// What the sheet should hold after this sync.
  final Map<String, SharedItem> merged;

  /// Keys where the sheet's value is newer, to be written to this phone.
  final Map<String, SharedItem> applyLocally;
}

/// Newest change wins per setting; on an exact tie the sheet's value stays,
/// so two phones never flip-flop. The XP start date is the exception: the
/// earliest date wins, so the phones can never disagree about old weeks.
SharedMerge mergeSharedState(
  Map<String, SharedItem> local,
  Map<String, SharedItem> remote,
) {
  final merged = <String, SharedItem>{};
  final apply = <String, SharedItem>{};
  for (final key in {...local.keys, ...remote.keys}) {
    final l = local[key];
    final r = remote[key];
    if (l == null) {
      merged[key] = r!;
      apply[key] = r;
      continue;
    }
    if (r == null) {
      merged[key] = l;
      continue;
    }
    if (l.value == r.value) {
      merged[key] = r.time.isAfter(l.time) ? r : l;
      continue;
    }
    if (key == kSharedTombstones) {
      final union = _unionTombstones(l.value, r.value);
      final time = l.time.isAfter(r.time) ? l.time : r.time;
      merged[key] = SharedItem(union, time);
      if (union != l.value) apply[key] = SharedItem(union, time);
      continue;
    }
    if (key == kSharedXpSince) {
      final lt = DateTime.tryParse(l.value);
      final rt = DateTime.tryParse(r.value);
      final localEarlier = lt != null && (rt == null || lt.isBefore(rt));
      if (localEarlier) {
        merged[key] = SharedItem(l.value, l.time);
      } else {
        merged[key] = r;
        apply[key] = r;
      }
      continue;
    }
    if (l.time.isAfter(r.time)) {
      merged[key] = l;
    } else {
      merged[key] = r;
      apply[key] = r;
    }
  }
  return SharedMerge(merged: merged, applyLocally: apply);
}

/// Per exercise name, the newest `[isoTime, deleted]` of the two sides.
String _unionTombstones(String a, String b) {
  Map<String, List<dynamic>> parse(String raw) {
    try {
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          '${e.key}': List<dynamic>.from(e.value as List),
      };
    } catch (_) {
      return {};
    }
  }

  final out = parse(a);
  for (final e in parse(b).entries) {
    final mine = out[e.key];
    final theirs = DateTime.tryParse('${e.value.first}');
    final mineTime = mine == null ? null : DateTime.tryParse('${mine.first}');
    if (mine == null ||
        (theirs != null && (mineTime == null || theirs.isAfter(mineTime)))) {
      out[e.key] = e.value;
    }
  }
  final sorted = Map.fromEntries(
    out.entries.toList()..sort((x, y) => x.key.compareTo(y.key)),
  );
  return jsonEncode(sorted);
}

/// Sheet rows (key, value, ISO time) -> items; malformed rows are skipped.
Map<String, SharedItem> decodeSharedRows(List<List<Object?>> rows) {
  final out = <String, SharedItem>{};
  for (final row in rows) {
    if (row.length < 2) continue;
    final key = '${row[0]}'.trim();
    if (key.isEmpty || key == 'key') continue;
    final time = row.length > 2
        ? DateTime.tryParse('${row[2]}')
        : null;
    out[key] = SharedItem('${row[1]}', time ?? DateTime.utc(1970));
  }
  return out;
}

List<List<Object?>> encodeSharedRows(Map<String, SharedItem> items) => [
  ['key', 'value', 'updatedAt'],
  for (final e in (items.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key))))
    [e.key, e.value.value, e.value.time.toUtc().toIso8601String()],
];
