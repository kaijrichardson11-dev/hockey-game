// Shootouts, played one attempt at a time.
import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;

/// Every shootout from a few seasons, with the league it came from.
List<(League, MatchData)> shootouts() {
  final found = <(League, MatchData)>[];
  for (var n = 0; n < 6; n++) {
    final league = League.create(secret: 'so-$n');
    while (league.phase == SeasonPhase.regular) {
      league.advanceTo(league.worldMs + 18 * hour);
    }
    for (final r in league.rounds) {
      for (final f in r.games) {
        if (f.result?.wentToShootout ?? false) found.add((league, f.result!));
      }
    }
  }
  return found;
}

void main() {
  test('best of three, then sudden death, ending as soon as it is settled', () {
    final all = shootouts();
    expect(all.length, greaterThan(30));
    var sudden = 0, short = 0;
    final results = <ShotResult>{};
    for (final (_, game) in all) {
      final away = game.away.teamId;
      var made = {away: 0, game.home.teamId: 0};
      var taken = {away: 0, game.home.teamId: 0};
      bool settled() {
        final a = taken[away]!, h = taken[game.home.teamId]!;
        final ag = made[away]!, hg = made[game.home.teamId]!;
        if (a <= 3 && h <= 3) return hg > ag + 3 - a || ag > hg + 3 - h;
        return a == h && ag != hg;
      }

      for (var i = 0; i < game.shootout.length; i++) {
        final shot = game.shootout[i];
        // Visitors first, then turn about, and nothing after it is settled.
        expect(shot.teamId, i.isEven ? away : game.home.teamId);
        expect(settled(), isFalse);
        taken[shot.teamId] = taken[shot.teamId]! + 1;
        if (shot.scored) made[shot.teamId] = made[shot.teamId]! + 1;
        results.add(shot.result);
        final onNet =
            shot.x >= 0 && shot.x <= 1 && shot.y >= 0 && shot.y <= 1;
        expect(onNet, shot.result != ShotResult.miss, reason: '${shot.x} ${shot.y}');
      }
      expect(settled(), isTrue);
      final winner = made[away]! > made[game.home.teamId]!
          ? game.away
          : game.home;
      // The winner gets exactly one more goal.
      expect(winner.goals, game.other(winner).goals + 1);
      if (taken.values.any((n) => n > 3)) sudden++;
      if (game.shootout.length < 6) short++;
    }
    expect(results, ShotResult.values.toSet());
    expect(sudden, greaterThan(0));
    expect(short, greaterThan(0));
  });

  test('watched live, attempts arrive one at a time over 15 seconds or more',
      () {
    // Follow a managed club half a second at a time until a game of its goes
    // to a shootout.
    var watched = 0;
    for (var n = 0; n < 12 && watched < 2; n++) {
      final league = newLeague('live-$n');
      while (league.phase == SeasonPhase.regular && watched < 2) {
        league.play('t0', league.roundKey);
        final round = league.currentRoundIndex;
        final times = <int>[];
        int? began, ended;
        var count = 0;
        while (league.currentRoundIndex == round) {
          final live = league.liveFixtureFor('t0');
          final sim = live?.sim;
          league.advanceTo(league.worldMs + 500);
          if (sim == null || !sim.wentToShootout) continue;
          began ??= league.worldMs;
          final now = sim.shootoutShots.length;
          expect(now - count, inInclusiveRange(0, 1));
          if (now > count) times.add(league.worldMs);
          count = now;
          if (sim.finished) ended ??= league.worldMs;
        }
        if (began == null) continue;
        watched++;
        expect(count, greaterThanOrEqualTo(4));
        for (var i = 1; i < times.length; i++) {
          expect(times[i] - times[i - 1], inInclusiveRange(3000, 4200));
        }
        final seconds = (ended! - began) / 1000;
        expect(seconds, greaterThanOrEqualTo(15), reason: '$count attempts');
        // Six attempts, the usual most before sudden death, fit in 30.
        if (count <= 6) expect(seconds, lessThanOrEqualTo(30));
      }
    }
    expect(watched, 2);
  });

  test('the manager picks who shoots first', () {
    final league = newLeague('order');
    final team = league.team('t0');
    expect(team.plan.shootout, hasLength(shootoutPicks));
    final plan = team.plan.copy();
    final last = plan.shootout.last, first = plan.shootout.first;
    plan.giveShot(0, last);
    expect(plan.shootout.first, last);
    expect(plan.shootout.last, first);
    expect(plan.shootout.toSet(), hasLength(shootoutPicks));
    league.submitPlan('t0', plan);
    expect(team.plan.shootout.first, last);
    plan.shootout.add(first);
    expect(() => league.submitPlan('t0', plan), throwsArgumentError);
    final goalie = team.roster.firstWhere((p) => p.position == Position.g);
    final bad = team.plan.copy()..shootout[0] = goalie.id;
    expect(() => league.submitPlan('t0', bad), throwsArgumentError);
  });
}
