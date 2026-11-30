import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/codec.dart';
import 'package:hockey_core/src/league/contracts.dart';
import 'package:hockey_core/src/league/trades.dart';
import 'package:test/test.dart';

void main() {
  group('the Team Builder names', () {
    test('every city, mascot, code, icon and colour is different', () {
      expect(cities, hasLength(32));
      expect(mascots, hasLength(32));
      expect(cities.toSet(), hasLength(32));
      expect(mascots.map((m) => m.name).toSet(), hasLength(32));
      expect(mascots.map((m) => m.code).toSet(), hasLength(32));
      expect(mascots.map((m) => m.icon).toSet(), hasLength(32));
      expect(mascots.map((m) => m.hue).toSet(), hasLength(32));
      expect(mascots.map((m) => m.primary).toSet(), hasLength(32));
    });

    test('a mascot has a four colour palette, all different', () {
      for (final m in mascots) {
        final palette = paletteOf(m);
        expect(palette, hasLength(4), reason: m.name);
        expect(palette.toSet(), hasLength(4), reason: m.name);
        // The main colour of the palette is the mascot's own.
        expect(palette.first, closeTo(m.primary, 0), reason: m.name);
      }
    });

    test('a manager builds the first free club, and names are kept', () {
      final league = League.create(secret: 'builder')
        ..claim('t1');
      final first = league.freeClubId!;
      expect(first, 't0');

      league.claimBuilt('Harbor Mist', 'Knights');
      final club = league.team('t0');
      expect(club.city, 'Harbor Mist');
      expect(club.nickname, 'Knights');
      expect(club.abbreviation, 'HKN');
      expect(clubCode('Dusktown', mascotNamed('Maples')!), 'DMP');
      expect(club.color, mascotNamed('Knights')!.primary);
      expect(club.mascot, 'Knights');
      expect(league.managed, {'t1', 't0'});

      // Taken names are refused, first come first served. Royals belong to a
      // club from the league's start.
      expect(() => league.claimBuilt('Harbor Mist', 'Hawks'),
          throwsArgumentError);
      expect(() => league.claimBuilt('Red Mesa', 'Royals'),
          throwsArgumentError);
      expect(league.builderProblem('t2', 'Harbor Mist', 'Hawks'), isNotNull);

      // The next manager gets the next free club, with names still free.
      final options = league.builderOptions();
      final cityRows = [for (final c in options['cities'] as List) c as Map];
      expect(
          cityRows.firstWhere((c) => c['name'] == 'Harbor Mist')['takenBy'],
          'Harbor Mist Knights');
      league.claimBuilt('Red Mesa', 'Hawks');
      expect(league.team('t2').mascot, 'Hawks');
      expect(league.freeClubId, 't3');
    });

    test('a built club keeps its names through a save', () {
      final league = League.create(secret: 'builder-save')..claim('t0');
      league.claimBuilt('Stone Harbor', 'Wildcats');
      final club = league.team('t1');
      final back = teamFromJson(teamToJson(club, private: true));
      expect(back.city, 'Stone Harbor');
      expect(back.nickname, 'Wildcats');
      expect(back.mascot, 'Wildcats');
      expect(back.color, club.color);
    });
  });

  group('computer clubs value money and picks', () {
    test('a first round pick is a 70 to 90 rated player', () {
      const secret = 'picks';
      double value(int rank) => pickValue(
            secret,
            't9',
            const PickRef(1, 1, 't9'),
            yearsAway: 0,
            rank: rank,
            teamCount: 16,
          );
      // The best club's pick comes last, worth about a 70. The worst club's
      // comes first, worth about a 90. Taste moves each by about 5%.
      final late = tradeValueOfRating(70);
      final top = tradeValueOfRating(90);
      expect(value(1), closeTo(late, late * .06));
      expect(value(16), closeTo(top, top * .06));
      expect(value(16), greaterThan(value(1)));
    });

    test('a second and third round pick are worth less than a first', () {
      double value(int round, int rank) => pickValue(
            'rounds',
            't3',
            PickRef(1, round, 't3'),
            yearsAway: 0,
            rank: rank,
            teamCount: 16,
          );
      expect(value(2, 1), lessThan(value(1, 1)));
      expect(value(3, 1), lessThan(value(2, 1)));
    });

    test('money counts: five million is about a 70 rated player', () {
      final cash = 5000 * cashPoints;
      expect(cash, closeTo(tradeValueOfRating(70), 2000));
    });

    test('a club that has not watched a player goes by what they are paid',
        () {
      // Paid exactly the going rate for a 70 rated player of this age.
      final paid = Player(
        id: 'guess-me',
        firstName: 'Guess',
        lastName: 'Me',
        age: 27,
        number: 9,
        position: Position.lw,
        role: Role.grinder,
        traits: {},
      )..contract = Contract(marketSalary(70, 27), 2);
      expect(salaryGuess(paid), closeTo(70, 1));
    });
  });

  group('computer clubs scout the league', () {
    test('each computer club has scouts and watches players', () {
      final league = League.create(secret: 'computer-scouts')..claim('t0');
      for (final t in league.teams) {
        if (t.id == 't0') continue;
        // One for each job, as far as their budget goes.
        expect(t.operations.scouts.length, inInclusiveRange(1, 3),
            reason: t.id);
      }
      var guard = 0;
      final start = league.currentRoundIndex;
      league.play('t0', league.roundKey);
      while (league.currentRoundIndex == start) {
        league.advanceTo(league.worldMs + 10 * minute);
        expect(++guard, lessThan(500));
      }
      // What a computer club has seen is kept, and it is what it judges by.
      final seen = league.knowledge['t7'] ?? {};
      expect(seen, isNotEmpty);
      final watched = league.teams
          .where((t) => t.id != 't7')
          .expand((t) => t.roster)
          .where((p) => seen.containsKey(p.id));
      expect(watched, isNotEmpty);
      for (final p in watched) {
        expect(league.reportOn('t7', p), isNotNull, reason: p.name);
      }
    });
  });
}
