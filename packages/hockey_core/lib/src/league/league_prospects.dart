part of 'league.dart';

/// Prospects: each season's draft class, each club's own prospect list, junior
/// games and call-ups.
///
/// [_followProspects] runs after every round, when the juniors play and managers'
/// scouts watch. Junior results and reports are worked out in scouting.dart.
extension LeagueProspects on League {
  void _newDraftClass() {
    _dropDraftClass(const {});
    prospects.addAll(generateDraftClass(
        secret: secret, season: season, teams: teams, vault: _vault));
    for (final x in prospects) {
      _attach(x.player);
    }
  }

  /// Each club gains three prospects as a season begins, and managers are told.
  void _addClubProspects() {
    for (final t in teams) {
      final fresh = generateClubProspects(
          secret: secret, season: season, team: t, teams: teams, vault: _vault);
      t.prospects.addAll(fresh);
      for (final p in fresh) {
        _attach(p);
      }
      if (managed.contains(t.id)) {
        _post(
            _nextSeasonStart,
            'Three new prospects joined your list: '
            '${[for (final p in fresh) '${p.name} (${p.position.code})'].join(', ')}. '
            'Scouts will tell you more.',
            t.id,
            'draft');
      }
    }
  }

  /// Clears the class, apart from the ratings of those in [kept].
  void _dropDraftClass(Set<String> kept) {
    for (final p in prospects) {
      if (kept.contains(p.id)) continue;
      _vault.remove(p.id);
      for (final seen in knowledge.values) {
        seen.remove(p.id);
      }
    }
    prospects.clear();
  }

  /// After a round: the juniors play too, and managers' scouts keep watching.
  void _followProspects(int roundIndex, {required bool minorGames}) {
    if (minorGames) {
      for (final p in prospects) {
        playMinorGame(secret, season, roundIndex, p, _vault[p.id]!);
      }
    }
    // Computer clubs watch the league too, so that their trade judgments rest on
    // what their scouts have seen.
    for (final id in [for (final t in teams) t.id]) {
      final seen = knowledge[id] ??= {};
      final ops = team(id).operations;
      // How many looks each scout still has for this game.
      final room = {for (final s in ops.scouts) s.id: scoutPace(s.stars)};
      // Nobody is watched twice after the same round, except that a look a club
      // asked for is always given.
      final taken = <String>{};
      void look(Player p, Scout scout) {
        _watch(id, p, scout.stars);
        taken.add(p.id);
        room[scout.id] = room[scout.id]! - 1;
      }

      // First, the players the club asked about, by the scout it chose.
      for (final f in [...ops.focus]) {
        final scout = ops.scouts.where((s) => s.id == f.scoutId).firstOrNull;
        final p = _playerNamed(f.playerId);
        if (scout == null || p == null) {
          ops.focus.remove(f);
          continue;
        }
        while (f.looks > 0 && room[scout.id]! > 0) {
          look(p, scout);
          f.looks--;
        }
        if (f.looks == 0) ops.focus.remove(f);
      }

      // Then the priorities, each to the best scout with room.
      final byStars = [...ops.scouts]
        ..sort((a, b) => b.stars != a.stars
            ? b.stars - a.stars
            : a.id.compareTo(b.id));
      for (final pid in [...ops.priorities]) {
        final p = _playerNamed(pid);
        if (p == null || taken.contains(pid)) {
          ops.priorities.remove(pid);
          continue;
        }
        final scout = byStars.where((s) => room[s.id]! > 0).firstOrNull;
        if (scout == null) break;
        look(p, scout);
        ops.priorities.remove(pid);
      }

      // Whatever room is left goes to each scout's task.
      for (final scout in ops.scouts) {
        final pool = <Player>[
          ...switch (scout.task) {
            ScoutTask.prospects => [for (final x in prospects) x.player],
            ScoutTask.ownTeam => [...team(id).roster, ...team(id).prospects],
            ScoutTask.league => [
                for (final t in teams)
                  if (t.id != id) ...t.roster,
                ...freeAgents,
              ],
          }
        ].where((p) => !taken.contains(p.id)).toList();
        // Whoever has been watched least comes first. Among those, the ones
        // producing the most catch the eye, so nobody is gone back to before
        // everyone has been seen once.
        final turn = {
          for (final p in pool)
            p.id: (seen[p.id]?.visits ?? 0) * 10 -
                formOf(p) -
                // Roles the club needs are looked at four looks sooner.
                (ops.needs.contains(p.role) ? 40 : 0) +
                Rng.keyed(secret, 'route:$season:$roundIndex:$id:${p.id}')
                        .nextDouble() *
                    .8
        };
        pool.sort((a, b) => turn[a.id]!.compareTo(turn[b.id]!));
        for (final p in pool.take(room[scout.id]!)) {
          look(p, scout);
        }
      }
    }
  }

  Player _prospectOf(String teamId, String prospectId) {
    final player = team(teamId)
        .prospects
        .where((p) => p.id == prospectId)
        .firstOrNull;
    if (player == null) {
      throw ArgumentError('That player is not on your prospect list.');
    }
    return player;
  }

  /// Moves a prospect onto the roster on an entry contract. Whoever makes way
  /// leaves the league.
  Map<String, dynamic> callUp(String teamId, String prospectId) {
    final club = team(teamId);
    final player = _prospectOf(teamId, prospectId);
    if (liveFixtureFor(teamId) != null) {
      throw ArgumentError('Your club is playing. Try again after the game.');
    }
    final problem = validateCallUp(club, player, config.salaryCap, phase);
    if (problem != null) throw ArgumentError(problem);
    return _order({'type': 'callUp', 'team': teamId, 'player': prospectId});
  }

  Map<String, dynamic> releaseProspect(String teamId, String prospectId) {
    _prospectOf(teamId, prospectId);
    return _order(
        {'type': 'releaseProspect', 'team': teamId, 'player': prospectId});
  }

  void _callUp(Team club, String prospectId, int timeMs) {
    final player = club.prospects.firstWhere((p) => p.id == prospectId);
    final out = makesWay(club, player)!;
    club.prospects.remove(player);
    club.roster.remove(out);
    _vault.remove(out.id);
    final numbers = {for (final p in club.roster) p.number};
    if (numbers.contains(player.number)) {
      player.number = [for (var n = 2; n < 99; n++) n]
          .firstWhere((n) => !numbers.contains(n));
    }
    _freshStart(player, 70);
    player
      ..contract = Contract(minSalary, entryContractYears)
      ..condition = 100
      ..asking = askingTerms(secret, season, player, config.salaryCap);
    club.roster.add(player);
    club.roster.sort((a, b) => a.lastName.compareTo(b.lastName));
    _reline(club, {out.id: player.id});
    if (managed.contains(club.id)) {
      _post(
          timeMs,
          'You called up ${player.name}. ${out.name} made way.',
          club.id);
    }
    _dropStaleOffers();
    _dropBidsThatNoLongerFit(club, timeMs);
  }

  void _removeProspect(Team club, Player player) {
    club.prospects.remove(player);
    _vault.remove(player.id);
  }

  /// Prospects who have waited too long move on.
  void _expireProspects(Team t) {
    for (final p in [...t.prospects]) {
      if (p.age < prospectAgeLimit) continue;
      _removeProspect(t, p);
      if (managed.contains(t.id)) {
        _post(
            _nextSeasonStart,
            '${p.name} turned $prospectAgeLimit without a call-up and left '
            'your prospect list.',
            t.id);
      }
    }
  }

  /// Computer clubs call up whoever is clearly better than their depth.
  void _computerCallUps(Team t) {
    final ready = [...t.prospects]
      ..sort((a, b) => a.overall != b.overall
          ? b.overall.compareTo(a.overall)
          : a.id.compareTo(b.id));
    for (final p in ready) {
      final out = makesWay(t, p);
      if (out != null &&
          p.overall >= out.overall + 2 &&
          validateCallUp(t, p, config.salaryCap, phase) == null) {
        _callUp(t, p.id, _nextSeasonStart);
      }
    }
  }
}
