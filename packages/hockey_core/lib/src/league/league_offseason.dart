part of 'league.dart';

/// The summer: awards, retirements, contracts running out and free agency.
///
/// After the draft come [_openFreeAgency], [_closeFreeAgency] and [_afterBidding].
/// The new season itself starts in league_season.dart.
extension LeagueOffseason on League {
  /// Settles [t]'s contracts as a season ends. Computer clubs, and managers
  /// who leave automatic re-signing on, keep whoever they can afford, best
  /// first. Anyone left unsigned becomes a free agent, and a cheap young
  /// call-up holds the spot, so every roster stays complete.
  void _settleContracts(Team t) {
    final expiring = [
      for (final p in t.roster)
        if (p.contract.expiring) p
    ]..sort((a, b) => b.rank != a.rank
        ? b.rank.compareTo(a.rank)
        : a.id.compareTo(b.id));
    for (final p in t.roster) {
      if (!p.contract.expiring) p.contract.years--;
    }
    // Contracts just counted down to their last season are not up yet, so
    // work from the list taken beforehand.
    final auto = !managed.contains(t.id) || t.plan.automation.autoResign;
    final settled = <String>{};
    int minimumCost() => t.roster.fold(deadMoney(t), (sum, p) {
          final c = p.contract;
          if (!expiring.contains(p) || settled.contains(p.id)) {
            return sum + c.salary;
          }
          return sum + (c.extension?.salary ?? minSalary);
        });

    final departed = <Player>[];
    for (final p in expiring) {
      var terms = p.contract.extension;
      if (terms == null && p.refusesToResign && managed.contains(t.id)) {
        _post(_nextSeasonStart,
            '${p.name} was too unhappy to re-sign.', t.id);
      }
      if (terms == null &&
          auto &&
          !p.contract.letGo &&
          !p.contract.movingOn &&
          !p.refusesToResign) {
        // Signing for a manager costs more than negotiating would have.
        final asking = managed.contains(t.id)
            ? ContractTerms(
                autoSalary(p.asking!.salary, config.salaryCap),
                p.asking!.years)
            : p.asking!;
        if (minimumCost() - minSalary + asking.salary <= config.salaryCap) {
          terms = asking;
          if (managed.contains(t.id)) {
            _post(
                _nextSeasonStart,
                '${p.name} was re-signed for you: '
                '${formatMoney(asking.salary)} for ${asking.years} '
                'season${asking.years == 1 ? '' : 's'}.',
                t.id);
          }
        }
      }
      if (terms == null) {
        departed.add(p);
      } else {
        p.contract = Contract(terms.salary, terms.years);
        settled.add(p.id);
      }
    }

    for (final gone in departed) {
      // Attached straight away, like every new player, so that their club
      // judges them by its scouts from the start.
      final callUp = _attach(generateCallUp(
        secret: secret,
        key: '$season:${gone.id}',
        position: gone.position,
        team: t,
        teams: teams,
        vault: _vault,
      ));
      t.roster[t.roster.indexOf(gone)] = callUp;
      final chose = gone.contract.movingOn;
      gone
        ..previousSalary = gone.contract.salary
        ..movedOnFrom = chose ? t.id : null
        ..contract = Contract(minSalary, 1);
      _freshStart(gone);
      freeAgents.add(gone);
      if (managed.contains(t.id)) {
        _post(
            _nextSeasonStart,
            '${gone.name} ${chose ? 'moved on' : 'left the club'} and is a free '
            'agent. ${callUp.name} was called up to hold the spot.',
            t.id);
      }
    }
    if (departed.isNotEmpty) {
      t.roster.sort((a, b) => a.lastName.compareTo(b.lastName));
      // Fill the places the departed held in the saved lines, and in the lines
      // for one game if any are set.
      t.plan = resolveLineup(t, t.plan, const {}).plan;
      final tonight = t.tonight;
      if (tonight != null) t.tonight = _refit(t, tonight, const {});
    }
  }

  /// Players whose contracts run out this summer, and who are done playing, leave
  /// the game for good. Their contracts end with them, so nothing stays on the
  /// cap. A call-up takes each place straight away, so the salaries that
  /// [_settleContracts] works from already include them. Returns the retirees.
  List<Player> _retireFrom(Team t) {
    final retired = [
      for (final p in t.roster)
        if (p.contract.expiring &&
            p.contract.extension == null &&
            retiresAfterSeason(secret, season, p))
          p
    ];
    if (retired.isEmpty) return retired;
    final heirs = <String, String>{};
    for (final p in retired) {
      _induct(p, t);
      t.roster.remove(p);
      _vault.remove(p.id);
      final callUp = _newCallUp(t, p.position);
      t.roster.add(callUp);
      heirs[p.id] = callUp.id;
    }
    t.roster.sort((a, b) => a.lastName.compareTo(b.lastName));
    _reline(t, heirs);
    return retired;
  }

  /// The season's awards, picked from the league's own statistics. A player
  /// must have played [awardGames] games to be picked.
  List<SeasonAward> _awardsFor(int season) {
    final skaters = [
      for (final t in teams)
        for (final p in t.roster)
          if (p.position != Position.g && p.season.gp >= awardGames) (p, t)
    ];
    final goalies = [
      for (final t in teams)
        for (final p in t.roster)
          if (p.position == Position.g &&
              p.season.gp >= awardGames &&
              p.season.shotsAgainst >= 100)
            (p, t)
    ];
    final found = <SeasonAward>[];

    // The best of [from] by [score], ties going to the lower id.
    void award(String title, Iterable<(Player, Team)> from, num Function(Player) score,
        String Function(Player) detail) {
      (Player, Team)? best;
      for (final e in from) {
        final b = best;
        if (b == null ||
            score(e.$1) > score(b.$1) ||
            (score(e.$1) == score(b.$1) && e.$1.id.compareTo(b.$1.id) < 0)) {
          best = e;
        }
      }
      if (best == null) return;
      found.add(SeasonAward(season, title, best.$1.id, best.$1.name,
          best.$2.name, detail(best.$1)));
    }

    String line(Player p) =>
        '${p.season.points} points in ${p.season.gp} games '
        '(${p.season.goals} goals)';
    award('Scoring champion', skaters, (p) => p.season.points * 100 + p.season.goals,
        line);
    // Most assists, with points to settle a tie.
    String assists(Player p) =>
        '${p.season.assists} assists and ${p.season.points} points in '
        '${p.season.gp} games';
    award('Most valuable player', skaters,
        (p) => p.season.assists * 100 + p.season.points, assists);
    award(
        'Best defenseman',
        skaters.where((e) => e.$1.position == Position.d),
        (p) => p.season.points * 100 + p.season.goals,
        line);
    award(
        'Rookie of the year',
        skaters.where((e) => e.$1.age <= 21),
        (p) => p.season.points * 100 + p.season.goals,
        line);
    award('Top goalie', goalies, (p) => p.season.savePct,
        (p) => '${p.season.savePct.toStringAsFixed(3)} save percentage in '
            '${p.season.gp} games');
    return found;
  }

  /// How every club did this season, for the history of each franchise.
  /// [finalStage] is the stage the final was played in.
  List<TeamSeason> _teamSeasonsFor(String championId, int finalStage) => [
        for (final t in teams)
          () {
            final r = t.record;
            final played =
                series.where((s) => s.highId == t.id || s.lowId == t.id);
            final result = t.id == championId
                ? 'Champions'
                : played.any((s) => s.stage == finalStage)
                    ? 'Lost in the final'
                    : played.isNotEmpty
                        ? 'Lost in the playoffs'
                        : 'Missed the playoffs';
            return TeamSeason(season, t.id, t.name, r.wins, r.losses,
                r.otLosses, r.points, result);
          }(),
      ];

  /// Takes a player who is retiring into the hall of fame, if they have won an
  /// award or their career reached [hallOfFamePoints]. Their history already
  /// includes the season just finished.
  void _induct(Player p, Team t) {
    var games = 0, goals = 0, assists = 0;
    for (final s in p.history) {
      games += s.stats.gp;
      goals += s.stats.goals;
      assists += s.stats.assists;
    }
    final won = awards.where((a) => a.playerId == p.id).length;
    if (won == 0 && goals + assists < hallOfFamePoints) return;
    hallOfFame.add(HallOfFameEntry(season, p.id, p.name, p.position.code,
        t.name, games, goals, assists, won));
  }

  /// Tells a club who has retired. Everyone is told when a player who was good
  /// retires.
  void _announceRetirements(Team t, List<Player> retired) {
    for (final p in retired) {
      if (managed.contains(t.id)) {
        _post(_nextSeasonStart,
            '${p.name} retired at ${p.age}. A call-up has taken the spot.', t.id);
      }
      if (p.overall >= 70) {
        _post(_nextSeasonStart, '${p.name} of the ${t.name} has retired.');
      }
    }
  }

  /// The year turns over: players age, contracts run down and whoever is left
  /// unsigned goes on the market.
  void _openFreeAgency() {
    // Judged on the season just played, before anything about it changes.
    final allowances = {for (final t in teams) t.id: allowanceFor(t)};
    // Everyone is still last season's age.
    _summerDevelopment();
    // Everyone cut or released during the season joins whoever was cut since
    // it ended, who is already waiting.
    freeAgents.addAll(awaitingMarket);
    awaitingMarket.clear();
    for (final p in freeAgents) {
      p
        ..season = StatLine()
        ..playoffs = StatLine()
        ..age += 1
        ..condition = 100
        ..returnRound = 0
        ..injury = null
        ..consecutiveStarts = 0;
    }
    for (final t in teams) {
      // A season of what was owed to cut players has been paid.
      for (final d in t.deadCap) {
        d.amounts.removeAt(0);
      }
      t.deadCap.removeWhere((d) => d.amounts.isEmpty);
      // Seasons are archived before anyone leaves or arrives.
      for (final p in t.roster) {
        if (p.season.gp > 0) {
          p.history.add(SeasonRecord('Season $season', t.name, p.season));
        }
        p.season = StatLine();
        p.playoffs = StatLine();
        p.age++;
        p.condition = 100;
        p.returnRound = 0;
        p.injury = null;
        p.consecutiveStarts = 0;
      }
      final retired = _retireFrom(t);
      _settleContracts(t);
      _announceRetirements(t, retired);
      for (final p in t.prospects) {
        p.age++;
      }
      _expireProspects(t);
    }
    freeAgents.sort(_bestFirst);
    phase = SeasonPhase.freeAgency;
    _refreshAskingPrices();
    // Contracts have changed, so earlier offers no longer mean what they did.
    tradeOffers.clear();
    for (final t in teams) {
      _staffLeaves(t);
    }
    _renewBudgets(allowances);
    for (final t in teams) {
      if (managed.contains(t.id)) continue;
      _computerHires(t);
      _computerBuilds(t);
    }
    ready.clear();
    _post(
        _nextSeasonStart,
        'Free agency is open: ${freeAgents.length} players are looking for '
        'a club.',
        null,
        'freeAgency');
    _nextSeasonStart += config.roundInterval;
  }

  /// Every free agent, best first, takes the most appealing offer that is good
  /// enough. Managers' bids were made without seeing anyone else's. Computer
  /// clubs decide as each player comes up, so one that misses out can still
  /// spend on the next. Whoever gets no good offer leaves the league.
  void _closeFreeAgency() {
    final time = _nextSeasonStart;
    // New signings cannot be pushed out again by a later one.
    final arrived = <String>{};
    final changed = <Team>{};
    final signed = <(Player, Team, ContractTerms)>[];

    for (final player in freeAgents) {
      final floor = lowestAppeal(secret, season, player);
      final offers = <(Team, ContractTerms)>[];
      for (final t in teams) {
        // Nobody goes back to the club they chose to leave.
        if (player.movedOnFrom == t.id) continue;
        final ContractTerms? offer;
        if (managed.contains(t.id)) {
          offer = bids[t.id]?[player.id];
        } else {
          final out = replaceable(t, player.position, arrived).firstOrNull;
          // A club with money to spare takes any step up, and pays for it.
          final flush = payroll(t) < config.salaryCap * .92;
          final seen = _clubEstimate(t.id, player).round();
          offer = out == null || seen < out.rank + (flush ? 0 : 2)
              ? null
              : computerBid(
                  secret,
                  season,
                  t.id,
                  player,
                  config.salaryCap - payroll(t) + out.contract.salary,
                  config.salaryCap,
                  seen: seen,
                  flush: flush);
        }
        if (offer != null) offers.add((t, offer));
      }

      final good = [
        for (final o in offers)
          if (offerAppeal(player, o.$2) >= floor) o
      ];
      // Equal offers are settled by the player's own preference.
      Rng.keyed(secret, 'choice:$season:${player.id}').shuffle(good);
      (Team, ContractTerms)? best;
      for (final o in good) {
        if (best == null ||
            offerAppeal(player, o.$2) > offerAppeal(player, best.$2)) {
          best = o;
        }
      }

      for (final (t, offer) in offers) {
        if (!managed.contains(t.id) || t == best?.$1) continue;
        final good = offerAppeal(player, offer) >= floor;
        _post(
            time,
            best == null
                ? '${player.name} turned down your offer and left the league.'
                : '${player.name} signed with the ${best.$1.name} for '
                    '${_describe(best.$2)}.'
                    '${good ? '' : ' Your offer was too low.'}',
            t.id);
      }
      if (best == null) continue;

      final (club, terms) = best;
      final out = replaceable(club, player.position, arrived).first;
      club.roster.remove(out);
      _vault.remove(out.id);
      final numbers = {for (final p in club.roster) p.number};
      if (numbers.contains(player.number)) {
        player.number = [for (var n = 2; n < 99; n++) n]
            .firstWhere((n) => !numbers.contains(n));
      }
      player
        ..contract = Contract(terms.salary, terms.years)
        ..movedOnFrom = null;
      _freshStart(player, 65);
      club.roster.add(player);
      arrived.add(player.id);
      changed.add(club);
      signed.add((player, club, terms));
      if (managed.contains(club.id)) {
        _post(
            time,
            'You signed free agent ${player.name} for ${_describe(terms)}. '
            '${out.name} made way. Check your lines.',
            club.id);
      }
    }

    for (final t in changed) {
      t.roster.sort((a, b) => a.lastName.compareTo(b.lastName));
      _reline(t);
    }
    _dropStaleOffers();
    // Whoever is still without a club has left the league.
    for (final p in freeAgents) {
      if (!arrived.contains(p.id)) _vault.remove(p.id);
    }
    freeAgents.clear();
    bids.clear();

    // The biggest deals are news to everyone.
    signed.sort((a, b) => b.$3.salary != a.$3.salary
        ? b.$3.salary.compareTo(a.$3.salary)
        : a.$1.id.compareTo(b.$1.id));
    for (final (player, club, terms) in signed.take(5).toList().reversed) {
      _post(time,
          'The ${club.name} signed ${player.name} for ${_describe(terms)}.');
    }
  }

  String _describe(ContractTerms t) => '${formatMoney(t.salary)} for ${t.years} '
      'season${t.years == 1 ? '' : 's'}';

  /// Bidding can leave a manager over the cap, and then there is time to get
  /// under before the season. Otherwise it starts straight away.
  void _afterBidding() {
    final over = [
      for (final id in managed)
        if (payroll(team(id)) > config.salaryCap) id
    ];
    if (over.isEmpty) {
      _startNextSeason();
      return;
    }
    phase = SeasonPhase.finalCuts;
    ready.clear();
    for (final id in over) {
      _post(
          _nextSeasonStart,
          'You are ${formatMoney(payroll(team(id)) - config.salaryCap)} over '
          'the salary cap. Cut or trade before the deadline, or players will '
          'be cut for you.',
          id,
          'contracts');
    }
    _nextSeasonStart += config.roundInterval;
  }
}
