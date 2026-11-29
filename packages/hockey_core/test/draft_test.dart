// Minor leagues, scouting, the draft and call-ups.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart'
    show newLeague, startNextSeason;

/// Plays on until the draft is waiting to start.
void reachDraft(League league) {
  while (league.phase != SeasonPhase.draft) {
    league.advanceTo(league.worldMs + 18 * hour);
  }
}

/// Starts the draft by asking, as every manager.
void startDraft(League league) {
  for (final id in league.managed) {
    league.play(id, league.roundKey);
  }
  league.advanceTo(league.worldMs);
  expect(league.draft!.started, isTrue);
}

/// Lets every pick that is left time out.
void finishDraft(League league) {
  reachDraft(league);
  while (league.phase == SeasonPhase.draft) {
    league.advanceTo(league.nextSeasonStartMs);
  }
  expect(league.phase, SeasonPhase.offseason);
}

/// Hires a scout for t0 and sends them to a league.
Scout hireFor(League league, ScoutTask task, {int stars = 1}) {
  final ops = league.team('t0').operations;
  final free = league
      .scoutsFor('t0')
      .where((s) => ops.scouts.every((mine) => mine.id != s.id))
      .toList();
  // The first good enough, or else the best on offer this year.
  final scout = free.where((s) => s.stars >= stars).firstOrNull ??
      free.reduce((a, b) => b.stars > a.stars ? b : a);
  league
    ..hireScout('t0', scout.id)
    ..assignScout('t0', scout.id, task);
  return scout;
}

LeagueView viewOf(League league, String team) => LeagueView.fromJson(
    jsonDecode(jsonEncode(publicLeague(league, team, const {})))
        as Map<String, dynamic>);

void checkRosters(League league) {
  final seen = <String>{};
  for (final team in league.teams) {
    expect(team.roster, hasLength(rosterSize), reason: team.name);
    expect(validatePlan(team, team.plan), isNull, reason: team.name);
    expect(payroll(team), lessThanOrEqualTo(league.config.salaryCap),
        reason: team.name);
    expect({for (final p in team.roster) p.number}, hasLength(rosterSize),
        reason: team.name);
    for (final p in [...team.roster, ...team.prospects]) {
      expect(seen.add(p.id), isTrue, reason: '${p.name} is in two places');
    }
    for (final p in team.prospects) {
      expect(p.age, lessThan(prospectAgeLimit), reason: p.name);
    }
  }
}

void main() {
  group('minor leagues', () {
    test('every season brings six leagues of young players', () {
      final league = newLeague('class');
      expect(league.prospects, hasLength(96));
      for (var i = 0; i < minorLeagues.length; i++) {
        final here = league.prospects.where((p) => p.league == i).toList();
        expect(here, hasLength(16));
        expect({for (final p in here) p.club},
            minorLeagues[i].clubs.toSet());
      }
      for (final p in league.prospects) {
        expect(p.player.age, inInclusiveRange(17, 19));
        expect(p.player.history, isEmpty);
        expect(p.player.season.gp, 0);
      }
      expect({for (final p in league.prospects) p.player.name}, hasLength(96));
      // A few are good enough to rival the pros, and most of the last round is
      // in the 50s, as in a real draft.
      final overalls = [for (final p in league.prospects) p.player.overall]
        ..sort();
      expect(overalls[48], inInclusiveRange(50, 62));
      expect(overalls.last, inInclusiveRange(70, 95));
    });

    test('their statistics build up through the regular season', () {
      final league = newLeague('juniors');
      reachDraft(league);
      var goals = 0, skaterGames = 0;
      for (final p in league.prospects) {
        final s = p.player.season;
        if (p.player.position == Position.g) {
          expect(s.gp, inInclusiveRange(10, 12));
          expect(s.savePct, inInclusiveRange(.8, .97));
          expect(s.wins + s.losses, s.gp);
        } else {
          expect(s.gp, league.config.regularGames);
          expect(s.goals, lessThanOrEqualTo(s.shots));
          goals += s.goals;
          skaterGames += s.gp;
        }
      }
      expect(goals / skaterGames, inInclusiveRange(.1, .6));
      // Better players tend to score more, but not always.
      final skaters = league.prospects
          .where((p) => p.player.position.isForward)
          .toList()
        ..sort((a, b) => b.player.overall.compareTo(a.player.overall));
      double points(Iterable<Prospect> group) =>
          group.fold(0, (s, p) => s + p.player.season.points) / group.length;
      expect(points(skaters.take(12)),
          greaterThan(points(skaters.reversed.take(12))));
    });

    test('overall and hidden ratings are never sent for a prospect', () {
      final league = newLeague('hush');
      hireFor(league, ScoutTask.prospects);
      league.advanceTo(100 * hour);
      final view = viewOf(league, 't0');
      expect(view.draftClass, hasLength(96));
      for (final p in view.draftClass) {
        expect(p.player.overall, p.player.report?.mid ?? 0);
        expect(p.player.traits, isEmpty);
      }
      final wire = jsonEncode(publicLeague(league, 't0', const {}));
      expect(wire, isNot(contains('"ratings"')));
      expect(wire, isNot(contains('knowledge')));
    });
  });

  group('draft', () {
    test('weaker clubs pick first and the champion last, three times', () {
      final league = newLeague('order');
      reachDraft(league);
      final order = league.draft!.order;
      expect(order, hasLength(48));
      final first = order.take(16).toList();
      expect(first.toSet(), hasLength(16));
      expect(order.sublist(16, 32), first);
      expect(order.sublist(32), first);
      expect(first.last, league.champions.last.teamId);
      final playoff = {
        for (final s in league.series) ...[s.highId, s.lowId]
      };
      expect(first.take(8).where(playoff.contains), isEmpty);
      expect(first.first, league.standings().last.id);
    });

    test('it waits for every manager, or for the deadline', () {
      final league = newLeague('wait')..claim('t1');
      reachDraft(league);
      final due = league.nextSeasonStartMs;
      league.play('t0', league.roundKey);
      league.advanceTo(league.worldMs);
      expect(league.draft!.started, isFalse);
      league.advanceTo(due);
      expect(league.draft!.started, isTrue);
      expect(() => league.play('t1', league.roundKey), throwsArgumentError);
    });

    test('computers pick at once, and a manager is waited for', () {
      final league = newLeague('turns');
      reachDraft(league);
      expect(() => league.pick('t0', league.prospects.first.id),
          throwsArgumentError);
      startDraft(league);
      final draft = league.draft!;
      final turn = draft.order.indexOf('t0');
      expect(draft.picks, hasLength(turn));
      expect(draft.onClock, 't0');
      expect(league.nextSeasonStartMs - league.worldMs,
          league.config.draftPickSeconds * 1000);

      final choice = league.available.last;
      expect(() => league.pick('t1', choice.id), throwsArgumentError);
      expect(
          () => league.pick('t0', draft.picks.isEmpty
              ? 'nobody'
              : draft.picks.first.playerId),
          throwsArgumentError);
      league.pick('t0', choice.id);
      league.advanceTo(league.worldMs);

      final mine = league
          .team('t0')
          .prospects
          .firstWhere((p) => p.id == choice.id);
      expect(mine.id, choice.id);
      expect(mine.overall, greaterThan(0));
      expect(league.team('t0').roster, hasLength(rosterSize));
      expect(draft.picks[turn].playerId, choice.id);
      expect(draft.picks[turn].automatic, isFalse);
      expect(draft.onClock, 't0');
      expect(league.available.any((p) => p.id == choice.id), isFalse);
    });

    test('a manager out of time gets their scouts\' favourite', () {
      final league = newLeague('late');
      hireFor(league, ScoutTask.prospects, stars: 3);
      reachDraft(league);
      startDraft(league);
      final reports = league.reportsFor('t0');
      final left = {for (final p in league.available) p.id};
      league.advanceTo(league.nextSeasonStartMs - 1);
      expect(league.draft!.onClock, 't0');
      league.advanceTo(league.nextSeasonStartMs);
      final pick = league.draft!.picks.lastWhere((p) => p.teamId == 't0');
      expect(pick.automatic, isTrue);
      expect(left, contains(pick.playerId));
      expect(
          league.newsFor('t0').any((n) => n.text.startsWith('Time ran out')),
          isTrue);
      // A scouted player, as the reports rate them well above a stat line.
      final best = reports.entries
          .where((e) => left.contains(e.key))
          .map((e) => e.value.futureHigh)
          .reduce((a, b) => a > b ? a : b);
      if (best > 66) expect(reports.keys, contains(pick.playerId));
    });

    test('everyone gets three, and then the offseason begins', () {
      final league = newLeague('three');
      finishDraft(league);
      for (final t in league.teams) {
        // Picks can change hands before the draft, so a club may hold more or
        // fewer than three. The picks made in total are checked below.
        final drafted = {
          for (final d in league.draft!.picks)
            if (d.teamId == t.id) d.playerId
        };
        for (final p in t.prospects.where((p) => drafted.contains(p.id))) {
          expect(p.history.single.seasonLabel, 'Season 1');
          expect(p.season.gp, 0);
        }
      }
      expect(league.prospects, isEmpty);
      expect(league.draft!.picks, hasLength(48));
      expect(viewOf(league, 't0').draft!.picks, hasLength(48));
      expect(league.nextSeasonStartMs - league.worldMs,
          league.config.roundInterval);
      checkRosters(league);
    });

    test('computer clubs pick well, but not perfectly', () {
      final league = newLeague('judge');
      reachDraft(league);
      final overall = {
        for (final p in league.prospects) p.id: p.player.overall
      };
      finishDraft(league);
      double average(Iterable<DraftPick> picks) =>
          picks.fold(0, (s, p) => s + overall[p.playerId]!) / picks.length;
      final picks = league.draft!.picks;
      expect(average(picks.take(10)), greaterThan(average(picks.skip(38)) + 3));
    });

    test('other clubs see who was taken, not how good they are', () {
      final league = newLeague('private')..claim('t1');
      finishDraft(league);
      final view = viewOf(league, 't0');
      // Three drafted and three gained at the start of the season.
      expect(view.userTeam.prospects, hasLength(6));
      expect(view.userTeam.prospects.first.overall, greaterThan(0));
      expect(view.team('t1').prospects, isEmpty);
      final wire = jsonEncode(publicLeague(league, 't0', const {}));
      for (final p in league.team('t1').prospects) {
        // The name is in the draft results, and nothing else about them is.
        expect(wire, isNot(contains('"id":"${p.id}"')));
      }
    });
  });

  group('call-ups', () {
    test('a prospect replaces a cheap player on an entry contract', () {
      // A team whose roster has a cheap forward on an entry contract to move.
      final league = newLeague('promote2');
      finishDraft(league);
      startNextSeason(league);
      final team = league.team('t0');
      final player = team.prospects.firstWhere((p) =>
          validateCallUp(
              team, p, league.config.salaryCap, league.phase) ==
          null);
      final out = makesWay(team, player)!;
      league.callUp('t0', player.id);
      expect(team.maybePlayer(player.id), isNotNull);
      expect(team.maybePlayer(out.id), isNull);
      expect((player.contract.salary, player.contract.years),
          (minSalary, entryContractYears));
      expect(player.asking, isNotNull);
      expect(team.prospects.any((p) => p.id == player.id), isFalse);
      checkRosters(league);
      expect(() => league.callUp('t0', player.id), throwsArgumentError);
    });

    test('a call-up needs somebody to make way, and no game in progress', () {
      final league = newLeague('blocked');
      finishDraft(league);
      startNextSeason(league);
      final team = league.team('t0');
      final player = team.prospects.first;
      league.play('t0', league.roundKey);
      league.advanceTo(league.worldMs + 1000);
      expect(() => league.callUp('t0', player.id), throwsArgumentError);
      expect(() => league.callUp('t1', player.id), throwsArgumentError);
    });

    test('prospects can be released, and leave at the age limit', () {
      final league = newLeague('aging');
      league.submitPlan(
          't0', league.team('t0').plan.copy()..automation.autoResign = true);
      finishDraft(league);
      final team = league.team('t0');
      final gone = team.prospects.first.id;
      league.releaseProspect('t0', gone);
      expect(team.prospects.any((p) => p.id == gone), isFalse);
      expect(() => league.releaseProspect('t0', gone), throwsArgumentError);
      final kept = [for (final p in team.prospects) (p.id, p.age)];
      for (var year = 0; year < 7; year++) {
        finishDraft(league);
        startNextSeason(league);
        checkRosters(league);
      }
      for (final (id, _) in kept) {
        expect(team.prospects.any((p) => p.id == id), isFalse);
      }
      expect(
          league.newsFor('t0').any((n) => n.text.contains('prospect list')),
          isTrue);
      // Computer clubs bring up those who are ready.
      final drafted = league.teams.skip(1).expand((t) => t.roster).where(
          (p) => p.history.any((h) => h.teamName.isNotEmpty) &&
              minorLeagues.any((m) => m.clubs.contains(
                  p.history.isEmpty ? '' : p.history.first.teamName)));
      expect(drafted, isNotEmpty);
    });

  });

  group('saving', () {
    test('scouting and a draft in progress survive a restore', () {
      final league = League.create(secret: 'resume');
      final commands = <String>[
        jsonEncode(league.claim('t0')),
        jsonEncode(league.claim('t1')),
      ];
      final results = <String, String>{};
      late String checkpoint;
      var from = 0;
      void save() {
        checkpoint = jsonEncode(league.toState());
        from = commands.length;
      }

      save();
      league.onCheckpoint = save;
      league.onGameFinished = (season, round, f) =>
          results['$season/${f.id}'] = jsonEncode(f.result!.toJson());
      void record(Map<String, dynamic> c) {
        commands.add(jsonEncode(c));
        league.advanceTo(league.worldMs);
      }

      League restore() {
        final copy = League.fromState(
          jsonDecode(checkpoint) as Map<String, dynamic>,
          secret: league.secret,
          resultFor: (season, id) => MatchData.fromJson(
              jsonDecode(results['$season/$id']!) as Map<String, dynamic>),
        );
        for (final raw in commands.skip(from)) {
          final c = jsonDecode(raw) as Map<String, dynamic>;
          copy.advanceTo(c['t'] as int);
          copy.applyCommand(c);
        }
        copy.advanceTo(league.worldMs);
        return copy;
      }

      String seen(League l) => jsonEncode([
            publicLeague(l, 't0', const {}),
            publicLeague(l, 't1', const {}),
          ]);

      final scout = league.scoutsFor('t0').first;
      record(league.hireScout('t0', scout.id));
      record(league.assignScout("t0", scout.id, ScoutTask.league));
      league.advanceTo(5 * 18 * hour);
      expect(seen(restore()), seen(league));

      reachDraft(league);
      record(league.play('t0', league.roundKey));
      record(league.play('t1', league.roundKey));
      var picked = 0;
      while (league.phase == SeasonPhase.draft) {
        final turn = league.draft!.onClock!;
        // One manager picks; the other is always out of time.
        if (turn == 't0') {
          record(league.pick(turn, league.available.first.id));
          picked++;
        } else {
          league.advanceTo(league.nextSeasonStartMs);
        }
        expect(seen(restore()), seen(league));
      }
      expect(picked, 3);
      record(league.releaseProspect(
          't0', league.team('t0').prospects.first.id));
      expect(seen(restore()), seen(league));

      startNextSeason(league);
      final mine = league.team('t0');
      final ready = mine.prospects.where((p) =>
          validateCallUp(mine, p, league.config.salaryCap, league.phase) ==
          null);
      if (ready.isNotEmpty) record(league.callUp('t0', ready.first.id));
      expect(seen(restore()), seen(league));
    });

    test('a world from before the minor leagues gets this season\'s class', () {
      final league = newLeague('older');
      while (league.currentRoundIndex < 6) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      final results = {
        for (final r in league.rounds)
          for (final f in r.games)
            if (f.result != null) f.id: f.result!
      };
      final state =
          jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>
            ..remove('draftClass')
            ..remove('knowledge')
            ..remove('draft');
      League load() => League.fromState(
          jsonDecode(jsonEncode(state)) as Map<String, dynamic>,
          secret: league.secret,
          resultFor: (season, id) => results[id]!);
      final loaded = load();
      expect(loaded.prospects, hasLength(96));
      expect(
          loaded.prospects
              .firstWhere((p) => p.player.position != Position.g)
              .player
              .season
              .gp,
          6);
      expect(jsonEncode(load().toState()), jsonEncode(loaded.toState()));
      finishDraft(loaded);
    });

    test('a world already between seasons holds no draft until the next', () {
      final league = newLeague('between');
      finishDraft(league);
      final results = {
        for (final r in league.rounds)
          for (final f in r.games) f.id: f.result!
      };
      final state =
          jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>
            ..remove('draftClass')
            ..remove('knowledge')
            ..remove('draft');
      final loaded = League.fromState(state,
          secret: league.secret, resultFor: (season, id) => results[id]!);
      expect(loaded.prospects, isEmpty);
      startNextSeason(loaded);
      expect(loaded.prospects, hasLength(96));
    });
  });
}
