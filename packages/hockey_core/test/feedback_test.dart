// Team roles, the wider spread of ratings and what planning says of a club.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/scale.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;
import 'reports_test.dart' show playRounds, viewOf;

League reload(League league, Map<String, dynamic> state) => League.fromState(
    jsonDecode(jsonEncode(state)) as Map<String, dynamic>,
    secret: league.secret,
    resultFor: (season, id) => throw StateError('none'));

void main() {
  test('the wider scale keeps order, lifts most players and can be undone', () {
    for (var old = 40.0; old <= 85; old++) {
      expect(widenOverall(old + 1), greaterThan(widenOverall(old)));
      expect(narrowOverall(widenOverall(old)), closeTo(old, 1e-9));
    }
    expect(widenOverall(62), 67);
    final overalls = [
      for (final t in newLeague('spread').teams)
        for (final p in t.roster) p.overall
    ];
    expect(overalls.where((o) => o >= 80).length, greaterThan(30));
    expect(overalls.where((o) => o < 60).length, greaterThan(50));
  });

  test('an older world is widened once, and given team roles', () {
    final league = newLeague('old-scale');
    final state = league.toState()
      ..remove('ratingScale')
      ..remove('roleSet');
    final copy =
        jsonDecode(jsonEncode(state)) as Map<String, dynamic>;
    for (final t in (copy['teams'] as List).cast<Map>()) {
      (t['plan'] as Map).remove('roles');
    }
    final once = reload(league, copy);
    final player = league.team('t0').roster.first;
    final wide = once.team('t0').player(player.id);
    expect(wide.overall,
        closeTo(widenOverall(player.overall.toDouble()), 1.5));
    // Nothing has changed this season just because the scale did.
    expect(wide.change.abs(), lessThanOrEqualTo(1));
    for (final t in once.teams) {
      expect(t.plan.roles.keys, containsAll(TeamRole.values), reason: t.name);
      expect(validatePlan(t, t.plan), isNull);
    }
    // Saved again, it stays as it is.
    final twice = reload(once, once.toState());
    expect(twice.team('t0').player(player.id).overall, wide.overall);
  });

  test('planning describes both clubs from public information', () {
    final league = newLeague('profile');
    final before = teamProfile(viewOf(league, 't0'), viewOf(league, 't0').team('t3'));
    expect(before.stats.every((s) => s.value == '-'), isTrue);
    expect(before.focus, isNotEmpty);
    expect(before.stories, isNotEmpty);
    playRounds(league, 12);
    final view = viewOf(league, 't0');
    for (final team in view.teams) {
      final profile = teamProfile(view, team);
      expect(profile.stats, hasLength(8));
      expect(profile.focus, isNotEmpty, reason: team.name);
      expect(profile.stories.length, inInclusiveRange(1, 4));
      for (final s in profile.stats) {
        if (s.rank != null) expect(s.rank, inInclusiveRange(1, 16));
      }
    }
  });
}
