import 'dart:convert';
import 'dart:math' as math;

import '../codec.dart';
import '../generator.dart';
import '../match_data.dart';
import '../models/contract.dart';
import '../models/player.dart';
import '../models/ratings.dart';
import '../models/team.dart';
import '../lineup.dart';
import '../rng.dart';
import '../rules.dart';
import '../sim/match.dart';
import 'contracts.dart';
import 'schedule.dart';

/// Bump when the generator, simulation or league rules change. Stored results
/// are unaffected; only a round that was in progress would play out differently.
const engineVersion = 8;

/// Layout of [League.toState].
const _stateVersion = 1;

const _newsPerClub = 40;

class Fixture {
  Fixture(this.id, this.homeId, this.awayId, {this.series});
  final String id;
  final String homeId;
  final String awayId;
  final Series? series;

  /// World time of the faceoff, once it has happened this session.
  int? startMs;

  /// Only while the game is being played.
  MatchSim? sim;

  /// Once the game is over.
  MatchData? result;

  bool get applied => result != null;
  bool get isLive => sim != null;
  bool involves(String teamId) => homeId == teamId || awayId == teamId;

  /// What can be seen of the game now; null before the puck drops.
  MatchData? get data => result ?? sim?.snapshot();
}

class Round {
  Round(this.index, this.label, this.startMs, this.games);
  final int index;
  final String label;
  /// When the round starts on its own if its managers have not started it.
  int startMs;
  final List<Fixture> games;
  bool opened = false;

  /// The games played live, in order. Set when the round opens.
  List<Fixture> live = const [];
}

/// The authoritative league world, which lives on the server. Time is "world
/// milliseconds" since creation and only moves forward through [advanceTo].
///
/// Every order is returned as a command. Persisting those, plus a [toState]
/// checkpoint whenever [onCheckpoint] fires, is enough to restore the world.
class League {
  /// [secret] decides every hidden rating and every game. Use an unguessable
  /// value and never send it to a client.
  factory League.create({
    required String secret,
    LeagueConfig config = const LeagueConfig(),
  }) {
    final generated = generateLeague(secret, config.teamCount,
        salaryCap: config.salaryCap);
    final league =
        League._(secret, config, generated.teams, generated.vault);
    // Clubs start with their own coaching styles.
    final rng = Rng.keyed(secret, 'coaches');
    for (final team in league.teams) {
      final t = team.plan.tactics;
      t.offense = rng.pick(OffenseSystem.values);
      t.defense = rng.pick(DefenseSystem.values);
      t.pressure = rng.range(2, 4);
      t.physicality = rng.range(1, 3);
      t.usage = rng.pick(LineUsage.values);
    }
    league._refreshAskingPrices();
    league._buildSeason(config.firstRoundDelayMinutes * minute);
    return league;
  }

  League._(this.secret, this.config, this.teams, this._vault);

  final String secret;
  final LeagueConfig config;
  final List<Team> teams;
  final RatingsVault _vault;

  /// Clubs run by a person.
  final Set<String> managed = {};

  int worldMs = 0;
  int season = 1;
  SeasonPhase phase = SeasonPhase.regular;
  final List<Round> rounds = [];
  final List<Series> series = [];
  int currentRoundIndex = 0;
  int _nextSeasonStart = 0;
  final List<NewsItem> news = [];
  final List<Champion> champions = [];

  /// Players left unsigned, until free agency closes.
  final List<Player> freeAgents = [];

  /// Team id to its bids, by free agent id. Each club's are private.
  final Map<String, Map<String, ContractTerms>> bids = {};

  /// Counts changes to anything other than live clocks and scores.
  int revision = 0;

  void Function(int season, Round round, Fixture fixture)? onGameFinished;

  /// Fires between rounds, the only moments when [toState] is allowed.
  void Function()? onCheckpoint;

  Team team(String id) => teams.firstWhere((t) => t.id == id);

  /// Null between seasons.
  Round? get currentRound =>
      phase.betweenSeasons ? null : rounds[currentRoundIndex];

  /// Between seasons, the deadline for the step now open: free agency opening,
  /// or the new season starting.
  int get nextSeasonStartMs => _nextSeasonStart;

  /// The deadline by which something new starts on its own; null while games
  /// are in progress.
  int? get nextStartMs {
    final r = currentRound;
    if (r == null) return _nextSeasonStart;
    return r.opened ? null : r.startMs;
  }

  /// Managers who have asked to start what comes next.
  final Set<String> ready = {};

  /// Names what [play] would start, so that a repeated or late request cannot
  /// start the thing after it.
  String get roundKey => leagueRoundKey(season, phase, currentRoundIndex);

  Fixture? liveFixtureFor(String teamId) {
    final r = currentRound;
    if (r == null) return null;
    for (final f in r.games) {
      if (f.isLive && f.involves(teamId)) return f;
    }
    return null;
  }

  Fixture? fixture(String id) {
    for (final r in rounds) {
      for (final f in r.games) {
        if (f.id == id) return f;
      }
    }
    return null;
  }

  List<Team> standings() => sortStandings(teams);

  List<(Player, Team)> leaders(num Function(StatLine) value,
          {int count = 10, bool goalies = false}) =>
      rankLeaders(teams, value, count: count, goalies: goalies);

  /// News for one club: its own mail and league-wide announcements.
  List<NewsItem> newsFor(String teamId) =>
      [for (final n in news) if (n.teamId == null || n.teamId == teamId) n];

  // ------------------------------------------------------------------ orders

  /// A manager takes over a club.
  Map<String, dynamic> claim(String teamId) {
    // Which clubs a person is offered is the server's business.
    if (!teams.any((t) => t.id == teamId)) {
      throw ArgumentError('There is no such club.');
    }
    if (managed.contains(teamId)) {
      throw ArgumentError('That club already has a manager.');
    }
    return _order({'type': 'claim', 'team': teamId});
  }

  /// A manager asks to start the next round now (or, between seasons, the
  /// next step). It starts at once when every manager with a game in it has
  /// asked; between seasons every manager must. If no manager has a game in a
  /// round, anyone may start it.
  Map<String, dynamic> play(String teamId, String key) {
    if (!managed.contains(teamId)) {
      throw ArgumentError('Only a manager can start games.');
    }
    if (key != roundKey || (currentRound?.opened ?? false)) {
      throw ArgumentError('That round has already started.');
    }
    final playing = playingManagers();
    if (playing.isNotEmpty && !playing.contains(teamId)) {
      throw ArgumentError(
          'Only the managers with a game in this round can start it.');
    }
    if (ready.contains(teamId)) {
      throw ArgumentError('You are already waiting to start.');
    }
    return _order({'type': 'play', 'team': teamId});
  }

  /// The managers who must all ask before what comes next starts: those with a
  /// game in the coming round, or, between seasons, all of them.
  Set<String> playingManagers() => phase.betweenSeasons
      ? {...managed}
      : {
          for (final f in currentRound!.games)
            for (final id in [f.homeId, f.awayId])
              if (managed.contains(id)) id
        };

  Map<String, dynamic> submitPlan(String teamId, GamePlan plan) {
    final problem = validatePlan(team(teamId), plan);
    if (problem != null) throw ArgumentError(problem);
    return _order({
      'type': 'plan',
      'team': teamId,
      'plan': jsonDecode(jsonEncode(plan.toJson())),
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
    final reply = answerOffer(secret, season, player, offer);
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
    if (phase == SeasonPhase.freeAgency) {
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
        _post(worldMs, 'Welcome, GM. Check your lines before the next game.',
            teamId);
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
      case 'offer':
        final player = team(teamId).player(c['player'] as String);
        final terms = ContractTerms(c['salary'] as int, c['years'] as int);
        if (answerOffer(secret, season, player, terms).accepted) {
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
          player.contract.rejections++;
        }
      case 'letGo':
        team(teamId).player(c['player'] as String).contract.letGo =
            c['value'] as bool;
      case 'bid':
        (bids[teamId] ??= {})[c['player'] as String] =
            ContractTerms(c['salary'] as int, c['years'] as int);
      case 'unbid':
        bids[teamId]?.remove(c['player'] as String);
      default:
        throw FormatException('Unknown command ${c['type']}');
    }
    revision++;
  }

  // -------------------------------------------------------------------- state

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
              for (final p in t.roster) p.id: ratingsToJson(_vault[p.id]!)
            },
          }
      ],
      'freeAgents': [
        for (final p in freeAgents)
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
      'champions': [for (final c in champions) c.toJson()],
    };
  }

  /// [resultFor] supplies the stored result of each finished game this season.
  static League fromState(
    Map<String, dynamic> state, {
    required String secret,
    required MatchData Function(int season, String fixtureId) resultFor,
  }) {
    if (state['v'] != _stateVersion) {
      throw FormatException('Unsupported world version ${state['v']}');
    }
    List<Map<String, dynamic>> maps(Object? list) =>
        [for (final item in list as List) (item as Map).cast()];

    final config = LeagueConfig.fromJson((state['config'] as Map).cast());
    final teams = <Team>[];
    final vault = <String, Ratings>{};
    for (final j in maps(state['teams'])) {
      final team = teamFromJson(j);
      teams.add(team);
      for (final e in (j['ratings'] as Map).entries) {
        vault[e.key as String] =
            ratingsFromJson((e.value as Map).cast());
      }
      // Derived from the ratings, which also covers worlds saved without it.
      for (final p in team.roster) {
        p.overall = vault[p.id]!.overallFor(p.position);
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
      league.freeAgents.add(player);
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
    league.news.addAll(maps(state['news']).map(NewsItem.fromJson));
    league.champions.addAll(maps(state['champions']).map(Champion.fromJson));
    league._refreshAskingPrices();
    return league;
  }

  void _refreshAskingPrices() {
    for (final p in [for (final t in teams) ...t.roster, ...freeAgents]) {
      p.asking = askingTerms(secret, season, p, config.salaryCap);
    }
  }

  // -------------------------------------------------------------------- time

  void advanceTo(int ms) {
    if (ms < worldMs) return;
    while (true) {
      if (phase.betweenSeasons) {
        if (ms < _nextSeasonStart) break;
        // Orders are stamped with worldMs, so it must keep up with events.
        worldMs = math.max(worldMs, _nextSeasonStart);
        if (phase == SeasonPhase.offseason) {
          _openFreeAgency();
        } else {
          _closeFreeAgency();
          _startNextSeason();
        }
        revision++;
        onCheckpoint?.call();
        continue;
      }
      final round = rounds[currentRoundIndex];
      if (!round.opened) {
        if (ms < round.startMs) break;
        _openRound(round);
        revision++;
      }
      final closedAt = _playLiveGames(round, ms);
      if (closedAt == null) break;
      // Games with no manager are not staged: their results arrive together.
      for (final f in round.games) {
        if (f.applied) continue;
        _startGame(round, f, closedAt);
        f.sim!.runToEnd();
        _finishGame(round, f, closedAt);
      }
      worldMs = math.max(worldMs, closedAt);
      _closeRound(round, closedAt);
      revision++;
      onCheckpoint?.call();
    }
    worldMs = ms;
  }

  /// Plays the managed clubs' games one after another, so only one is ever in
  /// progress. Returns when the last one ended, or null if they are not done
  /// by [ms].
  int? _playLiveGames(Round round, int ms) {
    var at = round.startMs;
    for (final f in round.live) {
      if (f.result != null) {
        at = f.startMs! + _worldMsFor(f.result!.elapsed);
        continue;
      }
      if (f.sim == null) {
        if (ms < at) return null;
        _startGame(round, f, at);
        revision++;
      }
      final sim = f.sim!;
      sim.runUntil(_engineSeconds(ms - f.startMs!));
      final end = f.startMs! + _worldMsFor(sim.elapsed);
      if (!sim.finished || ms < end) return null;
      _finishGame(round, f, end);
      at = end;
    }
    return ms < at ? null : at;
  }

  void _finishGame(Round round, Fixture f, int endMs) {
    _applyResult(f, round, endMs);
    revision++;
    onGameFinished?.call(season, round, f);
  }

  /// How far into a game the engine should be after [worldMs] of world time.
  int _engineSeconds(int worldMs) =>
      worldMs * periodSeconds ~/ (config.periodRealSeconds * 1000);

  int _worldMsFor(int engineSeconds) =>
      (engineSeconds * config.periodRealSeconds * 1000 / periodSeconds).ceil();

  void _openRound(Round round) {
    round.opened = true;
    if (round.index > 0) {
      for (final t in teams) {
        for (final p in t.roster) {
          p.condition = math.min(100, p.condition + 16);
          if (p.injury != null && p.returnRound <= round.index) {
            p.injury = null;
            if (managed.contains(t.id)) {
              _post(round.startMs, '${p.name} is fit to play again.', t.id);
            }
          }
        }
      }
    }
    ready.clear();
    // Fixed now, so that a club claimed mid-round cannot start a second game
    // alongside one in progress.
    round.live = [
      for (final f in round.games)
        if (managed.contains(f.homeId) || managed.contains(f.awayId)) f
    ];
  }

  /// Faceoff. This is when each club's saved plan is locked in.
  void _startGame(Round round, Fixture f, int atMs) {
    bool rotate(Team t) {
      final limit = t.plan.automation.rotateGoalieAfter;
      return limit > 0 &&
          t.player(t.plan.goalies[0]).consecutiveStarts >= limit;
    }

    final home = team(f.homeId);
    final away = team(f.awayId);
    f.startMs = atMs;
    f.sim = MatchSim(
      id: f.id,
      home: home,
      away: away,
      vault: _vault,
      rng: Rng.keyed(secret, 'game:${f.id}'),
      round: round.index,
      isPlayoff: f.series != null,
      homeSwapGoalies: rotate(home),
      awaySwapGoalies: rotate(away),
      periodRealSeconds: config.periodRealSeconds,
    );
  }

  void _applyResult(Fixture f, Round round, int endMs) {
    final sim = f.sim!;
    for (final side in [sim.home, sim.away]) {
      final t = side.team;
      final opponent = sim.other(side);
      final won = side.goals > opponent.goals;
      if (f.series == null) {
        final r = t.record;
        if (won) {
          r.wins++;
        } else if (sim.wentToOvertime) {
          r.otLosses++;
        } else {
          r.losses++;
        }
        r.goalsFor += side.goals;
        r.goalsAgainst += opponent.goals;
        r.ppGoals += side.ppGoals;
        r.ppChances += side.ppChances;
      }
      final starter = sim.startingGoalies[identical(side, sim.home) ? 0 : 1];
      for (final p in t.roster) {
        final line = sim.stats[p.id];
        if (line != null) {
          (f.series == null ? p.season : p.playoffs).add(line);
          if (p.position == Position.g) {
            p.condition = math.max(0, p.condition - line.toiSeconds / 300);
          } else {
            p.condition =
                math.max(0, p.condition - line.toiSeconds / 60 * .95);
          }
        }
        if (p.position == Position.g) {
          p.consecutiveStarts = p.id == starter ? p.consecutiveStarts + 1 : 0;
        }
        final out = sim.injuries[p.id];
        if (out != null) {
          p.returnRound = round.index + 1 + out;
          p.injury = 'Injured';
          if (managed.contains(t.id)) {
            _post(
                endMs,
                '${p.name} is injured and will miss $out game${out == 1 ? '' : 's'}.',
                t.id);
          }
        }
      }
      if (managed.contains(t.id)) {
        final extra = sim.wentToShootout
            ? ' (SO)'
            : sim.wentToOvertime
                ? ' (OT)'
                : '';
        _post(
            endMs,
            '${won ? 'Won' : 'Lost'} ${side.goals}-${opponent.goals}$extra '
            'against the ${opponent.team.name}.',
            t.id);
      }
    }

    final s = f.series;
    if (s != null) {
      final winnerId = sim.home.goals > sim.away.goals ? f.homeId : f.awayId;
      winnerId == s.highId ? s.highWins++ : s.lowWins++;
    }
    // Full play-by-play is kept for games a person had a stake in.
    final watched = managed.contains(f.homeId) || managed.contains(f.awayId);
    f.result = sim.snapshot(keyEventsOnly: !watched);
    f.sim = null;
  }

  /// [closedAt] is when the last game ended. The next round's deadline counts
  /// from then, so playing early never brings a pile-up of overdue rounds.
  void _closeRound(Round round, int closedAt) {
    currentRoundIndex++;
    final nextStart = closedAt + config.roundInterval;
    if (currentRoundIndex < rounds.length) {
      rounds[currentRoundIndex].startMs = nextStart;
      return;
    }

    if (phase == SeasonPhase.regular) {
      phase = SeasonPhase.playoffs;
      final seeds = standings().take(config.playoffTeams).toList();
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
      _post(closedAt, 'The ${winner.name} are Season $season champions!');
      phase = SeasonPhase.offseason;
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
    final pairings = roundRobin(teams.length, config.roundRobinCycles);
    for (var r = 0; r < pairings.length; r++) {
      rounds.add(Round(r, 'Round ${r + 1}', startMs + r * config.roundInterval, [
        for (var g = 0; g < pairings[r].length; g++)
          Fixture('s$season-r$r-g$g', order[pairings[r][g].$1].id,
              order[pairings[r][g].$2].id)
      ]));
    }
  }

  /// Settles [t]'s contracts as a season ends. Computer clubs, and managers
  /// who leave automatic re-signing on, keep whoever they can afford, best
  /// first. Anyone left unsigned becomes a free agent, and a cheap young
  /// call-up holds the spot, so every roster stays complete.
  void _settleContracts(Team t) {
    final expiring = [
      for (final p in t.roster)
        if (p.contract.expiring) p
    ]..sort((a, b) => b.overall != a.overall
        ? b.overall.compareTo(a.overall)
        : a.id.compareTo(b.id));
    for (final p in t.roster) {
      if (!p.contract.expiring) p.contract.years--;
    }
    // Contracts just counted down to their last season are not up yet, so
    // work from the list taken beforehand.
    final auto = !managed.contains(t.id) || t.plan.automation.autoResign;
    final settled = <String>{};
    int minimumCost() => t.roster.fold(0, (sum, p) {
          final c = p.contract;
          if (!expiring.contains(p) || settled.contains(p.id)) {
            return sum + c.salary;
          }
          return sum + (c.extension?.salary ?? minSalary);
        });

    final departed = <Player>[];
    for (final p in expiring) {
      var terms = p.contract.extension;
      if (terms == null && auto && !p.contract.letGo) {
        final asking = p.asking!;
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
      final callUp = generateCallUp(
        secret: secret,
        key: '$season:${gone.id}',
        position: gone.position,
        team: t,
        teams: teams,
        vault: _vault,
      );
      t.roster[t.roster.indexOf(gone)] = callUp;
      gone.contract = Contract(minSalary, 1);
      freeAgents.add(gone);
      if (managed.contains(t.id)) {
        _post(
            _nextSeasonStart,
            '${gone.name} left the club and is a free agent. ${callUp.name} '
            '(${callUp.overall} OVR) was called up to hold the spot.',
            t.id);
      }
    }
    if (departed.isNotEmpty) {
      t.roster.sort((a, b) => a.lastName.compareTo(b.lastName));
      // Fill the places the departed held in the saved lines.
      t.plan = resolveLineup(t, t.plan, const {}).plan;
    }
  }

  /// The year turns over: players age, contracts run down and whoever is left
  /// unsigned goes on the market.
  void _openFreeAgency() {
    for (final t in teams) {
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
      _settleContracts(t);
    }
    freeAgents.sort((a, b) => a.overall != b.overall
        ? b.overall.compareTo(a.overall)
        : a.id.compareTo(b.id));
    _refreshAskingPrices();
    phase = SeasonPhase.freeAgency;
    ready.clear();
    _post(
        _nextSeasonStart,
        'Free agency is open: ${freeAgents.length} players are looking for '
        'a club.');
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
        final ContractTerms? offer;
        if (managed.contains(t.id)) {
          offer = bids[t.id]?[player.id];
        } else {
          final out = replaceable(t, player.position, arrived).firstOrNull;
          // Only worth it for a clear step up on whoever would make way.
          offer = out == null || player.overall < out.overall + 3
              ? null
              : computerBid(
                  secret,
                  season,
                  t.id,
                  player,
                  config.salaryCap - payroll(t) + out.contract.salary,
                  config.salaryCap);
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
      player.contract = Contract(terms.salary, terms.years);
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
      if (managed.contains(t.id)) {
        t.plan = resolveLineup(t, t.plan, const {}).plan;
      } else {
        final fresh = autoPlan(t);
        t.plan = GamePlan(
          forwardLines: fresh.forwardLines,
          defensePairs: fresh.defensePairs,
          goalies: fresh.goalies,
          powerPlay: fresh.powerPlay,
          penaltyKill: fresh.penaltyKill,
          tactics: t.plan.tactics,
          automation: t.plan.automation,
        );
      }
    }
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

  void _startNextSeason() {
    for (final t in teams) {
      t.record = TeamRecord();
    }
    season++;
    _refreshAskingPrices();
    ready.clear();
    // The new season also waits to be started.
    _buildSeason(_nextSeasonStart + config.roundInterval);
    _post(_nextSeasonStart, 'Season $season is under way.');
  }

  void _post(int timeMs, String text, [String? teamId]) {
    news.insert(0, NewsItem(timeMs, text, teamId));
    // Each inbox is trimmed on its own, so a busy league cannot crowd one out.
    var kept = 0;
    news.removeWhere((n) => n.teamId == teamId && ++kept > _newsPerClub);
  }
}
