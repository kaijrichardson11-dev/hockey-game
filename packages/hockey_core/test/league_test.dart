import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/generator.dart';
import 'package:hockey_core/src/league/schedule.dart';
import 'package:test/test.dart';

String snapshot(League l) => jsonEncode({
      'phase': l.phase.name,
      'season': l.season,
      'teams': [
        for (final t in l.teams)
          [
            t.record.points,
            t.record.goalsFor,
            for (final p in t.roster)
              [
                p.season.goals,
                p.season.assists,
                p.season.shotsAgainst,
                p.condition.toStringAsFixed(4),
                p.returnRound,
              ],
          ]
      ],
      'live': [
        for (final f in l.currentRound?.games ?? const <Fixture>[])
          if (f.data != null)
            [f.data!.elapsed, f.data!.home.goals, f.data!.away.goals]
      ],
    });

/// The first round's deadline is brought forward to five minutes.
const quickStart = LeagueConfig(firstRoundDelayMinutes: 5);

const threeClubs = ['t0', 't1', 't14'];

/// Thirty seconds into the first game, which faces off at five minutes.
const midFirstGame = 5 * minute + 30000;

League newLeague([String secret = 'test-world']) =>
    League.create(secret: secret, config: quickStart)..claim('t0');

/// Plays the part of the server's database.
class Recorder {
  Recorder(this.league) {
    save();
    league.onGameFinished = (season, round, f) => results['$season/${f.id}'] =
        jsonEncode(f.result!.toJson());
    league.onCheckpoint = save;
  }

  final League league;
  final List<String> commands = [];
  final Map<String, String> results = {};
  late String checkpoint;
  int checkpointed = 0;

  void save() {
    checkpoint = jsonEncode(league.toState());
    checkpointed = commands.length;
  }

  void order(Map<String, dynamic>? command) =>
      commands.add(jsonEncode(command!));

  League restore(int worldMs) {
    final copy = League.fromState(
      jsonDecode(checkpoint) as Map<String, dynamic>,
      secret: league.secret,
      resultFor: (season, id) => MatchData.fromJson(
          jsonDecode(results['$season/$id']!) as Map<String, dynamic>),
    );
    for (final raw in commands.skip(checkpointed)) {
      final c = jsonDecode(raw) as Map<String, dynamic>;
      copy.advanceTo(c['t'] as int);
      copy.applyCommand(c);
    }
    copy.advanceTo(worldMs);
    return copy;
  }
}

GamePlan aggressive(League league) {
  final plan = league.team('t0').plan.copy()
    ..tactics.pressure = 5
    ..tactics.offense = OffenseSystem.rush
    ..tactics.shadowLine = 2;
  GamePlan.assign(plan.forwardLines, 0, 0, plan.forwardLines[2][2]);
  return plan;
}

void main() {
  test('round robin plays every pairing home and away once', () {
    final rounds = roundRobin(16, 2);
    expect(rounds, hasLength(30));
    final seen = <(int, int)>{};
    for (final r in rounds) {
      expect({for (final g in r) ...[g.$1, g.$2]}, hasLength(16));
      for (final g in r) {
        expect(seen.add(g), isTrue);
      }
    }
    expect(seen, hasLength(240));
  });

  test('result does not depend on how time is sliced', () {
    final a = newLeague();
    final b = newLeague();
    const end = 40 * hour + 25 * minute;
    a.advanceTo(end);
    for (var t = 0; t < end; t += 7 * minute + 311) {
      b.advanceTo(t);
    }
    b.advanceTo(end);
    expect(snapshot(b), snapshot(a));
  });

  test('checkpoint plus later orders restores the identical world', () {
    final league = League.create(secret: 'restore', config: quickStart);
    final db = Recorder(league);
    db.order(league.claim('t0'));
    league.advanceTo(4 * minute);
    db.order(league.submitPlan('t0', aggressive(league)));
    league.advanceTo(midFirstGame);
    expect(league.liveFixtureFor('t0'), isNotNull);
    // Sent mid-game: it must not touch this game, before or after a restore.
    db.order(league.submitPlan(
        't0', league.team('t0').plan.copy()..tactics.pressure = 1));

    // During the first round, then several rounds later.
    expect(snapshot(db.restore(league.worldMs)), snapshot(league));
    league.advanceTo(60 * hour);
    db.order(league.submitPlan(
        't0', league.team('t0').plan.copy()..tactics.pressure = 2));
    league.advanceTo(league.currentRound!.startMs + 30000);
    expect(league.liveFixtureFor('t0'), isNotNull);

    final restored = db.restore(league.worldMs);
    expect(snapshot(restored), snapshot(league));
    expect(restored.managed, {'t0'});
    // Only orders newer than the last checkpoint are replayed.
    expect(db.checkpointed, greaterThan(0));

    league.advanceTo(100 * hour);
    restored.advanceTo(100 * hour);
    expect(snapshot(restored), snapshot(league));
  });

  test('checkpoints work across the whole season and into the next', () {
    final league = newLeague('long');
    // Recording starts after the claim, so the first checkpoint includes it.
    final db = Recorder(league);
    var guard = 0;
    while (league.season == 1 || league.team('t0').record.gp < 2) {
      league.advanceTo(league.worldMs + 7 * hour);
      if (++guard % 11 == 0 || league.phase == SeasonPhase.offseason) {
        expect(snapshot(db.restore(league.worldMs)), snapshot(league));
      }
      expect(guard, lessThan(200));
    }
    expect(snapshot(db.restore(league.worldMs)), snapshot(league));
  });

  test('a checkpoint is refused while games are in progress', () {
    final league = newLeague()..advanceTo(midFirstGame);
    expect(league.toState, throwsStateError);
  });

  test('a plan counts if sent before faceoff, and waits if sent during', () {
    String play(int? sendAt) {
      final l = newLeague();
      if (sendAt != null) {
        l.advanceTo(sendAt);
        l.submitPlan('t0', aggressive(l));
      }
      l.advanceTo(2 * hour);
      final game =
          l.rounds.first.games.firstWhere((f) => f.involves('t0')).result!;
      return jsonEncode(game.toJson());
    }

    final untouched = play(null);
    expect(play(4 * minute), isNot(untouched));
    expect(play(midFirstGame), untouched);
  });

  test('a match lasts about a minute and counts down 20 seconds', () {
    final league = newLeague();
    league.advanceTo(5 * minute + 1000);
    var game = league.liveFixtureFor('t0')!.data!;
    expect(game.period, 1);
    expect(game.clockLabel, matches(RegExp(r'^P1 0:(1[6-9]|20)$')));
    league.advanceTo(5 * minute + 30000);
    game = league.liveFixtureFor('t0')!.data!;
    expect(game.period, 2);
    // A minute of regulation, plus at most a little overtime.
    league.advanceTo(5 * minute + 59000);
    expect(league.currentRoundIndex, 0);
    league.advanceTo(5 * minute + 90000);
    expect(league.currentRoundIndex, 1);
    for (final f in league.rounds.first.games) {
      final r = f.result!;
      if (r.shootout.isEmpty) {
        expect(r.elapsed, inInclusiveRange(3600, 3900));
        expect(r.clockFor(periodSeconds), '0:20');
      } else {
        // A game that needed a shootout runs on past the overtime.
        expect(r.elapsed, greaterThan(3600));
      }
    }
  });

  test('a full season crowns a champion and rolls over', () {
    final league = newLeague();
    var guard = 0;
    while (league.phase != SeasonPhase.offseason) {
      league.advanceTo(league.worldMs + 18 * hour);
      expect(++guard, lessThan(60));
    }
    for (final t in league.teams) {
      expect(t.record.gp, league.config.regularGames);
    }
    expect(league.champions, hasLength(1));
    expect(league.series, hasLength(7));
    expect(league.series.every((s) => s.decided), isTrue);
    // The season is over once re-signing and then free agency have closed.
    final days = (league.nextSeasonStartMs + league.config.roundInterval) /
        (24 * hour);
    // Twenty-two rounds, 18 hours apart, and then the offseason.
    expect(days, inInclusiveRange(21, 27));

    league.advanceTo(league.nextSeasonStartMs + 1000);
    expect(league.phase, SeasonPhase.freeAgency);
    league.advanceTo(league.nextSeasonStartMs + 1000);
    expect(league.season, 2);
    expect(league.phase, SeasonPhase.regular);
    expect(league.team('t0').record.gp, 0);
    expect(
        league.team('t0').roster.any(
            (p) => p.history.any((h) => h.seasonLabel == 'Season 1')),
        isTrue);
  });

  test('box scores are internally consistent', () {
    final league = newLeague('box')..advanceTo(10 * 18 * hour);
    for (final round in league.rounds.take(9)) {
      for (final f in round.games) {
        final s = f.result!;
        expect(s.finished, isTrue);
        expect(s.home.goals, isNot(s.away.goals));
        for (final side in [s.home, s.away]) {
          // Who played for this side then, not whoever is on the roster now.
          final lines = [
            for (final e in s.players.entries)
              if (e.value.teamId == side.teamId && s.stats[e.key] != null)
                s.stats[e.key]!
          ];
          final scored = lines.fold(0, (n, l) => n + l.goals);
          final won = side.goals > s.other(side).goals;
          // The shootout winner gets a goal that no skater is credited with.
          expect(scored, side.goals - (s.wentToShootout && won ? 1 : 0));
          expect(lines.fold(0, (n, l) => n + l.shots), side.shotsOnGoal);
          expect(lines.fold(0, (n, l) => n + l.assists),
              lessThanOrEqualTo(scored * 2));
        }
      }
    }
  });

  test('invalid and malformed plans are rejected', () {
    final league = newLeague();
    final broken = <void Function(GamePlan)>[
      (p) => p.forwardLines[0][0] = p.forwardLines[0][1],
      (p) => p.forwardLines.removeLast(),
      (p) => p.roles[TeamRole.captain] = p.goalies[0],
      (p) => p.roles[TeamRole.assistant1] = p.roles[TeamRole.captain]!,
      (p) => p.goalies[0] = league.team('t1').plan.goalies[0],
      (p) => p.tactics.pressure = 99,
      (p) => p.tactics.physicality = 0,
      (p) => p.tactics.shadowLine = 4,
      (p) => p.tactics.pullGoalieAt = -1,
      (p) => p.automation.restBelowCondition = 1000,
    ];
    for (final damage in broken) {
      final plan = league.team('t0').plan.copy();
      damage(plan);
      expect(() => league.submitPlan('t0', plan), throwsArgumentError);
    }
  });

  test('any club can be claimed, but only once', () {
    final league = newLeague();
    expect(() => league.claim('t0'), throwsArgumentError);
    expect(() => league.claim('nobody'), throwsArgumentError);
    league.claim('t1');
    league.claim('t14');
    league.claim('t7');
    expect(league.managed, {'t0', 't1', 't7', 't14'});
  });

  test('high line ratings are hard to come by', () {
    // Every possible assignment of roles, as if lines were filled at random.
    for (final (forwards, defense, most, tens) in [
      (3, 0, .20, .03),
      // With so few roles, the best pair is 2 of the 25 ways to fill one.
      (0, 2, .20, .13),
      (3, 2, .20, .02),
    ]) {
      var total = 0, high = 0, top = 0;
      void fill(List<Role> chosen, int f, int d) {
        if (f == 0 && d == 0) {
          final rating = synergyFor(chosen).rating;
          total++;
          if (rating >= 7) high++;
          if (rating == 10) top++;
          return;
        }
        for (final role in f > 0 ? Role.forwards : Role.defense) {
          fill([...chosen, role], f > 0 ? f - 1 : 0, f > 0 ? d : d - 1);
        }
      }

      fill([], forwards, defense);
      final shape = '$forwards forwards, $defense defense';
      expect(high / total, lessThan(most), reason: '7+ with $shape');
      expect(top / total, lessThan(tens), reason: '10 with $shape');
      // Still reachable by someone who works it out.
      expect(top, greaterThan(0), reason: shape);
    }
  });

  test('more role pairings hurt than help', () {
    final hurt = roleCombos.where((c) => !c.helps).length;
    expect(hurt, greaterThan(roleCombos.length / 2));
    // Penalties also bite harder than bonuses reward.
    double biggest(bool helps) => roleCombos
        .where((c) => c.helps == helps)
        .map((c) => c.value.abs())
        .reduce((a, b) => a > b ? a : b);
    expect(biggest(false), greaterThanOrEqualTo(biggest(true)));
  });

  test('every player has a visible overall that matches their ability', () {
    final generated = generateLeague('overall', 16);
    for (final team in generated.teams) {
      for (final p in team.roster) {
        expect(p.overall, generated.vault[p.id]!.overallFor(p.position));
        expect(p.overall, inInclusiveRange(25, 99));
      }
    }
  });

  test('overalls survive a checkpoint', () {
    final league = newLeague('ovr');
    final state =
        jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>;
    // As in a world saved before overalls were stored.
    for (final t in state['teams'] as List) {
      for (final p in (t as Map)['roster'] as List) {
        (p as Map).remove('overall');
      }
    }
    final restored = League.fromState(state,
        secret: league.secret,
        resultFor: (season, id) => throw StateError('no games yet'));
    // What managers are sent is covered by the scouting tests.
    for (final team in restored.teams) {
      for (final p in team.roster) {
        expect(p.overall, league.team(team.id).player(p.id).overall);
        expect(p.overall, greaterThan(0));
      }
    }
  });

  test('each manager has a private inbox', () {
    final league = newLeague()..claim('t1');
    league.advanceTo(3 * hour);
    final mine = league.newsFor('t0');
    expect(mine, isNotEmpty);
    expect(mine.every((n) => n.teamId == null || n.teamId == 't0'), isTrue);
  });

  test('a manager view hides everything secret', () {
    final league = newLeague()..claim('t1');
    league.advanceTo(2 * 18 * hour + 20 * minute);
    final view = publicLeague(league, 't0', {'t0': 'me', 't1': 'rival'});
    final wire = jsonEncode(view);
    for (final secret in [
      league.secret,
      '"ratings"',
      '"assessment"',
      '"potential"',
    ]) {
      expect(wire.contains(secret), isFalse, reason: secret);
    }
    for (final team in view['teams'] as List) {
      final own = (team as Map)['id'] == 't0';
      expect(team.containsKey('plan'), own);
      for (final p in team['roster'] as List) {
        expect((p as Map).containsKey('traits'), own);
        expect(p.containsKey('condition'), own);
      }
    }
    expect(
        (view['news'] as List).every((n) =>
            (n as Map)['team'] == null || n['team'] == 't0'),
        isTrue);

    final client =
        LeagueView.fromJson(jsonDecode(wire) as Map<String, dynamic>);
    expect(client.userTeam.plan.toJson(), league.team('t0').plan.toJson());
    expect(client.standings().map((t) => t.id),
        league.standings().map((t) => t.id));
    expect(validatePlan(client.userTeam, client.userTeam.plan), isNull);
  });

  test('nothing a manager sees hints at the talent order', () {
    final teams = generateLeague('shuffle', 16).teams;
    for (final t in teams) {
      final names = [for (final p in t.roster) p.lastName];
      expect(names, [...names]..sort());
      // Creation order ran from best to worst; neither ids nor the roster may
      // follow it, so positions end up mixed together.
      expect(t.roster.take(14).every((p) => p.position.isForward), isFalse);
    }
    final ids = [for (final t in teams) for (final p in t.roster) p.id];
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('different secrets give different worlds', () {
    String names(String secret) => [
          for (final p in generateLeague(secret, 16).teams.first.roster) p.name
        ].join();
    expect(names('a'), names('a'));
    expect(names('a'), isNot(names('b')));
  });

  test('injured players are left out of the next lineup', () {
    final league = newLeague();
    final team = league.team('t0');
    final star = team.player(team.plan.forwardLines[0][1]);
    star.returnRound = 5;
    league.advanceTo(2 * hour);
    final result =
        league.rounds.first.games.firstWhere((f) => f.involves('t0')).result!;
    expect(result.stats.containsKey(star.id), isFalse);
  });

  const skaters = [...Role.forwards, ...Role.defense];

  test('roles pair up within forwards and within defense, never across', () {
    expect(Role.forwards, hasLength(9));
    expect(Role.defense, hasLength(6));
    final seen = <Set<Role>>[];
    for (final c in roleCombos) {
      expect(c.a, isNot(c.b));
      expect(c.value, isNot(0), reason: c.title);
      expect(c.why, isNotEmpty);
      expect(Role.forwards.contains(c.a), Role.forwards.contains(c.b),
          reason: c.title);
      expect(seen.any((s) => s.containsAll([c.a, c.b])), isFalse,
          reason: 'listed twice: ${c.a.label} and ${c.b.label}');
      seen.add({c.a, c.b});
    }
    expect(roleCombos, hasLength(9 * 8 ~/ 2 + 6 * 5 ~/ 2));
    for (final group in [Role.forwards, Role.defense]) {
      for (final role in group) {
        for (final other in group) {
          if (other == role) continue;
          // The interaction reaches the engine's score, not just the text.
          expect(synergyScore([role, other]), isNot(0));
          expect(synergyFor([role, other]).notes, hasLength(1));
        }
        expect(combosFor(role), hasLength(group.length - 1));
        expect(combosFor(role).any((c) => c.helps), isTrue,
            reason: role.label);
        expect(combosFor(role).any((c) => !c.helps), isTrue,
            reason: role.label);
      }
    }
    for (final f in Role.forwards) {
      for (final d in Role.defense) {
        expect(synergyScore([f, d]), 0);
      }
    }
  });

  test('line ratings run from 1 to 10 for lines and pairs', () {
    for (final (group, size) in [(Role.forwards, 3), (Role.defense, 2)]) {
      final ratings = <int>{};
      void fill(List<Role> chosen, int from) {
        if (chosen.length == size) {
          ratings.add(synergyFor(chosen).rating);
          return;
        }
        for (var i = from; i < group.length; i++) {
          fill([...chosen, group[i]], i);
        }
      }

      fill([], 0);
      expect(ratings, containsAll([1, 10]));
      expect(ratings.every((r) => r >= 1 && r <= 10), isTrue);
    }
  });

  test('every role has a guide', () {
    for (final role in Role.values) {
      expect(roleInfo(role).inGame, isNotEmpty);
    }
    expect(synergyFor([Role.sharpshooter, Role.sharpshooter]).problems.first
        .title, '2 x Sharpshooter');
  });

  test('every club has every kind of forward and defenseman', () {
    for (final team in generateLeague('roles', 16).teams) {
      final roles = {for (final p in team.roster) p.role};
      expect(roles, containsAll(skaters));
    }
  });

  group('starting games', () {
    int liveGames(League l) =>
        (l.currentRound?.games ?? const <Fixture>[])
            .where((f) => f.isLive)
            .length;

    /// What the server does: apply the order, then bring the world up to now.
    void play(League l, String teamId) {
      l.play(teamId, l.roundKey);
      l.advanceTo(l.worldMs);
    }

    test('a game starts the moment its manager asks, long before its deadline',
        () {
      final league = League.create(secret: 'now')..claim('t0');
      league.advanceTo(3000);
      expect(liveGames(league), 0);
      play(league, 't0');
      final game = league.liveFixtureFor('t0')!;
      expect(game.data!.elapsed, 0);
      expect(game.startMs, 3000);
      // About a minute later it is over, and so is the whole round.
      league.advanceTo(3000 + 90000);
      expect(game.applied, isTrue);
      expect(league.currentRoundIndex, 1);
      expect(league.rounds.first.games.every((f) => f.applied), isTrue);
      // The next one waits to be asked for, with a fresh deadline.
      expect(liveGames(league), 0);
      expect(league.currentRound!.startMs, greaterThan(18 * hour));
    });

    test('left alone, a game still starts at its deadline', () {
      final league = League.create(secret: 'idle')..claim('t0');
      league.advanceTo(18 * hour - 1000);
      expect(liveGames(league), 0);
      league.advanceTo(18 * hour + 1000);
      expect(liveGames(league), 1);
    });

    test('only one game is ever live, and each plan locks at its own faceoff',
        () {
      final league = League.create(secret: 'three');
      for (final id in threeClubs) {
        league.claim(id);
      }
      final waiting = league.playingManagers().toList();
      for (final id in waiting.take(waiting.length - 1)) {
        play(league, id);
        expect(liveGames(league), 0, reason: 'others are not ready yet');
      }
      play(league, waiting.last);
      final round = league.rounds.first;
      expect(round.live.length, greaterThanOrEqualTo(2));
      final seen = <String>[];
      while (league.currentRoundIndex == 0) {
        expect(liveGames(league), lessThanOrEqualTo(1));
        for (final f in round.games.where((f) => f.isLive)) {
          if (!seen.contains(f.id)) seen.add(f.id);
        }
        league.advanceTo(league.worldMs + 4000);
      }
      expect(seen, [for (final f in round.live) f.id]);
      for (var i = 1; i < round.live.length; i++) {
        final before = round.live[i - 1];
        expect(round.live[i].startMs,
            greaterThanOrEqualTo(before.startMs! + 60000));
      }
    });

    test('a whole season with three managers never has two live games', () {
      final league = League.create(secret: 'season');
      for (final id in threeClubs) {
        league.claim(id);
      }
      var guard = 0;
      while (!league.phase.betweenSeasons) {
        for (final id in league.playingManagers()) {
          if (!league.ready.contains(id) && !league.currentRound!.opened) {
            play(league, id);
          }
        }
        // A round nobody manages in can be started by anyone.
        if (league.playingManagers().isEmpty && !league.currentRound!.opened) {
          play(league, 't0');
        }
        expect(liveGames(league), lessThanOrEqualTo(1));
        league.advanceTo(league.worldMs + 10000);
        expect(++guard, lessThan(3000));
      }
      // Played back to back, nothing waited for a deadline.
      expect(league.worldMs, lessThan(3 * hour));

      // Between seasons every manager has to be ready, for each step. The
      // draft comes first, and each manager picks in turn.
      expect(league.phase, SeasonPhase.draft);
      for (final id in threeClubs) {
        expect(league.draft!.started, isFalse);
        play(league, id);
      }
      while (league.phase == SeasonPhase.draft) {
        final turn = league.draft!.onClock!;
        expect(threeClubs, contains(turn));
        league.pick(turn, league.available.first.id);
        league.advanceTo(league.worldMs);
      }
      for (final step in [SeasonPhase.freeAgency, SeasonPhase.regular]) {
        expect(league.playingManagers(), threeClubs.toSet());
        final from = league.phase;
        for (final id in threeClubs) {
          expect(league.phase, from, reason: 'others are not ready yet');
          play(league, id);
        }
        expect(league.phase, step);
      }
      expect(league.season, 2);
      expect(league.phase, SeasonPhase.regular);
      // The new season waits to be started as well.
      expect(liveGames(league), 0);
    });

    test('repeated, late and unauthorised requests start nothing', () {
      final league = League.create(secret: 'refuse')
        ..claim('t0')
        ..claim('t1');
      final key = league.roundKey;
      expect(() => league.play('t2', key), throwsArgumentError);
      expect(() => league.play('t0', '1:7'), throwsArgumentError);
      final both = league.playingManagers();
      expect(both, {'t0', 't1'});
      play(league, 't0');
      if (liveGames(league) == 0) {
        expect(() => league.play('t0', key), throwsArgumentError);
        play(league, 't1');
      }
      expect(() => league.play('t1', key), throwsArgumentError);
      league.advanceTo(league.worldMs + 10 * minute);
      // A late double click must not start the following round.
      expect(() => league.play('t0', key), throwsArgumentError);
      expect(league.currentRound!.opened, isFalse);
    });

    test('requests to start survive a restore', () {
      final league = League.create(secret: 'replay');
      final db = Recorder(league);
      void send(Map<String, dynamic> order) {
        db.order(order);
        league.advanceTo(league.worldMs);
      }

      send(league.claim('t0'));
      send(league.claim('t1'));
      var checks = 0;
      for (var step = 0; step < 40; step++) {
        final round = league.currentRound!;
        final next = league.playingManagers().difference(league.ready);
        if (!round.opened && next.isNotEmpty) {
          send(league.play(next.first, league.roundKey));
          expect(snapshot(db.restore(league.worldMs)), snapshot(league));
          expect(db.restore(league.worldMs).ready, league.ready);
          checks++;
        }
        league.advanceTo(league.worldMs + 25000);
      }
      expect(checks, greaterThan(4));
      expect(snapshot(db.restore(league.worldMs)), snapshot(league));
    });
  });
}
