import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague, openFreeAgency, startNextSeason;

/// A league at its first free agency, in which t0 let every expiring player go.
League market([String secret = 'market']) {
  final league = newLeague(secret);
  league.submitPlan(
      't0', league.team('t0').plan.copy()..automation.autoResign = false);
  openFreeAgency(league);
  return league;
}

Map<String, ContractTerms> bidsOf(League league, [String team = 't0']) =>
    league.bids[team] ?? const {};

/// The best free agent t0 can bid [terms] for.
Player target(League league, ContractTerms Function(Player) terms) =>
    league.freeAgents.firstWhere((p) =>
        validateBid(league.team('t0'), league.freeAgents, bidsOf(league), p,
            terms(p), league.config.salaryCap) ==
        null);

/// Far more than anyone asks, at the length they want.
ContractTerms generous(Player p) => ContractTerms(
    (p.asking!.salary * 1.5 / salaryStep).round() * salaryStep,
    p.asking!.years);

Team? clubOf(League league, String playerId) =>
    league.teams.where((t) => t.maybePlayer(playerId) != null).firstOrNull;

void checkLegal(League league) {
  for (final team in league.teams) {
    expect(payroll(team), lessThanOrEqualTo(league.config.salaryCap),
        reason: team.name);
    expect(team.roster, hasLength(rosterSize), reason: team.name);
    expect(team.roster.where((p) => p.position.isForward),
        hasLength(rosterForwards));
    expect(team.roster.where((p) => p.position == Position.d), hasLength(rosterDefense));
    expect(team.roster.where((p) => p.position == Position.g),
        hasLength(rosterGoalies));
    expect({for (final p in team.roster) p.number}, hasLength(rosterSize));
    expect(validatePlan(team, team.plan), isNull, reason: team.name);
  }
  final ids = [
    for (final t in league.teams)
      for (final p in t.roster) p.id,
    for (final p in league.freeAgents) p.id,
  ];
  expect(ids.toSet(), hasLength(ids.length), reason: 'nobody is in two places');
}

void main() {
  test('unsigned players go on the market with call-ups in their places', () {
    final league = newLeague('opening');
    final team = league.team('t0');
    league.submitPlan('t0', team.plan.copy()..automation.autoResign = false);
    final leaving = [
      for (final p in team.roster)
        if (p.contract.unsigned) p.id
    ];
    final ages = {for (final p in team.roster) p.id: p.age};
    openFreeAgency(league);

    expect(league.season, 1);
    expect(league.currentRound, isNull);
    final free = {for (final p in league.freeAgents) p.id};
    final rostered = {
      for (final t in league.teams)
        for (final p in t.roster) p.id,
    };
    for (final id in leaving) {
      if (free.contains(id)) continue;
      // Anyone else who was unsigned has retired: only players of retiring age
      // can, and they are no longer in the league at all.
      expect(rostered.contains(id), isFalse, reason: id);
      expect(ages[id], greaterThanOrEqualTo(32), reason: 'retired at $id');
    }
    for (final p in league.freeAgents) {
      expect(p.asking, isNotNull);
    }
    // Whoever played this season has it on record already.
    expect(
        league.freeAgents.where((p) => p.history
            .any((h) => h.seasonLabel == 'Season 1')),
        isNotEmpty);
    final overalls = [for (final p in league.freeAgents) p.overall];
    expect(overalls, [...overalls]..sort((a, b) => b.compareTo(a)));
    checkLegal(league);
  });

  test('re-signing waits while free agency is open', () {
    final league = market();
    final player =
        league.team('t0').roster.firstWhere((p) => p.contract.expiring);
    expect(() => league.offerContract('t0', player.id, player.asking!),
        throwsArgumentError);
    expect(
        () => league.setLetGo('t0', player.id, true), throwsArgumentError);
  });

  test('a winning bid joins the club when free agency closes', () {
    final league = market();
    final team = league.team('t0');
    final player = target(league, generous);
    final terms = generous(player);
    final out = replaceable(team, player.position).first;
    league.placeBid('t0', player.id, terms);
    // Nothing happens before the market closes.
    expect(team.maybePlayer(player.id), isNull);

    startNextSeason(league);

    final signed = team.player(player.id);
    expect((signed.contract.salary, signed.contract.years),
        (terms.salary, terms.years));
    expect(team.maybePlayer(out.id), isNull);
    expect(league.freeAgents, isEmpty);
    expect(league.bids, isEmpty);
    expect(
        league
            .newsFor('t0')
            .any((n) => n.text.startsWith('You signed free agent ${player.name}')),
        isTrue);
    checkLegal(league);
  });

  test('a lowball never wins, and the player is gone afterwards', () {
    final league = market();
    final player = league.freeAgents.firstWhere((p) => p.asking!.salary > 1500);
    ContractTerms low(Player p) => const ContractTerms(minSalary, 1);
    league.placeBid('t0', player.id, low(player));
    startNextSeason(league);
    expect(league.team('t0').maybePlayer(player.id), isNull);
    expect(
        league
            .newsFor('t0')
            .any((n) => n.text.contains(player.name) && n.timeMs > 0),
        isTrue);
  });

  test('the better of two managers\' bids wins, whoever bid first', () {
    for (final highFirst in [true, false]) {
      final league = newLeague('rivals')..claim('t1');
      openFreeAgency(league);
      final cap = league.config.salaryCap;
      bool fits(String id, Player p, ContractTerms t) =>
          validateBid(league.team(id), league.freeAgents, const {}, p, t,
              cap) ==
          null;
      // A player whose price leaves room to bid well above it.
      final player = league.freeAgents.firstWhere((p) =>
          p.asking!.salary * 1.6 < maxSalary(cap) &&
          fits('t0', p, _max(p, cap)) &&
          fits('t1', p, _max(p, cap)));
      // Above anything a computer club would offer.
      final high = _max(player, cap);
      final low = ContractTerms(high.salary - salaryStep, high.years);
      final orders = [('t1', high), ('t0', low)];
      for (final (id, terms) in highFirst ? orders : orders.reversed) {
        league.placeBid(id, player.id, terms);
      }
      // Look as bidding closes: a club over the cap may then have to cut.
      league.advanceTo(league.nextSeasonStartMs);

      expect(clubOf(league, player.id)?.id, 't1');
      expect(
          league.newsFor('t0').any((n) =>
              n.text.startsWith('${player.name} signed with the ')),
          isTrue);
    }
  });

  test('a bid can be changed or withdrawn', () {
    final league = market();
    final player = target(league, generous);
    league.placeBid('t0', player.id, const ContractTerms(minSalary, 1));
    league.placeBid('t0', player.id, generous(player));
    expect(bidsOf(league), {player.id: generous(player)});
    league.withdrawBid('t0', player.id);
    expect(bidsOf(league), isEmpty);
    expect(() => league.withdrawBid('t0', player.id), throwsArgumentError);
    startNextSeason(league);
    expect(league.team('t0').maybePlayer(player.id), isNull);
  });

  test('every bid has to fit at once', () {
    final league = market('limits');
    final team = league.team('t0');
    final cap = league.config.salaryCap;
    final goalies =
        league.freeAgents.where((p) => p.position == Position.g).toList();
    final spots = replaceable(team, Position.g).length;
    final forwards =
        league.freeAgents.where((p) => p.position.isForward).toList();

    // No more bids in a group than there are places to give up.
    var placed = 0;
    for (final p in goalies.take(spots)) {
      league.placeBid('t0', p.id, const ContractTerms(minSalary, 1));
      placed++;
    }
    if (goalies.length > spots) {
      expect(
          () => league.placeBid(
              't0', goalies[spots].id, const ContractTerms(minSalary, 1)),
          throwsArgumentError);
    }
    expect(bidsOf(league), hasLength(placed));

    // And never more money than the cap has room for, all together.
    for (final p in forwards) {
      final most = maxBid(team, league.freeAgents, bidsOf(league), p, cap);
      if (most == null) break;
      league.placeBid('t0', p.id, ContractTerms(most, 2));
      expect(
          payrollWithBids(team, bidList(league.freeAgents, bidsOf(league))),
          lessThanOrEqualTo(capCeiling(cap)));
    }
    startNextSeason(league);
    checkLegal(league);
  });

  test('impossible bids are refused', () {
    final league = market('bad');
    final player = league.freeAgents.first;
    final rostered = league.team('t1').roster.first;
    final cap = league.config.salaryCap;
    for (final (team, id, terms) in [
      ('t0', rostered.id, const ContractTerms(1000, 1)),
      ('t0', 'nobody', const ContractTerms(1000, 1)),
      ('t1', player.id, const ContractTerms(1000, 1)),
      ('t0', player.id, const ContractTerms(minSalary - salaryStep, 1)),
      ('t0', player.id, ContractTerms(maxSalary(cap) + salaryStep, 1)),
      ('t0', player.id, const ContractTerms(1000, 0)),
      ('t0', player.id, const ContractTerms(1000, maxContractYears + 1)),
    ]) {
      expect(() => league.placeBid(team, id, terms), throwsArgumentError,
          reason: '$team $id $terms');
    }
    final early = newLeague('early');
    expect(
        () => early.placeBid(
            't0', early.team('t1').roster.first.id, const ContractTerms(900, 1)),
        throwsArgumentError);
  });

  test('computer clubs sign free agents', () {
    final league = market('busy');
    final free = {for (final p in league.freeAgents) p.id};
    startNextSeason(league);
    final signed = [
      for (final t in league.teams)
        for (final p in t.roster)
          if (free.contains(p.id) && !league.managed.contains(t.id)) p
    ];
    expect(signed.length, greaterThan(10));
    checkLegal(league);
  });

  test('over many seasons every club stays legal', () {
    final league = newLeague('markets');
    for (var year = 0; year < 5; year++) {
      openFreeAgency(league);
      // A greedy manager bids for everyone there is room for.
      for (final p in league.freeAgents) {
        final most = maxBid(league.team('t0'), league.freeAgents,
            bidsOf(league), p, league.config.salaryCap);
        if (most == null) continue;
        final salary = most.clamp(minSalary, generous(p).salary);
        league.placeBid('t0', p.id, ContractTerms(salary, p.asking!.years));
      }
      startNextSeason(league);
      checkLegal(league);
    }
  });

  test('only your own bids are sent to you, and asking prices are public', () {
    final league = newLeague('secretbids')..claim('t1');
    openFreeAgency(league);
    final player = league.freeAgents.firstWhere((p) =>
        validateBid(league.team('t1'), league.freeAgents, const {}, p,
            const ContractTerms(775, 4), league.config.salaryCap) ==
        null);
    league.placeBid('t1', player.id, const ContractTerms(775, 4));

    LeagueView view(String team) => LeagueView.fromJson(
        jsonDecode(jsonEncode(publicLeague(league, team, const {})))
            as Map<String, dynamic>);
    expect(view('t0').bids, isEmpty);
    expect(view('t1').bids, {player.id: const ContractTerms(775, 4)});
    for (final p in view('t0').freeAgents) {
      expect(p.asking, isNull);
      expect(p.traits, isEmpty, reason: 'personality stays private');
    }
    final wire = jsonEncode(publicLeague(league, 't0', const {}));
    expect(wire, isNot(contains('ratings')));
    expect((jsonDecode(wire) as Map)['bids'], isEmpty);
  });

  test('the market and its bids survive a restore', () {
    final league = League.create(secret: 'keep');
    final commands = <String>[jsonEncode(league.claim('t0'))];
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

    String seen(League l) => jsonEncode(publicLeague(l, 't0', const {}));

    openFreeAgency(league);
    final first = target(league, generous);
    commands.add(jsonEncode(
        league.placeBid('t0', first.id, const ContractTerms(minSalary, 1))));
    commands.add(
        jsonEncode(league.placeBid('t0', first.id, generous(first))));
    final restored = restore();
    expect(seen(restored), seen(league));

    // A checkpoint that already includes the bids restores them too.
    save();
    expect(seen(restore()), seen(league));

    // Both worlds settle the market the same way.
    startNextSeason(restored);
    startNextSeason(league);
    String rosters(League l) => jsonEncode([
          for (final t in l.teams)
            [for (final p in t.roster) '${p.id} ${p.contract.salary}']
        ]);
    expect(rosters(restored), rosters(league));
    expect(seen(restore()), seen(league));
  });

  test('a world saved before free agency still loads', () {
    final league = newLeague('older');
    final state =
        jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>
          ..remove('freeAgents')
          ..remove('bids');
    final loaded = League.fromState(state,
        secret: league.secret,
        resultFor: (season, id) => throw StateError('none'));
    expect(loaded.freeAgents, isEmpty);
    expect(loaded.bids, isEmpty);
  });
}

/// The most a computer club could never match, at the length wanted.
ContractTerms _max(Player p, int cap) => ContractTerms(
    ((p.asking!.salary * 1.6 / salaryStep).round() * salaryStep)
        .clamp(minSalary, maxSalary(cap)),
    p.asking!.years);
