/// The app's read-only picture of the league, built from what the server sends.
library;

import 'dart:math' as math;

import '../codec.dart';
import '../models/contract.dart';
import '../models/history.dart';
import '../models/operations.dart';
import '../models/team.dart';
import '../models/player.dart';
import '../models/review.dart';
import '../models/scouting.dart';
import '../models/trade.dart';
import '../rules.dart';

enum GameStatus { scheduled, live, finished }

class FixtureView {
  FixtureView({
    required this.id,
    required this.homeId,
    required this.awayId,
    required this.status,
    this.homeGoals,
    this.awayGoals,
    this.clockLabel,
  });

  final String id;
  final String homeId;
  final String awayId;
  GameStatus status;
  int? homeGoals;
  int? awayGoals;
  String? clockLabel;

  bool get started => status != GameStatus.scheduled;
  bool involves(String teamId) => homeId == teamId || awayId == teamId;

  static FixtureView fromJson(Map<String, dynamic> j) => FixtureView(
        id: j['id'] as String,
        homeId: j['home'] as String,
        awayId: j['away'] as String,
        status: GameStatus.values.byName(j['status'] as String),
        homeGoals: j['homeGoals'] as int?,
        awayGoals: j['awayGoals'] as int?,
        clockLabel: j['clock'] as String?,
      );

  /// Takes the score and clock from a newer copy of the same game.
  void update(FixtureView newer) {
    status = newer.status;
    homeGoals = newer.homeGoals;
    awayGoals = newer.awayGoals;
    clockLabel = newer.clockLabel;
  }
}

class RoundView {
  RoundView(this.index, this.label, this.startMs, this.opened, this.games);
  final int index;
  final String label;
  final int startMs;
  final bool opened;
  final List<FixtureView> games;

  static RoundView fromJson(Map<String, dynamic> j) => RoundView(
        j['index'] as int,
        j['label'] as String,
        j['start'] as int,
        j['opened'] as bool,
        [
          for (final g in j['games'] as List)
            FixtureView.fromJson((g as Map).cast())
        ],
      );
}

class LeagueView {
  LeagueView({
    required this.userTeamId,
    required this.config,
    required this.worldMs,
    required this.season,
    required this.phase,
    required this.currentRoundIndex,
    required this.nextSeasonStartMs,
    required this.teams,
    required this.freeAgents,
    required this.bids,
    required this.tradeOffers,
    required this.candidates,
    required this.reviews,
    required this.pickOwners,
    required this.firstDraftSeason,
    required this.draftClass,
    required this.draft,
    required this.scoutCandidates,
    required this.managers,
    required this.ready,
    required this.rounds,
    required this.series,
    required this.news,
    required this.champions,
    this.awards = const [],
    this.teamSeasons = const [],
    this.hallOfFame = const [],
    this.powerOrder = const [],
    this.divisions = const {},
    this.launched = true,
  });

  factory LeagueView.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) read) => [
          for (final item in j[key] as List) read((item as Map).cast())
        ];
    return LeagueView(
      userTeamId: j['userTeam'] as String,
      config: LeagueConfig.fromJson((j['config'] as Map).cast()),
      worldMs: j['world'] as int,
      season: j['season'] as int,
      phase: SeasonPhase.values.byName(j['phase'] as String),
      currentRoundIndex: j['currentRound'] as int,
      nextSeasonStartMs: j['nextSeasonStart'] as int,
      teams: list('teams', teamFromJson),
      freeAgents: list('freeAgents', playerFromJson),
      bids: bidsFromJson((j['bids'] as Map).cast()),
      tradeOffers: list('offers', TradeOffer.fromJson),
      candidates: list('candidates', StaffMember.fromJson),
      pickOwners: (j['picks'] as Map).cast<String, String>(),
      reviews: list('reviews', GameReview.fromJson),
      firstDraftSeason: j['firstDraft'] as int,
      draftClass: list(
          'draftClass',
          (p) => Prospect(playerFromJson(p), p['minorLeague'] as int,
              p['club'] as String)),
      draft: j['draft'] == null
          ? null
          : Draft.fromJson((j['draft'] as Map).cast()),
      scoutCandidates: list('scoutCandidates', Scout.fromJson),
      managers: (j['managers'] as Map).cast<String, String>(),
      ready: (j['ready'] as List).cast<String>().toSet(),
      rounds: list('rounds', RoundView.fromJson),
      series: list('series', Series.fromJson),
      news: list('news', NewsItem.fromJson),
      champions: list('champions', Champion.fromJson),
      awards: list('awards', SeasonAward.fromJson),
      teamSeasons: list('teamSeasons', TeamSeason.fromJson),
      hallOfFame: list('hallOfFame', HallOfFameEntry.fromJson),
      powerOrder: ((j['power'] as List?) ?? const []).cast<String>(),
      divisions: ((j['divisions'] as Map?) ?? const {}).cast<String, int>(),
      launched: j['launched'] as bool? ?? true,
    );
  }

  /// False while a new league waits for every manager to press Start league.
  final bool launched;

  final String userTeamId;
  final LeagueConfig config;
  int worldMs;
  final int season;
  final SeasonPhase phase;
  final int currentRoundIndex;
  final int nextSeasonStartMs;

  /// Only [userTeam] has a game plan, traits and exact condition.
  final List<Team> teams;

  /// Best first, while free agency is open. Their asking prices are public.
  final List<Player> freeAgents;

  /// This club's own bids, by free agent id.
  final Map<String, ContractTerms> bids;

  /// Trades this club has offered or been offered.
  final List<TradeOffer> tradeOffers;

  /// Who this club could hire this year.
  final List<StaffMember> candidates;

  /// This club's recent game reviews, newest first.
  final List<GameReview> reviews;

  GameReview? reviewOf(String fixtureId) =>
      reviews.where((r) => r.fixtureId == fixtureId).firstOrNull;

  /// Draft picks that have changed hands.
  final Map<String, String> pickOwners;
  final int firstDraftSeason;

  PickBook get pickBook => PickBook(
      pickOwners, firstDraftSeason, [for (final t in teams) t.id]);

  /// This season's prospects, until the draft is over. Their overalls are
  /// unknown: see [reports].
  final List<Prospect> draftClass;

  /// The draft being held, or the last one held.
  final Draft? draft;

  /// What this club's scouts think, by prospect id.
  Map<String, ScoutReport> get reports => {
        for (final p in draftClass)
          if (p.player.report case final report?) p.id: report
      };

  /// The scouts this club could hire this year.
  final List<Scout> scoutCandidates;

  /// Whether the draft has begun and is not yet over.
  bool get drafting =>
      phase == SeasonPhase.draft && (draft?.started ?? false);

  /// The prospects still to be picked.
  List<Prospect> get available {
    final taken = {for (final p in draft?.picks ?? const []) p.playerId};
    return [
      for (final p in draftClass)
        if (!taken.contains(p.id)) p
    ];
  }

  /// Whether the club is in a game right now, which stops it trading.
  bool isPlaying(String teamId) =>
      currentRound?.games.any(
          (f) => f.status == GameStatus.live && f.involves(teamId)) ??
      false;

  /// This club's budget next year, if this one ended as things stand.
  int get projectedAllowance => allowanceAfterSeason(
      userTeam, standings(), series, config.playoffTeams);

  /// Team id to the user name of its human manager.
  final Map<String, String> managers;

  /// Managed clubs that have asked to start the next round.
  final Set<String> ready;
  final List<RoundView> rounds;
  final List<Series> series;

  /// Newest first: this club's inbox plus league-wide news.
  final List<NewsItem> news;
  final List<Champion> champions;

  /// Awards, the history of each club, and the hall of fame.
  final List<SeasonAward> awards;
  final List<TeamSeason> teamSeasons;
  final List<HallOfFameEntry> hallOfFame;

  /// Every club, best first, by the power rankings. Empty from an older server,
  /// where the table can stand in.
  final List<String> powerOrder;

  /// Each club's division this season, by team id: 0 for the first division and
  /// 1 for the second. Empty from an older server.
  final Map<String, int> divisions;

  Team get userTeam => team(userTeamId);

  /// Sent with a request to start, naming what is to be started.
  String get roundKey =>
      leagueRoundKey(season, phase, currentRoundIndex, launched: launched);

  /// The managers who must all ask before what comes next starts: those with a
  /// game in the coming round, or, between seasons, all of them.
  Set<String> get playingManagers => phase.betweenSeasons
      ? managers.keys.toSet()
      : {
          for (final f in currentRound!.games)
            for (final id in [f.homeId, f.awayId])
              if (managers.containsKey(id)) id
        };
  Team team(String id) => teams.firstWhere((t) => t.id == id);

  /// Null between seasons.
  RoundView? get currentRound =>
      phase.betweenSeasons ? null : rounds[currentRoundIndex];

  /// Games [p] still has to miss through injury. A player keeps the number of
  /// the game they came back in, so ask here rather than compare it yourself.
  /// With no games left, between seasons, nobody is missing any.
  int gamesOut(Player p) {
    final round = currentRound;
    return round == null ? 0 : math.max(0, p.returnRound - round.index);
  }

  (RoundView, FixtureView)? nextFixtureFor(String teamId) {
    for (var i = currentRoundIndex; i < rounds.length; i++) {
      for (final f in rounds[i].games) {
        if (!f.started && f.involves(teamId)) return (rounds[i], f);
      }
    }
    return null;
  }

  /// Completed games this season, newest first.
  List<(RoundView, FixtureView)> resultsFor(String teamId) => [
        for (final r in rounds.reversed)
          for (final f in r.games)
            if (f.status == GameStatus.finished && f.involves(teamId)) (r, f)
      ];

  List<Team> standings() => sortStandings(teams);

  /// Whether each of [teamId]'s last [games] regular-season games was a win,
  /// most recent first. Playoff games are left out.
  List<bool> formOf(String teamId, {int games = 5}) {
    final regular = rounds.length < config.regularGames
        ? rounds.length
        : config.regularGames;
    final wins = <bool>[];
    for (var i = regular - 1; i >= 0 && wins.length < games; i--) {
      for (final f in rounds[i].games) {
        if (f.status != GameStatus.finished || !f.involves(teamId)) continue;
        final home = f.homeId == teamId;
        final mine = (home ? f.homeGoals : f.awayGoals) ?? 0;
        final theirs = (home ? f.awayGoals : f.homeGoals) ?? 0;
        wins.add(mine > theirs);
      }
    }
    return wins.take(games).toList();
  }

  List<(Player, Team)> leaders(num Function(StatLine) value,
          {bool goalies = false}) =>
      rankLeaders(teams, value, goalies: goalies);

  String stageName(int stage) =>
      playoffStageName(config.playoffTeams, stage);
}
