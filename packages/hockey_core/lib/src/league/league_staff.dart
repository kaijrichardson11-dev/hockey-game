part of 'league.dart';

/// Staff, facilities and budgets, including how computer clubs spend theirs.
///
/// Budgets turn over in [_renewBudgets] when free agency opens. Wages, prices and
/// effects are in models/operations.dart.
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
    ops.staff[member.role] = member;
    ops.wagesSpent += member.wage;
  }

  void _upgrade(Operations ops, Facility facility) {
    final level = ops.level(facility);
    ops.upgradeSpent += upgradeCost(level);
    ops.levels[facility] = level + 1;
  }

  /// Computer clubs fill empty jobs, each within its share of the budget.
  void _computerHires(Team t) {
    final ops = t.operations;
    _computerScouts(t);
    final candidates = candidatesFor(t.id);
    for (final (role, share) in const [
      (StaffRole.coach, .3),
      (StaffRole.doctor, .18),
      (StaffRole.trainer, .18),
    ]) {
      if (ops.staff.containsKey(role)) continue;
      final limit = math.min(ops.left, (ops.allowance * share).round());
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

  /// Computer clubs keep two scouts on the rest of the league, the best
  /// available. Their wages are not counted: a computer club's budget is not
  /// the manager's to see.
  void _computerScouts(Team t) {
    final ops = t.operations;
    final need = math.max(0, 2 - ops.scouts.length);
    if (need == 0) return;
    final employed = {for (final s in ops.scouts) s.id};
    final options = [
      for (final s in scoutsFor(t.id))
        if (!employed.contains(s.id)) s,
    ]..sort((a, b) => b.stars != a.stars
        ? b.stars - a.stars
        : a.id.compareTo(b.id));
    for (final scout in options.take(need)) {
      scout.task = ScoutTask.league;
      ops.scouts.add(scout);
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

  /// A new budget year. Unspent money lapses; staff stay on, as far as the new
  /// budget can pay them.
  void _renewBudgets(Map<String, int> allowances) {
    for (final t in teams) {
      final ops = t.operations
        ..allowance = allowances[t.id]!
        ..upgradeSpent = 0
        ..cashNet = 0;
      // Computer clubs hire afresh each year, as their budgets change.
      if (!managed.contains(t.id)) ops.staff.clear();
      ops.wagesSpent = ops.staff.values.fold(0, (sum, m) => sum + m.wage) +
          ops.scouts.fold(0, (sum, s) => sum + s.wage);
      while (ops.left < 0 &&
          (ops.staff.isNotEmpty || ops.scouts.isNotEmpty)) {
        // The dearest go first, staff and scouts alike.
        final people = [
          for (final m in ops.staff.values)
            (m.wage, m.name, m.role.label.toLowerCase(),
                () => ops.staff.remove(m.role)),
          for (final s in ops.scouts)
            (s.wage, s.name, 'scout', () => ops.scouts.remove(s)),
        ];
        final (wage, name, job, leave) =
            people.reduce((a, b) => b.$1 > a.$1 ? b : a);
        leave();
        ops.wagesSpent -= wage;
        if (managed.contains(t.id)) {
          _post(
              _nextSeasonStart,
              'The new budget cannot pay $name, your $job, who has left.',
              t.id);
        }
      }
      if (managed.contains(t.id)) {
        _post(_nextSeasonStart,
            'Your new yearly budget is ${formatMoney(ops.allowance)}.', t.id,
            'staff');

      }
    }
  }
}
