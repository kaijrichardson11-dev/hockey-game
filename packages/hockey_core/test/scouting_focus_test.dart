// Scout now and priority: a club asks for looks at one player in the next game.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;
import 'draft_test.dart' show hireFor;
import 'reports_test.dart' show playRounds;

int visitsOf(League league, String teamId, String playerId) =>
    league.knowledge[teamId]?[playerId]?.visits ?? 0;

void main() {
  test('scout now gives two looks in the next game from the best scout', () {
    final league = newLeague('focus-now');
    hireFor(league, ScoutTask.prospects, stars: 1);
    hireFor(league, ScoutTask.league, stars: 3);
    final target = league.team('t1').roster.first;
    final before = visitsOf(league, 't0', target.id);

    league.scoutNow('t0', target.id);
    expect(league.team('t0').operations.focus, hasLength(1));
    playRounds(league, 1);

    expect(visitsOf(league, 't0', target.id) - before, 2);
    expect(league.team('t0').operations.focus, isEmpty);
  });

  test('a priority is looked at first in the next game, and only once', () {
    final league = newLeague('focus-priority');
    hireFor(league, ScoutTask.league, stars: 1);
    final target = league.team('t1').roster.last;

    league.scoutPriority('t0', target.id);
    expect(league.team('t0').operations.priorities, {target.id});
    playRounds(league, 1);

    expect(visitsOf(league, 't0', target.id), 1);
    expect(league.team('t0').operations.priorities, isEmpty);
  });

  test('cancelling drops both the looks and the priority', () {
    final league = newLeague('focus-cancel');
    hireFor(league, ScoutTask.prospects, stars: 2);
    final target = league.team('t1').roster.first;

    league.scoutNow('t0', target.id);
    league.scoutPriority('t0', target.id);
    league.scoutCancel('t0', target.id);

    expect(league.team('t0').operations.focus, isEmpty);
    expect(league.team('t0').operations.priorities, isEmpty);
  });

  test('scouting needs a scout and a player who is in the league', () {
    final league = newLeague('focus-refuse');
    final target = league.team('t1').roster.first;
    expect(() => league.scoutNow('t0', target.id), throwsArgumentError);
    expect(() => league.scoutPriority('t0', target.id), throwsArgumentError);

    hireFor(league, ScoutTask.league, stars: 2);
    expect(() => league.scoutNow('t0', 'nobody'), throwsArgumentError);
    league.scoutNow('t0', target.id);
    expect(() => league.scoutNow('t0', target.id), throwsArgumentError);
  });

  test('scouting orders survive a restart', () {
    final league = newLeague('focus-restart');
    hireFor(league, ScoutTask.league, stars: 2);
    final target = league.team('t1').roster.first;
    league.scoutNow('t0', target.id);
    league.scoutPriority('t0', target.id);

    final state =
        jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>;
    final loaded = League.fromState(state,
        secret: league.secret,
        resultFor: (season, id) => throw StateError('none'));
    final ops = loaded.team('t0').operations;
    expect(ops.focus.single.playerId, target.id);
    expect(ops.focus.single.looks, scoutNowLooks);
    expect(ops.priorities, {target.id});
  });
}
