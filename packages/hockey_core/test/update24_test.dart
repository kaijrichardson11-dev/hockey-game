import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/league/contracts.dart';
import 'package:test/test.dart';

/// A manager's league, played through to the offseason.
League _offseason(String secret) {
  final league = League.create(secret: secret)..claim('t0');
  while (league.phase != SeasonPhase.offseason) {
    league.advanceTo(league.worldMs + 18 * hour);
  }
  return league;
}

void main() {
  group('the cap', () {
    test('is 104 million, and salaries keep the same share of it', () {
      final league = League.create(secret: 'cap');
      expect(league.config.salaryCap, 104000);
      // Clubs start spending most of the new cap.
      for (final t in league.teams) {
        expect(payroll(t) / league.config.salaryCap, greaterThan(.85),
            reason: t.name);
      }
    });

    test('the smallest salaries stay where they were, and the biggest fit the '
        'new maximum', () {
      expect(rescaleSalary(minSalary.toDouble()), minSalary);
      expect(rescaleSalary(1000), closeTo(1000, 120));
      expect(rescaleSalary(12000), lessThanOrEqualTo(maxSalary(104000)));
      // The biggest salaries grow more than the middle ones.
      final middle = rescaleSalary(4000) / 4000;
      final top = rescaleSalary(12000) / 12000;
      expect(top, greaterThan(middle));
    });
  });

  group('prospects', () {
    test('every club starts with three, and a few could become stars', () {
      final league = League.create(secret: 'prospects');
      for (final t in league.teams) {
        expect(t.prospects, hasLength(3), reason: t.name);
      }
      // Potentials are kept with the ratings, which only the save shows.
      final state = league.toState();
      final potentials = [
        for (final t in (state['teams'] as List).cast<Map>())
          for (final p in (t['prospects'] as List).cast<Map>())
            ((t['ratings'] as Map)[p['id']] as Map)['p'] as num,
      ];
      expect(potentials, hasLength(48));
      final stars = potentials.where((p) => p >= 80).length;
      expect(stars, inInclusiveRange(1, 25));
      expect(potentials.where((p) => p < 60).length, greaterThan(stars));
    });

    test('a club gains three more as each season begins', () {
      final league = _offseason('gain');
      while (league.season == 1) {
        league.advanceTo(league.nextSeasonStartMs);
      }
      for (final t in league.teams) {
        expect(t.prospects.length, greaterThanOrEqualTo(3), reason: t.name);
      }
      final news = league.newsFor('t0').map((n) => n.text);
      expect(news.any((t) => t.startsWith('Three new prospects')), isTrue);
    });
  });

  group('cutting a player', () {
    test('a prospect in the same position takes the spot, when picked', () {
      final league = League.create(secret: 'cut-pick')..claim('t0');
      final team = league.team('t0');
      final player = team.roster.firstWhere((p) => p.position.isForward);
      final prospect = team.prospects.firstWhere(
          (p) => sameGroup(p.position, player.position),
          orElse: () => throw StateError('no forward prospect'));
      league.cut('t0', player.id, prospectId: prospect.id);
      expect(team.maybePlayer(player.id), isNull);
      expect(team.maybePlayer(prospect.id), isNotNull);
      expect(team.prospects.any((p) => p.id == prospect.id), isFalse);
      expect(team.roster, hasLength(rosterSize));
    });

    test('a manager must pick one of their prospects for the spot', () {
      final league = League.create(secret: 'cut-must')..claim('t0');
      final team = league.team('t0');
      final player = team.roster.firstWhere((p) => p.position.isForward);
      final eligible = team.prospects
          .where((p) => sameGroup(p.position, player.position))
          .toList();
      if (eligible.isEmpty) return;
      expect(() => league.cut('t0', player.id), throwsArgumentError);
    });

    test('with no prospect in the position, a really poor free player does',
        () {
      final league = League.create(secret: 'cut-poor')..claim('t0');
      final team = league.team('t0');
      final player = team.roster.firstWhere((p) => p.position == Position.g);
      team.prospects.removeWhere((p) => sameGroup(p.position, player.position));
      league.cut('t0', player.id);
      final taker = team.roster.firstWhere((p) =>
          p.position == Position.g && p.id != player.id &&
          p.contract.years == 2 && p.contract.salary == minSalary);
      expect(taker.overall, lessThan(50));
      expect(team.roster, hasLength(rosterSize));
    });
  });

  group('season projection', () {
    test('a manager gets one before each season, with the offseason changes',
        () {
      final league = _offseason('projection');
      while (league.season == 1) {
        league.advanceTo(league.nextSeasonStartMs);
      }
      final news = league.newsFor('t0').map((n) => n.text);
      final projection =
          news.firstWhere((t) => t.startsWith('Season 2 projection'));
      expect(projection, contains('of 16'));
      expect(league.team('t0').lastRoster, isNotEmpty);
      expect(league.team('t0').projectedStrength, greaterThan(0));
    });
  });
}
