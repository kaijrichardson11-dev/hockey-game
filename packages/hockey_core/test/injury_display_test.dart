import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

void main() {
  test('between seasons nobody is shown as still injured', () {
    final league = League.create(secret: 'injuries')..claim('t0');
    // Hurt during the season. A player keeps the number of the game they came
    // back in, here the 25th.
    final id = league.team('t0').roster.first.id;
    league.team('t0').player(id).returnRound = 24;

    int shown() {
      final view = LeagueView.fromJson(publicLeague(league, 't0', {'t0': 'gm'}));
      return view.gamesOut(view.userTeam.player(id));
    }

    // In the first game of a season, that many games are still to be missed.
    expect(shown(), 24);
    // The screens used to say the same in the offseason, long after.
    league.phase = SeasonPhase.offseason;
    expect(shown(), 0);
  });
}
