part of 'league.dart';

/// The shape of a season: the schedule, closing each round, the playoffs and
/// starting the next season.
///
/// [_closeRound] runs after every round, and shows in order what happens then.
/// After the final it hands over to the draft.
extension LeagueSeason on League {
  /// [closedAt] is when the last game ended. The next round's deadline counts
  /// from then, so playing early never brings a pile-up of overdue rounds.
  void _closeRound(Round round, int closedAt) {
    // Anyone who has joined since can be assessed like the rest.
    _attachScouting();
    _followProspects(round.index,
        minorGames: phase == SeasonPhase.regular);
    if (phase == SeasonPhase.regular) {
      _advanceCareers(round);
      _botTrades(round, closedAt);
      final played = round.index + 1;
      if (played % roundsPerWeek == 0) {
        // Computer clubs pick again as their scouts learn more.
        for (final t in teams) {
          if (!managed.contains(t.id)) _reline(t);
        }
        _publishNewsletter(played ~/ roundsPerWeek, closedAt);
      }
    }
    currentRoundIndex++;
    if (phase == SeasonPhase.regular) _tradeDeadlineNews(closedAt);
    final nextStart = closedAt + config.roundInterval;
    if (currentRoundIndex < rounds.length) {
      rounds[currentRoundIndex].startMs = nextStart;
      return;
    }

    if (phase == SeasonPhase.regular) {
      phase = SeasonPhase.playoffs;
      final seeds =
          playoffQualifiers(standings(), divisions(), config.playoffTeams);
      final order = _bracketOrder(seeds.length);
      _addStage(0, [
        for (var i = 0; i < order.length; i += 2)
          (
            (seeds[order[i] - 1].id, order[i]),
            (seeds[order[i + 1] - 1].id, order[i + 1])
          )
      ]);
      for (final id in managed) {
        _post(
            round.startMs,
            seeds.any((t) => t.id == id)
                ? 'You have made the playoffs!'
                : 'You missed the playoffs.',
            id);
      }
      _addPlayoffRound(0, nextStart);
      return;
    }

    final stage = series.last.stage;
    final current = series.where((s) => s.stage == stage).toList();
    if (current.any((s) => !s.decided)) {
      _addPlayoffRound(stage, nextStart);
    } else if (current.length > 1) {
      _addStage(stage + 1, [
        for (var i = 0; i < current.length; i += 2)
          (
            (current[i].winnerId, current[i].winnerSeed),
            (current[i + 1].winnerId, current[i + 1].winnerSeed)
          )
      ]);
      _addPlayoffRound(stage + 1, nextStart);
    } else {
      final winner = team(current.single.winnerId);
      winner.championships++;
      champions.add(Champion(season, winner.id, winner.name));
      awards.addAll(_awardsFor(season));
      teamSeasons.addAll(_teamSeasonsFor(winner.id, stage));
      _post(closedAt, 'The ${winner.name} are Season $season champions!');
      // A world that began before the minor leagues may have nobody to pick.
      final holdDraft = prospects.isNotEmpty;
      if (holdDraft) draft = Draft(season, _draftOrder());
      phase = holdDraft ? SeasonPhase.draft : SeasonPhase.offseason;
      currentRoundIndex = rounds.length - 1;
      _nextSeasonStart = closedAt + config.roundInterval;
    }
  }

  /// Seed order such that the top seeds can only meet late: 1v8, 4v5, 2v7, 3v6.
  List<int> _bracketOrder(int size) {
    var order = [1];
    while (order.length < size) {
      final total = order.length * 2 + 1;
      order = [
        for (final s in order) ...[s, total - s]
      ];
    }
    return order;
  }

  void _addStage(int stage, List<((String, int), (String, int))> pairs) {
    for (var i = 0; i < pairs.length; i++) {
      var (a, b) = pairs[i];
      if (b.$2 < a.$2) (a, b) = (b, a);
      series.add(Series('s$season-$stage-$i', stage, a.$1, b.$1, a.$2, b.$2,
          config.seriesLength));
    }
  }

  void _addPlayoffRound(int stage, int startMs) {
    final index = rounds.length;
    final games = <Fixture>[];
    var number = 1;
    for (final s in series.where((s) => s.stage == stage && !s.decided)) {
      final played = s.highWins + s.lowWins;
      number = played + 1;
      final highHosts = played.isEven;
      games.add(Fixture('${s.id}-g$number', highHosts ? s.highId : s.lowId,
          highHosts ? s.lowId : s.highId,
          series: s));
    }
    rounds.add(Round(
        index,
        '${playoffStageName(config.playoffTeams, stage)}, Game $number',
        startMs,
        games));
  }

  void _buildSeason(int startMs) {
    rounds.clear();
    series.clear();
    currentRoundIndex = 0;
    phase = SeasonPhase.regular;
    // Shuffle so each season has a different order of opponents.
    final order = [...teams];
    Rng.keyed(secret, 'schedule:$season').shuffle(order);
    final split = divisions();
    final pairings = config.divisionSchedule
        ? divisionRoundRobin([
            for (final t in order) split[t.id]!,
          ])
        : roundRobin(teams.length, config.roundRobinCycles);
    for (var r = 0; r < pairings.length; r++) {
      rounds.add(Round(r, 'Round ${r + 1}', startMs + r * config.roundInterval, [
        for (var g = 0; g < pairings[r].length; g++)
          Fixture('s$season-r$r-g$g', order[pairings[r][g].$1].id,
              order[pairings[r][g].$2].id)
      ]));
    }
  }

  void _startNextSeason() {
    _weekMarks.clear();
    _weekPoints.clear();
    reviews.clear();
    phase = SeasonPhase.finalCuts;
    for (final t in teams) {
      _forceCuts(t);
      _lapseStaff(t);
    }
    for (final t in teams) {
      t.record = TeamRecord();
    }
    _turnCareerPage();
    season++;
    _refreshAskingPrices();
    ready.clear();
    pickOwners.removeWhere((id, _) => PickRef.parse(id)!.season < season);
    // The new season also waits to be started.
    _buildSeason(_nextSeasonStart + config.roundInterval);
    _newDraftClass();
    _addClubProspects();
    for (final t in teams) {
      if (managed.contains(t.id)) continue;
      _computerCallUps(t);
      // Players have changed over the summer, so computer clubs pick again.
      _reline(t);
    }
    for (final t in teams) {
      _chooseWhoMovesOn(t, _nextSeasonStart);
    }
    for (final t in teams) {
      if (managed.contains(t.id)) _projectSeason(t, _nextSeasonStart);
    }
    _post(_nextSeasonStart, 'Season $season is under way.');
  }
}
