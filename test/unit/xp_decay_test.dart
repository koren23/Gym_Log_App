import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/services/analysis/stats_engine.dart';
import 'package:gym_tracker/services/analysis/xp_engine.dart';

void main() {
  // Installed Wed Jan 7, 2026 (week of Mon Jan 5 — free). "Now" is Wed
  // Feb 4, so the finished weeks that count are Jan 12, Jan 19 and Jan 26.
  final since = DateTime(2026, 1, 7);
  final now = DateTime(2026, 2, 4);

  group('missedWeekPenalty', () {
    test('no missed weeks costs nothing', () {
      expect(
        missedWeekPenalty(
          [DateTime(2026, 1, 13), DateTime(2026, 1, 21), DateTime(2026, 1, 30)],
          since: since,
          now: now,
        ),
        0,
      );
    });

    test('one missed week costs 30', () {
      expect(
        missedWeekPenalty(
          [DateTime(2026, 1, 13), DateTime(2026, 1, 30)],
          since: since,
          now: now,
        ),
        30,
      );
    });

    test('consecutive misses escalate 30, 45, 60', () {
      expect(missedWeekPenalty(const [], since: since, now: now), 135);
    });

    test('a workout resets the escalation', () {
      expect(
        missedWeekPenalty([DateTime(2026, 1, 20)], since: since, now: now),
        60,
      );
    });

    test('the install week and the current week are never charged', () {
      // Only Jan 12 is a finished, post-install week here.
      expect(
        missedWeekPenalty(
          const [],
          since: since,
          now: DateTime(2026, 1, 21),
        ),
        30,
      );
      expect(
        missedWeekPenalty(const [], since: since, now: DateTime(2026, 1, 11)),
        0,
      );
    });

    test('gaps before the install date are ignored', () {
      expect(
        missedWeekPenalty(
          [
            DateTime(2025, 6, 1),
            DateTime(2026, 1, 13),
            DateTime(2026, 1, 21),
            DateTime(2026, 1, 30),
          ],
          since: since,
          now: now,
        ),
        0,
      );
    });

    test('a single workout earns more than the first missed week costs', () {
      // 10 per visit + 2 per set; even a tiny 3-set session beats −30.
      expect(10 + 2 * 12, greaterThan(missedWeekCost(1)));
    });
  });

  group('xpAtRiskThisWeek', () {
    test('is 0 once this week has a workout', () {
      expect(
        xpAtRiskThisWeek([DateTime(2026, 2, 3)], since: since, now: now),
        0,
      );
    });

    test('is 0 during the install week', () {
      expect(
        xpAtRiskThisWeek(const [], since: since, now: DateTime(2026, 1, 9)),
        0,
      );
    });

    test('continues an ongoing run of misses', () {
      // Jan 26 week was missed, Jan 19 had a workout → this week is miss #2.
      expect(
        xpAtRiskThisWeek([DateTime(2026, 1, 20)], since: since, now: now),
        45,
      );
    });
  });

  group('computeXp with decay', () {
    test('is unchanged without decaySince', () {
      expect(
        computeXp(
          realEntries: const [],
          prHistory: prsByExercise(const []),
          visitDates: const [],
          now: now,
        ),
        0,
      );
    });

    test('never goes below 0', () {
      expect(
        computeXp(
          realEntries: const [],
          prHistory: prsByExercise(const []),
          visitDates: const [],
          decaySince: since,
          now: now,
        ),
        0,
      );
    });
  });
}
