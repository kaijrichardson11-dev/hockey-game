// Trades, staff, facilities and the yearly budget.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/league/trades.dart'
    show lineupStrength, salaryGuess;
import 'package:test/test.dart';

import 'contracts_test.dart'
    show newLeague, finishSeason, openFreeAgency, startNextSeason;

/// Every player one club could send for one of another's, best first.
Iterable<(String, String)> oneForOne(League league, String a, String b) sync* {
  for (final x in league.team(a).roster) {
    for (final y in league.team(b).roster) {
      if (validateTrade(league.team(a), league.team(b), [x.id], [y.id],
              league.config.salaryCap, league.phase, league.pickBook) ==
          null) {
        yield (x.id, y.id);
      }
    }
  }
}

/// A trade the computer club [other] turns down or accepts, as asked.
(String, String) findTrade(League league, String other, TradeOutcome wanted) {
  for (final (give, get) in oneForOne(league, 't0', other)) {
    // Ask a copy, so that looking does not change this world.
    final copy = copyOf(league);
    if (copy.proposeTrade('t0', other, [give], [get]).$2.outcome == wanted) {
      return (give, get);
    }
  }
  throw StateError('No such trade.');
}

League copyOf(League league) => League.fromState(
    jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>,
    secret: league.secret,
    resultFor: (season, id) => league.fixture(id)!.result!);

void checkLegal(League league) {
  final seen = <String>{};
  for (final team in league.teams) {
    expect(team.roster, hasLength(rosterSize), reason: team.name);
    for (final entry in rosterLimits.entries) {
      expect(team.roster.where((p) => sameGroup(p.position, entry.key)).length,
          inInclusiveRange(entry.value.$1, entry.value.$2),
          reason: team.name);
    }
    expect({for (final p in team.roster) p.number}, hasLength(rosterSize),
        reason: team.name);
    expect(validatePlan(team, team.plan), isNull, reason: team.name);
    // Between seasons a club may run up to the ceiling until it cuts back in
    // the final cuts, as trades allow.
    final phase = league.phase;
    final limit = phase.betweenSeasons && phase != SeasonPhase.finalCuts
        ? capCeiling(league.config.salaryCap)
        : league.config.salaryCap;
    expect(payroll(team), lessThanOrEqualTo(limit), reason: team.name);
    expect(team.operations.left, greaterThanOrEqualTo(0), reason: team.name);
    for (final p in team.roster) {
      expect(seen.add(p.id), isTrue, reason: '${p.name} is in two places');
    }
  }
}

void main() {
  group('trades', () {
    test('a computer club accepts a deal that favours it', () {
      final league = newLeague('deal');
      final (give, get) = findTrade(league, 't1', TradeOutcome.done);
      final mine = league.team('t0').player(give);
      final theirs = league.team('t1').player(get);
      final slot = league.team('t0').plan.forwardLines.expand((l) => l);
      final wasDressed = slot.contains(give);

      final (command, reply) =
          league.proposeTrade('t0', 't1', [give], [get]);

      expect(reply.outcome, TradeOutcome.done, reason: reply.message);
      expect(command, isNotNull);
      expect(league.team('t0').maybePlayer(theirs.id), isNotNull);
      expect(league.team('t1').maybePlayer(mine.id), isNotNull);
      expect(league.team('t0').maybePlayer(mine.id), isNull);
      if (wasDressed && theirs.position.isForward && mine.position.isForward) {
        expect(
            league.team('t0').plan.forwardLines.expand((l) => l),
            contains(theirs.id),
            reason: 'the newcomer takes the place left');
      }
      expect(league.newsFor('t0').any((n) => n.text.startsWith('Trade: ')),
          isTrue);
      checkLegal(league);
    });

    test('a computer club refuses a bad deal, and nothing changes', () {
      final league = newLeague('refuse');
      // The legal swap that would gain us the most.
      int gain((String, String) t) =>
          league.team('t1').player(t.$2).overall -
          league.team('t0').player(t.$1).overall;
      final greedy = (oneForOne(league, 't0', 't1').toList()
            ..sort((a, b) => gain(b).compareTo(gain(a))))
          .first;
      final worst = league.team('t0').player(greedy.$1);
      final star = league.team('t1').player(greedy.$2);
      final before = jsonEncode(league.toState());
      final (command, reply) =
          league.proposeTrade('t0', 't1', [worst.id], [star.id]);
      expect(reply.outcome, TradeOutcome.refused);
      expect(command, isNull);
      expect(jsonEncode(league.toState()), before);
    });

    test('trading back and forth cannot milk a computer club', () {
      final league = newLeague('ratchet');
      final club = league.team('t1');
      // Judged the way the club judges itself: by its scouts.
      double judged(Player p) => league.reportOn('t1', p)?.mid.toDouble() ??
          salaryGuess(p);
      final start = lineupStrength(club.roster, judged);
      // Its own scout and its league scout see a player differently, so its view
      // of a player can change once he arrives. Each trade is judged by what it
      // knew when it said yes.
      var trades = 0;
      for (var i = 0; i < 6; i++) {
        late final (String, String) trade;
        try {
          trade = findTrade(league, 't1', TradeOutcome.done);
        } on StateError {
          break;
        }
        final known = {
          for (final p in [...club.roster, ...league.team('t0').roster])
            p.id: judged(p)
        };
        double then(Player p) => known[p.id]!;
        final before = lineupStrength(club.roster, then);
        league.proposeTrade('t0', 't1', [trade.$1], [trade.$2]);
        expect(lineupStrength(club.roster, then), greaterThanOrEqualTo(before));
        trades++;
      }
      // Swapping back and forth gets nothing out of it: after an even number of
      // trades it is no weaker than it started.
      if (trades.isEven) {
        expect(lineupStrength(club.roster, judged), greaterThanOrEqualTo(start));
      }
      checkLegal(league);
    });

    test('impossible trades are refused outright', () {
      final league = newLeague('rules');
      final a = league.team('t0').roster;
      final b = league.team('t1').roster;
      Player of(List<Player> r, Position p, [int n = 0]) =>
          r.where((x) => x.position == p).elementAt(n);
      for (final (other, give, get) in [
        ('t0', [a[0].id], [a[1].id]),
        ('nowhere', [a[0].id], [b[0].id]),
        ('t1', <String>[], <String>[]),
        ('t1', [for (final p in a.take(6)) p.id],
            [for (final p in b.take(6)) p.id]),
        ('t1', [b[0].id], [b[1].id]),
        ('t1', [a[0].id, a[0].id], [b[0].id, b[1].id]),
        // Two goalies for two forwards leaves only one goalie.
        (
          't1',
          [of(a, Position.g).id, of(a, Position.g, 1).id],
          [of(b, Position.c).id, of(b, Position.c, 1).id]
        ),
      ]) {
        expect(() => league.proposeTrade('t0', other, give, get),
            throwsArgumentError,
            reason: '$other $give $get');
      }
      expect(() => league.proposeTrade('t2', 't1', [a[0].id], [b[0].id]),
          throwsArgumentError);
    });

    test('nobody can trade while either club is playing', () {
      final league = newLeague('busy');
      league.play('t0', league.roundKey);
      league.advanceTo(league.worldMs + 1000);
      final opponent = league.liveFixtureFor('t0')!;
      final other =
          opponent.homeId == 't0' ? opponent.awayId : opponent.homeId;
      final third = league.teams
          .firstWhere((t) => t.id != 't0' && t.id != other)
          .id;
      expect(
          () => league.proposeTrade('t0', third,
              [league.team('t0').roster[0].id], [league.team(third).roster[0].id]),
          throwsA(isA<ArgumentError>().having(
              (e) => '${e.message}', 'message', contains('playing'))));
    });

    test('a manager has to accept, and only the two clubs see the offer', () {
      final league = newLeague('offer')
        ..claim('t1')
        ..claim('t2');
      final (give, get) = oneForOne(league, 't0', 't1').first;
      final reply = league.proposeTrade('t0', 't1', [give], [get]).$2;
      expect(reply.outcome, TradeOutcome.waiting);
      expect(league.team('t0').maybePlayer(give), isNotNull);
      final offer = league.tradeOffers.single;

      List<Object?> seenBy(String team) => (jsonDecode(jsonEncode(
          publicLeague(league, team, const {}))) as Map)['offers'] as List;
      expect(seenBy('t0'), hasLength(1));
      expect(seenBy('t1'), hasLength(1));
      expect(seenBy('t2'), isEmpty);

      expect(() => league.answerTrade('t0', offer.id, true),
          throwsArgumentError);
      expect(() => league.answerTrade('t2', offer.id, true),
          throwsArgumentError);
      expect(() => league.cancelTrade('t1', offer.id), throwsArgumentError);

      league.answerTrade('t1', offer.id, true);
      expect(league.team('t1').maybePlayer(give), isNotNull);
      expect(league.team('t0').maybePlayer(get), isNotNull);
      expect(league.tradeOffers, isEmpty);
      checkLegal(league);
    });

    test('offers can be declined or withdrawn, and go stale', () {
      final league = newLeague('stale')..claim('t1');
      final trades = oneForOne(league, 't0', 't1').toList();
      final (give, get) = trades.first;
      league.proposeTrade('t0', 't1', [give], [get]);
      league.answerTrade('t1', league.tradeOffers.single.id, false);
      expect(league.tradeOffers, isEmpty);
      expect(league.team('t0').maybePlayer(give), isNotNull);

      league.proposeTrade('t0', 't1', [give], [get]);
      league.cancelTrade('t0', league.tradeOffers.single.id);
      expect(league.tradeOffers, isEmpty);

      // Two offers for the same player: accepting one ends the other.
      final (give2, get2) =
          trades.firstWhere((t) => t.$1 != give && t.$2 != get);
      league
        ..proposeTrade('t0', 't1', [give], [get])
        ..proposeTrade('t0', 't1', [give2], [get2])
        ..proposeTrade('t0', 't1', [give], [get2]);
      league.answerTrade('t1', league.tradeOffers.first.id, true);
      expect(league.tradeOffers.map((o) => o.give.single), [give2]);

      for (var i = 1; i < maxOpenOffers; i++) {
        final next = oneForOne(league, 't0', 't1').first;
        league.proposeTrade('t0', 't1', [next.$1], [next.$2]);
      }
      final one = oneForOne(league, 't0', 't1').first;
      expect(() => league.proposeTrade('t0', 't1', [one.$1], [one.$2]),
          throwsArgumentError);
      openFreeAgency(league);
      expect(league.tradeOffers, isEmpty);
    });

    test('a trade withdraws bids that no longer fit', () {
      final league = newLeague('bids')..claim('t1');
      openFreeAgency(league);
      final team = league.team('t0');
      final cap = league.config.salaryCap;
      // Spend every bit of room on bids.
      for (final p in league.freeAgents) {
        final mine = league.bids['t0'] ?? const {};
        final most = maxBid(team, league.freeAgents, mine, p, cap);
        if (most != null) {
          league.placeBid('t0', p.id, ContractTerms(most, 2));
        }
      }
      final before = league.bids['t0']!.length;
      expect(before, greaterThan(0));
      // Take on more salary than is given away.
      final (give, get) = oneForOne(league, 't0', 't1').firstWhere((t) =>
          league.team('t1').player(t.$2).contract.salary >
          team.player(t.$1).contract.salary);
      league.proposeTrade('t0', 't1', [give], [get]);
      league.answerTrade('t1', league.tradeOffers.single.id, true);

      expect(
          payrollWithBids(
              team, bidList(league.freeAgents, league.bids['t0']!)),
          lessThanOrEqualTo(capCeiling(cap)));
      expect(
          league.newsFor('t0').any((n) => n.text.contains('was withdrawn')),
          isTrue);
      startNextSeason(league);
      checkLegal(league);
    });

    test('a season with trades up to the deadline stays legal and keeps box '
        'scores', () {
      final league = newLeague('busyseason');
      var made = 0;
      for (var step = 0; step < 8; step++) {
        league.advanceTo(league.worldMs + 4 * 18 * hour);
        if (league.currentRound?.opened ?? false) continue;
        if (tradingClosed(league.phase, league.currentRoundIndex,
            league.config.regularGames)) {
          continue;
        }
        final other = 't${1 + step % 15}';
        try {
          final (give, get) = findTrade(league, other, TradeOutcome.done);
          league.proposeTrade('t0', other, [give], [get]);
          made++;
        } on StateError {
          // Nothing suits that club.
        }
        checkLegal(league);
      }
      expect(made, greaterThan(0));
      startNextSeason(league);
      checkLegal(league);
    });

    test('a box score remembers who played for whom', () {
      final league = newLeague('box')..advanceTo(40 * hour);
      final game = league.rounds.first.games
          .firstWhere((f) => f.involves('t0'))
          .result!;
      expect(game.players.keys.toSet(), game.stats.keys.toSet());
      final copy = MatchData.fromJson(
          jsonDecode(jsonEncode(game.toJson())) as Map<String, dynamic>);
      for (final e in game.players.entries) {
        expect(copy.players[e.key]!.teamId, e.value.teamId);
        expect(copy.players[e.key]!.name, e.value.name);
      }
    });
  });

  group('staff and facilities', () {
    test('computer clubs start with staff, a new manager chooses their own',
        () {
      final league = League.create(secret: 'staffed');
      expect(league.teams.every((t) => t.operations.staff.isNotEmpty), isTrue);
      league.claim('t0');
      final ops = league.team('t0').operations;
      expect(ops.staff, isEmpty);
      expect((ops.allowance, ops.left), (baseAllowance, baseAllowance));
      expect(league.candidatesFor('t0'), hasLength(9));
    });

    test('hiring and upgrading come out of the budget', () {
      final league = newLeague('spend');
      final ops = league.team('t0').operations;
      final candidates = league.candidatesFor('t0');
      final coach = candidates.firstWhere((m) => m.role == StaffRole.coach);
      league.hire('t0', coach.id);
      expect(ops.staff[StaffRole.coach]!.id, coach.id);
      expect(ops.left, baseAllowance - coach.wage);
      expect(() => league.hire('t0', coach.id), throwsArgumentError);

      league.dismiss('t0', StaffRole.coach);
      expect(ops.staff, isEmpty);
      expect(ops.left, baseAllowance - coach.wage, reason: 'no refund');
      expect(() => league.dismiss('t0', StaffRole.coach), throwsArgumentError);

      final before = ops.left;
      league.upgrade('t0', Facility.training);
      expect(ops.level(Facility.training), 2);
      expect(ops.left, before - upgradeCost(1));
      expect(ops.recoveryBonus, greaterThan(0));

      while (ops.left >= upgradeCost(ops.level(Facility.arena))) {
        league.upgrade('t0', Facility.arena);
      }
      expect(() => league.upgrade('t0', Facility.arena), throwsArgumentError);
      expect(ops.left, greaterThanOrEqualTo(0));
      expect(() => league.hire('t0', 'nobody'), throwsArgumentError);
      final rival = league.candidatesFor('t1').first;
      expect(() => league.hire('t0', rival.id), throwsArgumentError);
    });

    test('winning, playoffs and the arena make the next budget bigger', () {
      int budget(int rank, [int series = 0, bool champion = false, int arena = 1]) =>
          nextAllowance(
              rank: rank,
              teamCount: 16,
              seriesWon: series,
              champion: champion,
              arenaLevel: arena);
      expect(budget(16), baseAllowance);
      expect(budget(1), baseAllowance + finishBonus);
      expect(budget(1, 3, true),
          baseAllowance + finishBonus + 3 * seriesBonus + titleBonus);
      expect(budget(16, 0, false, 5), baseAllowance + 4 * arenaBonusPerLevel);

      final league = newLeague('budget');
      finishSeason(league);
      final expected = {
        for (final t in league.teams) t.id: league.allowanceFor(t)
      };
      final champion = league.champions.single.teamId;
      expect(
          expected[champion],
          greaterThanOrEqualTo(baseAllowance + 3 * seriesBonus + titleBonus));
      final view = LeagueView.fromJson(
          jsonDecode(jsonEncode(publicLeague(league, 't0', const {})))
              as Map<String, dynamic>);
      expect(view.projectedAllowance, expected['t0']);
      league.advanceTo(league.nextSeasonStartMs);
      for (final t in league.teams) {
        expect(t.operations.allowance, expected[t.id], reason: t.name);
      }
    });

    test('unspent money lapses, and every contract is up for renewal', () {
      final league = newLeague('lapse');
      final ops = league.team('t0').operations;
      for (final role in StaffRole.values) {
        final best = league
            .candidatesFor('t0')
            .where((m) => m.role == role && m.wage <= ops.left)
            .lastOrNull;
        if (best != null) league.hire('t0', best.id);
      }
      final kept = ops.staff.length;
      openFreeAgency(league);
      expect(ops.wagesSpent, 0);
      expect(ops.upgradeSpent, 0);
      expect(ops.left, ops.allowance);
      // Whoever has not left of their own accord waits to be re-signed.
      expect(ops.staff.length, lessThanOrEqualTo(kept));
      expect(ops.expiring,
          {for (final m in ops.staff.values) m.id, ...ops.scouts.map((s) => s.id)});
      expect(
          league.newsFor('t0').any((n) => n.text.contains('yearly budget')),
          isTrue);
    });

    test('a doctor and a medical centre mean fewer, shorter injuries', () {
      (int, int) hurt(bool cared) {
        var count = 0, games = 0;
        for (var i = 0; i < 4; i++) {
          final league = League.create(secret: 'medic$i');
          for (final t in league.teams) {
            t.operations.staff.clear();
            if (!cared) continue;
            t.operations.levels[Facility.medical] = maxFacilityLevel;
            t.operations.staff[StaffRole.doctor] =
                const StaffMember('d', 'Doc', StaffRole.doctor, maxStars);
          }
          while (league.phase == SeasonPhase.regular) {
            league.advanceTo(league.worldMs + 18 * hour);
          }
          for (final r in league.rounds.take(15)) {
            for (final f in r.games) {
              count += f.result!.injuries.length;
              games += f.result!.injuries.values.fold(0, (a, b) => a + b);
            }
          }
        }
        return (count, games);
      }

      final without = hurt(false);
      final with_ = hurt(true);
      expect(with_.$1, lessThan(without.$1));
      expect(with_.$2, lessThan(without.$2));
    });

    test('staff are private', () {
      final league = newLeague('hidden');
      final wire = jsonDecode(jsonEncode(publicLeague(league, 't0', const {})))
          as Map<String, dynamic>;
      for (final t in (wire['teams'] as List).cast<Map>()) {
        expect(t.containsKey('ops'), t['id'] == 't0', reason: '${t['id']}');
      }
      expect([for (final m in wire['candidates'] as List) (m as Map)['name']],
          [for (final m in league.candidatesFor('t0')) m.name]);
    });

    test('trades and club spending survive a restore', () {
      final league = League.create(secret: 'replayed');
      final commands = <String>[
        jsonEncode(league.claim('t0')),
        jsonEncode(league.claim('t1')),
      ];
      final checkpoint = jsonEncode(league.toState());
      final from = commands.length;
      void record(Map<String, dynamic> c) => commands.add(jsonEncode(c));

      final coach = league.candidatesFor('t0').first;
      record(league.hire('t0', coach.id));
      record(league.upgrade('t0', Facility.medical));
      record(league.dismiss('t0', StaffRole.coach));
      final (give, get) = findTrade(league, 't2', TradeOutcome.done);
      record(league.proposeTrade('t0', 't2', [give], [get]).$1!);
      final offers = oneForOne(league, 't0', 't1').take(2).toList();
      for (final (a, b) in offers) {
        record(league.proposeTrade('t0', 't1', [a], [b]).$1!);
      }
      record(league.cancelTrade('t0', league.tradeOffers.last.id));
      record(league.answerTrade('t1', league.tradeOffers.first.id, true));
      final (a1, b1) = oneForOne(league, 't1', 't0').first;
      record(league.proposeTrade('t1', 't0', [a1], [b1]).$1!);


      League restore(String state, int skip) {
        final copy = League.fromState(
            jsonDecode(state) as Map<String, dynamic>,
            secret: league.secret,
            resultFor: (season, id) => throw StateError('none'));
        for (final raw in commands.skip(skip)) {
          final c = jsonDecode(raw) as Map<String, dynamic>;
          copy.advanceTo(c['t'] as int);
          copy.applyCommand(c);
        }
        return copy;
      }

      String all(League l) => jsonEncode(l.toState());
      expect(all(restore(checkpoint, from)), all(league));
      expect(all(restore(all(league), commands.length)), all(league));
    });

    test('a world saved before staff still loads, and computers hire', () {
      final league = newLeague('before');
      final state =
          jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>
            ..remove('offers')
            ..remove('nextOffer');
      for (final t in state['teams'] as List) {
        (t as Map).remove('ops');
      }
      final loaded = League.fromState(state,
          secret: league.secret,
          resultFor: (season, id) => throw StateError('none'));
      expect(loaded.team('t0').operations.staff, isEmpty);
      expect(loaded.team('t0').operations.left, baseAllowance);
      expect(loaded.team('t1').operations.staff, isNotEmpty);
    });

    test('over many seasons every club stays within budget', () {
      final league = newLeague('rich');
      for (var year = 0; year < 5; year++) {
        startNextSeason(league);
        checkLegal(league);
      }
      final built = [
        for (final t in league.teams.skip(1))
          for (final f in Facility.values) t.operations.level(f)
      ];
      expect(built.any((l) => l > 1), isTrue);
    });
  });
}
