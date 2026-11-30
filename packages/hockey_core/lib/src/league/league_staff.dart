part of 'league.dart';

/// Staff, scouts' pay, facilities and budgets, including how computer clubs
/// spend theirs.
///
/// Budgets turn over in [_renewBudgets] when free agency opens. Staff and scouts
/// are signed a year at a time: a manager re-signs them with [resignStaff]
/// before the season, or they leave in [_lapseStaff]. Wages, prices and effects
/// are in models/operations.dart.
extension LeagueStaff on League {
  /// Each season some of a club's staff leave. Each member's chance is somewhere
  /// between 10 and 40 percent, set for the club that season.
  void _staffLeaves(Team t) {
    final chance =
        .1 + .3 * Rng.keyed(secret, 'staff-exit:$season:${t.id}').nextDouble();
    for (final role in StaffRole.values) {
      final member = t.operations.staff[role];
      if (member == null) continue;
      if (!Rng.keyed(secret, 'staff-leaves:$season:${t.id}:${role.name}')
          .chance(chance)) {
        continue;
      }
      t.operations.staff.remove(role);
      if (managed.contains(t.id)) {
        _post(
            _nextSeasonStart,
            '${member.name}, your ${role.label.toLowerCase()}, has left the '
            'club. Hire a replacement.',
            t.id,
            'staff');
      }
    }
  }

  /// Hires one of this year's candidates, replacing whoever had the job. The
  /// whole year's pay comes out of the budget, and none comes back.
  Map<String, dynamic> hire(String teamId, String candidateId) {
    final ops = team(teamId).operations;
    final member =
        candidatesFor(teamId).where((m) => m.id == candidateId).firstOrNull;
    if (member == null) {
      throw ArgumentError('That person is not available.');
    }
    if (ops.staff[member.role]?.id == member.id) {
      throw ArgumentError('${member.name} already works for you.');
    }
    if (member.wage > ops.left) {
      throw ArgumentError('There is not enough left in the budget.');
    }
    return _order({'type': 'hire', 'team': teamId, 'candidate': candidateId});
  }

  /// Signs a member of staff or a scout whose year is up for another, at a
  /// year's pay.
  Map<String, dynamic> resignStaff(String teamId, String id) {
    final ops = team(teamId).operations;
    final wage = _wageOf(ops, id);
    if (!ops.expiring.contains(id) || wage == null) {
      throw ArgumentError('Their contract is not up.');
    }
    if (wage > ops.left) {
      throw ArgumentError('There is not enough left in the budget.');
    }
    return _order({'type': 'resignStaff', 'team': teamId, 'id': id});
  }

  /// The yearly pay of the member of staff or scout with [id].
  int? _wageOf(Operations ops, String id) =>
      ops.staff.values.where((m) => m.id == id).firstOrNull?.wage ??
      ops.scouts.where((s) => s.id == id).firstOrNull?.wage;

  /// The season is about to start: whoever was not re-signed leaves.
  void _lapseStaff(Team t) {
    final ops = t.operations;
    if (ops.expiring.isEmpty) return;
    final gone = [
      for (final m in ops.staff.values)
        if (ops.expiring.contains(m.id)) m.name,
      for (final s in ops.scouts)
        if (ops.expiring.contains(s.id)) s.name,
    ];
    ops.staff.removeWhere((_, m) => ops.expiring.contains(m.id));
    ops.scouts.removeWhere((s) => ops.expiring.contains(s.id));
    ops.focus
        .removeWhere((f) => !ops.scouts.any((s) => s.id == f.scoutId));
    ops.expiring.clear();
    if (gone.isNotEmpty && managed.contains(t.id)) {
      _post(
          _nextSeasonStart,
          '${gone.join(', ')} left, because their contracts were not renewed.',
          t.id,
          'staff');
    }
  }

  Map<String, dynamic> dismiss(String teamId, StaffRole role) {
    if (!team(teamId).operations.staff.containsKey(role)) {
      throw ArgumentError('Nobody holds that job.');
    }
    return _order({'type': 'dismiss', 'team': teamId, 'role': role.name});
  }

  Map<String, dynamic> upgrade(String teamId, Facility facility) {
    final ops = team(teamId).operations;
    final level = ops.level(facility);
    if (level >= maxFacilityLevel) {
      throw ArgumentError('The ${facility.label.toLowerCase()} is as good as '
          'it gets.');
    }
    if (upgradeCost(level) > ops.left) {
      throw ArgumentError('There is not enough left in the budget.');
    }
    return _order(
        {'type': 'upgrade', 'team': teamId, 'facility': facility.name});
  }

  void _hire(Operations ops, StaffMember member) {
    final before = ops.staff[member.role];
    if (before != null) ops.expiring.remove(before.id);
    ops.staff[member.role] = member;
    ops.wagesSpent += member.wage;
  }

  void _upgrade(Operations ops, Facility facility) {
    final level = ops.level(facility);
    ops.upgradeSpent += upgradeCost(level);
    ops.levels[facility] = level + 1;
  }

  /// Computer clubs hire their scouts first, and then share out most of what is
  /// left among the three staff jobs.
  void _computerHires(Team t) {
    final ops = t.operations;
    _computerScouts(t);
    final candidates = candidatesFor(t.id);
    final money = ops.left;
    for (final (role, share) in const [
      (StaffRole.coach, .44),
      (StaffRole.doctor, .28),
      (StaffRole.trainer, .28),
    ]) {
      if (ops.staff.containsKey(role)) continue;
      final limit = math.min(ops.left, (money * share).round());
      StaffMember? best;
      for (final m in candidates) {
        if (m.role == role &&
            m.wage <= limit &&
            (best == null || m.stars > best.stars)) {
          best = m;
        }
      }
      if (best != null) _hire(ops, best);
    }
  }

  /// Computer clubs pay for their scouts like anyone else: up to three, one
  /// each for their own players, the rest of the league and the prospects.
  /// How much of the budget goes on them differs from club to club and year to
  /// year, and so does how well each club judges players.
  void _computerScouts(Team t) {
    final ops = t.operations;
    if (ops.scouts.isNotEmpty) return;
    final share = .18 +
        .17 *
            Rng.keyed(secret, 'scout-spending:$budgetYear:${t.id}')
                .nextDouble();
    var money = math.min(ops.left, (ops.allowance * share).round());
    final options = [...scoutsFor(t.id)]..sort((a, b) =>
        b.stars != a.stars ? b.stars - a.stars : a.id.compareTo(b.id));
    const jobs = [ScoutTask.ownTeam, ScoutTask.league, ScoutTask.prospects];
    for (final (i, task) in jobs.indexed) {
      // Enough is kept back for a modest scout in each job still open.
      final keep = (jobs.length - 1 - i) * scoutWage(1);
      final scout = options
          .where((s) => s.wage <= money - keep && !ops.scouts.contains(s))
          .firstOrNull;
      if (scout == null) continue;
      scout.task = task;
      ops.scouts.add(scout);
      ops.wagesSpent += scout.wage;
      money -= scout.wage;
    }
  }

  /// And then put what is left into their weakest buildings.
  void _computerBuilds(Team t) {
    final ops = t.operations;
    while (true) {
      final options = [
        for (final f in Facility.values)
          if (ops.level(f) < maxFacilityLevel &&
              upgradeCost(ops.level(f)) <= ops.left)
            f
      ]..sort((a, b) => ops.level(a) != ops.level(b)
          ? ops.level(a) - ops.level(b)
          : a.index - b.index);
      if (options.isEmpty) return;
      _upgrade(ops, options.first);
    }
  }

  /// The budget [t] would get if the year ended with things as they stand.
  int allowanceFor(Team t) => allowanceAfterSeason(
      t, standings(), series, config.playoffTeams);

  /// A new budget year. Unspent money lapses and everyone's year is up:
  /// computer clubs hire afresh, and managers choose whom to re-sign.
  void _renewBudgets(Map<String, int> allowances) {
    for (final t in teams) {
      final ops = t.operations
        ..allowance = allowances[t.id]!
        ..upgradeSpent = 0
        ..cashNet = 0
        ..wagesSpent = 0
        ..expiring.clear();
      if (!managed.contains(t.id)) {
        ops.staff.clear();
        ops.scouts.clear();
        ops.focus.clear();
        continue;
      }
      ops.expiring.addAll([
        for (final m in ops.staff.values) m.id,
        for (final s in ops.scouts) s.id,
      ]);
      _post(
          _nextSeasonStart,
          'Your new yearly budget is ${formatMoney(ops.allowance)}.'
          '${ops.expiring.isEmpty ? '' : ' Your staff and scouts are out of '
              'contract: re-sign the ones you want before the season, or they '
              'leave.'}',
          t.id,
          'staff');
    }
  }
}
