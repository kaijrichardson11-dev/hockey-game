import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;

void main() {
  test('two divisions of eight clubs, and every club is in one of them', () {
    final league = newLeague('divisions');
    final divisions = league.divisions();
    expect(divisions.keys.toSet(), {for (final t in league.teams) t.id});
    for (var d = 0; d < divisionNames.length; d++) {
      expect(divisions.values.where((v) => v == d), hasLength(8));
    }
  });

  test('the split is the same all season, and drawn again the next', () {
    bool sameSplit(Map<String, int> a, Map<String, int> b) =>
        a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

    final league = newLeague('redraw');
    final first = league.divisions();
    expect(sameSplit(league.divisions(), first), isTrue);
    var changed = false;
    for (var season = 2; season <= 6; season++) {
      league.season = season;
      if (!sameSplit(league.divisions(), first)) changed = true;
    }
    expect(changed, isTrue);
  });

  test('the same league and season always give the same split', () {
    final a = newLeague('same-split');
    final b = newLeague('same-split');
    for (var season = 1; season <= 3; season++) {
      a.season = season;
      b.season = season;
      expect(a.divisions(), equals(b.divisions()), reason: 'season $season');
    }
  });
}
