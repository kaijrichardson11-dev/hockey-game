// Scouts, their three jobs and the estimates they give.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;
import 'draft_test.dart' show hireFor, viewOf;
import 'reports_test.dart' show playRounds;

/// What the server really knows.
int trueOverall(League league, String id) => [
      for (final t in league.teams) ...[...t.roster, ...t.prospects],
      ...league.freeAgents,
      for (final p in league.prospects) p.player,
    ].firstWhere((p) => p.id == id).overall;

void main() {
  test('a club starts with rough ranges for its own players only', () {
    final league = newLeague('fresh');
    for (final p in league.team('t0').roster) {
      final report = league.reportOn('t0', p)!;
      expect(p.overall, inInclusiveRange(report.low, report.high),
          reason: p.name);
      expect(report.high - report.low, inInclusiveRange(9, 17));
      expect(report.knowsFuture, isFalse);
      expect(report.trend, Trend.unknown);
      expect(p.rank, report.mid);
    }
    for (final p in league.team('t1').roster) {
      expect(league.reportOn('t0', p), isNull);
      // A computer club goes by its own scouts, not by the truth.
      expect(p.rank, p.report!.mid);
    }
    for (final p in league.freeAgents) {
      expect(league.reportOn('t0', p), isNull);
    }
  });

  test('no exact overall reaches a manager', () {
    final league = newLeague('sealed');
    hireFor(league, ScoutTask.league, stars: 3);
    playRounds(league, 6);
    final view = viewOf(league, 't0');
    var unknown = 0, estimated = 0;
    for (final t in view.teams) {
      for (final p in [...t.roster, ...t.prospects]) {
        final report = p.report;
        if (report == null) {
          expect(p.overall, 0, reason: p.name);
          unknown++;
        } else {
          expect(p.overall, report.mid, reason: p.name);
          expect(trueOverall(league, p.id),
              inInclusiveRange(report.low, report.high));
          estimated++;
        }
        expect(p.change, 0);
        expect(p.ratingHistory, isEmpty);
      }
    }
    expect(unknown, greaterThan(250));
    expect(estimated, greaterThan(24));
    final wire = jsonEncode(publicLeague(league, 't0', const {}));
    for (final secret in ['"ratings"', '"scouting"', '"potential"']) {
      expect(wire, isNot(contains(secret)));
    }
    // Someone else sees none of it.
    final other = viewOf(league, 't1');
    expect(other.team('t2').roster.every((p) => p.report == null), isTrue);
  });

  test('ranges hold the truth and narrow, further with better scouts', () {
    double width(int stars) {
      final league = newLeague('narrow-$stars');
      hireFor(league, ScoutTask.ownTeam, stars: stars);
      hireFor(league, ScoutTask.ownTeam, stars: stars);
      playRounds(league, 14);
      var total = 0, count = 0;
      for (final p in league.team('t0').roster) {
        final r = league.reportOn('t0', p)!;
        expect(p.overall, inInclusiveRange(r.low, r.high), reason: p.name);
        if (r.visits > 0) {
          expect(r.knowsFuture, isTrue);
          expect(r.futureHigh, greaterThanOrEqualTo(r.futureLow));
          expect(r.futureHigh, greaterThanOrEqualTo(r.high));
        }
        total += r.high - r.low;
        count++;
      }
      return total / count;
    }

    final cheap = width(1), dear = width(4);
    expect(dear, lessThan(cheap));
    expect(dear, lessThan(11));
  });

  test('looking again shows skills and which way a player is heading', () {
    final league = newLeague('again');
    hireFor(league, ScoutTask.ownTeam, stars: 5);
    hireFor(league, ScoutTask.ownTeam, stars: 4);
    playRounds(league, 14);
    final reports = [
      for (final p in league.team('t0').roster) league.reportOn('t0', p)!
    ];
    final twice = reports.where((r) => r.visits >= 2).toList();
    expect(twice, isNotEmpty);
    for (final r in twice) {
      expect(r.strengths, hasLength(2));
      expect(r.weakness, isNotNull);
      expect(r.trend, isNot(Trend.unknown));
    }
  });

  test('each job watches its own people, a few a game', () {
    for (final task in ScoutTask.values) {
      final league = newLeague('job-${task.name}');
      final scout = hireFor(league, task, stars: 3);
      playRounds(league, 5);
      final seen = league.knowledge['t0']!;
      expect(seen.values.fold(0, (n, k) => n + k.visits),
          5 * scoutPace(scout.stars));
      // Everyone is seen once before anyone twice.
      expect(seen.values.every((k) => k.visits == 1), isTrue);
      final club = league.team('t0');
      final own = {for (final p in [...club.roster, ...club.prospects]) p.id};
      final juniors = {for (final p in league.prospects) p.id};
      for (final id in seen.keys) {
        switch (task) {
          case ScoutTask.prospects:
            expect(juniors, contains(id));
          case ScoutTask.ownTeam:
            expect(own, contains(id));
          case ScoutTask.league:
            expect(own.contains(id) || juniors.contains(id), isFalse);
        }
      }
    }
  });

  test('prospect scouts are not tied to one league', () {
    final league = newLeague('roam');
    hireFor(league, ScoutTask.prospects, stars: 5);
    playRounds(league, 10);
    final seen = league.reportsFor('t0');
    final leagues = {
      for (final p in league.prospects)
        if (seen.containsKey(p.id)) p.league
    };
    expect(leagues.length, greaterThan(3));
  });

  test('strong play raises what scouts think, and poor play lowers it', () {
    final league = newLeague('form');
    final player =
        league.team('t0').roster.firstWhere((p) => p.position.isForward);
    int middle(int goals) {
      player.season = StatLine()
        ..gp = 10
        ..goals = goals;
      return league.reportOn('t0', player)!.mid;
    }

    expect(middle(14), greaterThan(middle(0)));
    for (final goals in [0, 14]) {
      middle(goals);
      final r = league.reportOn('t0', player)!;
      expect(player.overall, inInclusiveRange(r.low, r.high));
    }
  });

  test('a club may employ five scouts', () {
    final league = newLeague('five');
    final ops = league.team('t0').operations..allowance = 100000;
    for (var i = 0; i < maxScouts; i++) {
      hireFor(league, ScoutTask.prospects);
    }
    expect(ops.scouts, hasLength(5));
    expect(() => hireFor(league, ScoutTask.prospects), throwsArgumentError);
    expect(() => league.assignScout('t0', 'nobody', ScoutTask.league),
        throwsArgumentError);
    final spent = ops.spent;
    league.releaseScout('t0', ops.scouts.first.id);
    expect((ops.scouts.length, ops.spent), (4, spent));
  });

  test('what was learned survives saving, and old visit counts carry over', () {
    final league = newLeague('keep');
    hireFor(league, ScoutTask.ownTeam, stars: 3);
    playRounds(league, 3);
    final state =
        jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>;
    League load(Map<String, dynamic> s) => League.fromState(
        jsonDecode(jsonEncode(s)) as Map<String, dynamic>,
        secret: league.secret,
        resultFor: (season, id) => league.rounds
            .expand((r) => r.games)
            .firstWhere((f) => f.id == id)
            .result!);
    final loaded = load(state);
    for (final p in league.team('t0').roster) {
      expect(loaded.reportOn('t0', loaded.team('t0').player(p.id))!.toJson(),
          league.reportOn('t0', p)!.toJson());
    }
    final id = league.prospects.first.id;
    final old = {...state}
      ..remove('scouting')
      ..['visits'] = {
        't0': {id: 3}
      };
    expect(load(old).knowledge['t0']![id]!.visits, 3);
  });
}
