// Computer clubs proposing trades, and the facilities that no longer cost money.
import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/league/trades.dart'
    show botTradeRounds, maxBotTrades, minBotTrades;
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague, finishSeason, openFreeAgency;
import 'reports_test.dart' show playRounds;

void main() {
  test('computer clubs aim for one to three trades a season, two on average',
      () {
    var total = 0;
    var clubs = 0;
    for (var season = 1; season <= 100; season++) {
      for (var i = 0; i < 16; i++) {
        final due = botTradeRounds('aims', season, 'c$i', 15);
        expect(due.length, inInclusiveRange(minBotTrades, maxBotTrades));
        expect(due, everyElement(inInclusiveRange(0, 14)));
        // One proposal in each stretch of the season, so they come in order.
        for (var k = 1; k < due.length; k++) {
          expect(due[k], greaterThan(due[k - 1]));
        }
        total += due.length;
        clubs++;
      }
    }
    expect(total / clubs, closeTo(2, 0.1));
  });

  test('a season of computer trades: clubs deal with each other, and offer '
      'the manager a few', () {
    final league = newLeague('bot-trades');
    final managed = league.team('t0').name;
    final seen = <Object>{};
    final completed = <String, int>{};
    const report = 'Trade: the ';
    for (var r = 1; r <= league.config.regularGames; r++) {
      playRounds(league, r);
      for (final n in league.news) {
        if (!seen.add(n)) continue;
        final text = n.text;
        // Nothing else announces a trade, so each is reported exactly once.
        expect(text.startsWith('The ') && text.contains(' traded '), isFalse,
            reason: text);
        if (text.startsWith(report)) {
          expect(n.teamId, isNull);
          expect(n.link, 'trades');
          final club = text.substring(report.length, text.indexOf(' send '));
          completed[club] = (completed[club] ?? 0) + 1;
          // A deal with the manager's club is only ever an offer.
          expect(text, isNot(contains(' to the $managed for ')));
        }
      }
    }
    // No two reports are of the same deal.
    final reports = [
      for (final n in seen.cast<NewsItem>())
        if (n.text.startsWith(report)) n.text
    ];
    expect(reports.toSet(), hasLength(reports.length));

    final done = completed.values.fold(0, (a, b) => a + b);
    expect(done, greaterThan(0));
    // Each club aims for one to three, so none can complete more than that.
    expect(completed.values, everyElement(lessThanOrEqualTo(maxBotTrades)));
    // Averaged over the computer clubs, that is about one to three a season.
    expect(done / (league.teams.length - 1), greaterThanOrEqualTo(1));

    for (final offer in league.tradeOffers) {
      expect(offer.toId, 't0');
      expect(offer.fromId, isNot('t0'));
    }
  });

  test('the training and medical centres cost nothing to run', () {
    final league = newLeague('upkeep');
    final ops = league.team('t0').operations;
    ops.levels[Facility.training] = 5;
    ops.levels[Facility.medical] = 5;
    finishSeason(league);
    openFreeAgency(league);
    expect(ops.upgradeSpent, 0);
    expect(ops.spent, ops.wagesSpent);
    expect(ops.left, ops.allowance - ops.wagesSpent);
  });

  test('a save from before upkeep was removed still loads its upgrades', () {
    final ops = Operations.fromJson({
      'allowance': 6000,
      'levels': {'arena': 1, 'training': 2, 'medical': 1},
      'staff': <Object>[],
      'spent': [1200, 300, 900],
      'cash': 0,
    });
    expect(ops.wagesSpent, 1200);
    expect(ops.upgradeSpent, 900);
    expect(ops.spent, 2100);
    expect(ops.toJson()['spent'], [1200, 900]);
  });
}
