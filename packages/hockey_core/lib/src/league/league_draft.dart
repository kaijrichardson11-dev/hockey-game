part of 'league.dart';

/// The draft: the yearly one, a new league's starting draft and the debug mock
/// draft.
///
/// advanceTo calls [_runDraft] to move it on. Computer clubs pick at once; a
/// manager who runs out of time has the pick made for them.
extension LeagueDraft on League {
  /// Development only: holds a draft the way the end of a season does, for
  /// testing. Every club picks once in each round, whatever has been traded.
  /// The class is a fresh one, and the managers' clubs have mostly scouted it.
  /// It replaces this season's class.
  Map<String, dynamic> startMockDraft(String teamId) {
    if (phase == SeasonPhase.draft && (draft?.started ?? false)) {
      throw ArgumentError('The draft is under way.');
    }
    if (phase != SeasonPhase.draft && phase != SeasonPhase.offseason) {
      throw ArgumentError(
          'A mock draft is held between seasons, after the playoffs.');
    }
    return _order({'type': 'mockDraft', 'team': teamId});
  }

  /// The work of [startMockDraft], as it is replayed from a stored command.
  void _runMockDraft() {
    _dropDraftClass(const {});
    prospects.addAll(generateDraftClass(
        secret: '$secret/mock/$revision',
        season: season,
        teams: teams,
        vault: _vault));
    for (final x in prospects) {
      _attach(x.player);
    }
    final rng = Rng.keyed(secret, 'mock-scouting:$revision');
    for (final id in managed) {
      for (final p in prospects) {
        if (!rng.chance(.85)) continue;
        for (var looks = 1 + rng.range(0, 2); looks > 0; looks--) {
          _watch(id, p.player, 3);
        }
      }
    }
    draft = Draft(season, _draftOrder(), mock: true);
    phase = SeasonPhase.draft;
    ready.clear();
    revision++;
  }

  /// A new world's starting draft, held before its first season. The class is
  /// twice the usual size, and the draft runs twice as many rounds, in a snake
  /// order (see [_startingOrder]).
  void _startingDraft(int startMs) {
    phase = SeasonPhase.draft;
    rounds.clear();
    series.clear();
    currentRoundIndex = 0;
    _nextSeasonStart = startMs;
    prospects.addAll(generateDraftClass(
        secret: secret,
        season: season,
        teams: teams,
        vault: _vault,
        copies: 2,
        tag: ':start'));
    for (final x in prospects) {
      _attach(x.player);
    }
    _startingScouting();
    draft = Draft(season, _startingOrder(), starting: true);
  }

  /// Before the starting draft, every club's scouts take two looks at each
  /// prospect, and how good those looks are depends on the minor league (see
  /// [startingCoverage]).
  void _startingScouting() {
    for (final t in teams) {
      final stars = startingCoverage(secret, t.id);
      for (final x in prospects) {
        for (var look = 0; look < 2; look++) {
          _watch(t.id, x.player, stars[x.league]);
        }
      }
    }
  }

  /// The starting draft's order, a snake: every club picks once a round, the
  /// first round in a random order and each round after it the other way round.
  /// Whoever picks first in one round picks last in the next.
  List<String> _startingOrder() {
    final first = [for (final t in teams) t.id];
    Rng.keyed(secret, 'start-order').shuffle(first);
    return [
      for (var round = 0; round < startingDraftRounds; round++)
        ...round.isEven ? first : first.reversed,
    ];
  }

  /// The starting draft is over. The first season's prospects arrive, and the
  /// season is built to start a round after.
  void _finishStartingDraft() {
    _dropDraftClass({for (final p in draft!.picks) p.playerId});
    ready.clear();
    _nextSeasonStart = worldMs + config.roundInterval;
    _newDraftClass();
    _addClubProspects();
    _buildSeason(worldMs + config.roundInterval);
    for (final t in teams) {
      _chooseWhoMovesOn(t, worldMs);
    }
    _post(
        worldMs,
        'The starting draft is over. Season $season starts soon.',
        null,
        'draft');
  }

  int get _pickMs => config.draftPickSeconds * 1000;

  /// Non-playoff clubs pick first, worst first. Then the playoff clubs in the
  /// order they went out, so the champion is last. Every round is the same.
  List<String> _draftOrder() {
    final table = standings();
    int reached(Team t) {
      final played =
          series.where((s) => s.highId == t.id || s.lowId == t.id);
      if (played.isEmpty) return 0;
      final last = played.map((s) => s.stage).reduce(math.max);
      final won = played
          .any((s) => s.stage == last && s.decided && s.winnerId == t.id);
      return 1 + last * 2 + (won ? 1 : 0);
    }

    final order = [...table.reversed];
    final depth = {for (final t in teams) t.id: reached(t)};
    final rank = {for (var i = 0; i < table.length; i++) table[i].id: i};
    order.sort((a, b) => depth[a.id] != depth[b.id]
        ? depth[a.id]! - depth[b.id]!
        : rank[b.id]! - rank[a.id]!);
    return [
      for (var round = 0; round < draftRounds; round++)
        for (final t in order) t.id
    ];
  }

  /// The prospects not yet picked.
  Iterable<Prospect> get available {
    final taken = {for (final p in draft?.picks ?? const []) p.playerId};
    return prospects.where((p) => !taken.contains(p.id));
  }

  /// Picks for the manager on the clock.
  Map<String, dynamic> pick(String teamId, String prospectId) {
    if (phase != SeasonPhase.draft || draft?.onClock != teamId) {
      throw ArgumentError('It is not your turn to pick.');
    }
    if (!available.any((p) => p.id == prospectId)) {
      throw ArgumentError('That prospect has been taken.');
    }
    return _order({'type': 'pick', 'team': teamId, 'player': prospectId});
  }

  void _makePick(String prospectId, int timeMs, {bool automatic = false}) {
    final d = draft!;
    final club = team(d.onClock!);
    final prospect = prospects.firstWhere((p) => p.id == prospectId);
    final player = prospect.player;
    d.picks.add(DraftPick(d.picks.length + 1, club.id, player.id, player.name,
        player.position,
        automatic: automatic));
    // A new life begins: junior statistics go on the record.
    final drafted = playerFromJson(playerToJson(player, private: true));
    if (drafted.season.gp > 0) {
      drafted.history.add(SeasonRecord(
          'Season ${d.season}', prospect.club, drafted.season));
    }
    drafted.season = StatLine();
    club.prospects.add(drafted);
    if (managed.contains(club.id)) {
      _post(
          timeMs,
          '${automatic ? 'Time ran out, so a pick was made for you: ' : 'You drafted '}'
          '${player.name} (${player.position.code}).',
          club.id);
    }
    _nextSeasonStart = timeMs + _pickMs;
  }

  /// Runs the draft as far as it can go by [ms]. Returns whether anything
  /// that needs saving happened: the league or the draft starting, or it
  /// ending.
  bool _runDraft(int ms) {
    if (!launched) {
      if (managed.isEmpty || !ready.containsAll(managed)) return false;
      _launch();
      return true;
    }
    final d = draft!;
    if (!d.started) {
      if (ms < _nextSeasonStart) return false;
      worldMs = math.max(worldMs, _nextSeasonStart);
      // From here on, a pick belongs to whoever holds it now. A mock draft
      // ignores trades.
      if (!d.mock && !d.starting) {
        final book = pickBook;
        for (var i = 0; i < d.order.length; i++) {
          d.order[i] = book
              .ownerOf(PickRef(d.season, i ~/ teams.length + 1, d.order[i]));
        }
      }
      d.started = true;
      ready.clear();
      _dropStaleOffers();
      _post(
          worldMs,
          d.starting
              ? 'The starting draft is under way.'
              : 'The Season ${d.season} draft is under way.',
          null,
          'draft');
      _nextSeasonStart = worldMs + _pickMs;
      return true;
    }
    while (!d.done) {
      final id = d.onClock!;
      if (!managed.contains(id)) {
        // Computer clubs never keep anyone waiting. They pick by what their
        // scouts have reported, as a manager's automatic pick does.
        final reports = reportsFor(id);
        final best = _highest(
            available, (p) => autoPickScore(p, reports[p.id]));
        _makePick(best.id, worldMs);
        revision++;
        continue;
      }
      if (ms < _nextSeasonStart) return false;
      worldMs = math.max(worldMs, _nextSeasonStart);
      final reports = reportsFor(id);
      final best =
          _highest(available, (p) => autoPickScore(p, reports[p.id]));
      _makePick(best.id, worldMs, automatic: true);
      revision++;
    }
    if (d.starting) {
      _finishStartingDraft();
      return true;
    }
    _dropDraftClass({for (final p in d.picks) p.playerId});
    pickOwners.removeWhere((id, _) => PickRef.parse(id)!.season <= d.season);
    phase = SeasonPhase.offseason;
    ready.clear();
    _nextSeasonStart = worldMs + config.roundInterval;
    _post(
        worldMs,
        'The draft is over. Re-sign your players before free agency opens.',
        null,
        'contracts');
    return true;
  }

  Prospect _highest(
      Iterable<Prospect> options, double Function(Prospect) score) {
    Prospect? best;
    var top = double.negativeInfinity;
    for (final p in options) {
      final value = score(p);
      if (value > top) {
        best = p;
        top = value;
      }
    }
    return best!;
  }
}
