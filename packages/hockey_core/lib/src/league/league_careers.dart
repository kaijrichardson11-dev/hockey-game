part of 'league.dart';

/// How players change over time: development, morale, trade requests, and the
/// projection each manager gets before a season.
///
/// [_advanceCareers] runs after each regular season round, and
/// [_summerDevelopment] when free agency opens. The numbers are in careers.dart.
extension LeagueCareers on League {
  /// Before a season: how a club's lineup rates against the league as its
  /// scouts see it, what the offseason changed, and where that leaves the club.
  void _projectSeason(Team club, int timeMs) {
    final strengths = {
      for (final t in teams)
        t.id: lineupStrength(t.roster, (p) => _clubEstimate(club.id, p)),
    };
    final order = strengths.entries.toList()
      ..sort((a, b) => b.value != a.value
          ? b.value.compareTo(a.value)
          : a.key.compareTo(b.key));
    final rank = order.indexWhere((e) => e.key == club.id) + 1;
    final now = strengths[club.id]!;
    final current = {for (final p in club.roster) p.id};
    final before = club.lastRoster.toSet();
    String names(Iterable<String> ids) => [
          for (final id in ids)
            if (_playerNamed(id) case final p?) p.shortName
        ].take(5).join(', ');
    final arrived = names(current.where((id) => !before.contains(id)));
    final left = names(before.where((id) => !current.contains(id)));
    final playoffs = config.playoffTeams;
    final outlook = rank <= playoffs - 2
        ? 'expect the playoffs'
        : rank <= playoffs + 2
            ? 'the playoffs are a close call'
            : 'the playoffs are a long shot';
    final change = now - club.projectedStrength;
    _post(
        timeMs,
        [
          'Season $season projection: after the offseason, your lineup rates '
              '${_ordinal(rank)} of ${teams.length}, so $outlook.',
          if (club.projectedStrength > 0)
            'Strength is ${change >= 0 ? 'up' : 'down'} '
                '${change.abs().round()} on last season.',
          if (arrived.isNotEmpty) 'New faces: $arrived.',
          if (left.isNotEmpty) 'Gone: $left.',
        ].join(' '),
        club.id,
        'roster');
    club.lastRoster = [for (final p in club.roster) p.id];
    club.projectedStrength = now;
  }

  String _ordinal(int n) {
    if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
    return switch (n % 10) {
      1 => '${n}st',
      2 => '${n}nd',
      3 => '${n}rd',
      _ => '${n}th',
    };
  }

  void _develop(Team t, Player p, double part, double experience) => develop(
        secret,
        season,
        p,
        _vault[p.id]!,
        part: part,
        experience: experience,
        facility: t.operations.level(Facility.training),
      );

  /// After a regular season round, everyone improves or declines a little and
  /// takes stock of how things are going.
  void _advanceCareers(Round round) {
    final part = seasonShare / _regularRounds;
    for (final t in teams) {
      final game = round.games.where((f) => f.involves(t.id)).firstOrNull;
      for (final p in t.roster) {
        final line = game?.result?.stats[p.id];
        _develop(t, p, part,
            roundExperience(p.position, line == null ? null : line.toiSeconds / 60));
      }
      for (final p in t.prospects) {
        _develop(t, p, part, prospectExperience);
      }
      final regulars = expectedRegulars(t);
      for (final p in t.roster) {
        settleMorale(
            p, moraleTarget(t, p, regular: regulars.contains(p.id)));
        _checkTradeRequest(t, p);
      }
    }
    _refreshAskingPrices();
  }

  /// A player who is really unhappy asks to be traded, and the request lapses
  /// once they are content again. Their club is told when it is made.
  void _checkTradeRequest(Team t, Player p) {
    if (!p.wantsTrade && p.morale < tradeRequestBelow) {
      p.wantsTrade = true;
      if (managed.contains(t.id)) {
        _post(worldMs, '${p.name} has asked to be traded. Trade them, or '
            'help them get back to content.', t.id, 'trades');
      }
    } else if (p.wantsTrade && p.morale >= tradeRequestCleared) {
      p.wantsTrade = false;
    }
  }

  /// The rest of the year's development, followed by each manager's report on
  /// the whole season.
  void _summerDevelopment() {
    const part = 1 - seasonShare;
    for (final t in teams) {
      for (final p in t.roster) {
        _develop(
            t, p, part, seasonExperience(p.dressedGames / _regularRounds));
      }
      for (final p in t.prospects) {
        _develop(t, p, part, prospectExperience);
      }
      if (managed.contains(t.id)) _reportDevelopment(t);
    }
  }

  void _reportDevelopment(Team t) {
    // Only what the scouts have worked out: nobody is told for nothing.
    final players = [...t.roster, ...t.prospects];
    String list(Trend trend) => [
          for (final p in players)
            if (reportOn(t.id, p)?.trend == trend) p.shortName
        ].take(6).join(', ');
    for (final (trend, word) in const [
      (Trend.falling, 'slipping'),
      (Trend.rising, 'improving'),
    ]) {
      final names = list(trend);
      if (names.isEmpty) continue;
      _post(_nextSeasonStart,
          'Season $season: your scouts see these players $word: $names.', t.id);
    }
  }

  /// A new season: last year goes on record and old feelings fade.
  void _turnCareerPage() {
    for (final t in teams) {
      for (final p in [...t.roster, ...t.prospects]) {
        p.ratingHistory.add((season, p.startOverall));
        p
          ..startOverall = p.overall
          ..morale = startingMorale + (p.morale - startingMorale) * .4
          ..healthyGames = 0
          ..dressedGames = 0;
      }
    }
  }

  /// Someone who has just joined a club starts with a clean slate.
  void _freshStart(Player p, [double morale = startingMorale]) {
    p
      ..morale = morale
      ..healthyGames = 0
      ..dressedGames = 0
      ..contract.movingOn = false;
  }

  /// Each season a player or two at every club who are in the last year of
  /// their contracts decide to leave when it ends, however well the club is
  /// doing. Unhappy players are the likeliest. Managers are told as the season
  /// starts, so there is time to trade them.
  void _chooseWhoMovesOn(Team t, int timeMs) {
    final candidates = [
      for (final p in t.roster)
        if (p.contract.unsigned) p
    ];
    if (candidates.isEmpty) return;
    final rng = Rng.keyed(secret, 'moving-on:$season:${t.id}');
    final count = math.min(candidates.length, rng.chance(.5) ? 2 : 1);
    for (var i = 0; i < count; i++) {
      final p = rng.weighted(candidates, _restlessness);
      candidates.remove(p);
      p.contract.movingOn = true;
    }
    if (managed.contains(t.id)) _announceMovingOn(t, timeMs);
  }

  /// How likely [p] is to be one of those who leave, against the rest.
  double _restlessness(Player p) {
    var weight = 1 + math.max(0, startingMorale - p.morale) / 12;
    if (p.traits.contains(Trait.hothead)) weight += 1;
    if (p.traits.contains(Trait.superstar)) weight += .5;
    if (p.traits.contains(Trait.teamPlayer)) weight *= .5;
    return weight;
  }

  /// Tells [t]'s manager who has decided to leave.
  void _announceMovingOn(Team t, int timeMs) {
    final names = [
      for (final p in t.roster)
        if (p.contract.movingOn) p.name
    ];
    if (names.isEmpty) return;
    final one = names.length == 1;
    _post(
        timeMs,
        '${names.join(' and ')} ${one ? 'wants' : 'want'} a change when '
        '${one ? 'their contract ends' : 'their contracts end'} after this '
        'season, and will not re-sign. You could trade '
        '${one ? 'them' : 'either of them'} first.',
        t.id,
        'contracts');
  }
}
