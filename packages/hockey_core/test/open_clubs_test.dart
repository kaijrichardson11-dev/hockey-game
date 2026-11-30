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
      expect(mascotRows.where((m) => m['noLogo'] == true), isEmpty);
    });

    test('every mascot has a logo, so any of them can be chosen', () {
      expect(logoMascots, {for (final m in mascots) m.name});
      for (final m in mascots) {
        final league = League.create(secret: 'open-logo', openClubs: true);
        expect(league.builderProblem('t0', 'Aurora Bay', m.name), isNull,
            reason: m.name);
      }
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

    /// A new world as the server makes one: open clubs and a starting draft.
    League newWorld(String secret) =>
        League.create(secret: secret, openClubs: true, startingDraft: true);

    test('a new world waits to be started, with nothing counting down', () {
      final league = newWorld('lobby');
      expect(league.launched, isFalse);
      expect(league.roundKey, '1:lobby');
      expect(league.nextStartMs, isNull);
      league.claimBuilt('Aurora Bay', 'Royals');
      // Weeks go by, and neither the league nor the draft starts on its own.
      league.advanceTo(30 * 24 * hour);
      expect(league.launched, isFalse);
      expect(league.draft!.started, isFalse);
      expect(
          league.teams.where((t) => t.nickname == openClubName), hasLength(15));
    });

    test('every manager has to press Start league, and then the bots pick', () {
      final league = newWorld('lobby-start');
      league.claimBuilt('Aurora Bay', 'Royals');
      league.claimBuilt('Red Mesa', 'Hawks');
      final key = league.roundKey;
      league.play('t0', key);
      league.advanceTo(league.worldMs);
      expect(league.launched, isFalse, reason: 't1 has not pressed it');
      expect(() => league.play('t0', key), throwsArgumentError);
      // A manager who joins now has to press it too.
      league.claimBuilt('Frostholm', 'Rockets');
      league.play('t1', key);
      league.advanceTo(league.worldMs);
      expect(league.launched, isFalse, reason: 't2 has not pressed it');
      league.play('t2', key);
      league.advanceTo(league.worldMs + hour);

      expect(league.launched, isTrue);
      expect(league.ready, isEmpty);
      // The draft has not begun: it counts down a day from the start.
      expect(league.phase, SeasonPhase.draft);
      expect(league.draft!.started, isFalse);
      expect(league.nextSeasonStartMs, inInclusiveRange(24 * hour, 25 * hour));
      expect(league.roundKey, '1:draft');
      // Every club now has a city and a mascot from the managers' own pool.
      for (final t in league.teams) {
        expect(cities, contains(t.city), reason: t.id);
        final mascot = mascotNamed(t.nickname)!;
        expect(t.mascot, mascot.name);
        expect(t.color, mascot.primary);
        expect(t.abbreviation, clubCode(t.city, mascot));
      }
      for (final read in <Object Function(Team)>[
        (t) => t.city,
        (t) => t.nickname,
        (t) => t.abbreviation,
      ]) {
        expect(league.teams.map(read).toSet(), hasLength(league.teams.length));
      }
      expect(league.team('t0').name, 'Aurora Bay Royals');
      expect(league.team('t2').name, 'Frostholm Rockets');
      expect(league.news.map((n) => n.text),
          anyElement(startsWith('The league has started.')));

      // Pressing the old button again does nothing; Start the draft still works.
      expect(() => league.play('t0', key), throwsArgumentError);
      for (final id in ['t0', 't1', 't2']) {
        expect(league.draft!.started, isFalse);
        league.play(id, league.roundKey);
        league.advanceTo(league.worldMs);
      }
      expect(league.draft!.started, isTrue);
    });

    test('which clubs the bots become is random, and holds through a save', () {
      String names(String secret) {
        final league = newWorld(secret)..claimBuilt('Aurora Bay', 'Royals');
        league.play('t0', league.roundKey);
        league.advanceTo(league.worldMs);
        final back = League.fromState(league.toState(),
            secret: secret, resultFor: noResults);
        expect(back.launched, isTrue);
        expect(back.nextSeasonStartMs, league.nextSeasonStartMs);
        expect(back.teams.map((t) => t.name), league.teams.map((t) => t.name));
        return [for (final t in league.teams) t.name].join(', ');
      }

      expect(names('one'), isNot(names('two')));
    });

    test('a new league saved before the button waits for it, a day apart', () {
      final league = newWorld('lobby-old')..claimBuilt('Aurora Bay', 'Royals');
      // As the old rules saved it: no mention of a start, and 18 hour steps.
      final state = league.toState()..remove('launched');
      state['config'] = {
        ...state['config'] as Map,
        'interval': 18 * 60,
        'delay': 18 * 60,
      };
      final back = League.fromState(state,
          secret: 'lobby-old', resultFor: noResults);
      expect(back.launched, isFalse);
      expect(back.config.roundIntervalMinutes, 24 * 60);
      expect(back.config.firstRoundDelayMinutes, 24 * 60);
      back.advanceTo(back.worldMs + 40 * hour);
      expect(back.draft!.started, isFalse);
      // A draft that had already begun is not sent back to wait.
      (state['draft'] as Map)['started'] = true;
      expect(
          League.fromState(state, secret: 'lobby-old', resultFor: noResults)
              .launched,
          isTrue);
    });

    test('a season under way moves to a day apart when it is loaded', () {
      // As the old rules saved it, part way in: games 18 hours apart.
      final league = League.create(
          secret: 'mid-season',
          config: const LeagueConfig(
              roundIntervalMinutes: 18 * 60, firstRoundDelayMinutes: 18 * 60))
        ..claim('t0')
        ..advanceTo(3 * 18 * hour + hour);
      final next = league.currentRoundIndex;
      expect(next, greaterThan(0));
      final due = league.rounds[next].startMs;
      final results = {
        for (final r in league.rounds.take(next))
          for (final f in r.games) f.id: f.result!
      };
      MatchData stored(int season, String id) => results[id]!;
      final state = league.toState()..remove('launched');
      final back = League.fromState(state,
          secret: 'mid-season', resultFor: stored);
      expect(back.config.roundIntervalMinutes, 24 * 60);
      expect(back.currentRoundIndex, next);
      expect(back.rounds[next].startMs, due + 6 * hour);
      for (var i = next + 1; i < back.rounds.length; i++) {
        expect(back.rounds[i].startMs - back.rounds[i - 1].startMs, 24 * hour);
      }
      // Once saved again it is not moved a second time.
      final again = League.fromState(back.toState(),
          secret: 'mid-season', resultFor: stored);
      expect(again.rounds[next].startMs, due + 6 * hour);
    });

    test('games and every step between seasons are a day apart', () {
      expect(const LeagueConfig().roundInterval, 24 * hour);
      final league = League.create(secret: 'daily');
      expect(league.rounds.first.startMs, 24 * hour);
      for (var i = 1; i < league.rounds.length; i++) {
        expect(league.rounds[i].startMs - league.rounds[i - 1].startMs,
            24 * hour);
      }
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

