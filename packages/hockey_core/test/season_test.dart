// A 15 game season, tiring goalies and the extra defenseman.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;
import 'reports_test.dart' show playRounds;

League reload(League league, Map<String, dynamic> state) => League.fromState(
    jsonDecode(jsonEncode(state)) as Map<String, dynamic>,
    secret: league.secret,
    resultFor: (season, id) => league.rounds
        .expand((r) => r.games)
        .firstWhere((f) => f.id == id)
        .result!);

void main() {
  test('a season is 15 games, one against every other club', () {
    final league = newLeague('short-season');
    expect(league.rounds, hasLength(15));
    for (final t in league.teams) {
      final met = [
        for (final r in league.rounds)
          for (final f in r.games)
            if (f.involves(t.id)) f.homeId == t.id ? f.awayId : f.homeId
      ];
      expect(met, hasLength(15));
      expect(met.toSet(), hasLength(15));
    }
    playRounds(league, 15);
    expect(league.phase, SeasonPhase.playoffs);
    for (final t in league.teams) {
      expect(t.record.gp, 15);
    }
  });

  for (final played in [4, 20]) {
    test('a long season $played games in is shortened without a reset', () {
      final league = League.create(
          secret: 'long-$played',
          config: const LeagueConfig(roundRobinCycles: 2));
      playRounds(league, played);
      final state = league.toState()..remove('squadShape');
      final loaded = reload(league, state);
      final end = played < 15 ? 15 : played + 1;
      expect(loaded.config.roundRobinCycles, 1);
      expect(loaded.rounds, hasLength(end));
      expect(loaded.currentRoundIndex, played);
      expect(loaded.team('t0').record.gp, played);
      playRounds(loaded, end);
      expect(loaded.phase, SeasonPhase.playoffs);
    });
  }

  test('an older world moves a spare forward back to defense', () {
    final league = newLeague('move');
    final state =
        jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>
          ..remove('squadShape');
    // Back to 14 forwards and 8 defensemen.
    for (final t in (state['teams'] as List).cast<Map>()) {
      final roster = (t['roster'] as List).cast<Map>();
      final plan = jsonEncode(t['plan']);
      final spare = roster.firstWhere(
          (p) => p['pos'] == 'd' && !plan.contains(p['id'] as String));
      spare['pos'] = 'lw';
      spare['role'] = 'grinder';
    }
    final once = reload(league, state);
    for (final t in once.teams) {
      expect(t.roster, hasLength(24));
      expect(t.roster.where((p) => p.position.isForward), hasLength(13),
          reason: t.name);
      expect(t.roster.where((p) => p.position == Position.d), hasLength(9));
      for (final p in t.roster) {
        expect(
            p.position == Position.d, Role.defense.contains(p.role),
            reason: p.name);
      }
      expect(validatePlan(t, t.plan), isNull, reason: t.name);
    }
    expect(jsonEncode(reload(once, once.toState()).toState()),
        jsonEncode(once.toState()));
  });

  test('goalies tire quickly enough that the backup has to play', () {
    final league = newLeague('nets');
    playRounds(league, 1);
    final starts = <String, int>{};
    for (final t in league.teams) {
      final starter = t.roster
          .where((p) => p.position == Position.g && p.season.gp > 0)
          .single;
      // A little less than a full game if pulled late.
      expect(starter.condition, lessThan(100 - goalieWear + 3),
          reason: starter.name);
    }
    playRounds(league, 15);
    for (final t in league.teams) {
      final goalies =
          t.roster.where((p) => p.position == Position.g).toList();
      for (final g in goalies) {
        starts[g.id] = g.season.gp;
      }
      // Both have had real work.
      expect(goalies.map((g) => g.season.gp).reduce((a, b) => a < b ? a : b),
          greaterThanOrEqualTo(3),
          reason: t.name);
    }
  });
}
