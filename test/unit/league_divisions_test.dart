import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/services/analysis/xp_engine.dart';

void main() {
  test('leagues are contiguous with no gaps or overlaps', () {
    expect(kXpTiers.first.minXp, 0);
    for (var i = 0; i < kXpTiers.length - 1; i++) {
      expect(kXpTiers[i].maxXp, kXpTiers[i + 1].minXp, reason: kXpTiers[i].name);
    }
    expect(kXpTiers.last.maxXp, isNull);
    expect(kXpTiers.length, 27);
  });

  test('existing leagues keep their thresholds', () {
    expect(xpTierFor(0).name, 'Wood');
    expect(xpTierFor(2200).name, 'Gold');
    expect(xpTierFor(41999).name, 'Olympian');
    expect(xpTierFor(42000).name, 'Immortal');
  });

  test('new leagues above Immortal', () {
    expect(xpTierFor(52000).name, 'Celestial');
    expect(xpTierFor(135000).name, 'Godlike');
    expect(xpTierFor(500000).name, 'Omnipotent');
  });

  test('divisions split a league in thirds, III up to I', () {
    // Gold is 2200-3000: thirds at ~2466.7 and ~2733.3.
    expect(leagueLabel(2200), 'Gold III');
    expect(leagueLabel(2466), 'Gold III');
    expect(leagueLabel(2467), 'Gold II');
    expect(leagueLabel(2733), 'Gold II');
    expect(leagueLabel(2734), 'Gold I');
    expect(leagueLabel(2999), 'Gold I');
    expect(leagueLabel(3000), 'Platinum III');
    expect(leagueLabel(200000), 'Omnipotent');
  });

  test('XP to the next division', () {
    expect(xpToNextDivision(2200), 267); // edge at 2466.67 -> 2467
    expect(xpToNextDivision(2467), 267); // edge at 2733.33 -> 2734
    expect(xpToNextDivision(2999), 1);
    expect(xpToNextDivision(200000), isNull);
  });
}
