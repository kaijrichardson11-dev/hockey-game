part of 'league.dart';

/// Players coming and going outside the market: cutting, releasing, the fill-ins
/// who take empty spots, and fitting a club's lines and bids to its new roster.
///
/// A player who is cut or released goes through [_release], which sends them to
/// free agency, now or when the season ends. The cap rules for cutting are in
/// rules_salary_cap.dart.
extension LeagueRoster on League {
  /// Gives [player] a shirt number nobody at [club] is wearing.
  void _freeNumber(Team club, Player player) {
    final numbers = {for (final x in club.roster) x.number};
    if (numbers.contains(player.number)) {
      player.number = [for (var n = 2; n < 99; n++) n]
          .firstWhere((n) => !numbers.contains(n));
    }
  }

  /// A free player for a spot. [poor] ones are really weak: the last resort
  /// when a club has no prospect left to move up.
  Player _newCallUp(Team club, Position position, {bool poor = false}) =>
      _attach(generateCallUp(
        secret: secret,
        key: '$season:x${_callUps++}',
        position: position,
        team: club,
        teams: teams,
        vault: _vault,
        level: poor ? 40 : 55,
      )..asking = const ContractTerms(minSalary, 2));

  /// Picks [t]'s lines the way its assistant coach would, going by how the club
  /// sees its players. Tactics and resting rules stay as they are.
  void _assistantLines(Team t) {
    final picked = autoPlan(t, round: currentRound?.index ?? 0);
    t.plan = GamePlan(
      forwardLines: picked.forwardLines,
      defensePairs: picked.defensePairs,
      goalies: picked.goalies,
      powerPlay: picked.powerPlay,
      penaltyKill: picked.penaltyKill,
      roles: picked.roles,
      shootout: picked.shootout,
      tactics: t.plan.tactics,
      automation: t.plan.automation,
    );
  }

  /// Fits a club's lines to its roster after players have come and gone.
  /// [heirs] says who takes over a departed player's places. Computer clubs
  /// simply pick their best again.
  void _reline(Team t, [Map<String, String> heirs = const {}]) {
    final old = t.plan;
    if (managed.contains(t.id)) {
      t.plan = _refit(t, old, heirs);
      // Lines for one game follow the same changes.
      final tonight = t.tonight;
      if (tonight != null) t.tonight = _refit(t, tonight, heirs);
    } else {
      final fresh = autoPlan(t, round: currentRound?.index ?? 0);
      t.plan = GamePlan(
        forwardLines: fresh.forwardLines,
        defensePairs: fresh.defensePairs,
        goalies: fresh.goalies,
        powerPlay: fresh.powerPlay,
        penaltyKill: fresh.penaltyKill,
        roles: fresh.roles,
        shootout: fresh.shootout,
        tactics: old.tactics,
        automation: old.automation,
      );
    }
  }

  /// [saved] with departed players swapped for their [heirs], and then every
  /// spot that is empty or no longer on the roster filled from the roster.
  GamePlan _refit(Team t, GamePlan saved, Map<String, String> heirs) {
    final plan = saved.copy();
    for (final group in [
      plan.forwardLines,
      plan.defensePairs,
      [plan.goalies],
      plan.powerPlay,
      plan.penaltyKill,
    ]) {
      for (final line in group) {
        for (var i = 0; i < line.length; i++) {
          line[i] = heirs[line[i]] ?? line[i];
        }
      }
    }
    return resolveLineup(t, plan, const {}).plan;
  }

  /// Releases a player. Half of what their contract still owes stays on the
  /// cap. The manager picks one of their prospects to move up into the spot.
  /// With no prospects left, a free player who is really poor takes it.
  Map<String, dynamic> cut(String teamId, String playerId,
      {String? prospectId}) {
    final club = team(teamId);
    final player = club.maybePlayer(playerId);
    if (player == null) {
      throw ArgumentError('That player is not on your team.');
    }
    if (liveFixtureFor(teamId) != null) {
      throw ArgumentError('Your club is playing. Try again after the game.');
    }
    final problem = validateCut(club, player, config.salaryCap, phase);
    if (problem != null) throw ArgumentError(problem);
    final eligible = _prospectsFor(club, player);
    if (prospectId != null && !eligible.any((p) => p.id == prospectId)) {
      throw ArgumentError('That prospect cannot take this spot.');
    }
    if (prospectId == null && eligible.isNotEmpty) {
      throw ArgumentError('Pick one of your prospects to take the spot.');
    }
    return _order({
      'type': 'cut',
      'team': teamId,
      'player': playerId,
      'prospect': prospectId,
    });
  }

  /// A prospect moves up to the roster on the same contract as a call-up.
  Player _promoteProspect(Team club, Player player) {
    club.prospects.remove(player);
    _freshStart(player, 70);
    player
      ..contract = Contract(minSalary, entryContractYears)
      ..condition = 100;
    _freeNumber(club, player);
    return player;
  }

  /// The prospects who can take [player]'s spot: the same group, so that the
  /// roster keeps its forwards, defense and goalies.
  List<Player> _prospectsFor(Team club, Player player) => [
        for (final p in club.prospects)
          if (sameGroup(p.position, player.position)) p
      ];

  void _cut(Team club, String playerId, int timeMs,
      {bool forced = false, String? prospectId}) {
    final player = club.player(playerId);
    final dead = deadFromCutting(player);
    club.deadCap.add(DeadCap(player.name, dead));
    club.roster.remove(player);
    final eligible = _prospectsFor(club, player);
    final Player callUp;
    if (eligible.isEmpty) {
      // Out of prospects for this spot: a free player, and a really poor one.
      callUp = _newCallUp(club, player.position, poor: true);
    } else {
      // Unless a manager picked one, the best placed prospect moves up.
      callUp = _promoteProspect(
          club,
          prospectId == null
              ? eligible.reduce((a, b) => a.rank >= b.rank ? a : b)
              : eligible.firstWhere((p) => p.id == prospectId));
    }
    club.roster
      ..add(callUp)
      ..sort((a, b) => a.lastName.compareTo(b.lastName));
    if (managed.contains(club.id)) {
      _post(
          timeMs,
          '${forced ? 'Over the cap at the deadline, so ' : ''}'
          '${player.name} was cut. ${formatMoney(dead.first)} a season stays '
          'on your cap. ${callUp.name} takes the spot.'
          '${_marketStillToClose ? '' : ' ${player.name} joins free agency when the season ends.'}',
          club.id);
    }
    _release(club, player);
    _reline(club, {player.id: callUp.id});
    _dropStaleOffers();
    _dropBidsThatNoLongerFit(club, timeMs);
  }

  /// Whether the summer's market is open or about to be, so that someone let go
  /// now can still be bid for before it closes.
  bool get _marketStillToClose =>
      phase == SeasonPhase.offseason ||
      phase == SeasonPhase.freeAgency ||
      (phase == SeasonPhase.draft && !(draft?.starting ?? false));

  /// [player] has been cut or released by [club]. They become a free agent: at
  /// once if this summer's market has yet to close, and otherwise when the
  /// coming season ends.
  void _release(Team club, Player player) {
    // The games played for this club go on the record before they leave it.
    if (player.season.gp > 0) {
      player.history
          .add(SeasonRecord('Season $season', club.name, player.season));
    }
    player
      ..season = StatLine()
      ..playoffs = StatLine()
      ..previousSalary = player.contract.salary
      ..contract = Contract(minSalary, 1);
    _freshStart(player);
    if (_marketStillToClose) {
      player.asking = askingTerms(secret, season, player, config.salaryCap);
      freeAgents
        ..add(player)
        ..sort(_bestFirst);
    } else {
      awaitingMarket.add(player);
    }
  }

  int _bestFirst(Player a, Player b) => a.overall != b.overall
      ? b.overall.compareTo(a.overall)
      : a.id.compareTo(b.id);

  /// Cuts players for a club that is still over the cap, starting with those
  /// who save the most for the least talent.
  void _forceCuts(Team t) {
    while (payroll(t) > config.salaryCap) {
      Player? worst;
      var score = 0.0;
      for (final p in t.roster) {
        final saved = payroll(t) - payrollAfterCut(t, p);
        final talent = math.max(1, p.rank - 45);
        final value = saved / (talent * talent);
        if (value > score) {
          worst = p;
          score = value;
        }
      }
      if (worst == null) return;
      _cut(t, worst.id, _nextSeasonStart, forced: true);
    }
  }

  /// A trade can use up the room or the places a club's bids counted on. The
  /// newest go first.
  void _dropBidsThatNoLongerFit(Team t, int timeMs) {
    final mine = bids[t.id];
    if (mine == null) return;
    bool fits() {
      final all = bidList(freeAgents, mine);
      final cap = config.salaryCap;
      return all.every((b) =>
          validateBid(t, freeAgents, mine, b.$1, b.$2, cap) == null);
    }

    while (mine.isNotEmpty && !fits()) {
      final id = mine.keys.last;
      mine.remove(id);
      final player = freeAgents.firstWhere((p) => p.id == id);
      _post(
          timeMs,
          'Your bid for ${player.name} no longer fits and was withdrawn.',
          t.id,
          'freeAgency');
    }
  }
}
