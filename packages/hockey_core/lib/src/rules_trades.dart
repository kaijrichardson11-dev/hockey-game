part of 'rules.dart';

// Trades and call-ups: what each does to a roster, and whether it is allowed. The
// app and the server use the same checks.

/// The most players and picks either club may send in one trade.
const maxTradePlayers = 5;

/// How many unanswered offers a manager may have out at once.
const maxOpenOffers = 5;

/// How many regular-season games are played before trading closes: about three
/// quarters of the season, so 17 of 22.
int tradeDeadline(int regularGames) => (regularGames * 3 / 4).round();

/// Whether trading is closed: from the trade deadline until the playoffs are
/// over. [roundIndex] is the round being played, or the next one to be played.
bool tradingClosed(SeasonPhase phase, int roundIndex, int regularGames) =>
    phase == SeasonPhase.playoffs ||
    (phase == SeasonPhase.regular && roundIndex >= tradeDeadline(regularGames));

const tradingClosedMessage =
    'The trade deadline has passed. Trading opens again after the playoffs.';

/// The fewest and most players a roster may hold in each group, so that a full
/// lineup with a spare can always be dressed.
const rosterLimits = {
  Position.c: (11, 15),
  Position.d: (8, 11),
  Position.g: (2, 3),
};

/// What a trade does to one club's roster. Rosters stay the same size, so a
/// club taking more players than it sends releases depth players to make room,
/// and one taking fewer brings up call-ups.
class TradeRoster {
  const TradeRoster(this.released, this.callUps, this.payroll, this.nextSeason);

  /// Who is let go to make room.
  final List<Player> released;

  /// The positions call-ups will fill.
  final List<Position> callUps;

  final int payroll;
  final int nextSeason;
}

/// Works out [club]'s side of sending [out] for [back]. Returns it, or the
/// reason it cannot be done.
(TradeRoster?, String?) tradeRoster(
    Team club, List<Player> out, List<Player> back) {
  final staying = [
    for (final p in club.roster)
      if (!out.contains(p)) p
  ];
  int count(Position group, Iterable<Position> positions) =>
      positions.where((p) => sameGroup(p, group)).length;
  List<Position> positions(Iterable<Player> players) =>
      [for (final p in players) p.position];

  final released = <Player>[];
  var extra = back.length - out.length;
  if (extra > 0) {
    final spare = [
      for (final p in staying)
        if (p.contract.salary <= depthSalary) p
    ]..sort((a, b) => a.rank != b.rank
        ? a.rank.compareTo(b.rank)
        : a.id.compareTo(b.id));
    for (final p in spare) {
      if (extra == 0) break;
      final group = p.position.isForward ? Position.c : p.position;
      final left = count(group, positions([...staying, ...back]));
      if (left <= rosterLimits[group]!.$1) continue;
      staying.remove(p);
      released.add(p);
      extra--;
    }
    if (extra > 0) {
      return (
        null,
        'The ${club.name} have no room. To take an extra player they must be '
            'able to release someone earning ${formatMoney(depthSalary)} or '
            'less.'
      );
    }
  }

  final callUps = <Position>[];
  var short = out.length - back.length;
  if (short > 0) {
    // First replace those who leave without a like player coming in.
    final unmatched = positions(back);
    final gone = <Position>[];
    for (final p in out) {
      final match = unmatched.indexWhere((x) => sameGroup(x, p.position));
      if (match < 0) {
        gone.add(p.position);
      } else {
        unmatched.removeAt(match);
      }
    }
    for (final p in [...gone, ...positions(out)].take(short)) {
      callUps.add(p);
    }
  }

  final shape = [...positions(staying), ...positions(back), ...callUps];
  for (final entry in rosterLimits.entries) {
    final n = count(entry.key, shape);
    final (fewest, most) = entry.value;
    if (n < fewest || n > most) {
      final name = _plural(groupName(entry.key));
      return (
        null,
        'The ${club.name} would have $n $name. A club needs $fewest to $most.'
      );
    }
  }

  final after = [...staying, ...back];
  final fill = callUps.length * minSalary;
  return (
    TradeRoster(
      released,
      callUps,
      after.fold(0, (s, p) => s + p.contract.salary) +
          fill +
          deadMoney(club),
      after.fold(0, (s, p) {
            final c = p.contract;
            return s +
                (c.extension?.salary ?? (c.expiring ? minSalary : c.salary));
          }) +
          fill +
          deadMoney(club, 1),
    ),
    null
  );
}

/// Returns why [from] cannot send [give] to [to] in return for [get], or null
/// when the trade is allowed. Each is a list of player and pick ids. A trade
/// may never push a club further over the limit that applies at this time of
/// year.
String? validateTrade(Team from, Team to, List<String> give, List<String> get,
    int cap, SeasonPhase phase, PickBook picks,
    {int cashGive = 0, int cashGet = 0, bool partnerBudget = true}) {
  if (from.id == to.id) return 'Choose another club to trade with.';
  if (cashGive < 0 ||
      cashGet < 0 ||
      cashGive > maxTradeCash ||
      cashGet > maxTradeCash) {
    return 'Money in a trade is up to ${formatMoney(maxTradeCash)} each way.';
  }
  // Money alone can stand for one side of the trade.
  if ((give.isEmpty && cashGive == 0) || (get.isEmpty && cashGet == 0)) {
    return 'Choose something from each club.';
  }
  if (cashGive > from.operations.left) {
    return 'The ${from.name} cannot afford ${formatMoney(cashGive)}.';
  }
  // Another club's budget is private: the app cannot see it, so it passes
  // [partnerBudget] false and the server checks it.
  if (partnerBudget && cashGet > to.operations.left) {
    return 'The ${to.name} cannot afford ${formatMoney(cashGet)}.';
  }
  if (give.length > maxTradePlayers || get.length > maxTradePlayers) {
    return 'A trade can move $maxTradePlayers players and picks each way at '
        'most.';
  }
  bool holds(Team club, String id) {
    final pick = PickRef.parse(id);
    return pick == null
        ? club.maybePlayer(id) != null
        : picks.tradable(pick, draftRounds) && picks.ownerOf(pick) == club.id;
  }

  if (give.toSet().length != give.length ||
      get.toSet().length != get.length ||
      !give.every((id) => holds(from, id)) ||
      !get.every((id) => holds(to, id))) {
    return 'One of those is no longer that club\'s to trade.';
  }
  List<Player> players(Team club, List<String> ids) => [
        for (final id in ids)
          if (PickRef.parse(id) == null) club.player(id)
      ];
  final out = players(from, give);
  final back = players(to, get);

  final spending = phase.betweenSeasons && phase != SeasonPhase.finalCuts
      ? capCeiling(cap)
      : cap;
  for (final (club, leaving, arriving) in [(from, out, back), (to, back, out)]) {
    final (result, problem) = tradeRoster(club, leaving, arriving);
    if (result == null) return problem;
    final over = !phase.seasonSpent &&
        result.payroll > math.max(spending, payroll(club));
    final overNext = result.nextSeason >
        math.max(capCeiling(cap), nextSeasonMinimum(club));
    if (over || overNext) {
      return 'The ${club.name} would be too far over the salary cap.';
    }
  }
  return null;
}

/// Who would make way for [prospect]: the lowest-rated player in the same
/// group earning [depthSalary] or less. Null when there is nobody.
Player? makesWay(Team team, Player prospect) =>
    replaceable(team, prospect.position).firstOrNull;

/// Returns why [team] cannot call up [prospect], or null when it can.
String? validateCallUp(
    Team team, Player prospect, int cap, SeasonPhase phase) {
  final out = makesWay(team, prospect);
  if (out == null) {
    return 'Nobody can make way: a called-up prospect replaces a '
        '${groupName(prospect.position)} earning '
        '${formatMoney(depthSalary)} or less.';
  }
  final before = nextSeasonMinimum(team);
  final after = before -
      (out.contract.extension?.salary ??
          (out.contract.expiring ? minSalary : out.contract.salary)) +
      minSalary;
  if (after > math.max(capCeiling(cap), before) ||
      (!phase.seasonSpent &&
          payroll(team) - out.contract.salary + minSalary >
              math.max(phase.betweenSeasons && phase != SeasonPhase.finalCuts ? capCeiling(cap) : cap, payroll(team)))) {
    return 'There is no room under the salary cap.';
  }
  return null;
}
