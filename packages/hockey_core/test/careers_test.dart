// Development, ageing, personalities and morale.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/league/careers.dart';
import 'package:hockey_core/src/league/contracts.dart' show askingTerms;
import 'package:hockey_core/src/models/ratings.dart';
import 'package:test/test.dart';

import 'contracts_test.dart'
    show newLeague, finishSeason, openFreeAgency, startNextSeason;

Player someone({
  int age = 19,
  Position position = Position.c,
  Set<Trait> traits = const {},
  String id = 'x',
}) =>
    Player(
      id: id,
      firstName: 'Test',
      lastName: 'Player',
      age: age,
      number: 9,
      position: position,
      role: position == Position.g ? Role.goalie : Role.twoWay,
      traits: {...traits},
    );

Ratings even(double level, double potential) =>
    Ratings(List.filled(Attr.values.length, level), potential: potential);

/// The overall points gained in a year by many different players like this.
double yearly({
  int age = 19,
  Position position = Position.c,
  Set<Trait> traits = const {},
  double level = 60,
  double potential = 78,
  double experience = 1,
  int facility = 1,
  int players = 400,
}) {
  var total = 0.0;
  for (var i = 0; i < players; i++) {
    final p =
        someone(age: age, position: position, traits: traits, id: 'y$i');
    final r = even(level, potential);
    develop('secret', 1, p, r,
        part: 1, experience: experience, facility: facility);
    total += r.overall(position) - level;
  }
  return total / players;
}

void main() {
  group('development', () {
    test('the young improve, prime players hold and veterans decline', () {
      expect(yearly(age: 19), greaterThan(2));
      expect(yearly(age: 19), greaterThan(yearly(age: 25)));
      // On average little happens: a few have started to slip.
      expect(yearly(age: 28), inInclusiveRange(-.4, .4));

      expect(yearly(age: 31), lessThan(0));
      expect(yearly(age: 36), lessThan(yearly(age: 31) - 1));
      // Goalies last a year longer.
      expect(yearly(age: 33, position: Position.g),
          greaterThan(yearly(age: 33)));
    });

    test('nobody grows past their potential', () {
      for (var i = 0; i < 200; i++) {
        final p = someone(id: 'cap$i');
        final r = even(70, 72);
        for (var year = 0; year < 8; year++) {
          develop('secret', year, p, r,
              part: 1, experience: 1.2, facility: 5);
        }
        expect(r.overall(p.position), lessThanOrEqualTo(72.001));
      }
      expect(yearly(level: 70, potential: 60), closeTo(0, 1e-9));
    });

    test('playing, a training centre and hard work all help', () {
      final plain = yearly();
      expect(yearly(experience: 1.2), greaterThan(plain));
      expect(yearly(experience: .75), lessThan(plain));
      expect(yearly(facility: 5), greaterThan(plain));
      expect(yearly(traits: {Trait.workhorse}), greaterThan(plain));
      expect(yearly(age: 35, traits: {Trait.workhorse}),
          greaterThan(yearly(age: 35)));
      expect(roundExperience(Position.c, 20),
          greaterThan(roundExperience(Position.c, 8)));
      expect(roundExperience(Position.c, null),
          lessThan(roundExperience(Position.c, 8)));
    });

    test('some years are much better than others', () {
      final gains = [
        for (var i = 0; i < 300; i++)
          () {
            final r = even(60, 80);
            develop('secret', 1, someone(id: 'v$i'), r,
                part: 1, experience: 1, facility: 1);
            return r.overall(Position.c) - 60;
          }()
      ]..sort();
      expect(gains.last, greaterThan(gains[150] * 2));
      expect(gains.first, lessThan(gains[150] * .5));
    });

    test("a skater's legs go first", () {
      final r = even(70, 70)..shift(-10, Position.c);
      expect(r[Attr.speed], lessThan(r[Attr.shotAccuracy]));
      expect(r.overall(Position.c), closeTo(60, 1));
    });

    test('overalls move during the season and again over the summer', () {
      final league = newLeague('moving');
      final all = [for (final t in league.teams) ...t.roster];
      final first = {for (final p in all) p.id: p.overall};
      int moved() => all.where((p) => p.overall != first[p.id]).length;
      while (league.currentRoundIndex < 7) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      final half = moved();
      expect(half, greaterThan(10));
      finishSeason(league);
      final atEnd = moved();
      expect(atEnd, greaterThan(half));
      // The playoffs themselves change nothing.
      for (final p in all) {
        expect(p.change, p.overall - first[p.id]!);
      }
      openFreeAgency(league);
      expect(moved(), greaterThan(atEnd));
      expect(
          // With no scout watching, nobody is told who moved.
          league.newsFor('t0').any((n) => n.text.contains('your scouts see')),
          isFalse);
    });

    test('a new season records last year and starts counting afresh', () {
      final league = newLeague('pages');
      final player = league.team('t1').roster.first;
      final began = player.overall;
      startNextSeason(league);
      final kept = league.teams
          .expand((t) => t.roster)
          .where((p) => p.id == player.id)
          .firstOrNull;
      if (kept != null) {
        expect(kept.ratingHistory.single, (1, began));
      }
      for (final t in league.teams) {
        for (final p in t.roster) {
          expect(p.change, 0, reason: p.name);
          expect((p.healthyGames, p.dressedGames), (0, 0));
        }
      }
    });

    test('prospects improve toward what scouts foresaw', () {
      final league = newLeague('farm');
      final seen = <String, (int, int)>{};
      var grew = 0, tracked = 0;
      for (var year = 0; year < 4; year++) {
        startNextSeason(league);
        for (final t in league.teams) {
          for (final p in t.prospects) {
            final first = seen.putIfAbsent(p.id, () => (p.overall, p.age));
            if (p.age >= first.$2 + 2) {
              tracked++;
              if (p.overall > first.$1) grew++;
              expect(p.overall, greaterThanOrEqualTo(first.$1),
                  reason: p.name);
            }
          }
        }
      }
      expect(grew, greaterThan(tracked ~/ 2));
    });

    test('over many seasons the league stays about as good', () {
      final league = newLeague('balance');
      double average() {
        final all = [for (final t in league.teams) ...t.roster];
        return all.fold(0, (s, p) => s + p.overall) / all.length;
      }

      final start = average();
      for (var year = 0; year < 10; year++) {
        startNextSeason(league);
        // Better draft classes lift the league a little over the years.
        expect(average(), closeTo(start, 6), reason: 'season ${league.season}');
        for (final t in league.teams) {
          expect(payroll(t), lessThanOrEqualTo(league.config.salaryCap));
          expect(t.roster, hasLength(rosterSize));
          expect(validatePlan(t, t.plan), isNull);
        }
      }
      final ages = [for (final t in league.teams) ...t.roster.map((p) => p.age)];
      expect(ages.reduce((a, b) => a + b) / ages.length,
          inInclusiveRange(23.5, 30));
    });
  });

  group('morale', () {
    /// A club on a .500 record with this player's season so far.
    double target({
      int healthy = 20,
      int dressed = 20,
      bool regular = true,
      int wins = 5,
      int losses = 5,
      Set<Trait> traits = const {},
      int rejections = 0,
      int salary = 2500,
    }) {
      final player = someone(age: 27, traits: traits)
        ..overall = 65
        ..healthyGames = healthy
        ..dressedGames = dressed
        ..contract = (Contract(salary, 2)..rejections = rejections);
      final team = Team(
          id: 't',
          city: 'A',
          nickname: 'B',
          abbreviation: 'ABC',
          color: 0,
          roster: [player])
        ..record.wins = wins
        ..record.losses = losses;
      return moraleTarget(team, player, regular: regular);
    }

    test('winning, ice time, pay and talks all matter', () {
      expect(target(wins: 9, losses: 1), greaterThan(target()));
      expect(target(wins: 1, losses: 9), lessThan(target()));
      expect(target(dressed: 2), lessThan(target() - 20));
      // A depth player does not mind sitting.
      expect(target(dressed: 2, regular: false), greaterThan(50));
      expect(target(salary: 900), lessThan(target()));
      expect(target(rejections: 2), lessThan(target() - 10));
    });

    test('personality shapes how it feels', () {
      final benched = target(dressed: 4);
      expect(target(dressed: 4, traits: {Trait.teamPlayer}),
          greaterThan(benched));
      expect(target(dressed: 4, traits: {Trait.hothead}), lessThan(benched));
      expect(
          target(dressed: 4, traits: {Trait.superstar}), lessThan(benched));
      expect(target(traits: {Trait.leader}), greaterThan(target()));
    });

    test('a benched star on a losing team ends up wanting out', () {
      final low = target(dressed: 0, wins: 1, losses: 19);
      expect(low, lessThan(refusesBelow));
      final p = someone()..morale = startingMorale;
      var rounds = 0;
      while (!p.refusesToResign) {
        settleMorale(p, low);
        expect(++rounds, lessThan(30));
      }
      // It takes a while: one bad week does not do it.
      expect(rounds, greaterThan(5));
      expect(moraleLabel(p.morale), 'Wants out');
    });

    test('mood changes the asking price', () {
      final p = someone(age: 27)..overall = 72;
      int asking(double morale) {
        p.morale = morale;
        return askingTerms('secret', 1, p, 60000).salary;
      }

      expect(asking(20), greaterThan(asking(60)));
      expect(asking(95), lessThan(asking(60)));
    });

    test('someone who wants out will not re-sign, by hand or automatically',
        () {
      final league = newLeague('unhappy');
      finishSeason(league);
      final team = league.team('t0');
      final player = team.roster.firstWhere((p) => p.contract.unsigned);
      player.morale = 10;
      expect(
          () => league.offerContract('t0', player.id, player.asking!),
          throwsA(isA<ArgumentError>().having(
              (e) => '${e.message}', 'message', contains('unhappy'))));
      expect(team.plan.automation.autoResign, isTrue);
      openFreeAgency(league);
      expect(team.maybePlayer(player.id), isNull);
      expect(league.freeAgents.map((p) => p.id), contains(player.id));
      expect(
          league.newsFor('t0').any((n) => n.text.contains('too unhappy')),
          isTrue);
      expect(league.freeAgents.every((p) => p.morale == startingMorale),
          isTrue);
    });

    test('morale has no effect on games', () {
      String play(double morale) {
        final league = League.create(secret: 'same');
        for (final t in league.teams) {
          for (final p in t.roster) {
            p.morale = morale;
          }
        }
        league.advanceTo(25 * hour);
        return jsonEncode(
            [for (final f in league.rounds.first.games) f.result!.toJson()]);
      }

      expect(play(5), play(95));
    });

    test('feelings fade between seasons and moves start afresh', () {
      final league = newLeague('fresh');
      finishSeason(league);
      final team = league.team('t0');
      final kept = team.roster.firstWhere((p) => !p.contract.expiring);
      kept.morale = 10;
      startNextSeason(league);
      expect(team.player(kept.id).morale, closeTo(40, .001));
    });

    test('only your own players tell you how they feel', () {
      final league = newLeague('feelings');
      while (league.currentRoundIndex < 8) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      final wire = jsonDecode(jsonEncode(publicLeague(league, 't0', const {})))
          as Map<String, dynamic>;
      for (final t in (wire['teams'] as List).cast<Map>()) {
        for (final p in (t['roster'] as List).cast<Map>()) {
          expect(p.containsKey('morale'), t['id'] == 't0');
          expect(p.containsKey('games'), t['id'] == 't0');
        }
      }
      // Progress shows for pros, but nothing about a prospect's ability.
      for (final p in (wire['draftClass'] as List).cast<Map>()) {
        expect([p['overall'], p['startOverall']], [0, 0]);
        expect(p['ratingHistory'], isEmpty);
        expect(p.containsKey('morale'), isFalse);
      }
      expect(jsonEncode(wire), isNot(contains('potential')));
    });
  });

  group('saving', () {
    test('careers survive a restore, mid-season and between seasons', () {
      final league = newLeague('lasting');
      final results = <String, String>{};
      late String checkpoint;
      void save() => checkpoint = jsonEncode(league.toState());
      save();
      league.onCheckpoint = save;
      league.onGameFinished = (season, round, f) =>
          results['$season/${f.id}'] = jsonEncode(f.result!.toJson());

      League restore() => League.fromState(
            jsonDecode(checkpoint) as Map<String, dynamic>,
            secret: league.secret,
            resultFor: (season, id) => MatchData.fromJson(
                jsonDecode(results['$season/$id']!) as Map<String, dynamic>),
          )..advanceTo(league.worldMs);

      String all(League l) => jsonEncode(l.toState());
      for (final days in [4, 11, 19, 29, 31, 33, 40]) {
        league.advanceTo(days * 24 * hour);
        expect(all(restore()), all(league), reason: 'day $days');
      }
    });

    test('a world saved before careers loads and starts developing', () {
      final league = newLeague('legacy');
      final state =
          jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>;
      for (final t in state['teams'] as List) {
        for (final p in (t as Map)['roster'] as List) {
          (p as Map)
            ..remove('startOverall')
            ..remove('ratingHistory')
            ..remove('morale')
            ..remove('games');
        }
      }
      final loaded = League.fromState(state,
          secret: league.secret,
          resultFor: (season, id) => throw StateError('none'));
      for (final t in loaded.teams) {
        for (final p in t.roster) {
          expect(p.startOverall, p.overall);
          expect(p.morale, startingMorale);
        }
      }
      startNextSeason(loaded);
    });
  });
}
