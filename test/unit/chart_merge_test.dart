import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/widgets/simple_line_chart.dart';

void main() {
  final anchor = DateTime(2025, 1, 1);

  List<ChartPoint> daily(int days, {double Function(int)? value}) => [
    for (var i = 0; i < days; i++)
      ChartPoint(
        date: anchor.add(Duration(days: i)),
        value: value?.call(i) ?? i.toDouble(),
      ),
  ];

  double chunkFor(int visibleDays) => visibleDays * kChartChunkPercent / 100;

  test('a year of daily points merges to about a dozen', () {
    final merged = mergePointsByChunk(
      daily(365),
      anchor: anchor,
      chunkDays: chunkFor(365),
    );
    expect(merged.length, inInclusiveRange(12, 14));
  });

  test('a month merges to about the same number of points', () {
    final merged = mergePointsByChunk(
      daily(30),
      anchor: anchor,
      chunkDays: chunkFor(30),
    );
    expect(merged.length, inInclusiveRange(12, 15));
  });

  test('zoomed in far enough, every point stays as it is', () {
    final points = daily(5);
    final merged = mergePointsByChunk(
      points,
      anchor: anchor,
      chunkDays: chunkFor(5),
    );
    expect(merged.length, 5);
    expect(identical(merged.first, points.first), isTrue);
  });

  test('a merged point is the average of its chunk', () {
    final merged = mergePointsByChunk(
      [
        ChartPoint(date: anchor, value: 10),
        ChartPoint(date: anchor.add(const Duration(days: 2)), value: 20),
        ChartPoint(date: anchor.add(const Duration(days: 50)), value: 40),
      ],
      anchor: anchor,
      chunkDays: 10,
    );
    expect(merged.length, 2);
    expect(merged.first.value, 15);
    expect(merged.first.date, anchor.add(const Duration(days: 1)));
    expect(merged.first.label, contains('average of 2'));
    expect(merged.last.value, 40);
  });

  test('averages are right for negative values', () {
    final merged = mergePointsByChunk(
      [
        ChartPoint(date: anchor, value: -10),
        ChartPoint(date: anchor.add(const Duration(days: 1)), value: 4),
      ],
      anchor: anchor,
      chunkDays: 10,
    );
    expect(merged.single.value, -3);
  });

  test('chunk edges stay put, so panning does not reshuffle points', () {
    final points = daily(200);
    final a = mergePointsByChunk(points, anchor: anchor, chunkDays: 16);
    final b = mergePointsByChunk(
      points.sublist(40),
      anchor: anchor,
      chunkDays: 16,
    );
    // Every merged point of the second run that sits past its first partial
    // chunk matches the same chunk of the first run.
    final byDate = {for (final p in a) p.date: p.value};
    for (final p in b.skip(1)) {
      expect(byDate[p.date], p.value);
    }
  });

  test('result is in date order even if the input is not', () {
    final merged = mergePointsByChunk(
      [
        ChartPoint(date: anchor.add(const Duration(days: 90)), value: 3),
        ChartPoint(date: anchor, value: 1),
        ChartPoint(date: anchor.add(const Duration(days: 45)), value: 2),
      ],
      anchor: anchor,
      chunkDays: 10,
    );
    expect(merged.map((p) => p.value), [1, 2, 3]);
  });
}
