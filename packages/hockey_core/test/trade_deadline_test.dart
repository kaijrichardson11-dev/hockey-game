// The trade deadline: trading closes three quarters of the way through the
// regular season, and opens again when the playoffs are over.
import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'reports_test.dart' show playRounds, viewOf;

/// A player of [from]'s and one of [to]'s in the same position on nearly the
/// same pay, so trading one for the other fits under both caps.
(Player, Player) evenPair(League league, String from, String to) {
  final pairs = [
    for (final a in league.team(from).roster)
      for (final b in league.team(to).roster)
        if (a.position == b.position) (a, b)
  ]..sort((x, y) =>
      (x.$1.contract.salary - x.$2.contract.salary).abs() -
      (y.$1.contract.salary - y.$2.contract.salary).abs());
  return pairs.first;
}

final _closed = throwsA(isA<ArgumentError>()
    .having((e) => e.message, 'message', tradingClosedMessage));

void main() {
  test('the deadline is three quarters of the way through the season', () {
    expect(tradeDeadline(22), 17);
    expect(tradeDeadline(15), 11);
    expect(tradingClosed(SeasonPhase.regular, 16, 22), isFalse);
    expect(tradingClosed(SeasonPhase.regular, 17, 22), isTrue);
    expect(tradingClosed(SeasonPhase.playoffs, 0, 22), isTrue);
    for (final phase in [
      SeasonPhase.draft,
      SeasonPhase.offseason,
      SeasonPhase.freeAgency,
      SeasonPhase.finalCuts,
    ]) {
      expect(tradingClosed(phase, 30, 22), isFalse, reason: phase.name);
    }
  });

  test('clubs are warned, offers end at the deadline, and trading opens after '
      'the playoffs', () {
    final league = League.create(secret: 'deadline')
      ..claim('t0')
      ..claim('t1');
    final deadline = tradeDeadline(league.config.regularGames);
    expect(deadline, 17);

    playRounds(league, deadline - 1);
    final warning = league.news.where((n) =>
        n.teamId == null && n.text.startsWith('The trade deadline is after'));
    expect(warning, hasLength(1));
    expect(warning.single.link, 'trades');

    // An offer can still go out before the deadline game.
    final (mine, theirs) = evenPair(league, 't1', 't0');
    league.proposeTrade('t1', 't0', [mine.id], [theirs.id]);
    expect(league.tradeOffers.where((o) => o.fromId == 't1'), hasLength(1));

    playRounds(league, deadline);
    expect(league.tradeOffers, isEmpty);
    for (final id in ['t0', 't1']) {
      expect(
          league.news.any((n) =>
              n.teamId == id && n.text.contains('your trade talks with the')),
          isTrue,
          reason: id);
    }
    final closedAt = league.news
        .singleWhere(
            (n) => n.teamId == null && n.text == tradingClosedMessage)
        .timeMs;
    expect(() => league.proposeTrade('t1', 't0', [mine.id], [theirs.id]),
        _closed);
    // A trade with a computer club is closed too.
    final (a, b) = evenPair(league, 't0', 't5');
    expect(() => league.proposeTrade('t0', 't5', [a.id], [b.id]), _closed);
    // The app works it out the same way.
    final view = viewOf(league, 't0');
    expect(
        tradingClosed(
            view.phase, view.currentRoundIndex, view.config.regularGames),
        isTrue);

    while (league.phase == SeasonPhase.regular) {
      league.advanceTo(league.worldMs + 18 * hour);
    }
    expect(league.phase, SeasonPhase.playoffs);
    expect(() => league.proposeTrade('t0', 't5', [a.id], [b.id]), _closed);

    // Computer clubs made every trade of theirs before the deadline.
    final trades = [
      for (final n in league.news)
        if (n.teamId == null && n.text.startsWith('Trade: ')) n
    ];
    expect(trades, isNotEmpty);
    expect(trades.map((n) => n.timeMs), everyElement(lessThan(closedAt)));

    while (league.phase == SeasonPhase.playoffs) {
      league.advanceTo(league.worldMs + 18 * hour);
    }
    expect(
        tradingClosed(
            league.phase, league.currentRoundIndex, league.config.regularGames),
        isFalse);
    final (c, d) = evenPair(league, 't1', 't0');
    try {
      league.proposeTrade('t1', 't0', [c.id], [d.id]);
    } on ArgumentError catch (e) {
      // Anything else may stand in the way, such as next season's cap, but not
      // the deadline.
      expect(e.message, isNot(tradingClosedMessage));
    }
  });
}
