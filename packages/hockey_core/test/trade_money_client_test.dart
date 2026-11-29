// The app cannot see another club's budget, so it skips that check and leaves
// it to the server.
import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;
import 'management_test.dart' show findTrade;

void main() {
  test('money from a club is refused only when its budget is checked', () {
    final league = newLeague('money-client');
    final (give, get) = findTrade(league, 't1', TradeOutcome.done);
    final from = league.team('t0');
    final to = league.team('t1');
    // More than the other club has left.
    final ask = to.operations.left + 1;
    expect(ask, lessThanOrEqualTo(maxTradeCash),
        reason: 'the test needs a sum that fits the limit');

    final checked = validateTrade(from, to, [give], [get],
        league.config.salaryCap, league.phase, league.pickBook,
        cashGet: ask);
    expect(checked, contains('cannot afford'));

    final unchecked = validateTrade(from, to, [give], [get],
        league.config.salaryCap, league.phase, league.pickBook,
        cashGet: ask, partnerBudget: false);
    expect(unchecked, isNot(contains('cannot afford')));
  });
}
