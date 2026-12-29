import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/services/sync/shared_state.dart';

void main() {
  final t1 = DateTime.utc(2026, 1, 1);
  final t2 = DateTime.utc(2026, 1, 2);

  test('newer edit wins in either direction', () {
    final m = mergeSharedState(
      {'plans': SharedItem('mine', t2)},
      {'plans': SharedItem('theirs', t1)},
    );
    expect(m.merged['plans']!.value, 'mine');
    expect(m.applyLocally, isEmpty);

    final n = mergeSharedState(
      {'plans': SharedItem('mine', t1)},
      {'plans': SharedItem('theirs', t2)},
    );
    expect(n.merged['plans']!.value, 'theirs');
    expect(n.applyLocally.keys, ['plans']);
  });

  test('a tie keeps the sheet value so phones never flip-flop', () {
    final m = mergeSharedState(
      {'plans': SharedItem('a', t1)},
      {'plans': SharedItem('b', t1)},
    );
    expect(m.merged['plans']!.value, 'b');
    expect(m.applyLocally.keys, ['plans']);
  });

  test('missing on one side is copied across', () {
    final m = mergeSharedState(
      {'tempDays': SharedItem('[]', t1)},
      {'planDays': SharedItem('["x"]', t1)},
    );
    expect(m.merged.keys.toSet(), {'tempDays', 'planDays'});
    expect(m.applyLocally.keys, ['planDays']);
  });

  test('the XP start date takes the earliest, whoever edited last', () {
    final m = mergeSharedState(
      {kSharedXpSince: SharedItem('2026-03-01T00:00:00.000', t2)},
      {kSharedXpSince: SharedItem('2026-02-01T00:00:00.000', t1)},
    );
    expect(m.merged[kSharedXpSince]!.value, '2026-02-01T00:00:00.000');
    expect(m.applyLocally.keys, [kSharedXpSince]);
  });

  tombstoneTests();

  test('rows round-trip and bad rows are skipped', () {
    final rows = encodeSharedRows({'plans': SharedItem('{"a":1}', t1)});
    expect(decodeSharedRows(rows)['plans']!.value, '{"a":1}');
    expect(decodeSharedRows(rows)['plans']!.time, t1);
    expect(decodeSharedRows([['only-key'], []]), isEmpty);
  });
}

void tombstoneTests() {
  final t1 = DateTime.utc(2026, 1, 1);
  final t2 = DateTime.utc(2026, 1, 2);

  test('exercise deletes from both phones are kept, newest word per name', () {
    final m = mergeSharedState(
      {
        kSharedTombstones: SharedItem(
          '{"curl":["2026-01-01T00:00:00.000Z",true]}',
          t1,
        ),
      },
      {
        kSharedTombstones: SharedItem(
          '{"curl":["2026-01-02T00:00:00.000Z",false],'
          '"fly":["2026-01-02T00:00:00.000Z",true]}',
          t2,
        ),
      },
    );
    final merged = m.merged[kSharedTombstones]!.value;
    expect(merged, contains('"curl":["2026-01-02T00:00:00.000Z",false]'));
    expect(merged, contains('"fly":["2026-01-02T00:00:00.000Z",true]'));
    expect(m.applyLocally.keys, [kSharedTombstones]);
  });

  test('nothing to apply when this phone already knows everything', () {
    final item = SharedItem('{"a":["2026-01-01T00:00:00.000Z",true]}', t1);
    final m = mergeSharedState(
      {kSharedTombstones: item},
      {kSharedTombstones: item},
    );
    expect(m.applyLocally, isEmpty);
  });
}
