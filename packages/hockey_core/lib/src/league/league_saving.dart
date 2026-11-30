part of 'league.dart';

/// Saving and loading.
///
/// [toState] writes the whole world, hidden ratings included, and only between
/// rounds. [_restoreLeague], at the bottom of this file, reads it back and brings
/// older saves up to date. Give anything new a default when reading it, so that
/// earlier saves still load.
extension LeagueSaving on League {
  /// Everything needed to restore the world between rounds, apart from
  /// finished games, which are stored one by one from [onGameFinished].
  /// This contains the hidden ratings: it is for the database only.
  Map<String, dynamic> toState() {
    if (currentRound?.opened ?? false) {
      throw StateError('Games are in progress.');
    }
    return {
      'v': _stateVersion,
      'config': config.toJson(),
      'world': worldMs,
      'season': season,
      'phase': phase.name,
      'currentRound': currentRoundIndex,
      'nextSeasonStart': _nextSeasonStart,
      'managed': managed.toList(),
      'teams': [
        for (final t in teams)
          {
            ...teamToJson(t, private: true),
            'ratings': {
              for (final p in [...t.roster, ...t.prospects])
                p.id: ratingsToJson(_vault[p.id]!)
            },
          }
      ],
      'draftClass': [
        for (final p in prospects)
          {
            ...playerToJson(p.player, private: true),
            'minorLeague': p.league,
            'club': p.club,
            'ratings': ratingsToJson(_vault[p.id]!),
          }
      ],
      'scouting': {
        for (final e in knowledge.entries)
          e.key: {for (final k in e.value.entries) k.key: k.value.toJson()}
      },
      'picks': pickOwners,
      'callUps': _callUps,
      'reviews': {
        for (final e in reviews.entries)
          e.key: [for (final r in e.value) r.toJson()]
      },
      'weekMarks': {
        for (final e in _weekMarks.entries) e.key: e.value.toJson()
      },
      'weekPoints': _weekPoints,
      'rosterSize': rosterSize,
      'roleSet': _roleSet,
      'ratingScale': 2,
      'squadShape': 2,
      'movingOn': 1,
      'draft': draft?.toJson(),
      'freeAgents': [
        for (final p in freeAgents)
          {
            ...playerToJson(p, private: true),
            'ratings': ratingsToJson(_vault[p.id]!),
          }
      ],
      'awaitingMarket': [
        for (final p in awaitingMarket)
          {
            ...playerToJson(p, private: true),
            'ratings': ratingsToJson(_vault[p.id]!),
          }
      ],
      'bids': {
        for (final e in bids.entries)
          e.key: {
            for (final b in e.value.entries)
              b.key: [b.value.salary, b.value.years]
          }
      },
      'offers': [for (final o in tradeOffers) o.toJson()],
      'nextOffer': _nextOffer,
      'series': [for (final s in series) s.toJson()],
      'rounds': [
        for (final r in rounds)
          {
            'index': r.index,
            'label': r.label,
            'start': r.startMs,
            'games': [
              for (final f in r.games)
                {
                  'id': f.id,
                  'home': f.homeId,
                  'away': f.awayId,
                  'series': f.series?.id,
                }
            ],
          }
      ],
      'news': [for (final n in news) n.toJson()],
      'announced': announcedUpdate,
      'open': openClubs,
      'launched': launched,
      'champions': [for (final c in champions) c.toJson()],
      'awards': [for (final a in awards) a.toJson()],
      'teamSeasons': [for (final s in teamSeasons) s.toJson()],
      'hallOfFame': [for (final h in hallOfFame) h.toJson()],
    };
  }

  /// Brings a saved world down to today's squads: three forward lines, and no
  /// more than [rosterForwards] forwards and [rosterGoalies] goalies. The
  /// weakest go, at no cost to the cap.
  void _shrinkSquads() {
    for (final t in teams) {
      final lines = t.plan.forwardLines;
      if (lines.length > 3) lines.removeRange(3, lines.length);
      // Whoever still had the old default now waits as long as everyone.
      if (t.plan.automation.restBelowCondition == 60) {
        t.plan.automation.restBelowCondition = tiredBelow;
      }
      final released = <Player>[];
      for (final (fits, keep) in <(bool Function(Position), int)>[
        // One more than a squad now holds: _addDefender moves that one back.
        ((p) => p.isForward, rosterForwards + 1),
        ((p) => p == Position.g, rosterGoalies),
      ]) {
        final group = [
          for (final p in t.roster)
            if (fits(p.position)) p
        ]..sort((a, b) => a.overall != b.overall
            ? b.overall - a.overall
            : a.id.compareTo(b.id));
        released.addAll(group.skip(keep));
      }
      t.roster.removeWhere(released.contains);
      _reline(t);
      if (released.isNotEmpty && managed.contains(t.id)) {
        _post(
            worldMs,
            'Squads are smaller now, with three forward lines. Released at no '
            'cost: ${released.map((p) => p.name).join(', ')}.',
            t.id);
      }
    }
    _dropStaleOffers();
  }

  /// Moves one forward at each club back to defense: the best of those left
  /// out of the saved lines. Their overall stays where it was.
  void _addDefenders() {
    for (final t in teams) {
      int count(bool Function(Position) fits) =>
          t.roster.where((p) => fits(p.position)).length;
      if (count((p) => p.isForward) <= rosterForwards ||
          count((p) => p == Position.d) >= rosterDefense) {
        continue;
      }
      final dressed = {...t.plan.forwardLines.expand((l) => l)};
      final forwards = [
        for (final p in t.roster)
          if (p.position.isForward) p
      ]..sort((a, b) {
          final spare = (dressed.contains(a.id) ? 1 : 0) -
              (dressed.contains(b.id) ? 1 : 0);
          if (spare != 0) return spare;
          return a.overall != b.overall
              ? b.overall - a.overall
              : a.id.compareTo(b.id);
        });
      final moved = forwards.first;
      // The kind of defenseman the club has fewest of.
      int have(Role role) => t.roster.where((p) => p.role == role).length;
      var role = Role.defense.first;
      for (final other in Role.defense) {
        if (have(other) < have(role)) role = other;
      }
      final old = _vault[moved.id]!;
      final before = old.overall(moved.position);
      moved
        ..position = Position.d
        ..role = role;
      final fitted = old.shifted(before - old.overall(Position.d));
      _vault[moved.id] =
          fitted.withPotential(math.max(old.potential, before));
      moved.overall = _vault[moved.id]!.overallFor(Position.d);
      _reline(t);
      if (managed.contains(t.id)) {
        _post(
            worldMs,
            '${moved.name} has moved from forward to defense, as a '
            '${role.label}.',
            t.id);
      }
    }
  }

  /// Gives each club that has none an Iron Man: the hardiest of the
  /// defensemen who share a role with a teammate. Their overall stays put.
  void _addIronMen() {
    for (final t in teams) {
      final defense = [
        for (final p in t.roster)
          if (p.position == Position.d) p
      ];
      if (defense.isEmpty || defense.any((p) => p.role == Role.ironManD)) {
        continue;
      }
      final doubled = [
        for (final p in defense)
          if (defense.where((o) => o.role == p.role).length > 1) p
      ];
      double stamina(Player p) => _vault[p.id]![Attr.endurance];
      final pick = ([...(doubled.isEmpty ? defense : doubled)]
            ..sort((a, b) => stamina(a) != stamina(b)
                ? stamina(b).compareTo(stamina(a))
                : a.id.compareTo(b.id)))
          .first;
      pick.role = Role.ironManD;
      if (managed.contains(t.id)) {
        _post(worldMs,
            'New defense role: ${pick.name} is now your Iron Man.', t.id);
      }
    }
  }

  /// Moves what was already waiting, in a world saved with 18 hour steps, to
  /// the daily pace: the next game or step comes 6 hours later, and the games
  /// after it follow a day apart. A draft under way keeps its pick clock.
  void _slowToDaily() {
    const extra = 6 * hour;
    if (!launched) return;
    if (phase.betweenSeasons) {
      if (!(draft?.started == true && phase == SeasonPhase.draft)) {
        _nextSeasonStart += extra;
      }
      return;
    }
    final next = currentRoundIndex;
    if (next >= rounds.length || rounds[next].opened) return;
    final start = rounds[next].startMs + extra;
    for (var i = next; i < rounds.length; i++) {
      rounds[i].startMs = start + (i - next) * config.roundInterval;
    }
  }

  void _refreshAskingPrices() {
    for (final p in [for (final t in teams) ...t.roster, ...freeAgents]) {
      p.asking = askingTerms(secret, season, p, config.salaryCap);
    }
  }
}

/// Stretches one saved player, and what is remembered of them, onto the wider
/// scale of ratings.
void _widen(Player p, RatingsVault vault) {
  final wide = vault[p.id]!.widened(p.position);
  vault[p.id] = wide;
  p.overall = wide.overallFor(p.position);
  int stretch(int old) => widenOverall(old.toDouble()).round().clamp(1, 99);
  if (p.startOverall != 0) p.startOverall = stretch(p.startOverall);
  for (var i = 0; i < p.ratingHistory.length; i++) {
    final (season, overall) = p.ratingHistory[i];
    p.ratingHistory[i] = (season, stretch(overall));
  }
}

/// Rebuilds a saved league, bringing older saves up to date. [resultFor] supplies the stored result of each finished game this season.
League _restoreLeague(
  Map<String, dynamic> state, {
  required String secret,
  required MatchData Function(int season, String fixtureId) resultFor,
}) {
  if (state['v'] != _stateVersion) {
    throw FormatException('Unsupported world version ${state['v']}');
  }
  List<Map<String, dynamic>> maps(Object? list) =>
      [for (final item in list as List) (item as Map).cast()];

  // A world from before the shorter season and the extra defenseman.
  final oldShape = !state.containsKey('squadShape');
  final saved = (state['config'] as Map).cast<String, dynamic>();
  // Seasons used to play every opponent twice.
  final longSeason = oldShape && saved['cycles'] == 2;
  // Games and every other step used to be 18 hours apart. A world saved then
  // (before there was a Start league button) moves to a day apart.
  final oldPace = !state.containsKey('launched');
  final config = LeagueConfig.fromJson({
    ...saved,
    if (longSeason) 'cycles': 1,
    if (oldPace && saved['interval'] == 18 * 60) 'interval': 24 * 60,
    if (oldPace && saved['delay'] == 18 * 60) 'delay': 24 * 60,
  });
  // A world from before the spread of ratings was widened.
  final narrow = !state.containsKey('ratingScale');
  final teams = <Team>[];
  final vault = <String, Ratings>{};
  for (final j in maps(state['teams'])) {
    final team = teamFromJson(j);
    // A built club's colour is its mascot's, so clubs saved with the older,
    // duller colours take the current ones.
    final built = team.mascot == null ? null : mascotNamed(team.mascot!);
    if (built != null) team.color = built.primary;
    teams.add(team);
    for (final e in (j['ratings'] as Map).entries) {
      vault[e.key as String] =
          ratingsFromJson((e.value as Map).cast());
    }
    for (final p in [...team.roster, ...team.prospects]) {
      if (narrow) _widen(p, vault);
    }
    // Derived from the ratings, which also covers worlds saved without it.
    for (final p in [...team.roster, ...team.prospects]) {
      p.overall = vault[p.id]!.overallFor(p.position);
      if (p.startOverall == 0) p.startOverall = p.overall;
    }
    // A world from before contracts signs everyone now.
    if (!maps(j['roster']).first.containsKey('contract')) {
      assignStartingContracts(secret, team, config.salaryCap);
    }
  }
  final league = League._(secret, config, teams, vault)
    ..worldMs = state['world'] as int
    ..season = state['season'] as int
    ..phase = SeasonPhase.values.byName(state['phase'] as String)
    ..currentRoundIndex = state['currentRound'] as int
    .._nextSeasonStart = state['nextSeasonStart'] as int;
  league.managed.addAll((state['managed'] as List).cast<String>());
  // Absent in worlds saved before free agency.
  for (final j in maps(state['freeAgents'] ?? const [])) {
    final player = playerFromJson(j);
    vault[player.id] = ratingsFromJson((j['ratings'] as Map).cast());
    if (narrow) _widen(player, vault);
    league.freeAgents.add(player);
  }
  // Absent in worlds saved before players cut in a season came back.
  for (final j in maps(state['awaitingMarket'] ?? const [])) {
    final player = playerFromJson(j);
    vault[player.id] = ratingsFromJson((j['ratings'] as Map).cast());
    league.awaitingMarket.add(player);
  }
  for (final e in ((state['bids'] as Map?) ?? const {}).entries) {
    league.bids[e.key as String] =
        bidsFromJson((e.value as Map).cast<String, dynamic>());
  }
  league.series.addAll(maps(state['series']).map(Series.fromJson));
  final bySeries = {for (final s in league.series) s.id: s};
  for (final r in maps(state['rounds'])) {
    final index = r['index'] as int;
    final played = league.phase.betweenSeasons ||
        index < league.currentRoundIndex;
    league.rounds.add(Round(index, r['label'] as String, r['start'] as int, [
      for (final g in maps(r['games']))
        Fixture(g['id'] as String, g['home'] as String, g['away'] as String,
            series: bySeries[g['series']])
          ..result = played
              ? resultFor(league.season, g['id'] as String)
              : null
    ])
      ..opened = played);
  }
  league.tradeOffers.addAll(
      maps(state['offers'] ?? const []).map(TradeOffer.fromJson));
  league._nextOffer = state['nextOffer'] as int? ?? 1;
  // A world from before staff: computer clubs hire now, and managers choose
  // for themselves.
  for (final j in maps(state['teams'])) {
    if (j.containsKey('ops') || league.managed.contains(j['id'])) continue;
    league._computerHires(league.team(j['id'] as String));
  }
  for (final j in maps(state['draftClass'] ?? const [])) {
    final player = playerFromJson(j);
    vault[player.id] = ratingsFromJson((j['ratings'] as Map).cast());
    if (narrow) _widen(player, vault);
    league.prospects.add(
        Prospect(player, j['minorLeague'] as int, j['club'] as String));
  }
  for (final e in ((state['scouting'] as Map?) ?? const {}).entries) {
    league.knowledge[e.key as String] = {
      for (final k in (e.value as Map).entries)
        k.key as String: Knowledge.fromJson(k.value)
    };
  }
  // Scouting used to count visits only, and before that was out of 100.
  for (final (key, each) in const [('knowledge', 30), ('visits', 1)]) {
    for (final e in ((state[key] as Map?) ?? const {}).entries) {
      league.knowledge[e.key as String] = {
        for (final k in (e.value as Map).entries)
          k.key as String: () {
            final visits = ((k.value as num) / each).ceil();
            return Knowledge(visits, visits.toDouble(), 3);
          }()
      };
    }
  }
  // Clubs used to be allowed a scout for every minor league.
  for (final t in league.teams) {
    final scouts = t.operations.scouts;
    if (scouts.length > maxScouts) {
      scouts.removeRange(maxScouts, scouts.length);
    }
  }
  league.pickOwners
      .addAll(((state['picks'] as Map?) ?? const {}).cast<String, String>());
  league._callUps = state['callUps'] as int? ?? 0;
  for (final e in ((state['reviews'] as Map?) ?? const {}).entries) {
    league.reviews[e.key as String] =
        maps(e.value).map(GameReview.fromJson).toList();
  }
  for (final e in ((state['weekMarks'] as Map?) ?? const {}).entries) {
    league._weekMarks[e.key as String] = WeekMark.fromJson(e.value);
  }
  league._weekPoints.addAll(
      ((state['weekPoints'] as Map?) ?? const {}).cast<String, int>());
  // Lines picked before positions counted, and while there were still
  // Two-Way Defensemen. Computer clubs pick again; managers keep theirs.
  if (!state.containsKey('roleSet')) {
    for (final t in league.teams) {
      if (!league.managed.contains(t.id)) league._reline(t);
    }
  }
  // Worlds from before captains and the other team roles.
  for (final t in league.teams) {
    if (t.plan.roles.isEmpty || t.plan.shootout.isEmpty) {
      fillRoles(t, t.plan);
    }
  }
  final draft = state['draft'] as Map?;
  if (draft != null) league.draft = Draft.fromJson(draft.cast());
  // A starting draft that has not begun takes the current order, which comes
  // out the same every time. One under way keeps the order it began with.
  final waiting = league.draft;
  if (waiting != null && waiting.starting && !waiting.started) {
    league.draft =
        Draft(waiting.season, league._startingOrder(), starting: true);
  }
  // A world from before the minor leagues gets this season's class, with
  // the games it would have played so far.
  if (!state.containsKey('draftClass') && !league.phase.betweenSeasons) {
    league._newDraftClass();
    final played = math.min(league.currentRoundIndex, config.regularGames);
    for (var r = 0; r < played; r++) {
      league._followProspects(r, minorGames: true);
    }
  }
  // Worlds from when clubs were bigger and played four forward lines.
  if (state['rosterSize'] != rosterSize) league._shrinkSquads();
  // Worlds from before there were Iron Men.
  if ((state['roleSet'] as int? ?? 0) < _roleSet) league._addIronMen();
  if (oldShape) league._addDefenders();
  // A season already under way ends once everyone has met once, or after the
  // round now due if that point has passed.
  if (longSeason && league.phase == SeasonPhase.regular) {
    final keep = math.max(config.teamCount - 1, league.currentRoundIndex + 1);
    if (league.rounds.length > keep) {
      league.rounds.removeRange(keep, league.rounds.length);
      for (final id in league.managed) {
        league._post(league.worldMs,
            'The season is shorter now: it ends after $keep games.', id);
      }
    }
  }
  league.news.addAll(maps(state['news']).map(NewsItem.fromJson));
  league.announcedUpdate =
      state['announced'] as int? ?? unnoticedUpdates;
  league.openClubs = state['open'] as bool? ?? false;
  // A new league saved before there was a Start league button, whose draft
  // has not begun, now waits for its managers to press it.
  league.launched = state['launched'] as bool? ??
      !(league.openClubs &&
          (league.draft?.starting ?? false) &&
          !league.draft!.started);
  if (oldPace && saved['interval'] == 18 * 60) league._slowToDaily();
  league.champions.addAll(maps(state['champions']).map(Champion.fromJson));
  league.awards.addAll(
      maps(state['awards'] ?? const []).map(SeasonAward.fromJson));
  league.teamSeasons.addAll(
      maps(state['teamSeasons'] ?? const []).map(TeamSeason.fromJson));
  league.hallOfFame.addAll(
      maps(state['hallOfFame'] ?? const []).map(HallOfFameEntry.fromJson));
  // Computer clubs from before they scouted hire their scouts now. Newer
  // saves are loaded as they are, even if a club has no scouts.
  if (!state.containsKey('movingOn')) {
    for (final t in league.teams) {
      if (!league.managed.contains(t.id)) league._computerScouts(t);
    }
  }
  league._attachScouting();
  league._refreshAskingPrices();
  // A season already under way, from before players chose to move on, has
  // them choose now, while contracts are still to be settled.
  if (!state.containsKey('movingOn') &&
      league.phase != SeasonPhase.freeAgency &&
      league.phase != SeasonPhase.finalCuts &&
      !(league.draft?.starting ?? false)) {
    for (final t in league.teams) {
      league._chooseWhoMovesOn(t, league.worldMs);
    }
  }
  return league;
}
