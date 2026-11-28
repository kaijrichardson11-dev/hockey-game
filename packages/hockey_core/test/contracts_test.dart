import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/league/contracts.dart'
    show lowestAppeal, patience;
import 'package:test/test.dart';

League newLeague([String secret = 'contracts']) =>
    League.create(secret: secret)..claim('t0');

/// Plays every game left in the season, stopping in the offseason.
void finishSeason(League league) {
  while (league.phase != SeasonPhase.offseason) {
    league.advanceTo(league.worldMs + 18 * hour);
  }
}

void openFreeAgency(League league) {
  finishSeason(league);
  league.advanceTo(league.nextSeasonStartMs);
  expect(league.phase, SeasonPhase.freeAgency);
}

void startNextSeason(League league) {
  final season = league.season;
  if (!(league.phase == SeasonPhase.freeAgency ||
      league.phase == SeasonPhase.finalCuts)) {
    openFreeAgency(league);
  }
  // A manager over the cap adds a step for final cuts.
  while (league.season == season) {
    league.advanceTo(league.nextSeasonStartMs);
  }
  expect(league.season, season + 1);
}

List<Player> expiring(Team team) =>
    [for (final p in team.roster) if (p.contract.unsigned) p];

void autoResign(League league, bool on) => league.submitPlan(
    't0', league.team('t0').plan.copy()..automation.autoResign = on);

/// Signs [player] at the asking price.
ContractReply signAtAsking(League league, Player player) =>
    league.offerContract('t0', player.id, player.asking!).$2;

/// Someone expiring whom the club can afford to keep.
Player affordable(League league) {
  final team = league.team('t0');
  return expiring(team).firstWhere((p) =>
      validateOffer(team, p, p.asking!, league.config.salaryCap) == null);
}

Map<Position, int> shape(Team team) => {
      for (final position in [Position.d, Position.g])
        position: team.roster.where((p) => p.position == position).length
    };

void main() {
  test('every club starts under the cap with contracts to deal with', () {
    for (final secret in ['a', 'b', 'c']) {
      final league = League.create(secret: secret);
      final cap = league.config.salaryCap;
      var upForRenewal = 0;
      for (final team in league.teams) {
        expect(payroll(team), lessThanOrEqualTo(cap * .97), reason: team.name);
        for (final p in team.roster) {
          expect(p.contract.salary,
              inInclusiveRange(minSalary, maxSalary(cap)));
          expect(p.contract.years, inInclusiveRange(1, maxContractYears));
          expect(p.asking!.salary,
              inInclusiveRange(minSalary, maxSalary(cap)));
        }
        upForRenewal += expiring(team).length;
      }
      expect(upForRenewal / 16, inInclusiveRange(5, 13));
    }
  });

  test('better players are paid more', () {
    final players = [
      for (final t in newLeague().teams) ...t.roster
    ]..sort((a, b) => a.overall.compareTo(b.overall));
    double pay(Iterable<Player> group) =>
        group.fold(0, (s, p) => s + p.contract.salary) / group.length;
    expect(pay(players.reversed.take(40)), greaterThan(pay(players.take(40)) * 2));
  });

  test('a new deal starts next season and leaves this one alone', () {
    final league = newLeague();
    final team = league.team('t0');
    final player = affordable(league);
    final before = (payroll(team), player.contract.salary);
    final terms = player.asking!;

    final reply = signAtAsking(league, player);
    expect(reply.accepted, isTrue, reason: reply.message);
    expect(player.contract.extension, terms);
    expect((payroll(team), player.contract.salary), before);
    expect(league.newsFor('t0').first.text, contains(player.name));
    expect(() => signAtAsking(league, player), throwsArgumentError);

    autoResign(league, false);
    startNextSeason(league);
    final kept = team.player(player.id);
    expect((kept.contract.salary, kept.contract.years),
        (terms.salary, terms.years));
    expect(kept.contract.extension, isNull);
  });

  test('players take a little less than they ask, but never a lowball', () {
    final league = newLeague('haggle');
    var bargains = 0, tried = 0;
    for (final team in league.teams) {
      for (final p in expiring(team)) {
        if (p.asking!.salary < 1500) continue;
        tried++;
        ContractReply offer(double share) {
          // Ask afresh each time, without using up the player's patience.
          p.contract.rejections = 0;
          final copy = League.fromState(
              jsonDecode(jsonEncode(league.toState()))
                  as Map<String, dynamic>,
              secret: league.secret,
              resultFor: (season, id) => throw StateError('none'));
          final salary =
              (p.asking!.salary * share / salaryStep).round() * salaryStep;
          final player = copy.team(team.id).player(p.id);
          if (validateOffer(copy.team(team.id), player,
                  ContractTerms(salary, p.asking!.years),
                  copy.config.salaryCap) !=
              null) {
            return const ContractReply(false, 'no room');
          }
          return copy
              .offerContract(
                  team.id, p.id, ContractTerms(salary, p.asking!.years))
              .$2;
        }

        expect(offer(.80).accepted, isFalse, reason: p.name);
        if (offer(.97).accepted) bargains++;
        if (tried >= 25) break;
      }
      if (tried >= 25) break;
    }
    // Some will take 5% less and some will not.
    expect(bargains, greaterThan(0));
    expect(bargains, lessThan(tried));
  });

  test('the wrong contract length makes an offer less attractive', () {
    final league = newLeague('length');
    final (team, player) = [
      for (final t in league.teams)
        for (final p in expiring(t))
          if (p.asking!.years <= 2 &&
              p.asking!.salary > 1200 &&
              validateOffer(t, p, p.asking!, league.config.salaryCap) == null)
            (t, p)
    ].first;
    final reply = league
        .offerContract(team.id, player.id,
            ContractTerms(player.asking!.salary, maxContractYears))
        .$2;
    expect(reply.accepted, isFalse);
    expect(reply.message, contains('The money works'));
  });

  test('patience varies, and running out of it ends talks', () {
    final seen = <int>{};
    final league = newLeague('talks');
    for (final team in league.teams) {
      for (final p in expiring(team)) {
        seen.add(patience(league.secret, league.season, p));
      }
    }
    expect(seen, {3, 4, 5});

    final player = expiring(league.team('t0'))
        .reduce((a, b) => a.asking!.salary > b.asking!.salary ? a : b);
    final lasts = patience(league.secret, league.season, player);
    // Close offers use one turn of patience each.
    final floor = lowestAppeal(league.secret, league.season, player);
    final near = ContractTerms(
        (floor * .97 / salaryStep).floor() * salaryStep,
        player.asking!.years);
    for (var i = 1; i <= lasts; i++) {
      final reply = league.offerContract('t0', player.id, near).$2;
      expect(reply.accepted, isFalse);
      expect(reply.talksOver, i == lasts, reason: 'offer $i of $lasts');
    }
    expect(player.contract.turnedDown, hasLength(lasts));
    expect(() => signAtAsking(league, player), throwsArgumentError);
  });

  test('a lowball insults: it costs patience and raises the price', () {
    final league = newLeague('insult');
    final player = expiring(league.team('t0'))
        .reduce((a, b) => a.asking!.salary > b.asking!.salary ? a : b);
    final before = lowestAppeal(league.secret, league.season, player);
    final reply = league
        .offerContract('t0', player.id, const ContractTerms(minSalary, 1))
        .$2;
    expect(reply.message, contains('insulted'));
    expect(player.contract.rejections, 2);
    expect(lowestAppeal(league.secret, league.season, player),
        closeTo(before * 1.04, .01));
  });

  test('the lowest price can be found by offering', () {
    final league = newLeague('search');
    final player = affordable(league);
    final floor = lowestAppeal(league.secret, league.season, player);
    final under = ContractTerms(
        (floor * .95 / salaryStep).floor() * salaryStep, player.asking!.years);
    final close = league.offerContract('t0', player.id, under).$2;
    expect(close.accepted, isFalse);
    expect(close.message, anyOf(contains('close'), contains('not far off')));
    final enough = ContractTerms(
        (floor / salaryStep).ceil() * salaryStep, player.asking!.years);
    expect(league.offerContract('t0', player.id, enough).$2.accepted, isTrue);
  });

  test('players want a real raise for holding their level', () {
    final league = newLeague('raises');
    var raises = 0, held = 0;
    for (final t in league.teams) {
      for (final p in expiring(t)) {
        if (p.age > 31 ||
            p.contract.salary <= minSalary ||
            p.contract.salary * 1.1 > maxSalary(league.config.salaryCap)) {
          continue;
        }
        held++;
        if (p.asking!.salary >= p.contract.salary * 1.08) raises++;
      }
    }
    expect(raises, held);
  });

  test('impossible offers are refused before they reach the player', () {
    final league = newLeague('invalid');
    final team = league.team('t0');
    final cap = league.config.salaryCap;
    final target = expiring(team).first;
    final signed = team.roster.firstWhere((p) => !p.contract.expiring);
    final rival = expiring(league.team('t1')).first;
    for (final (id, terms) in [
      (signed.id, signed.asking!),
      (rival.id, rival.asking!),
      ('nobody', const ContractTerms(1000, 1)),
      (target.id, const ContractTerms(minSalary - salaryStep, 2)),
      (target.id, ContractTerms(maxSalary(cap) + salaryStep, 2)),
      (target.id, const ContractTerms(1000, 0)),
      (target.id, const ContractTerms(1000, maxContractYears + 1)),
    ]) {
      expect(() => league.offerContract('t0', id, terms), throwsArgumentError,
          reason: '$id $terms');
    }
    expect(target.contract.rejections, 0);
  });

  test("an offer may not break next season's cap", () {
    final league = newLeague('tight');
    final team = league.team('t0');
    final cap = league.config.salaryCap;
    for (final p in expiring(team)) {
      final most = maxOffer(team, p, cap);
      if (most < maxSalary(cap)) {
        expect(
            validateOffer(team, p,
                ContractTerms(most + salaryStep, p.asking!.years), cap),
            contains('cap'));
        return;
      }
      // Fill up the cap with very generous deals until room runs out.
      league.offerContract('t0', p.id, ContractTerms(most, p.asking!.years));
    }
    fail('The cap never became tight.');
  });

  test('a player left unsigned leaves, and a call-up takes the spot', () {
    final league = newLeague('leave');
    final team = league.team('t0');
    autoResign(league, false);
    final leaving = expiring(team);
    final stayers = [
      for (final p in team.roster)
        if (!p.contract.unsigned) p.id
    ];
    final before = shape(team);

    startNextSeason(league);

    final ids = {for (final p in team.roster) p.id};
    expect(ids.containsAll(stayers), isTrue);
    expect(leaving.any((p) => ids.contains(p.id)), isFalse);
    expect(team.roster, hasLength(rosterSize));
    expect(shape(team), before);
    expect(ids, hasLength(rosterSize));
    expect({for (final p in team.roster) p.number}, hasLength(rosterSize));
    expect({for (final p in team.roster) p.lastName}, hasLength(rosterSize));
    expect(validatePlan(team, team.plan), isNull);
    expect(
        league.newsFor('t0').where((n) => n.text.contains('called up')),
        hasLength(leaving.length));
    final callUps =
        team.roster.where((p) => !stayers.contains(p.id)).toList();
    for (final p in callUps) {
      expect(p.age, inInclusiveRange(19, 27));
      expect((p.contract.salary, p.contract.years), (minSalary, 2));
      expect(p.overall, greaterThan(0));
    }
    // The new season can be played with them.
    league.advanceTo(league.worldMs + 40 * hour);
    expect(team.record.gp, greaterThan(0));
  });

  test('automatic re-signing keeps players, except those told to go', () {
    final league = newLeague('auto');
    final team = league.team('t0');
    // Older players may retire rather than re-sign, so this keeps to the young.
    final wanted = [for (final p in expiring(team)) if (p.age < 31) p]
      ..sort((a, b) => b.overall.compareTo(a.overall));
    final star = wanted.first;
    final unwanted = wanted[1];
    league.setLetGo('t0', unwanted.id, true);

    startNextSeason(league);

    expect(team.maybePlayer(star.id), isNotNull);
    expect(team.maybePlayer(unwanted.id), isNull);
    expect(payroll(team), lessThanOrEqualTo(league.config.salaryCap));
  });

  test('a player marked to leave can be kept after all', () {
    final league = newLeague('undo');
    final player = affordable(league);
    league.setLetGo('t0', player.id, true);
    league.setLetGo('t0', player.id, false);
    expect(player.contract.letGo, isFalse);
    league.setLetGo('t0', player.id, true);
    expect(signAtAsking(league, player).accepted, isTrue);
    expect(player.contract.letGo, isFalse);
    expect(() => league.setLetGo('t0', player.id, true), throwsArgumentError);
  });

  test('deals can still be made in the offseason', () {
    final league = newLeague('late');
    autoResign(league, false);
    finishSeason(league);
    final player = affordable(league);
    expect(signAtAsking(league, player).accepted, isTrue);
    startNextSeason(league);
    expect(league.team('t0').maybePlayer(player.id), isNotNull);
  });

  test('over many seasons every club stays legal', () {
    final league = newLeague('dynasty');
    for (var year = 0; year < 6; year++) {
      startNextSeason(league);
      for (final team in league.teams) {
        expect(payroll(team), lessThanOrEqualTo(league.config.salaryCap),
            reason: '${team.name} in season ${league.season}');
        expect(team.roster, hasLength(rosterSize));
        expect(shape(team),
            {Position.d: rosterDefense, Position.g: rosterGoalies});
        expect(validatePlan(team, team.plan), isNull, reason: team.name);
      }
    }
  });

  test('offers and departures survive a restore', () {
    final league = League.create(secret: 'saved');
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

    String contracts(League l) => jsonEncode([
          for (final t in l.teams) teamToJsonForTest(l, t.id),
        ]);

    final team = league.team('t0');
    final people = expiring(team);
    commands.add(jsonEncode(league
        .offerContract('t0', people[0].id, const ContractTerms(minSalary, 1))
        .$1));
    final keep = affordable(league);
    commands.add(jsonEncode(
        league.offerContract('t0', keep.id, keep.asking!).$1));
    final go = expiring(team).first;
    commands.add(jsonEncode(league.setLetGo('t0', go.id, true)));
    expect(contracts(restore()), contracts(league));

    startNextSeason(league);
    expect(contracts(restore()), contracts(league));
  });

  test('a world saved before contracts gains them, under the cap', () {
    final league = newLeague('old');
    final state =
        jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>;
    for (final t in state['teams'] as List) {
      for (final p in (t as Map)['roster'] as List) {
        (p as Map)
          ..remove('contract')
          ..remove('asking');
      }
    }
    (state['config'] as Map).remove('cap');
    League load() => League.fromState(
        jsonDecode(jsonEncode(state)) as Map<String, dynamic>,
        secret: league.secret,
        resultFor: (season, id) => throw StateError('none'));
    final loaded = load();
    for (final team in loaded.teams) {
      expect(payroll(team), lessThanOrEqualTo(loaded.config.salaryCap));
      expect(team.roster.every((p) => p.asking != null), isTrue);
    }
    // The same contracts every time it loads.
    expect([for (final t in load().teams) payroll(t)],
        [for (final t in loaded.teams) payroll(t)]);
    expect(expiring(loaded.team('t0')), isNotEmpty);
  });

  test('talks are private, salaries are public', () {
    final league = newLeague('private')..claim('t1');
    final rival = expiring(league.team('t1')).first;
    league.offerContract('t1', rival.id, const ContractTerms(minSalary, 1));
    final wire = jsonEncode(publicLeague(league, 't0', const {}));
    final view =
        LeagueView.fromJson(jsonDecode(wire) as Map<String, dynamic>);
    for (final team in view.teams) {
      final own = team.id == 't0';
      for (final p in team.roster) {
        final real = league.team(team.id).player(p.id);
        expect((p.contract.salary, p.contract.years),
            (real.contract.salary, real.contract.years));
        expect(p.asking, isNull, reason: 'demands are never sent');
        if (!own) {
          expect((p.contract.rejections, p.contract.letGo), (0, false));
          expect(p.contract.turnedDown, isEmpty);
        }
      }
      expect(payroll(team), payroll(league.team(team.id)));
    }
    expect(wire, isNot(contains('floor')));
  });

  test('money reads naturally', () {
    expect(formatMoney(750), r'$750K');
    expect(formatMoney(4000), r'$4.0M');
    expect(formatMoney(2525), r'$2.525M');
    expect(formatMoney(60000), r'$60.0M');
    expect(formatMoney(-500), r'-$500K');
  });
}

/// Every contract at one club, as its own manager would see it.
List<Object?> teamToJsonForTest(League league, String teamId) {
  final view = publicLeague(league, teamId, const {});
  final team = (view['teams'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((t) => t['id'] == teamId);
  return [
    for (final p in team['roster'] as List)
      [(p as Map)['id'], p['contract'], p['asking']]
  ];
}
