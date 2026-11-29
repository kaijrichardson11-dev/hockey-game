// Every look a scout takes narrows what the club is told, and the truth always
// stays inside the range.
import 'package:hockey_core/src/generator.dart';
import 'package:hockey_core/src/league/scouting.dart';
import 'package:test/test.dart';

void main() {
  final league = generateLeague('narrowing', 16);
  final players = [
    for (final t in league.teams)
      for (final p in t.roster) p
  ];

  // The narrowest half-width each quality of scout reaches, as in scouting.dart.
  const narrowest = [3.0, 2.5, 2.0, 1.5, 1.0];

  for (final stars in [1, 3, 5]) {
    test('each look narrows the range, with a $stars-star scout', () {
      // The width of the range at the narrowest it can get, with rounding.
      final floorWidth = 2 * narrowest[stars - 1] + 2;
      for (final p in players.take(40)) {
        final ratings = league.vault[p.id]!;
        final known = Knowledge();
        (int, int, int, int)? last;
        for (var look = 1; look <= 8; look++) {
          known.watched(stars);
          final report =
              scoutReport('narrowing', 't0', p, ratings, known);
          known.hold(report,
              overall: p.overall, potential: ratings.potential);
          final now = (report.low, report.high, report.futureLow,
              report.futureHigh);
          // The truth is always inside.
          expect(report.low, lessThanOrEqualTo(p.overall), reason: p.name);
          expect(report.high, greaterThanOrEqualTo(p.overall),
              reason: p.name);
          if (last != null) {
            // Nested: never wider, and never moved outward on either side.
            expect(now.$1, greaterThanOrEqualTo(last.$1),
                reason: '${p.name} look $look');
            expect(now.$2, lessThanOrEqualTo(last.$2),
                reason: '${p.name} look $look');
            // Every look makes it tighter, until it is as tight as a scout of
            // this quality can make it.
            if (last.$2 - last.$1 > floorWidth) {
              expect(now.$2 - now.$1, lessThan(last.$2 - last.$1),
                  reason: '${p.name} look $look');
            }
          }
          last = now;
        }
      }
    });
  }

  test('a player who changed is judged afresh, not held to the old range', () {
    final p = players.first;
    final ratings = league.vault[p.id]!;
    final known = Knowledge()..watched(3);
    known.hold(scoutReport('narrowing', 't0', p, ratings, known),
        overall: p.overall - 9, potential: ratings.potential);
    final report = scoutReport('narrowing', 't0', p, ratings, known);
    expect(report.low, lessThanOrEqualTo(p.overall));
    expect(report.high, greaterThanOrEqualTo(p.overall));
  });

  test('a held range survives a save', () {
    final p = players.first;
    final ratings = league.vault[p.id]!;
    final known = Knowledge()..watched(2);
    known.hold(scoutReport('narrowing', 't0', p, ratings, known),
        overall: p.overall, potential: ratings.potential);
    final loaded = Knowledge.fromJson(known.toJson());
    expect(loaded.held, known.held);
    expect(loaded.visits, known.visits);
  });
}
