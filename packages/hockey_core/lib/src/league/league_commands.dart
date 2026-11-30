part of 'league.dart';

/// Every order that changes the league, and how each is carried out.
///
/// A League method builds an order with [_order]. [applyCommand] makes the change,
/// both then and when the server replays stored orders after a restart. Replayed
/// orders are not checked again and run with the newest code, so every stored kind
/// of order must keep working: do not rename one or change what its fields mean.
extension LeagueCommands on League {
  Map<String, dynamic> _order(Map<String, dynamic> body) {
    final command = {'t': worldMs, ...body};
    applyCommand(command);
    return command;
  }

  /// Replays a stored command. The caller must first [advanceTo] its time.
  void applyCommand(Map<String, dynamic> c) {
    final teamId = c['team'] as String;
    switch (c['type']) {
      case 'claim':
        managed.add(teamId);
        // A manager who built the club names it themselves.
        final city = c['city'] as String?;
        if (city != null) {
          final pick = mascotNamed(c['mascot'] as String)!;
          team(teamId)
            ..city = city
            ..nickname = pick.name
            ..abbreviation = clubCode(city, pick)
            ..color = pick.primary
            ..mascot = pick.name;
        }
        // A new manager picks their own staff, with the money to do it.
        team(teamId).operations
          ..staff.clear()
          ..scouts.clear()
          ..expiring.clear()
          ..wagesSpent = 0;
        // Their lines are theirs to put together, starting from the bench.
        // Until then their assistant coach picks, by the club's own scouting.
        _attachScouting();
        _assistantLines(team(teamId));
        team(teamId).linesChosen = false;
        _post(worldMs, 'Welcome, GM. Check your lines before the next game.',
            teamId, 'lines');
        _announceMovingOn(team(teamId), worldMs);
        // Before the first game of a season, the new manager gets the projection
        // straight away.
        if (phase == SeasonPhase.regular &&
            currentRoundIndex == 0 &&
            !rounds[0].opened) {
          _projectSeason(team(teamId), worldMs);
        }
      case 'mockDraft':
        _runMockDraft();
      case 'play':
        ready.add(teamId);
        if (ready.containsAll(playingManagers())) {
          // The next [advanceTo] starts it, even at this same instant.
          final round = currentRound;
          if (round == null) {
            _nextSeasonStart = worldMs;
          } else {
            round.startMs = worldMs;
          }
        }
      case 'plan':
        // A game under way keeps the plan it started with.
        team(teamId).plan =
            GamePlan.fromJson((c['plan'] as Map).cast<String, dynamic>());
        if (c['lines'] == true) team(teamId).linesChosen = true;
      case 'tonight':
        final plan = c['plan'] as Map?;
        team(teamId).tonight =
            plan == null ? null : GamePlan.fromJson(plan.cast<String, dynamic>());
      case 'needs':
        team(teamId).operations.needs
          ..clear()
          ..addAll([
            for (final r in c['roles'] as List) Role.values.byName(r as String)
          ]);
      case 'offer':
        final player = team(teamId).player(c['player'] as String);
        final terms = ContractTerms(c['salary'] as int, c['years'] as int);
        final result = answerOffer(secret, season, player, terms);
        if (result.reply.accepted) {
          player.contract
            ..extension = terms
            ..letGo = false;
          _post(
              worldMs,
              '${player.name} signed a new deal: '
              '${formatMoney(terms.salary)} for ${terms.years} '
              'season${terms.years == 1 ? '' : 's'}.',
              teamId);
        } else {
          player.contract
            ..rejections += result.cost
            ..insults += result.insult ? 1 : 0
            ..talksOver = result.reply.talksOver
            ..turnedDown.add(terms);
        }
      case 'cut':
        _cut(team(teamId), c['player'] as String, worldMs,
            prospectId: c['prospect'] as String?);
      case 'letGo':
        team(teamId).player(c['player'] as String).contract.letGo =
            c['value'] as bool;
      case 'bid':
        (bids[teamId] ??= {})[c['player'] as String] =
            ContractTerms(c['salary'] as int, c['years'] as int);
      case 'unbid':
        bids[teamId]?.remove(c['player'] as String);
      case 'swap':
        _swap(
            team(teamId),
            team(c['other'] as String),
            (c['give'] as List).cast(),
            (c['get'] as List).cast(),
            worldMs,
            cashGive: c['cashGive'] as int? ?? 0,
            cashGet: c['cashGet'] as int? ?? 0);
      case 'propose':
        final offer = TradeOffer(
            'o${_nextOffer++}',
            teamId,
            c['other'] as String,
            (c['give'] as List).cast(),
            (c['get'] as List).cast(),
            cashGive: c['cashGive'] as int? ?? 0,
            cashGet: c['cashGet'] as int? ?? 0);
        tradeOffers.add(offer);
        _post(worldMs, 'The ${team(teamId).name} have offered you a trade.',
            offer.toId, 'trades');
      case 'answer':
        final offer = tradeOffers.firstWhere((o) => o.id == c['offer']);
        tradeOffers.remove(offer);
        if (c['accept'] as bool) {
          _swap(team(offer.fromId), team(offer.toId), offer.give, offer.get,
              worldMs,
              cashGive: offer.cashGive, cashGet: offer.cashGet);
        } else {
          _post(worldMs,
              'The ${team(teamId).name} declined your trade offer.',
              offer.fromId);
        }
      case 'cancel':
        tradeOffers.removeWhere((o) => o.id == c['offer']);
      case 'hire':
        _hire(
            team(teamId).operations,
            candidatesFor(teamId)
                .firstWhere((m) => m.id == c['candidate']));
      case 'dismiss':
        final ops = team(teamId).operations;
        final gone = ops.staff.remove(
            StaffRole.values.byName(c['role'] as String));
        if (gone != null) ops.expiring.remove(gone.id);
      case 'resignStaff':
        final ops = team(teamId).operations;
        final id = c['id'] as String;
        ops
          ..wagesSpent += _wageOf(ops, id)!
          ..expiring.remove(id);
      case 'upgrade':
        _upgrade(team(teamId).operations,
            Facility.values.byName(c['facility'] as String));
      case 'hireScout':
        final scout =
            scoutsFor(teamId).firstWhere((s) => s.id == c['candidate']);
        team(teamId).operations
          ..scouts.add(scout)
          ..wagesSpent += scout.wage;
      case 'releaseScout':
        team(teamId)
            .operations
            .scouts
            .removeWhere((s) => s.id == c['scout']);
        team(teamId)
            .operations
            .focus
            .removeWhere((f) => f.scoutId == c['scout']);
        team(teamId).operations.expiring.remove(c['scout']);
      case 'scoutNow':
        final ops = team(teamId).operations;
        final best = _bestScout(ops);
        final id = c['player'] as String;
        if (best != null && !ops.focus.any((f) => f.playerId == id)) {
          ops.focus.add(FocusLook(id, best.id, scoutNowLooks));
        }
      case 'scoutPriority':
        team(teamId).operations.priorities.add(c['player'] as String);
      case 'scoutCancel':
        final ops = team(teamId).operations;
        final id = c['player'] as String;
        ops.focus.removeWhere((f) => f.playerId == id);
        ops.priorities.remove(id);
      case 'assignScout':
        for (final s in team(teamId).operations.scouts) {
          if (s.id == c['scout']) {
            s.task = ScoutTask.values.asNameMap()[c['task']] ??
                ScoutTask.prospects;
          }
        }
      case 'pick':
        _makePick(c['player'] as String, worldMs);
      case 'callUp':
        _callUp(team(teamId), c['player'] as String, worldMs);
      case 'releaseProspect':
        _removeProspect(team(teamId),
            team(teamId).prospects.firstWhere((p) => p.id == c['player']));
      default:
        throw FormatException('Unknown command ${c['type']}');
    }
    // Here rather than in [_order], so that replaying an order after a restart
    // leaves exactly the league it did the first time.
    _attachScouting();
    revision++;
  }
}
