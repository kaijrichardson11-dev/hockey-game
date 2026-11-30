part of 'rules.dart';

// Roster size and shape, who a newcomer can replace, and free agent bids.

/// Rosters are full, so a signed free agent takes the place of someone earning
/// no more than this, such as a call-up holding an open spot.
const depthSalary = 1000;

/// How many players every club carries.
const rosterSize = 24;

/// How a full roster divides: forwards, defensemen and goalies.
const rosterForwards = 13;

const rosterDefense = 9;

const rosterGoalies = 2;

/// Forwards can stand in for each other; defensemen and goalies cannot.
bool sameGroup(Position a, Position b) =>
    a == b || (a.isForward && b.isForward);

String groupName(Position p) => p.isForward
    ? 'forward'
    : p == Position.d
        ? 'defenseman'
        : 'goalie';

/// Who a free agent at [position] could replace, in the order they would go:
/// the lowest overall first.
List<Player> replaceable(Team team, Position position,
        [Set<String> keep = const {}]) =>
    [
      for (final p in team.roster)
        if (sameGroup(p.position, position) &&
            p.contract.salary <= depthSalary &&
            !keep.contains(p.id))
          p
    ]..sort((a, b) => a.rank != b.rank
        ? a.rank.compareTo(b.rank)
        : a.id.compareTo(b.id));

/// The highest next season's payroll can reach, whichever of [bids] win.
int payrollWithBids(Team team, List<(Player, ContractTerms)> bids) {
  var total = payroll(team);
  for (final group in [Position.c, Position.d, Position.g]) {
    final salaries = [
      for (final (p, terms) in bids)
        if (sameGroup(p.position, group)) terms.salary
    ]..sort((a, b) => b.compareTo(a));
    final out = replaceable(team, group);
    // Any number of them may win; the dearest ones are the worst case.
    var extra = 0, worst = 0;
    for (var i = 0; i < salaries.length && i < out.length; i++) {
      extra += salaries[i] - out[i].contract.salary;
      worst = math.max(worst, extra);
    }
    total += worst;
  }
  return total;
}

/// Pairs each of [bids] (free agent id to offer) with its player.
List<(Player, ContractTerms)> bidList(
        Iterable<Player> freeAgents, Map<String, ContractTerms> bids) =>
    [
      for (final p in freeAgents)
        if (bids[p.id] != null) (p, bids[p.id]!)
    ];

/// Returns why [team] cannot bid [terms] for [player], or null when it can.
/// [bids] are its bids so far; a new bid for [player] replaces the old one.
/// Every bid must fit at once, so that all of them could win.
String? validateBid(
    Team team,
    Iterable<Player> freeAgents,
    Map<String, ContractTerms> bids,
    Player player,
    ContractTerms terms,
    int cap) {
  if (player.movedOnFrom == team.id) {
    return '${player.name} chose to move on, and will not come back.';
  }
  if (terms.years < 1 || terms.years > maxContractYears) {
    return 'Contracts run for 1 to $maxContractYears seasons.';
  }
  if (terms.salary < minSalary || terms.salary > maxSalary(cap)) {
    return 'Salaries run from ${formatMoney(minSalary)} to '
        '${formatMoney(maxSalary(cap))}.';
  }
  final all = bidList(freeAgents, {...bids, player.id: terms});
  final wanted =
      all.where((b) => sameGroup(b.$1.position, player.position)).length;
  final spots = replaceable(team, player.position).length;
  if (wanted > spots) {
    final name = groupName(player.position);
    return spots == 0
        ? 'You have no spot for a $name. A free agent can only replace '
            'someone earning ${formatMoney(depthSalary)} or less.'
        : 'You can bid for $spots ${spots == 1 ? name : _plural(name)} at '
            'most. Withdraw another bid first.';
  }
  if (payrollWithBids(team, all) > capCeiling(cap)) {
    return 'If all your bids won, you would be too far over the salary cap.';
  }
  if (payrollWithBids(team, all) -
          cuttable([
            for (final p in team.roster) p.contract.salary,
            for (final (_, offer) in all) offer.salary,
          ]) >
      cap) {
    return _noWayBack;
  }

  return null;
}

String _plural(String group) =>
    group == 'defenseman' ? 'defensemen' : '${group}s';

/// The most that can be bid for [player] alongside the other [bids], or null
/// when no bid is possible at all.
int? maxBid(Team team, Iterable<Player> freeAgents,
    Map<String, ContractTerms> bids, Player player, int cap) {
  for (var s = maxSalary(cap); s >= minSalary; s -= salaryStep) {
    if (validateBid(
            team, freeAgents, bids, player, ContractTerms(s, 1), cap) ==
        null) {
      return s;
    }
  }
  return null;
}
