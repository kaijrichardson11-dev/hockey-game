part of 'league.dart';

/// Trades: checking them, computer clubs' answers and their own proposals, and
/// moving players, picks and money.
///
/// [proposeTrade] is the way in. [_swap] carries out every agreed trade, and is the
/// only place a completed trade is reported. How computer clubs value players is in
/// trades.dart.
extension LeagueTrading on League {
  /// Why [from] and [to] cannot make this trade right now, or null.
  String? _tradeProblem(Team from, Team to, List<String> give, List<String> get,
      {int cashGive = 0, int cashGet = 0}) {
    if (tradingClosed(phase, currentRoundIndex, _regularRounds)) {
      return tradingClosedMessage;
    }
    for (final club in [from, to]) {
      if (liveFixtureFor(club.id) != null) {
        return 'The ${club.name} are playing. Try again after the game.';
      }
    }
    return validateTrade(from, to, give, get, config.salaryCap, phase, pickBook,
        cashGive: cashGive, cashGet: cashGet);
  }

  List<Player> _playersIn(Team club, List<String> ids) => [
        for (final id in ids)
          if (PickRef.parse(id) == null) club.player(id)
      ];

  /// Why the computer club [to] will not take [get] from it for [give].
  String? _computerAnswer(Team from, Team to, List<String> give, List<String> get,
      {int cashGive = 0, int cashGet = 0}) {
    final leaving = _playersIn(to, get);
    final arriving = _playersIn(from, give);
    final result = tradeRoster(to, leaving, arriving).$1!;
    final cap = config.salaryCap;
    // Computer clubs never go over the cap.
    if ((!phase.seasonSpent &&
            result.payroll > math.max(cap, payroll(to))) ||
        result.nextSeason > math.max(cap, nextSeasonMinimum(to))) {
      return 'The ${to.name} turn it down. They have no room under the cap.';
    }
    final table = standings();
    double worth(List<String> ids) => ids.fold(0, (sum, id) {
          final pick = PickRef.parse(id);
          if (pick == null) return sum;
          return sum +
              pickValue(secret, to.id, pick,
                  yearsAway: pick.season - firstDraftSeason,
                  rank: table.indexWhere((t) => t.id == pick.originalId) + 1,
                  teamCount: teams.length);
        });
    return computerRefusal(
      secret,
      to,
      leaving,
      arriving,
      after: [
        for (final p in to.roster)
          if (!leaving.contains(p) && !result.released.contains(p)) p,
        ...arriving,
      ],
      estimate: (p) => _clubEstimate(to.id, p),
      // Money counts for much the same as a salary saving: see [cashPoints].
      picksOut: worth(get) + cashGet * cashPoints,
      picksIn: worth(give) + cashGive * cashPoints,
    );
  }

  /// What [teamId]'s scouts make of [p]: the middle of their estimate. Until a
  /// scout has watched someone, the club goes by what their contract suggests,
  /// or for a free agent, by what they earned before.
  double _clubEstimate(String teamId, Player p) {
    final report = reportOn(teamId, p);
    if (report != null) return report.mid.toDouble();
    return salaryGuess(
        p, freeAgents.contains(p) ? math.max(minSalary, p.previousSalary) : null);
  }

  /// Proposes sending [give] to [otherId] for [get]. A computer club answers at
  /// once; a manager has to accept. A refusal changes nothing, so there is no
  /// order to store.
  (Map<String, dynamic>?, TradeReply) proposeTrade(
      String teamId, String otherId, List<String> give, List<String> get,
      {int cashGive = 0, int cashGet = 0}) {
    if (!managed.contains(teamId)) {
      throw ArgumentError('Only a manager can trade.');
    }
    if (!teams.any((t) => t.id == otherId)) {
      throw ArgumentError('There is no such club.');
    }
    final from = team(teamId);
    final to = team(otherId);
    final problem = _tradeProblem(from, to, give, get,
        cashGive: cashGive, cashGet: cashGet);
    if (problem != null) throw ArgumentError(problem);
    final body = {
      'team': teamId,
      'other': otherId,
      'give': [...give],
      'get': [...get],
      'cashGive': cashGive,
      'cashGet': cashGet,
    };

    if (managed.contains(otherId)) {
      if (tradeOffers.where((o) => o.fromId == teamId).length >=
          maxOpenOffers) {
        throw ArgumentError(
            'You have $maxOpenOffers offers waiting. Withdraw one first.');
      }
      return (
        _order({'type': 'propose', ...body}),
        TradeReply(TradeOutcome.waiting,
            'Your offer was sent to the ${to.name}.'),
      );
    }
    final refusal = _computerAnswer(from, to, give, get,
        cashGive: cashGive, cashGet: cashGet);
    if (refusal != null) {
      return (null, TradeReply(TradeOutcome.refused, refusal));
    }
    return (
      _order({'type': 'swap', ...body}),
      TradeReply(TradeOutcome.done, 'The ${to.name} accept the trade.'),
    );
  }

  /// Accepts or declines an offer made to [teamId].
  Map<String, dynamic> answerTrade(String teamId, String offerId, bool accept) {
    final offer = tradeOffers.where((o) => o.id == offerId).firstOrNull;
    if (offer == null || offer.toId != teamId) {
      throw ArgumentError('That offer is no longer open.');
    }
    if (accept) {
      final problem = _tradeProblem(
          team(offer.fromId), team(offer.toId), offer.give, offer.get,
          cashGive: offer.cashGive, cashGet: offer.cashGet);
      if (problem != null) throw ArgumentError(problem);
    }
    return _order({
      'type': 'answer',
      'team': teamId,
      'offer': offerId,
      'accept': accept,
    });
  }

  Map<String, dynamic> cancelTrade(String teamId, String offerId) {
    if (!tradeOffers.any((o) => o.id == offerId && o.fromId == teamId)) {
      throw ArgumentError('That offer is no longer open.');
    }
    return _order({'type': 'cancel', 'team': teamId, 'offer': offerId});
  }

  /// At the close of [round], each computer club due to propose a trade looks
  /// for one. A deal with another computer club happens at once, if that club
  /// takes it, and is reported in the league news. A manager's club gets it as
  /// an offer to accept or decline. A club only asks for a better player in
  /// return for a weaker one, going by its scouts' view of them.
  ///
  /// They do it in the rounds before the deadline round, so that a manager
  /// always has a game's time to answer.
  void _botTrades(Round round, int closedAt) {
    final rounds = math.max(1, tradeDeadline(_regularRounds) - 1);
    for (final club in teams) {
      if (managed.contains(club.id)) continue;
      final due = botTradeRounds(secret, season, club.id, rounds);
      if (due.contains(round.index)) _proposeTrade(club, round.index, closedAt);
    }
  }

  /// [club] asks a few other clubs, in an order of its own, until one has a
  /// deal for it.
  void _proposeTrade(Team club, int roundIndex, int closedAt) {
    final order = [for (final t in teams) if (t.id != club.id) t];
    Rng.keyed(secret, 'bot-trade-target:$season:$roundIndex:${club.id}')
        .shuffle(order);
    for (final other in order.take(botTargetsTried)) {
      final deal = _botDeal(club, other);
      if (deal == null) continue;
      final (give, get, pick) = deal;
      final out = [give.id, if (pick != null) pick];
      final back = [get.id];
      if (managed.contains(other.id)) {
        tradeOffers.add(
            TradeOffer('o${_nextOffer++}', club.id, other.id, out, back));
        _post(closedAt, 'The ${club.name} have offered you a trade.', other.id,
            'trades');
      } else {
        _swap(club, other, out, back, closedAt);
      }
      return;
    }
  }

  /// A deal [club] would propose to [other]: one of [other]'s better players,
  /// for one of its own weaker ones in the same kind of position. It may add a
  /// draft pick, the least valuable first, to make the deal worth taking. A
  /// computer [other] has to take it too; a manager decides for their own club,
  /// so their offers always come with a pick.
  (Player, Player, String?)? _botDeal(Team club, Team other) {
    double rating(Player p) => _clubEstimate(club.id, p);
    final wanted = [...other.roster]
      ..sort((a, b) => rating(b).compareTo(rating(a)));
    // One pick a round: the latest draft of each, which is worth least.
    final held = pickBook.heldBy(club.id, draftRounds);
    final sweeteners = <String?>[];
    for (var round = draftRounds; round >= 1; round--) {
      final ofRound = [for (final p in held) if (p.round == round) p];
      if (ofRound.isNotEmpty) sweeteners.add(ofRound.last.id);
    }
    final extras = managed.contains(other.id)
        ? sweeteners
        : <String?>[null, ...sweeteners];
    for (final get in wanted.take(4)) {
      // The best of the club's own players who are still below [get], so the
      // other club's lineup loses as little as possible.
      final gives = [
        for (final p in club.roster)
          if (sameSpot(p, get) && rating(p) < rating(get)) p,
      ]..sort((a, b) => rating(b).compareTo(rating(a)));
      for (final give in gives.take(3)) {
        for (final pick in extras) {
          final out = [give.id, if (pick != null) pick];
          final back = [get.id];
          if (_tradeProblem(club, other, out, back) != null) continue;
          if (!managed.contains(other.id) &&
              _computerAnswer(club, other, out, back) != null) {
            continue;
          }
          return (give, get, pick);
        }
      }
    }
    return null;
  }

  void _swap(Team from, Team to, List<String> give, List<String> get, int timeMs,
      {int cashGive = 0, int cashGet = 0}) {
    final out = _playersIn(from, give);
    final back = _playersIn(to, get);
    // Both sides are worked out before anyone moves.
    final mine = tradeRoster(from, out, back).$1!;
    final theirs = tradeRoster(to, back, out).$1!;

    String describe(Team owner, List<String> ids) => [
          for (final id in ids)
            if (PickRef.parse(id) case final pick?)
              'their ${pickName(pick, (c) => team(c).name, owner.id)}'
            else
              owner.player(id).name
        ].join(', ');
    final sent = [
      describe(from, give),
      if (cashGive > 0) formatMoney(cashGive),
    ].where((s) => s.isNotEmpty).join(', ');
    final received = [
      describe(to, get),
      if (cashGet > 0) formatMoney(cashGet),
    ].where((s) => s.isNotEmpty).join(', ');
    from.operations.cashNet += cashGet - cashGive;
    to.operations.cashNet += cashGive - cashGet;

    for (final (ids, club) in [(give, to), (get, from)]) {
      for (final id in ids) {
        final pick = PickRef.parse(id);
        if (pick == null) continue;
        if (pick.originalId == club.id) {
          pickOwners.remove(id);
        } else {
          pickOwners[id] = club.id;
        }
      }
    }

    from.roster.removeWhere(out.contains);
    to.roster.removeWhere(back.contains);
    for (final (club, leaving, arriving, change) in [
      (from, out, back, mine),
      (to, back, out, theirs)
    ]) {
      for (final p in change.released) {
        club.roster.remove(p);
        _release(club, p);
        if (managed.contains(club.id)) {
          _post(
              timeMs,
              '${p.name} was released to make room.'
              '${_marketStillToClose ? '' : ' ${p.name} joins free agency when the season ends.'}',
              club.id);
        }
      }
      for (final p in arriving) {
        _freeNumber(club, p);
        p.contract.letGo = false;
        p.consecutiveStarts = 0;
        _freshStart(p);
        p.asking = askingTerms(secret, season, p, config.salaryCap);
        club.roster.add(p);
      }
      final newcomers = [...arriving];
      for (final position in change.callUps) {
        final callUp = _newCallUp(club, position);
        club.roster.add(callUp);
        newcomers.add(callUp);
        if (managed.contains(club.id)) {
          _post(timeMs, '${callUp.name} was called up to fill the roster.',
              club.id);
        }
      }
      club.roster.sort((a, b) => a.lastName.compareTo(b.lastName));
      // A newcomer steps into the place of a departing player like them.
      final places = [...leaving, ...change.released];
      final heirs = <String, String>{};
      for (final p in newcomers) {
        final old = places.where((x) => sameGroup(x.position, p.position));
        if (old.isEmpty) continue;
        heirs[old.first.id] = p.id;
        places.remove(old.first);
      }
      _reline(club, heirs);
    }

    // Every trade is reported to the league here, and only here.
    _post(
        timeMs,
        'Trade: the ${from.name} send $sent to the ${to.name} for '
        '$received.',
        null,
        'trades');
    _dropStaleOffers();
    for (final club in [from, to]) {
      _dropBidsThatNoLongerFit(club, timeMs);
    }
  }

  /// Before the game that is the trade deadline, every club is told. After it,
  /// offers still waiting are off, and trading stays closed until the playoffs
  /// are over. [currentRoundIndex] has just moved on.
  void _tradeDeadlineNews(int timeMs) {
    final deadline = tradeDeadline(_regularRounds);
    if (currentRoundIndex == deadline - 1) {
      _post(
          timeMs,
          'The trade deadline is after the next game. Trading then closes '
          'until the playoffs are over.',
          null,
          'trades');
    }
    if (currentRoundIndex != deadline) return;
    for (final o in tradeOffers) {
      for (final (id, other) in [(o.fromId, o.toId), (o.toId, o.fromId)]) {
        if (managed.contains(id)) {
          _post(
              timeMs,
              'The trade deadline has passed, so your trade talks with the '
              '${team(other).name} are off.',
              id,
              'trades');
        }
      }
    }
    tradeOffers.clear();
    _post(timeMs, tradingClosedMessage, null, 'trades');
  }

  /// Offers naming someone or something that has moved can never be accepted.
  void _dropStaleOffers() {
    final book = pickBook;
    bool holds(String teamId, String id) {
      final pick = PickRef.parse(id);
      return pick == null
          ? team(teamId).maybePlayer(id) != null
          : book.tradable(pick, draftRounds) && book.ownerOf(pick) == teamId;
    }

    tradeOffers.removeWhere((o) =>
        !o.give.every((id) => holds(o.fromId, id)) ||
        !o.get.every((id) => holds(o.toId, id)));
  }
}
