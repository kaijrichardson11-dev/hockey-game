import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/codec.dart';
import 'package:hockey_core/src/league/careers.dart';
import 'package:hockey_core/src/league/contracts.dart';
import 'package:test/test.dart';

League _league(String secret) => League.create(secret: secret)..claim('t0');

/// Starts t0's next round and runs until that round has ended.
void _playRound(League league) {
  final start = league.currentRoundIndex;
  league.play('t0', league.roundKey);
  var guard = 0;
  while (league.currentRoundIndex == start) {
    league.advanceTo(league.worldMs + 10 * minute);
    expect(++guard, lessThan(500));
  }
}

/// Plays out the season and the offseason that follows it.
void _finishSeasonAndOffseason(League league) {
  final season = league.season;
  while (league.phase != SeasonPhase.offseason) {
    league.advanceTo(league.worldMs + 18 * hour);
  }
  while (league.season == season) {
    league.advanceTo(league.nextSeasonStartMs);
  }
}

Player _player(String id, int age, {double overall = 60, double morale = 60}) {
  final p = Player(
    id: id,
    firstName: 'Test',
    lastName: id,
    age: age,
    number: 9,
    position: Position.lw,
    role: Role.grinder,
    traits: {},
  )
    ..overall = overall.round()
    ..startOverall = overall.round()
    ..morale = morale;
  return p;
}

void main() {
  group('lines for one game', () {
    test('are used for that game only, then the usual lines return', () {
      final league = _league('tonight');
      final team = league.team('t0');
      final plan = team.plan.copy();
      final dressed = {
        for (final l in plan.forwardLines) ...l,
        for (final l in plan.defensePairs) ...l,
        ...plan.goalies,
      };
      final spare = team.roster.firstWhere((p) =>
          p.position.isForward && !dressed.contains(p.id) && p.returnRound == 0);
      GamePlan.assign(plan.forwardLines, 0, 1, spare.id);

      league.submitTonight('t0', plan);
      expect(team.tonight, isNotNull);
      expect(team.playingPlan.forwardLines[0][1], spare.id);
      expect(team.plan.forwardLines[0][1], isNot(spare.id));

      _playRound(league);

      expect(team.tonight, isNull);
      expect(team.plan.forwardLines[0][1], isNot(spare.id));
      final game = league.rounds[0].games.firstWhere((f) => f.involves('t0'));
      expect(game.result!.stats[spare.id]?.toiSeconds ?? 0, greaterThan(0));
    });

    test('can be cleared before the game, and bad lines are refused', () {
      final league = _league('tonight-clear');
      final team = league.team('t0');
      final plan = team.plan.copy();
      GamePlan.assign(plan.forwardLines, 0, 0, plan.goalies[0]);
      expect(() => league.submitTonight('t0', plan), throwsArgumentError);

      final fine = team.plan.copy();
      league.submitTonight('t0', fine);
      expect(team.tonight, isNotNull);
      league.submitTonight('t0', null);
      expect(team.tonight, isNull);
    });

    test('follow a cut, so the game still starts', () {
      final league = _league('tonight-cut');
      final team = league.team('t0');
      final plan = team.plan.copy();
      final out = plan.forwardLines[1][1];
      league.submitTonight('t0', plan);
      league.cut('t0', out,
          prospectId: team.prospects
              .where((p) => sameGroup(p.position, team.player(out).position))
              .firstOrNull
              ?.id);
      expect(team.maybePlayer(out), isNull);
      expect(
          team.tonight!.forwardLines.expand((l) => l), isNot(contains(out)));
      expect(validatePlan(team, team.playingPlan), isNull);

      _playRound(league);
      expect(team.tonight, isNull);
    });

    test('survive a save', () {
      final league = _league('tonight-save');
      final team = league.team('t0');
      league.submitTonight('t0', team.plan.copy());
      final back = teamFromJson(teamToJson(team, private: true));
      expect(back.tonight?.toJson(), team.tonight?.toJson());
      expect(back.tonight, isNotNull);
    });
  });

  group('scouts', () {
    test('watch one player for each star', () {
      expect([for (var s = 1; s <= maxStars; s++) scoutPace(s)], [1, 2, 3, 4, 5]);
    });
  });

  group('team needs', () {
    test('are limited in number, may include goalies, and survive a save', () {
      final league = _league('needs');
      expect(
          () => league.setNeeds('t0', [
                Role.sharpshooter,
                Role.playmaker,
                Role.grinder,
                Role.enforcer,
                Role.speedster,
              ]),
          throwsArgumentError);

      league.setNeeds('t0', [Role.sharpshooter, Role.goalie]);
      final ops = league.team('t0').operations;
      expect(ops.needs, {Role.sharpshooter, Role.goalie});
      final back = Operations.fromJson(ops.toJson());
      expect(back.needs, {Role.sharpshooter, Role.goalie});
    });

    test('a club that needs goalies has its scouts look at rival goalies',
        () {
      final league = _league('needs-goalie');
      league.setNeeds('t0', [Role.goalie]);
      final scout = league.scoutsFor('t0').first;
      league.hireScout('t0', scout.id);
      league.assignScout('t0', scout.id, ScoutTask.league);
      _playRound(league);

      final goalies = {
        for (final t in league.teams)
          if (t.id != 't0')
            for (final p in t.roster)
              if (p.position == Position.g) p.id,
        for (final p in league.freeAgents)
          if (p.position == Position.g) p.id,
      };
      final looked = league.knowledge['t0']!.keys.toList();
      expect(looked, isNotEmpty);
      // The scout's looks go to goalies first, before any skater.
      expect(looked.where(goalies.contains), hasLength(looked.length));
    });
  });

  group('retirement', () {
    test('comes from the early thirties, and everyone is done by 38', () {
      const secret = 'retire-rates';
      int retiring(int age) => [
            for (var i = 0; i < 400; i++)
              if (retiresAfterSeason(secret, 1, _player('r$age-$i', age)))
                i
          ].length;
      expect(retiring(30), 0);
      expect(retiring(38), 400);
      final mid = retiring(34) / 400;
      expect(mid, inInclusiveRange(0.15, 0.35));
    });

    test('keeps every roster complete over several seasons', () {
      final league = _league('retire-seasons');
      for (var season = 0; season < 4; season++) {
        _finishSeasonAndOffseason(league);
        for (final t in league.teams) {
          expect(t.roster, hasLength(rosterSize), reason: t.name);
          expect({for (final p in t.roster) p.number}, hasLength(rosterSize),
              reason: t.name);
          expect(validatePlan(t, t.plan), isNull, reason: t.name);
        }
      }
    });
  });

  group('morale', () {
    test('a pleased player asks for less than a content one', () {
      Player paid(double morale) => _player('pay', 27, overall: 70,
          morale: morale)
        ..contract = Contract(9000, 2);
      const secret = 'pleased';
      final content = askingTerms(secret, 1, paid(70), 60000);
      final pleased = askingTerms(secret, 1, paid(90), 60000);
      expect(pleased.salary, lessThan(content.salary));
    });

    test('a really unhappy player asks to be traded', () {
      final league = _league('trade-request');
      final player = league.team('t0').roster.first;
      player.morale = 0;
      _playRound(league);
      expect(player.wantsTrade, isTrue);
      expect(
          league
              .newsFor('t0')
              .any((n) => n.text.contains('asked to be traded')),
          isTrue);
    });
  });
}
