import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

void main() {
  group('open clubs', () {
    test('a new league starts with unnamed clubs and every mascot to choose',
        () {
      final league = League.create(secret: 'open-start', openClubs: true);
      for (final t in league.teams) {
        expect(t.nickname, openClubName);
      }
      final options = league.builderOptions();
      final mascotRows = [
        for (final m in options['mascots'] as List) m as Map,
      ];
      expect(mascotRows, hasLength(32));
      final noLogo = mascotRows.where((m) => m['noLogo'] == true);
      expect(noLogo.map((m) => m['name']).toSet(),
          isNot(contains('Avalanche')));
      expect(noLogo, hasLength(32 - logoMascots.length));
    });

    test('a mascot with no logo cannot be chosen yet', () {
      final league = League.create(secret: 'open-nologo', openClubs: true);
      expect(() => league.claimBuilt('Aurora Bay', 'Rockets'),
          throwsArgumentError);
      expect(league.builderProblem('t0', 'Aurora Bay', 'Rockets'),
          'The Rockets have no mascot yet.');
    });

    test('bots take the mascots nobody picked when the first round opens', () {
      final league = League.create(secret: 'open-bots', openClubs: true);
      league.claimBuilt('Aurora Bay', 'Royals');
      expect(league.team('t0').nickname, 'Royals');
      league.advanceTo(league.config.firstRoundDelayMinutes * minute + minute);

      final names = [for (final t in league.teams) t.nickname];
      expect(names.where((n) => n == openClubName), isEmpty);
      expect(names.toSet(), hasLength(league.teams.length));
      expect(names.every(logoMascots.contains), isTrue);
      final codes = [for (final t in league.teams) t.abbreviation];
      expect(codes.toSet(), hasLength(league.teams.length));
      final cities = [for (final t in league.teams) t.city];
      expect(cities.toSet(), hasLength(league.teams.length));
      // The manager keeps their own club.
      expect(league.team('t0').nickname, 'Royals');
    });

    test('a league saved as open stays open, and an old one is not', () {
      final open = League.create(secret: 'open-save', openClubs: true);
      final back = League.fromState(open.toState(), secret: 'open-save', resultFor: noResults);
      expect(back.openClubs, isTrue);
      final old = League.create(secret: 'old-save');
      expect(League.fromState(old.toState(), secret: 'old-save', resultFor: noResults).openClubs,
          isFalse);
    });
  });
}

MatchData noResults(int season, String fixtureId) =>
    throw StateError('no finished games in $fixtureId');

