// Positions on a line, goalie partners and the retired defense role.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/codec.dart';
import 'package:hockey_core/src/generator.dart';
import 'package:test/test.dart';

void main() {
  const natural = [Position.lw, Position.c, Position.rw];

  test('each forward out of position costs the line three points', () {
    expect(playersOutOfPosition(natural), 0);
    expect(playersOutOfPosition([Position.c, Position.lw, Position.rw]), 2);
    expect(playersOutOfPosition([Position.c, Position.c, Position.c]), 2);
    const best = [Role.playmaker, Role.powerForward, Role.sharpshooter];
    const slot = LineSlot.forwards(0);
    final clean = synergyFor(best, slot: slot).rating;
    for (var wrong = 1; wrong <= 3; wrong++) {
      expect(synergyFor(best, slot: slot, outOfPosition: wrong).rating,
          (clean - 3 * wrong).clamp(1, 10));
    }
  });

  test('goalies have no styles, and old ones become plain goalies', () {
    final team = generateLeague('nets', 2).teams.first;
    final goalie = team.roster.firstWhere((p) => p.position == Position.g);
    expect(goalie.role, Role.goalie);
    for (final old in ['reflexG', 'positioningG', 'hybridG']) {
      final saved = playerToJson(goalie, private: true)..['role'] = old;
      expect(playerFromJson(saved).role, Role.goalie);
    }
  });

  test("the coaches keep forwards in position", () {
    for (var n = 0; n < 5; n++) {
      final league = generateLeague('coach-$n', 16);
      var wrong = 0;
      for (final t in league.teams) {
        final plan = autoPlan(t);
        for (final line in plan.forwardLines) {
          wrong += playersOutOfPosition(
              [for (final id in line) t.player(id).position]);
        }
        final dressed = {
          ...plan.forwardLines.expand((l) => l),
          ...plan.defensePairs.expand((l) => l),
        };
        for (final unit in [...plan.powerPlay, ...plan.penaltyKill]) {
          expect(dressed, containsAll(unit));
        }
      }
      // 192 forward places in all.
      expect(wrong, lessThan(30));
    }
  });

  test('an older world is given an Iron Man at every club', () {
    final league = League.create(secret: 'iron');
    final state =
        jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>
          ..['roleSet'] = 2;
    for (final t in (state['teams'] as List).cast<Map>()) {
      for (final p in (t['roster'] as List).cast<Map>()) {
        if (p['role'] == 'ironManD') p['role'] = 'defensiveD';
      }
    }
    final loaded = League.fromState(
        jsonDecode(jsonEncode(state)) as Map<String, dynamic>,
        secret: league.secret,
        resultFor: (season, id) => throw StateError('none'));
    for (final t in loaded.teams) {
      final men = t.roster.where((p) => p.role == Role.ironManD).toList();
      expect(men, hasLength(1), reason: t.name);
      expect(men.single.overall,
          league.team(t.id).player(men.single.id).overall);
    }
  });

  test('a saved Two-Way Defenseman keeps the role', () {
    final team = generateLeague('old', 2).teams.first;
    final player = team.roster.firstWhere((p) => p.position == Position.d);
    final saved = playerToJson(player, private: true)..['role'] = 'twoWayD';
    expect(playerFromJson(saved).role, Role.twoWayD);
  });
}
