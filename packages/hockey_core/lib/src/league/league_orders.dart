part of 'league.dart';

/// A manager's everyday orders: game plans, one-game lines, team needs, contract
/// offers and free agent bids.
///
/// Each method checks the request, throws [ArgumentError] with words a player can
/// read if it cannot be done, and only then returns an order. The change itself is
/// made by applyCommand, in league_commands.dart.
extension LeagueOrders on League {
  /// Saves [teamId]'s usual plan. [lines] says the manager put the lines
  /// together, rather than only changing tactics or resting rules.
  Map<String, dynamic> submitPlan(String teamId, GamePlan plan,
      {bool lines = false}) {
    final problem = validatePlan(team(teamId), plan);
    if (problem != null) throw ArgumentError(problem);
    return _order({
      'type': 'plan',
      'team': teamId,
      'plan': jsonDecode(jsonEncode(plan.toJson())),
      if (lines) 'lines': true,
    });
  }

  /// Sets the lines for [teamId]'s next game only, or clears them with null.
  /// The usual plan plays again once that game has been played.
  Map<String, dynamic> submitTonight(String teamId, GamePlan? plan) {
    if (plan != null) {
      final problem = validatePlan(team(teamId), plan);
      if (problem != null) throw ArgumentError(problem);
    }
    return _order({
      'type': 'tonight',
      'team': teamId,
      'plan': plan == null ? null : jsonDecode(jsonEncode(plan.toJson())),
    });
  }

  /// Sets the roles [teamId] needs. Scouts on other teams look at players in
  /// these roles first, and trade targets are those who fill them. Goalies can
  /// be needed too.
  Map<String, dynamic> setNeeds(String teamId, List<Role> roles) {
    final unique = roles.toSet().toList();
    if (unique.length > maxTeamNeeds) {
      throw ArgumentError('Pick up to $maxTeamNeeds roles.');
    }
    return _order({
      'type': 'needs',
      'team': teamId,
      'roles': [for (final r in unique) r.name],
    });
  }

  /// Offers a player in the last season of a contract a new deal, starting
  /// next season. Returns the order to store and the player's answer.
  (Map<String, dynamic>, ContractReply) offerContract(
      String teamId, String playerId, ContractTerms offer) {
    _checkResigningOpen();
    final club = team(teamId);
    final player = club.maybePlayer(playerId);
    if (player == null) {
      throw ArgumentError('That player is not on your team.');
    }
    final problem = validateOffer(club, player, offer, config.salaryCap);
    if (problem != null) throw ArgumentError(problem);
    // The answer is worked out from the state before the offer is applied.
    final reply = answerOffer(secret, season, player, offer).reply;
    final command = _order({
      'type': 'offer',
      'team': teamId,
      'player': playerId,
      'salary': offer.salary,
      'years': offer.years,
    });
    return (command, reply);
  }

  /// Marks an unsigned player to leave when the season ends, even if the club
  /// would otherwise re-sign them automatically. Can be undone until then.
  Map<String, dynamic> setLetGo(String teamId, String playerId, bool letGo) {
    _checkResigningOpen();
    final player = team(teamId).maybePlayer(playerId);
    if (player == null) {
      throw ArgumentError('That player is not on your team.');
    }
    if (!player.contract.unsigned) {
      throw ArgumentError('${player.name} is under contract.');
    }
    return _order({
      'type': 'letGo',
      'team': teamId,
      'player': playerId,
      'value': letGo,
    });
  }

  void _checkResigningOpen() {
    if (phase == SeasonPhase.freeAgency || phase == SeasonPhase.finalCuts) {
      throw ArgumentError('Re-signing opens again when the season starts.');
    }
  }

  /// Bids for a free agent, replacing any earlier bid. The player answers when
  /// free agency closes.
  Map<String, dynamic> placeBid(
      String teamId, String playerId, ContractTerms offer) {
    if (!managed.contains(teamId)) {
      throw ArgumentError('Only a manager can bid.');
    }
    if (phase != SeasonPhase.freeAgency) {
      throw ArgumentError('Free agency is not open.');
    }
    final player = freeAgents.where((p) => p.id == playerId).firstOrNull;
    if (player == null) {
      throw ArgumentError('That player is not a free agent.');
    }
    final problem = validateBid(team(teamId), freeAgents,
        bids[teamId] ?? const {}, player, offer, config.salaryCap);
    if (problem != null) throw ArgumentError(problem);
    return _order({
      'type': 'bid',
      'team': teamId,
      'player': playerId,
      'salary': offer.salary,
      'years': offer.years,
    });
  }

  Map<String, dynamic> withdrawBid(String teamId, String playerId) {
    if (!(bids[teamId]?.containsKey(playerId) ?? false)) {
      throw ArgumentError('You have no bid for that player.');
    }
    return _order({'type': 'unbid', 'team': teamId, 'player': playerId});
  }
}
