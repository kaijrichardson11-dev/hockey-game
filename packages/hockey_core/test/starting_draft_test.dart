// The starting draft of a new world, the scouting it is held with, the MVP
// award, and how computer clubs pick.
import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/league/scouting.dart'
    show autoPickScore, startingCoverage;
import 'package:test/test.dart';

import 'contracts_test.dart' show finishSeason, newLeague;
import 'draft_test.dart' show hireFor;
import 'reports_test.dart' show playRounds;

/// A new world, with no clubs claimed yet, so every club is a computer club.
League newWorld(String secret) =>
    League.create(secret: secret, startingDraft: true);

void main() {
  test('a new world starts with a draft of twice the usual prospects', () {
    final league = newWorld('start');
    expect(league.phase, SeasonPhase.draft);
    final draft = league.draft!;
    expect(draft.starting, isTrue);
    expect(draft.started, isFalse);
    // Six leagues of sixteen, twice over.
    expect(league.prospects, hasLength(2 * 6 * 16));
  });

  test('each round every club picks once, and the order snakes', () {
    final league = newWorld('order');
    final order = league.draft!.order;
    final ids = [for (final t in league.teams) t.id];
    expect(order, hasLength(startingDraftRounds * ids.length));
    List<String> round(int r) =>
        order.sublist(r * ids.length, (r + 1) * ids.length);
    final first = round(0);
    // The first round is shuffled, and holds each club once.
    expect(first, unorderedEquals(ids));
    expect(first.join(','), isNot(ids.join(',')));
    for (var r = 1; r < startingDraftRounds; r++) {
      expect(round(r), r.isEven ? first : first.reversed.toList(),
          reason: 'round ${r + 1}');
    }
    // First in one round is last in the next.
    expect(round(1).last, first.first);
    expect(round(1).first, first.last);
    // So over each pair of rounds, every club's two places add up the same.
    for (final id in ids) {
      expect(first.indexOf(id) + round(1).indexOf(id), ids.length - 1,
          reason: id);
    }
  });

  test('a starting draft saved before the snake takes it, until it begins', () {
    final league = newWorld('resnake');
    final snake = [...league.draft!.order];
    League reload(League from) => League.fromState(from.toState(),
        secret: 'resnake',
        resultFor: (_, id) => throw StateError('no games yet: $id'));
    // As saved by the old rules: some other order, not yet started.
    final state = league.toState();
    final old = [...snake]..sort();
    (state['draft'] as Map)['order'] = old;
    final waiting = League.fromState(state,
        secret: 'resnake',
        resultFor: (_, id) => throw StateError('no games yet: $id'));
    expect(waiting.draft!.order, snake);
    expect(reload(waiting).draft!.order, snake);
    // Once it has begun, the order it began with stays.
    (state['draft'] as Map)['order'] = old;
    (state['draft'] as Map)['started'] = true;
    final begun = League.fromState(state,
        secret: 'resnake',
        resultFor: (_, id) => throw StateError('no games yet: $id'));
    expect(begun.draft!.order, old);
  });

  test('each club knows two minor leagues well, two okay and two badly', () {
    for (final t in newWorld('coverage').teams) {
      final stars = startingCoverage('coverage', t.id);
      expect(stars, hasLength(6));
      expect(stars.where((s) => s == 5), hasLength(2));
      expect(stars.where((s) => s == 3), hasLength(2));
      expect(stars.where((s) => s == 1), hasLength(2));
    }
    // Which leagues they are is random: not every club has the same ones.
    final shapes = {
      for (final t in newWorld('coverage').teams)
        startingCoverage('coverage', t.id).join(','),
    };
    expect(shapes.length, greaterThan(1));
  });

  test('every club has a report on every prospect before the draft', () {
    final league = newWorld('reports');
    for (final t in league.teams) {
      for (final x in league.prospects) {
        expect(league.reportOn(t.id, x.player), isNotNull,
            reason: '${t.id} on ${x.id}');
      }
    }
  });

  test('the draft runs to a season, with six picks for each club', () {
    final league = newWorld('run');
    while (league.phase == SeasonPhase.draft) {
      league.advanceTo(league.nextSeasonStartMs);
    }
    expect(league.phase, SeasonPhase.regular);
    expect(league.season, 1);
    expect(league.rounds, hasLength(league.config.regularGames));
    expect(league.draft!.picks, hasLength(2 * 3 * league.teams.length));
    for (final t in league.teams) {
      final picked = league.draft!.picks.where((p) => p.teamId == t.id);
      expect(picked, hasLength(6), reason: t.id);
      // The club keeps its picks, and its prospects arrive with them.
      expect(t.prospects.length, greaterThanOrEqualTo(6), reason: t.id);
    }
  });

  test('computer clubs pick the prospect their scouts rate highest', () {
    final league = newWorld('picks');
    while (league.phase == SeasonPhase.draft) {
      league.advanceTo(league.nextSeasonStartMs);
    }
    final picks = league.draft!.picks;
    // Everyone chosen after pick i was on the board for pick i. Each club's
    // pick must score at least as well, by its own scouts, as any of those.
    for (var i = 0; i < picks.length; i++) {
      final club = picks[i].teamId;
      double score(String playerId) {
        final player = [
          for (final t in league.teams) ...[...t.roster, ...t.prospects],
        ].firstWhere((p) => p.id == playerId);
        return autoPickScore(
            Prospect(player, 0, ''), league.reportOn(club, player));
      }

      final mine = score(picks[i].playerId);
      for (var j = i + 1; j < picks.length; j++) {
        expect(score(picks[j].playerId), lessThanOrEqualTo(mine),
            reason: 'pick ${i + 1} by $club against pick ${j + 1}');
      }
    }
  });

  test('a single look shows trade flags, so trade targets can appear', () {
    var flagged = 0;
    for (final seed in ['targets', 'targets2', 'targets3']) {
      final league = newLeague(seed);
      hireFor(league, ScoutTask.league, stars: 4);
      hireFor(league, ScoutTask.league, stars: 3);
      playRounds(league, 8);
      for (final t in league.teams) {
        if (t.id == 't0') continue;
        for (final p in t.roster) {
          final r = league.reportOn('t0', p);
          if (r != null && (r.mightMove || r.shortOfIceTime || r.goodValue)) {
            flagged++;
          }
        }
      }
    }
    expect(flagged, greaterThan(0));
  });

  test('the most valuable player is the skater with the most assists', () {
    final league = newLeague('mvp');
    finishSeason(league);
    final award = league.awards
        .lastWhere((a) => a.title == 'Most valuable player');
    final skaters = [
      for (final t in league.teams)
        for (final p in t.roster)
          if (p.position != Position.g && p.season.gp > 0) p,
    ];
    final most = skaters.map((p) => p.season.assists).reduce((a, b) => a > b ? a : b);
    final winner = skaters.firstWhere((p) => p.id == award.playerId);
    expect(winner.season.assists, most);
  });
}
