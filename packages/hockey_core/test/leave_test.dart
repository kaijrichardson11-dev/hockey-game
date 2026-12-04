import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

void main() {
  group('a manager leaves', () {
    test('the computer runs the club, with staff, scouts and lines', () {
      final league = League.create(secret: 'leave')..claim('t0');
      final club = league.team('t0');
      // A new manager starts with no staff and no scouts.
      expect(club.operations.staff, isEmpty);
      expect(club.operations.scouts, isEmpty);

      league.leave('t0');
      expect(league.managed, isNot(contains('t0')));
      expect(club.operations.staff, isNotEmpty);
      expect(club.operations.scouts, isNotEmpty);
      final dressed = {
        ...club.plan.forwardLines.expand((l) => l),
        ...club.plan.defensePairs.expand((l) => l),
      };
      // Three forward lines and three defense pairs.
      expect(dressed, hasLength(15));
      expect(
          league.news.any((n) =>
              n.teamId == null && n.text.contains('The computer runs them')),
          isTrue);
      expect(() => league.leave('t0'), throwsArgumentError);
    });

    test('trade talks with the club end, and the other manager hears', () {
      final league = League.create(secret: 'leave-trade')
        ..claim('t0')
        ..claim('t1');
      // Two players in the same position on nearly the same pay, so the trade
      // fits under both caps.
      final pairs = [
        for (final a in league.team('t1').roster)
          for (final b in league.team('t0').roster)
            if (a.position == b.position) (a, b)
      ]..sort((x, y) =>
          (x.$1.contract.salary - x.$2.contract.salary).abs() -
          (y.$1.contract.salary - y.$2.contract.salary).abs());
      final (mine, theirs) = pairs.first;
      league.proposeTrade('t1', 't0', [mine.id], [theirs.id]);
      expect(league.tradeOffers, hasLength(1));

      league.leave('t0');
      expect(league.tradeOffers, isEmpty);
      expect(
          league.news.any((n) =>
              n.teamId == 't1' && n.text.contains('trade talks with them')),
          isTrue);
    });

    test('a round that was waiting only for them starts', () {
      final league = League.create(secret: 'leave-ready')
        ..claim('t0')
        ..claim('t1');
      final round = league.currentRound!;
      final due = round.startMs;
      league.play('t0', league.roundKey);
      expect(round.startMs, due, reason: 't1 has not asked yet');

      league.leave('t1');
      expect(round.startMs, league.worldMs);
    });

    test('nothing starts early when nobody was waiting', () {
      final league = League.create(secret: 'leave-idle')
        ..claim('t0')
        ..claim('t1');
      final due = league.currentRound!.startMs;
      league.leave('t1');
      expect(league.currentRound!.startMs, due);
    });

    test('the stored order replays to the same league', () {
      const secret = 'leave-replay';
      final league = League.create(secret: secret)
        ..claim('t0')
        ..claim('t1');
      final before = league.toState();
      final order = league.leave('t0');

      final again = League.fromState(
          jsonDecode(jsonEncode(before)) as Map<String, dynamic>,
          secret: secret,
          resultFor: (_, __) => throw StateError('no games yet'));
      again.advanceTo(order['t'] as int);
      again.applyCommand(order);
      expect(jsonEncode(again.toState()), jsonEncode(league.toState()));
    });
  });
}
