part of 'rules.dart';

// The salary cap: payrolls, what cut players still cost, contract offers and
// cutting. The app and the server use the same checks.

/// How far past the cap a club may commit between seasons. It must be back
/// under the cap itself before the season starts.
int capCeiling(int cap) => cap + cap ~/ 4;

/// What cut players cost [season] seasons from now.
int deadMoney(Team team, [int season = 0]) => team.deadCap.fold(
    0, (sum, d) => sum + (d.amounts.length > season ? d.amounts[season] : 0));

/// This season's salaries, including what cut players still cost.
int payroll(Team team) =>
    team.roster.fold(0, (sum, p) => sum + p.contract.salary) +
    deadMoney(team);

/// Money already promised for next season.
int committedNextSeason(Team team) => team.roster.fold(0, (sum, p) {
      final c = p.contract;
      return sum + (c.extension?.salary ?? (c.expiring ? 0 : c.salary));
    }) + deadMoney(team, 1);

/// Players with nothing signed for next season.
int unsignedPlayers(Team team) =>
    team.roster.where((p) => p.contract.unsigned).length;

/// The least next season can cost: every unsigned spot has to be filled by
/// someone, at the minimum salary or more.
int nextSeasonMinimum(Team team) =>
    committedNextSeason(team) + unsignedPlayers(team) * minSalary;

/// No single player may take more than this.
int maxSalary(int cap) => cap ~/ 5;

/// The most that can be offered to [player] without next season passing the
/// ceiling, counting every other open spot at the minimum.
int maxOffer(Team team, Player player, int cap) {
  final rest = nextSeasonMinimum(team) - minSalary;
  return math.min(capCeiling(cap) - rest, maxSalary(cap));
}

/// Returns why [terms] cannot be offered to [player], or null when they can.
String? validateOffer(
    Team team, Player player, ContractTerms terms, int cap) {
  final contract = player.contract;
  if (!contract.expiring) {
    return 'Only players in the last season of a contract can be re-signed.';
  }
  if (contract.extension != null) {
    return '${player.name} has already signed a new deal.';
  }
  if (contract.movingOn) {
    return '${player.name} has decided to move on after this season.';
  }
  if (player.refusesToResign) {
    return '${player.name} is too unhappy to talk about a new deal.';
  }
  if (contract.talksOver) {
    return '${player.name} will not talk again this season.';
  }
  if (terms.years < 1 || terms.years > maxContractYears) {
    return 'Contracts run for 1 to $maxContractYears seasons.';
  }
  if (terms.salary < minSalary || terms.salary > maxSalary(cap)) {
    return 'Salaries run from ${formatMoney(minSalary)} to '
        '${formatMoney(maxSalary(cap))}.';
  }
  if (terms.salary > maxOffer(team, player, cap)) {
    return 'That would put next season more than '
        '${formatMoney(capCeiling(cap) - cap)} over the salary cap.';
  }
  final next = [
    for (final p in team.roster)
      if (p.id == player.id)
        terms.salary
      else
        p.contract.extension?.salary ??
            (p.contract.expiring ? minSalary : p.contract.salary)
  ];
  final total = next.fold(0, (a, b) => a + b) + deadMoney(team, 1);
  if (total - cuttable(next) > cap) return _noWayBack;
  return null;
}

/// What cutting [player] leaves on the cap, season by season: half of what
/// their contract still owes, including a new deal already signed.
List<int> deadFromCutting(Player player) {
  final c = player.contract;
  return [
    for (var i = 0; i < c.years; i++) deadShare(c.salary),
    if (c.extension != null)
      for (var i = 0; i < c.extension!.years; i++)
        deadShare(c.extension!.salary),
  ];
}

/// This season's payroll after cutting [player], with a call-up in the spot.
int payrollAfterCut(Team team, Player player) =>
    payroll(team) -
    player.contract.salary +
    deadShare(player.contract.salary) +
    minSalary;

/// How much of [salary] a club must still count if it does its best to be rid
/// of it: the whole thing, or what a cut leaves plus a call-up.
int leastCost(int salary) => math.min(salary, deadShare(salary) + minSalary);

/// How much cutting could take off a payroll made of [salaries].
int cuttable(Iterable<int> salaries) =>
    salaries.fold(0, (sum, s) => sum + s - leastCost(s));

const _noWayBack =
    'You could not get back under the cap afterwards, even by cutting.';

/// Returns why [player] cannot be cut, or null when they can.
String? validateCut(Team team, Player player, int cap, SeasonPhase phase) {
  final now = payroll(team);
  final limit = phase.betweenSeasons && phase != SeasonPhase.finalCuts
      ? capCeiling(cap)
      : cap;
  // The season just played no longer counts against anything.
  if (!phase.seasonSpent &&
      payrollAfterCut(team, player) > math.max(limit, now)) {
    return 'Cutting them would cost more than it saves, and there is no cap '
        'room for that.';
  }
  return null;
}
