// Fatigue: each game a few skaters tire faster or slower, and the bench is
// needed before the season is over.
import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/wear.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;
import 'reports_test.dart' show playRounds;

void main() {
  test('each game three skaters per club tire much faster or slower', () {
    final league = newLeague('wear-swing');
    final roster = league.team('t0').roster;
    final factors = wearFactors('wear-swing', 'game-1', 't0', roster);
    final skaters = [
      for (final p in roster)
        if (p.position != Position.g) p.id
    ];
    expect(factors.keys.toSet(), skaters.toSet());
    final swinging = factors.entries
        .where((e) => e.value < .5 || e.value > 1.5)
        .map((e) => e.key)
        .toList();
    expect(swinging, hasLength(swingingSkaters));
    for (final e in factors.entries) {
      if (swinging.contains(e.key)) continue;
      expect(e.value, inInclusiveRange(.85, 1.15));
    }
  });

  test('the swings are the same on a replay and differ between clubs', () {
    final league = newLeague('wear-replay');
    final roster = league.team('t0').roster;
    final once = wearFactors('wear-replay', 'game-7', 't0', roster);
    final again = wearFactors('wear-replay', 'game-7', 't0', roster.reversed);
    expect(again, once);
    final other = wearFactors('wear-replay', 'game-7', 't1', league.team('t1').roster);
    expect(other.keys.toSet(), isNot(once.keys.toSet()));
  });

  test('the bench is needed before the season ends, not only at the end', () {
    final league = newLeague('wear-season');
    var midSeason = 0;
    var skaters = 0;
    var late = 0;
    for (var r = 1; r <= 15; r++) {
      playRounds(league, r);
      if (r == 8) {
        for (final t in league.teams) {
          for (final p in t.roster) {
            if (p.position == Position.g) continue;
            skaters++;
            if (p.condition < tiredBelow) midSeason++;
          }
        }
      }
      if (r == 15) {
        for (final t in league.teams) {
          for (final p in t.roster) {
            if (p.position != Position.g && p.condition < tiredBelow) late++;
          }
        }
      }
    }
    // Some are tired by mid-season, but most of the league is still fresh.
    expect(midSeason / skaters, inInclusiveRange(.02, .25));
    expect(late, greaterThan(0));
  });
}
