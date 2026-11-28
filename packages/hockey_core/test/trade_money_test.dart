// Money in trades: budgets pay for it, and the computer clubs weigh it.
import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;
import 'management_test.dart' show findTrade;

void main() {
  test('a manager cannot give more money than the budget has left', () {
    final league = newLeague('money-afford');
    final left = league.team('t0').operations.left;
    final (give, get) = findTrade(league, 't1', TradeOutcome.done);
    expect(
        () => league.proposeTrade('t0', 't1', [give], [get],
            cashGive: left + 1),
        throwsArgumentError);
  });

  test('money beyond the limits is refused', () {
    final league = newLeague('money-limit');
    final (give, get) = findTrade(league, 't1', TradeOutcome.done);
    expect(
        () => league.proposeTrade('t0', 't1', [give], [get],
            cashGive: maxTradeCash + 1),
        throwsArgumentError);
    expect(
        () => league.proposeTrade('t0', 't1', [give], [get], cashGive: -5),
        throwsArgumentError);
  });

  test('a trade the computer accepts moves the money both ways', () {
    final league = newLeague('money-moves');
    final (give, get) = findTrade(league, 't1', TradeOutcome.done);
    final before = league.team('t0').operations.left;

    // Money only makes the offer better for the computer club.
    final (_, reply) = league.proposeTrade('t0', 't1', [give], [get],
        cashGive: 500);
    expect(reply.outcome, TradeOutcome.done);
    expect(league.team('t0').operations.cashNet, -500);
    expect(league.team('t1').operations.cashNet, 500);
    expect(league.team('t0').operations.left, before - 500);
  });

  test('money alone can stand for one side of a trade', () {
    final league = newLeague('money-alone');
    final player = league.team('t1').roster.last;
    // Nothing offered but money: the computer club decides, and no rule breaks.
    final (_, reply) = league.proposeTrade('t0', 't1', [], [player.id],
        cashGive: 300);
    expect(reply.outcome, anyOf(TradeOutcome.done, TradeOutcome.refused));
  });
}
