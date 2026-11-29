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
    test('a club that cannot be caught is clinched, and one that cannot '
        'catch up is out', () {
      final league = newLeague('race');
      // Everyone has played 14 of 15 games.
      for (final t in league.teams) {
        setRecord(league, t.id, 0, 14);
      }
      setRecord(league, 't0', 14, 0);
      setRecord(league, 't1', 13, 1);
      final race = playoffRace(league.standings(),
          games: league.config.regularGames,
          playoffTeams: league.config.playoffTeams);
      expect(race['t0'], PlayoffRace.clinched);
      expect(race['t1'], PlayoffRace.clinched);
      expect(race['t2'], PlayoffRace.alive);
    });

    test('a club with no way into the top eight is eliminated', () {
      final league = newLeague('out');
      // Eight clubs have 20 points and can still reach 22; the other eight
      // have none and can reach only 2.
      for (final t in league.teams) {
        final top = int.parse(t.id.substring(1)) < 8;
        if (top) {
          setRecord(league, t.id, 10, 4);
        } else {
          setRecord(league, t.id, 0, 14);
        }
      }
      final race = playoffRace(league.standings(),
          games: league.config.regularGames,
          playoffTeams: league.config.playoffTeams);
      for (final t in league.teams) {
        final top = int.parse(t.id.substring(1)) < 8;
        expect(race[t.id], top ? PlayoffRace.clinched : PlayoffRace.eliminated,
            reason: t.id);
      }
    });

    test('once every club has played, the table decides', () {
      final league = newLeague('done');
      for (final t in league.teams) {
        final wins = int.parse(t.id.substring(1));
        setRecord(league, t.id, wins, 15 - wins);
      }
      final table = league.standings();
      final race = playoffRace(table,
          games: league.config.regularGames,
          playoffTeams: league.config.playoffTeams);
      for (final (i, t) in table.indexed) {
        expect(race[t.id],
            i < league.config.playoffTeams
                ? PlayoffRace.clinched
                : PlayoffRace.eliminated);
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
