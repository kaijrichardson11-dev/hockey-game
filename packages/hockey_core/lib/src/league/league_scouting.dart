part of 'league.dart';

/// What each club knows about players, and the orders for its scouts.
///
/// [reportOn] is how one club sees one player. [_attachScouting] lets every player
/// be ordered by how their own club sees them, not by the hidden truth. How looks
/// become reports is in scouting.dart.
extension LeagueScouting on League {
  /// The scouts [teamId] could hire this year.
  List<Scout> scoutsFor(String teamId) =>
      scoutCandidates(secret, budgetYear, teamId);

  /// What [teamId]'s scouts report, for each prospect they have watched.
  Map<String, ScoutReport> reportsFor(String teamId) => {
        for (final p in prospects)
          if (reportOn(teamId, p.player) case final report?) p.id: report
      };

  /// How [teamId]'s scouts see [p]. They always have a rough idea of their own
  /// players; anyone else is unknown until one of them has had a look.
  ScoutReport? reportOn(String teamId, Player p) {
    final mine = team(teamId);
    final own = mine.maybePlayer(p.id) != null ||
        mine.prospects.any((x) => x.id == p.id);
    final known = knowledge[teamId]?[p.id];
    final ratings = _vault[p.id];
    if ((!own && known == null) || ratings == null) return null;
    // Only a rival has a club to be prised away from.
    final holder = own
        ? null
        : teams.where((t) => t.maybePlayer(p.id) != null).firstOrNull;
    return scoutReport(secret, teamId, p, ratings, known,
        shortOfIceTime: holder != null && _shortOfIceTime(holder, p),
        mightMove: holder != null && _mightMove(holder, p));
  }

  /// Left out of the lineup while good enough to be in it.
  bool _shortOfIceTime(Team club, Player p) {
    final dressed = {
      ...club.plan.forwardLines.expand((l) => l),
      ...club.plan.defensePairs.expand((l) => l),
      ...club.plan.goalies.take(1),
    };
    if (dressed.contains(p.id)) return false;
    final inThere = [
      for (final x in club.roster)
        if (dressed.contains(x.id) && sameGroup(x.position, p.position))
          x.overall
    ];
    return inThere.isNotEmpty && p.overall >= inThere.reduce(math.min) - 3;
  }

  /// Unhappy, or in a last season and not part of the club's best lineup.
  bool _mightMove(Team club, Player p) =>
      p.wantsTrade ||
      p.morale < 45 ||
      (p.contract.expiring && !expectedRegulars(club).contains(p.id));

  /// Gives every player the way to ask how their own club sees them, going by
  /// its scouts. Every club, computer ones too, orders its players that way:
  /// nobody gets to go by the hidden ratings.

  void _attachScouting() {
    for (final p in [
      for (final t in teams) ...[...t.roster, ...t.prospects],
      ...freeAgents,
      ...awaitingMarket,
      for (final x in prospects) x.player,
    ]) {
      _attach(p);
    }
  }

  Player _attach(Player p) {
    ScoutReport? own() {
      for (final t in teams) {
        if (t.maybePlayer(p.id) != null ||
            t.prospects.any((x) => x.id == p.id)) {
          return reportOn(t.id, p);
        }
      }
      return null;
    }

    return p..assess = own;
  }

  /// Hires one of this year's scouts, who starts on the prospects.
  Map<String, dynamic> hireScout(String teamId, String candidateId) {
    final ops = team(teamId).operations;
    final scout =
        scoutsFor(teamId).where((s) => s.id == candidateId).firstOrNull;
    if (scout == null) throw ArgumentError('That scout is not available.');
    if (ops.scouts.any((s) => s.id == scout.id)) {
      throw ArgumentError('${scout.name} already works for you.');
    }
    if (ops.scouts.length >= maxScouts) {
      throw ArgumentError(
          'You can employ $maxScouts scouts. Let one go first.');
    }
    if (scout.wage > ops.left) {
      throw ArgumentError('There is not enough left in the budget.');
    }
    return _order(
        {'type': 'hireScout', 'team': teamId, 'candidate': candidateId});
  }

  Scout _scoutOf(String teamId, String scoutId) {
    final scout = team(teamId)
        .operations
        .scouts
        .where((s) => s.id == scoutId)
        .firstOrNull;
    if (scout == null) throw ArgumentError('That scout does not work for you.');
    return scout;
  }

  Map<String, dynamic> releaseScout(String teamId, String scoutId) {
    _scoutOf(teamId, scoutId);
    return _order({'type': 'releaseScout', 'team': teamId, 'scout': scoutId});
  }

  Map<String, dynamic> assignScout(
      String teamId, String scoutId, ScoutTask task) {
    _scoutOf(teamId, scoutId);
    return _order({
      'type': 'assignScout',
      'team': teamId,
      'scout': scoutId,
      'task': task.name,
    });
  }

  /// Asks for [scoutNowLooks] looks at [playerId] in the next game, from the
  /// club's best scout.
  Map<String, dynamic> scoutNow(String teamId, String playerId) {
    final ops = team(teamId).operations;
    if (ops.scouts.isEmpty) throw ArgumentError('Hire a scout first.');
    if (_playerNamed(playerId) == null) {
      throw ArgumentError('That player is not in the league.');
    }
    if (ops.focus.any((f) => f.playerId == playerId)) {
      throw ArgumentError('That player is already being scouted next game.');
    }
    return _order({'type': 'scoutNow', 'team': teamId, 'player': playerId});
  }

  /// Puts [playerId] first in line for the next game's scouting.
  Map<String, dynamic> scoutPriority(String teamId, String playerId) {
    final ops = team(teamId).operations;
    if (ops.scouts.isEmpty) throw ArgumentError('Hire a scout first.');
    if (_playerNamed(playerId) == null) {
      throw ArgumentError('That player is not in the league.');
    }
    return _order({'type': 'scoutPriority', 'team': teamId, 'player': playerId});
  }

  /// Drops any looks and any priority asked for on [playerId].
  Map<String, dynamic> scoutCancel(String teamId, String playerId) =>
      _order({'type': 'scoutCancel', 'team': teamId, 'player': playerId});

  /// One look by [teamId]'s scouts at [p], and what they now report.
  void _watch(String teamId, Player p, int stars) {
    final seen = knowledge[teamId] ??= {};
    final k = (seen[p.id] ??= Knowledge())..watched(stars);
    final ratings = _vault[p.id]!;
    // What the scouts now report, which the next look can only narrow.
    k.hold(scoutReport(secret, teamId, p, ratings, k),
        overall: p.overall, potential: ratings.potential);
  }

  /// The club's most skilled scout, ties going to the lower id.
  Scout? _bestScout(Operations ops) {
    Scout? best;
    for (final s in ops.scouts) {
      if (best == null ||
          s.stars > best.stars ||
          (s.stars == best.stars && s.id.compareTo(best.id) < 0)) {
        best = s;
      }
    }
    return best;
  }

  /// Any player in the league: on a roster, a club's prospects, the draft
  /// class, or a free agent.
  Player? _playerNamed(String id) {
    for (final t in teams) {
      for (final p in [...t.roster, ...t.prospects]) {
        if (p.id == id) return p;
      }
    }
    for (final p in freeAgents) {
      if (p.id == id) return p;
    }
    for (final p in prospects) {
      if (p.id == id) return p.player;
    }
    return null;
  }
}
