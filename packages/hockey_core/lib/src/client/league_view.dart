/// The app's read-only picture of the league, built from what the server sends.
library;

import '../codec.dart';
import '../models/contract.dart';
import '../models/team.dart';
import '../models/player.dart';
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
    required this.managers,
    required this.ready,
    required this.rounds,
    required this.series,
    required this.news,
    required this.champions,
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
      managers: (j['managers'] as Map).cast<String, String>(),
      ready: (j['ready'] as List).cast<String>().toSet(),
      rounds: list('rounds', RoundView.fromJson),
      series: list('series', Series.fromJson),
      news: list('news', NewsItem.fromJson),
      champions: list('champions', Champion.fromJson),
    );
  }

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

  /// Team id to the user name of its human manager.
  final Map<String, String> managers;

  /// Managed clubs that have asked to start the next round.
  final Set<String> ready;
  final List<RoundView> rounds;
  final List<Series> series;

  /// Newest first: this club's inbox plus league-wide news.
  final List<NewsItem> news;
  final List<Champion> champions;

  Team get userTeam => team(userTeamId);

  /// Sent with a request to start, naming what is to be started.
  String get roundKey => leagueRoundKey(season, phase, currentRoundIndex);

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

  List<(Player, Team)> leaders(num Function(StatLine) value,
          {bool goalies = false}) =>
      rankLeaders(teams, value, goalies: goalies);

  String stageName(int stage) =>
      playoffStageName(config.playoffTeams, stage);
}
