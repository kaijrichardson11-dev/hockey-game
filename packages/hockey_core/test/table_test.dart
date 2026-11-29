// The power rankings, the playoff race and each club's form in the table.
import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;
import 'draft_test.dart' show viewOf;
import 'reports_test.dart' show playRounds;

/// Sets [wins] and [losses] for the club [id], with no overtime losses.
void setRecord(League league, String id, int wins, int losses) {
  final r = league.team(id).record;
  r
    ..wins = wins
    ..losses = losses
    ..otLosses = 0;
}

void main() {
  test('the power rankings are not simply the table', () {
    var differs = false;
    for (final seed in ['power', 'power2', 'power3']) {
      final league = newLeague(seed);
      playRounds(league, 8);
      final table = [for (final t in league.standings()) t.id];
      final power = league.powerOrder();
      // Every club is ranked once, and the same league gives the same order.
      expect(power.toSet(), table.toSet());
      expect(power, hasLength(table.length));
      expect(league.powerOrder(), power);
      if (power.join(',') != table.join(',')) differs = true;
    }
    expect(differs, isTrue);
  });

  test('the power rankings are in the public view for everyone', () {
    final league = newLeague('power-view');
    playRounds(league, 3);
    final view = viewOf(league, 't0');
    expect(view.powerOrder, league.powerOrder());
  });

  group('the playoff race', () {
    // East is t0 to t7 and West is t8 to t15.
    final divisionOf = {
      for (var i = 0; i < 16; i++) 't$i': i < 8 ? 0 : 1,
    };

    test('a club sure of a top three place in its division is clinched', () {
      final league = newLeague('race');
      // Everyone has played 20 of 22 games.
      for (final t in league.teams) {
        setRecord(league, t.id, 0, 20);
      }
      setRecord(league, 't0', 20, 0);
      setRecord(league, 't8', 18, 2);
      final race = playoffRace(league.standings(),
          games: league.config.regularGames,
          playoffTeams: league.config.playoffTeams,
          divisionOf: divisionOf);
      expect(race['t0'], PlayoffRace.clinched);
      expect(race['t8'], PlayoffRace.clinched);
      expect(race['t1'], PlayoffRace.alive);
    });

    test('a club that can reach neither its division top three nor a '
        'wildcard place is eliminated', () {
      final league = newLeague('out');
      // Nine clubs have 20 points with two games left, and the rest have none.
      // The strong clubs are t0 to t2 in the East and t8 to t13 in the West.
      for (final t in league.teams) {
        final i = int.parse(t.id.substring(1));
        final strong = i < 3 || (i >= 8 && i < 14);
        if (strong) {
          setRecord(league, t.id, 10, 10);
        } else {
          setRecord(league, t.id, 0, 20);
        }
      }
      final race = playoffRace(league.standings(),
          games: league.config.regularGames,
          playoffTeams: league.config.playoffTeams,
          divisionOf: divisionOf);
      for (final id in ['t0', 't1', 't2']) {
        expect(race[id], PlayoffRace.clinched, reason: id);
      }
      for (final id in ['t3', 't7', 't14', 't15']) {
        expect(race[id], PlayoffRace.eliminated, reason: id);
      }
      for (final id in ['t8', 't13']) {
        expect(race[id], PlayoffRace.alive, reason: id);
      }
    });

    test('once every club has played, the qualifiers decide', () {
      final league = newLeague('done');
      // In the East, t0 to t2 are the top three, even with fewer wins than the
      // West's t13 and t14. In the West, t8 to t10 are the top three, and t11
      // and t12 have the best records of the rest, so t13 to t15 miss out.
      final wins = {
        't0': 10, 't1': 9, 't2': 8, 't3': 7, 't4': 6, 't5': 5, 't6': 4,
        't7': 3, 't8': 20, 't9': 19, 't10': 18, 't11': 17, 't12': 16,
        't13': 15, 't14': 14, 't15': 13,
      };
      for (final entry in wins.entries) {
        setRecord(league, entry.key, entry.value, 22 - entry.value);
      }
      final race = playoffRace(league.standings(),
          games: league.config.regularGames,
          playoffTeams: league.config.playoffTeams,
          divisionOf: divisionOf);
      final qualified = {
        't0', 't1', 't2', 't8', 't9', 't10', 't11', 't12',
      };
      for (final id in wins.keys) {
        expect(race[id],
            qualified.contains(id)
                ? PlayoffRace.clinched
                : PlayoffRace.eliminated,
            reason: id);
      }
    });
  });

  test('form is the last five regular-season games, most recent first', () {
    final league = newLeague('form');
    playRounds(league, 7);
    final expected = <bool>[];
    for (var i = 6; i >= 0 && expected.length < 5; i--) {
      for (final f in league.rounds[i].games) {
        if (f.result == null || !f.involves('t0')) continue;
        final home = f.homeId == 't0';
        final mine = home ? f.result!.home.goals : f.result!.away.goals;
        final theirs = home ? f.result!.away.goals : f.result!.home.goals;
        expected.add(mine > theirs);
      }
    }
    expect(expected, hasLength(5));
    expect(viewOf(league, 't0').formOf('t0'), expected);
  });
}
