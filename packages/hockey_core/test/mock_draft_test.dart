// The debug mock draft, and how good a draft class is.
import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;
import 'draft_test.dart' show finishDraft, reachDraft, startDraft;

void main() {
  test('a mock draft gives every club one pick in each round', () {
    final league = newLeague('mock-order');
    reachDraft(league);
    league.startMockDraft('t0');
    final draft = league.draft!;
    expect(draft.mock, isTrue);
    expect(draft.order, hasLength(league.teams.length * draftRounds));
    for (var round = 0; round < draftRounds; round++) {
      final picks = draft.order.sublist(round * league.teams.length,
          (round + 1) * league.teams.length);
      expect(picks.toSet(), {for (final t in league.teams) t.id},
          reason: 'round ${round + 1}');
    }
  });

  test('most of a mock class is already scouted by the managers', () {
    final league = newLeague('mock-scouted');
    reachDraft(league);
    league.startMockDraft('t0');
    final scouted = league.prospects
        .where((p) => league.reportOn('t0', p.player) != null)
        .length;
    expect(scouted / league.prospects.length, inInclusiveRange(.7, .95));
  });

  test('a mock draft runs to the end, and each club picks once a round', () {
    final league = newLeague('mock-run');
    reachDraft(league);
    league.startMockDraft('t0');
    startDraft(league);
    finishDraft(league);
    final picks = league.draft!.picks;
    expect(picks, hasLength(league.teams.length * draftRounds));
    for (final t in league.teams) {
      expect(picks.where((p) => p.teamId == t.id), hasLength(draftRounds),
          reason: t.name);
    }
  });

  test('a draft class starts with a few in the 70s and 80s, and falls away',
      () {
    final league = newLeague('class-curve');
    final overalls = [for (final p in league.prospects) p.player.overall]
      ..sort((a, b) => b.compareTo(a));
    expect(overalls.first, greaterThanOrEqualTo(70));
    final high = overalls.where((o) => o >= 70).length;
    expect(high, inInclusiveRange(4, 14), reason: 'a few, not most');
    // The last of the three rounds: most are in the 50s.
    final late = overalls.sublist(overalls.length - 32);
    final fifties = late.where((o) => o >= 50 && o < 60).length;
    expect(fifties / late.length, greaterThan(.6), reason: '$late');
  });
}
