// Game reviews, the weekly newsletter and two extra forwards.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;

void playRounds(League league, int rounds) {
  while (league.currentRoundIndex < rounds) {
    league.advanceTo(league.worldMs + 18 * hour);
  }
}

LeagueView viewOf(League league, String team) => LeagueView.fromJson(
    jsonDecode(jsonEncode(publicLeague(league, team, const {})))
        as Map<String, dynamic>);

void main() {
  test('clubs carry 24 players: 13 forwards, 9 defensemen and 2 goalies', () {
    for (final t in newLeague().teams) {
      expect(t.roster, hasLength(24));
      expect(t.roster.where((p) => p.position.isForward), hasLength(13));
      expect(t.roster.where((p) => p.position == Position.d), hasLength(9));
      expect(t.roster.where((p) => p.position == Position.g), hasLength(2));
      expect(t.plan.forwardLines, hasLength(3));
    }
  });

  test('an older world is cut to the new squads, the same every time', () {
    final league = newLeague('big');
    final state =
        jsonDecode(jsonEncode(league.toState())) as Map<String, dynamic>
          ..['rosterSize'] = 27
          ..remove('squadShape');
    var added = 0;
    for (final t in (state['teams'] as List).cast<Map>()) {
      final roster = (t['roster'] as List).cast<Map>();
      final ratings = (t['ratings'] as Map).cast<String, dynamic>();
      // Two more forwards and a third goalie, and a fourth forward line.
      // Back then there were eight defensemen too.
      final eighth = roster.firstWhere((p) =>
          p['pos'] == 'd' &&
          !jsonEncode(t['plan']).contains(p['id'] as String));
      eighth['pos'] = 'lw';
      eighth['role'] = 'grinder';
      for (final p in [
        roster.firstWhere((p) => p['pos'] == 'lw'),
        roster.firstWhere((p) => p['pos'] == 'rw'),
        roster.firstWhere((p) => p['pos'] == 'g'),
      ]) {
        final id = 'extra${added++}';
        roster.add({...p.cast<String, dynamic>(), 'id': id, 'number': 99});
        ratings[id] = ratings[p['id']];
      }
      final plan = (t['plan'] as Map);
      final lines = plan['f'] as List;
      lines.add([...lines.first as List]);
      (plan['tactics'] as Map)['shadowLine'] = 3;
      (plan['auto'] as Map)['rest'] = 60;
    }
    League load() => League.fromState(
        jsonDecode(jsonEncode(state)) as Map<String, dynamic>,
        secret: league.secret,
        resultFor: (season, id) => throw StateError('none'));
    final loaded = load();
    for (final t in loaded.teams) {
      expect(t.roster, hasLength(24), reason: t.name);
      expect(t.roster.where((p) => p.position.isForward), hasLength(13));
      expect(t.roster.where((p) => p.position == Position.d), hasLength(9));
      expect(t.roster.where((p) => p.position == Position.g), hasLength(2));
      expect(t.plan.forwardLines, hasLength(3));
      expect(t.plan.tactics.shadowLine, 2);
      expect(t.plan.automation.restBelowCondition, 50);
      expect(validatePlan(t, t.plan), isNull, reason: t.name);
    }
    expect(loaded.newsFor('t0').any((n) => n.text.contains('Released at no cost')),
        isTrue);
    expect(jsonEncode(load().toState()), jsonEncode(loaded.toState()));
    playRounds(loaded, 2);
  });

  test('each game is reviewed, briefly, with what it took out of people', () {
    final league = newLeague('review');
    playRounds(league, 12);
    final reviews = league.reviews['t0']!;
    expect(reviews, hasLength(12));
    var praised = 0, advised = 0, tales = 0;
    for (final r in reviews) {
      expect(r.headline, matches(RegExp(r'^(Won|Lost) \d+-\d+')));
      // A short review, not everything that happened.
      expect(r.good.length, lessThanOrEqualTo(3));
      // Always three things to work on, and none said twice.
      expect(r.improve.toSet(), hasLength(3), reason: r.headline);
      expect(r.lineNotes, hasLength(6));
      expect(r.best, hasLength(3));
      expect(r.stories.length, lessThanOrEqualTo(3));
      praised += r.good.length;
      advised += r.improve.length;
      tales += r.stories.length;
      expect(r.fatigue.length, greaterThanOrEqualTo(16));
      // Nobody both played and rested.
      final played = {for (final f in r.fatigue) f.playerId};
      expect(r.rested, isNotEmpty);
      for (final f in r.rested) {
        expect(played, isNot(contains(f.playerId)));
        expect(f.byNextGame, greaterThanOrEqualTo(f.condition));
        expect(f.saved, greaterThan(0));
      }
      for (final f in r.fatigue) {
        expect(f.after, lessThanOrEqualTo(f.before), reason: f.name);
      }
      expect(r.fatigue.any((f) => f.after < f.before - 5), isTrue);
      final worn = [for (final f in r.fatigue) f.after];
      expect(worn, [...worn]..sort());
    }
    expect(praised, greaterThan(12));
    expect(advised, greaterThan(8));
    // Storylines are only for the unusual, so some stretches have few.
    expect(tales, greaterThan(0));
    expect(
        league.newsFor('t0').any(
            (n) => n.link == 'game:${reviews.first.fixtureId}'),
        isTrue);
  });

  test('reviews are private to the club', () {
    final league = newLeague('mine')..claim('t1');
    playRounds(league, 2);
    final first = viewOf(league, 't0');
    expect(first.reviews, hasLength(2));
    final theirs = {for (final r in league.reviews['t1']!) r.headline};
    final wire = jsonEncode(publicLeague(league, 't2', const {}));
    expect((jsonDecode(wire) as Map)['reviews'], isEmpty);
    for (final headline in theirs) {
      expect(jsonEncode(publicLeague(league, 't0', const {})['reviews']),
          isNot(contains(headline)));
    }
  });

  test('a newsletter every five rounds tells three to five stories', () {
    final league = newLeague('weekly');
    playRounds(league, 15);
    final issues = league
        .newsFor('t0')
        .where((n) => n.text.startsWith('Weekly newsletter'))
        .toList();
    expect(issues, hasLength(3));
    for (final issue in issues) {
      expect(issue.teamId, isNull);
      expect(issue.lines.length, inInclusiveRange(3, 5), reason: issue.text);
      expect(issue.lines.toSet(), hasLength(issue.lines.length));
    }
    // Weeks differ from one another.
    expect({for (final i in issues) i.lines.join()}.length, issues.length);
    final seen = viewOf(league, 't0')
        .news
        .firstWhere((n) => n.text.startsWith('Weekly'));
    expect(seen.lines, isNotEmpty);
  });

  test('reviews and newsletters survive a restore', () {
    final league = newLeague('keep-reports');
    final results = <String, String>{};
    late String checkpoint;
    void save() => checkpoint = jsonEncode(league.toState());
    save();
    league.onCheckpoint = save;
    league.onGameFinished = (season, round, f) =>
        results['$season/${f.id}'] = jsonEncode(f.result!.toJson());
    for (final rounds in [3, 5, 8, 11]) {
      playRounds(league, rounds);
      final copy = League.fromState(
        jsonDecode(checkpoint) as Map<String, dynamic>,
        secret: league.secret,
        resultFor: (season, id) => MatchData.fromJson(
            jsonDecode(results['$season/$id']!) as Map<String, dynamic>),
      )..advanceTo(league.worldMs);
      expect(jsonEncode(copy.toState()), jsonEncode(league.toState()),
          reason: 'after $rounds rounds');
    }
  });
}
