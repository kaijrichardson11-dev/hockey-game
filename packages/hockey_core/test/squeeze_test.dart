// The salary squeeze, cuts, hidden demands, uneven careers and pick trades.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/league/careers.dart' show careerArc;
import 'package:hockey_core/src/league/contracts.dart'
    show autoSalary, lowestAppeal;
import 'package:test/test.dart';

import 'contracts_test.dart'
    show newLeague, finishSeason, openFreeAgency, startNextSeason;

Player dearest(Team team) => team.roster
    .reduce((a, b) => a.contract.salary >= b.contract.salary ? a : b);

LeagueView viewOf(League league, String team) => LeagueView.fromJson(
    jsonDecode(jsonEncode(publicLeague(league, team, const {})))
        as Map<String, dynamic>);

League copyOf(League league) => League.fromState(
    jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>,
    secret: league.secret,
    resultFor: (season, id) => league.fixture(id)!.result!);

String pickId(int season, int round, String team) =>
    PickRef(season, round, team).id;

/// Cuts [playerId] the way a manager would: with the first prospect of the
/// same group to take the spot, if the club has one.
Map<String, dynamic> cutFor(League league, String teamId, String playerId) {
  final club = league.team(teamId);
  final player = club.player(playerId);
  final pick = club.prospects
      .where((p) => sameGroup(p.position, player.position))
      .firstOrNull;
  return league.cut(teamId, playerId, prospectId: pick?.id);
}

void main() {
  group('careers', () {
    test('players start to slip at different ages', () {
      final league = newLeague('arcs');
      final arcs = [
        for (final t in league.teams)
          for (final p in t.roster) careerArc(league.secret, p)
      ];
      final starts = {for (final a in arcs) a.declineStarts};
      expect(starts.length, greaterThan(7));
      expect(starts.any((a) => a <= 28), isTrue);
      expect(starts.any((a) => a >= 35), isTrue);
      expect({for (final a in arcs) a.growthEnds}.length, greaterThan(4));
      expect(arcs.every((a) => a.growthEnds <= a.declineStarts), isTrue);
      // The same player always has the same career.
      final p = league.team('t0').roster.first;
      expect(careerArc(league.secret, p).declineStarts,
          careerArc(league.secret, p).declineStarts);
      expect(jsonEncode(publicLeague(league, 't0', const {})),
          isNot(contains('declineStarts')));
    });
  });

  group('the squeeze', () {
    test('clubs spend close to the cap and cannot keep everyone', () {
      final league = newLeague('spend');
      for (var year = 0; year < 5; year++) {
        final cap = league.config.salaryCap;
        // Most clubs spend most of the cap, but not all of them the same.
        final shares = [for (final t in league.teams) payroll(t) / cap];
        expect(shares.where((s) => s > .85), hasLength(greaterThan(10)));
        for (final s in shares) {
          expect(s, greaterThan(.7));
        }
        finishSeason(league);
        final squeezed = league.teams.where((t) {
          final wanted = t.roster
              .where((p) => p.contract.unsigned)
              .fold(0, (s, p) => s + p.asking!.salary - minSalary);
          return nextSeasonMinimum(t) + wanted > cap;
        });
        // Some clubs are held back by the cap, but not all of them.
        expect(squeezed.length, inInclusiveRange(2, 14));
        startNextSeason(league);
      }
    });

    test('nobody is told what a player is asking', () {
      final league = newLeague('mum');
      openFreeAgency(league);
      final wire = jsonEncode(publicLeague(league, 't0', const {}));
      expect(wire, isNot(contains('asking')));
      final view = viewOf(league, 't0');
      for (final p in [
        ...view.freeAgents,
        for (final t in view.teams) ...t.roster
      ]) {
        expect(p.asking, isNull);
      }
      expect(view.freeAgents.any((p) => p.previousSalary > 0), isTrue);
    });

    test('automatic re-signing pays well over the asking price', () {
      final league = newLeague('auto-over');
      finishSeason(league);
      final team = league.team('t0');
      final best = team.roster.where((p) => p.contract.unsigned).toList()
        ..sort((a, b) => b.overall.compareTo(a.overall));
      final star = best.first;
      final asked = star.asking!.salary;
      final floor = lowestAppeal(league.secret, league.season, star);
      openFreeAgency(league);
      final kept = team.maybePlayer(star.id);
      if (kept != null) {
        expect(kept.contract.salary,
            autoSalary(asked, league.config.salaryCap));
        if (kept.contract.salary < maxSalary(league.config.salaryCap)) {
          expect(kept.contract.salary, greaterThan(floor * 1.1));
        }
      }
      expect(payroll(team), lessThanOrEqualTo(league.config.salaryCap));
    });

    test('offers can run past the cap between seasons, up to a limit', () {
      final league = newLeague('beyond');
      final team = league.team('t0');
      final cap = league.config.salaryCap;
      var over = false;
      for (final p in team.roster.where((p) => p.contract.unsigned).toList()) {
        final most = maxOffer(team, p, cap);
        final terms = ContractTerms(most, p.asking!.years);
        if (validateOffer(team, p, terms, cap) != null) continue;
        league.offerContract('t0', p.id, terms);
        if (nextSeasonMinimum(team) > cap) over = true;
        expect(nextSeasonMinimum(team), lessThanOrEqualTo(capCeiling(cap)));
      }
      expect(over, isTrue);
    });
  });

  group('cuts', () {
    test('half stays on the cap for as long as the contract ran', () {
      final league = newLeague('cut');
      final team = league.team('t0');
      final player = team.roster
          .where((p) => p.contract.years >= 2)
          .reduce((a, b) => a.contract.salary >= b.contract.salary ? a : b);
      final salary = player.contract.salary;
      final years = player.contract.years;
      final before = payroll(team);

      cutFor(league, 't0', player.id);

      expect(team.maybePlayer(player.id), isNull);
      expect(team.roster, hasLength(rosterSize));
      expect(validatePlan(team, team.plan), isNull);
      expect(team.deadCap.single.amounts,
          List.filled(years, deadShare(salary)));
      expect(payroll(team), before - salary + deadShare(salary) + minSalary);
      expect(viewOf(league, 't1').team('t0').deadCap.single.amounts,
          team.deadCap.single.amounts);

      for (var left = years - 1; left >= 0; left--) {
        startNextSeason(league);
        expect(deadMoney(team),
            left == 0 ? 0 : deadShare(salary), reason: '$left seasons left');
      }
      expect(team.deadCap, isEmpty);
    });

    test('someone cut before bidding closes joins the market', () {
      final league = newLeague('market-cut');
      finishSeason(league);
      final player = dearest(league.team('t0'));
      cutFor(league, 't0', player.id);
      openFreeAgency(league);
      expect(league.freeAgents.map((p) => p.id), contains(player.id));
      final again = dearest(league.team('t0'));
      cutFor(league, 't0', again.id);
      expect(league.freeAgents.map((p) => p.id), contains(again.id));
    });

    test('someone cut during the season is gone', () {
      final league = newLeague('gone');
      final player = dearest(league.team('t0'));
      cutFor(league, 't0', player.id);
      expect(league.freeAgents, isEmpty);
      expect(() => league.cut('t0', player.id), throwsArgumentError);
      expect(
          () => league.cut('t0', league.team('t1').roster.first.id),
          throwsArgumentError);
    });

    /// A league where t0 comes out of bidding over the cap.
    League overTheCap(String secret) {
      final league = newLeague(secret);
      openFreeAgency(league);
      final team = league.team('t0');
      final cap = league.config.salaryCap;
      for (final p in league.freeAgents) {
        // Well above the asking price first, so that the club wins them; the
        // most the rules allow otherwise.
        final generous = ContractTerms(
            (p.asking!.salary * 1.3 / salaryStep).round() * salaryStep,
            p.asking!.years);
        final most = maxBid(
            team, league.freeAgents, league.bids['t0'] ?? const {}, p, cap);
        final terms = validateBid(team, league.freeAgents,
                    league.bids['t0'] ?? const {}, p, generous, cap) ==
                null
            ? generous
            : most == null
                ? null
                : ContractTerms(most, p.asking!.years);
        if (terms != null) league.placeBid('t0', p.id, terms);
      }
      // Bidding alone may find no one to replace; then take on a big contract,
      // which leaves the club over the cap all the same.
      if (payroll(team) <= cap) {
        team.roster.first.contract = Contract(cap ~/ 4, 2);
      }
      league.advanceTo(league.nextSeasonStartMs);
      expect(league.phase, SeasonPhase.finalCuts);
      expect(payroll(team), greaterThan(cap));
      return league;
    }

    test('over the cap after bidding means cutting before the season', () {
      final league = overTheCap('over');
      final team = league.team('t0');
      final cap = league.config.salaryCap;
      expect(() => league.play('t0', league.roundKey), throwsArgumentError);
      expect(
          () => league.offerContract('t0', team.roster.first.id,
              const ContractTerms(1000, 1)),
          throwsArgumentError);
      while (payroll(team) > cap) {
        final worth = [...team.roster]..sort((a, b) =>
            (payroll(team) - payrollAfterCut(team, b))
                .compareTo(payroll(team) - payrollAfterCut(team, a)));
        cutFor(league, 't0', worth.first.id);
      }
      final season = league.season;
      league.play('t0', league.roundKey);
      league.advanceTo(league.worldMs);
      expect(league.season, season + 1);
      expect(payroll(team), lessThanOrEqualTo(cap));
    });

    test('left alone, the deadline cuts for you', () {
      final league = overTheCap('forced');
      final team = league.team('t0');
      final season = league.season;
      league.advanceTo(league.nextSeasonStartMs);
      expect(league.season, season + 1);
      expect(payroll(team), lessThanOrEqualTo(league.config.salaryCap));
      expect(team.roster, hasLength(rosterSize));
      expect(validatePlan(team, team.plan), isNull);
      expect(
          league.newsFor('t0').any((n) => n.text.contains('was cut')), isTrue);
    });

    test('a greedy manager can always be brought back under the cap', () {
      final league = newLeague('greedy');
      final cap = league.config.salaryCap;
      for (var year = 0; year < 6; year++) {
        final team = league.team('t0');
        for (final p
            in team.roster.where((p) => p.contract.unsigned).toList()) {
          final most = maxOffer(team, p, cap);
          final terms = ContractTerms(most, p.asking!.years);
          if (validateOffer(team, p, terms, cap) == null) {
            league.offerContract('t0', p.id, terms);
          }
        }
        openFreeAgency(league);
        for (final p in league.freeAgents) {
          final most = maxBid(
              team, league.freeAgents, league.bids['t0'] ?? const {}, p, cap);
          if (most != null) {
            league.placeBid('t0', p.id, ContractTerms(most, p.asking!.years));
          }
        }
        startNextSeason(league);
        for (final t in league.teams) {
          expect(payroll(t), lessThanOrEqualTo(cap),
              reason: '${t.name} in season ${league.season}');
          expect(t.roster, hasLength(rosterSize));
        }
      }
    });
  });

  group('draft picks', () {
    /// t0's 1st for a pick or player of t1's that a manager will accept.
    League twoManagers(String secret) => newLeague(secret)..claim('t1');

    void trade(League league, List<String> give, List<String> get) {
      league.proposeTrade('t0', 't1', give, get);
      league.answerTrade('t1', league.tradeOffers.last.id, true);
    }

    test('picks three drafts ahead, in three rounds, can be traded', () {
      final league = twoManagers('picks');
      final book = league.pickBook;
      expect(book.firstSeason, 1);
      final mine = book.heldBy('t0', draftRounds);
      expect(mine, hasLength(9));
      expect({for (final p in mine) p.season}, {1, 2, 3});
      expect({for (final p in mine) p.round}, {1, 2, 3});
      for (final bad in [
        pickId(4, 1, 't0'),
        pickId(1, 4, 't0'),
        pickId(1, 0, 't0'),
        pickId(1, 1, 't1'),
        pickId(1, 1, 'nobody'),
        'pick:x:1:t0',
      ]) {
        expect(
            () => league.proposeTrade('t0', 't1', [bad], [pickId(1, 1, 't1')]),
            throwsArgumentError,
            reason: bad);
      }
      trade(league, [pickId(3, 3, 't0')], [pickId(2, 2, 't1')]);
      expect(league.pickBook.ownerOf(const PickRef(3, 3, 't0')), 't1');
      expect(league.pickBook.ownerOf(const PickRef(2, 2, 't1')), 't0');
      // And back again.
      trade(league, [pickId(2, 2, 't1')], [pickId(3, 3, 't0')]);
      expect(league.pickOwners, isEmpty);
    });

    test('the club holding a pick makes it', () {
      final league = twoManagers('onclock');
      trade(league, [pickId(1, 3, 't0')], [pickId(1, 1, 't1')]);
      expect(viewOf(league, 't2').pickOwners, hasLength(2));
      while (league.phase != SeasonPhase.draft) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      while (league.phase == SeasonPhase.draft) {
        league.advanceTo(league.nextSeasonStartMs);
      }
      int picksBy(String id) =>
          league.draft!.picks.where((p) => p.teamId == id).length;
      expect((picksBy('t0'), picksBy('t1')), (3, 3));
      final firstRound = league.draft!.picks.take(16);
      expect(firstRound.where((p) => p.teamId == 't0'), hasLength(2));
      expect(firstRound.where((p) => p.teamId == 't1'), isEmpty);
      // Used picks are gone, and a new year has opened up. Later drafts' picks
      // may have passed between computer clubs, and stay where they went.
      expect(league.pickOwners.keys, everyElement(isNot(startsWith('pick:1:'))));
      expect(league.pickBook.firstSeason, 2);
      expect(
          () => league.proposeTrade(
              't0', 't1', [pickId(1, 2, 't0')], [pickId(2, 2, 't1')]),
          throwsArgumentError);
    });

    test('a player for picks keeps both rosters whole', () {
      final league = twoManagers('whole');
      final team = league.team('t0');
      final other = league.team('t1');
      final (player, pick) = [
        for (final p in team.roster)
          for (final r in [1, 2, 3])
            if (validateTrade(team, other, [p.id], [pickId(2, r, 't1')],
                    league.config.salaryCap, league.phase, league.pickBook) ==
                null)
              (p, pickId(2, r, 't1'))
      ].first;
      trade(league, [player.id], [pick]);
      expect(other.maybePlayer(player.id), isNotNull);
      for (final t in [team, other]) {
        expect(t.roster, hasLength(rosterSize), reason: t.name);
        expect(validatePlan(t, t.plan), isNull);
        expect({for (final p in t.roster) p.number}, hasLength(rosterSize));
      }
      expect(
          league.newsFor('t0').any((n) => n.text.contains('round pick')),
          isTrue);
    });

    test('computer clubs trade picks only at a fair price', () {
      final league = newLeague('pickvalue');
      TradeOutcome ask(List<String> give, List<String> get) => copyOf(league)
          .proposeTrade('t0', 't1', give, get)
          .$2
          .outcome;
      // A 3rd never buys a 1st; two 1sts always buy a 3rd.
      expect(ask([pickId(1, 3, 't0')], [pickId(1, 1, 't1')]),
          TradeOutcome.refused);
      expect(
          ask([pickId(1, 1, 't0'), pickId(2, 1, 't0')],
              [pickId(1, 3, 't1')]),
          TradeOutcome.done);
      // A late third a few years out never buys a second this year.
      expect(ask([pickId(3, 3, 't0')], [pickId(1, 2, 't1')]),
          TradeOutcome.refused);
    });

    test('cuts, talks, picks and scouting survive a restore', () {
      final league = twoManagers('replay-squeeze');
      final commands = <String>[];
      final checkpoint = jsonEncode(league.toState());
      void record(Map<String, dynamic> c) => commands.add(jsonEncode(c));
      final team = league.team('t0');
      final expiring =
          team.roster.where((p) => p.contract.unsigned).toList();
      record(league
          .offerContract(
              't0', expiring.first.id, const ContractTerms(minSalary, 1))
          .$1);
      record(cutFor(league, 't0', dearest(team).id));
      record(league.proposeTrade(
          't0', 't1', [pickId(2, 1, 't0')], [pickId(3, 1, 't1')]).$1!);
      record(league.answerTrade('t1', league.tradeOffers.last.id, true));
      record(cutFor(league, 't0', dearest(team).id));
      final copy = League.fromState(
          jsonDecode(checkpoint) as Map<String, dynamic>,
          secret: league.secret,
          resultFor: (season, id) => throw StateError('none'));
      for (final raw in commands) {
        final c = jsonDecode(raw) as Map<String, dynamic>;
        copy.advanceTo(c['t'] as int);
        copy.applyCommand(c);
      }
      expect(jsonEncode(copy.toState()), jsonEncode(league.toState()));
      expect(jsonEncode(copyOf(league).toState()),
          jsonEncode(league.toState()));
    });
  });
}
