import 'dart:convert';
import 'dart:math' as math;

import '../codec.dart';
import '../generator.dart';
import '../match_data.dart';
import '../models/identity.dart';
import '../models/contract.dart';
import '../models/history.dart';
import '../models/operations.dart';
import '../models/player.dart';
import '../models/ratings.dart';
import '../models/review.dart';
import '../models/scouting.dart';
import '../models/team.dart';
import '../models/trade.dart';
import '../lineup.dart';
import '../rng.dart';
import '../rules.dart';
import '../scale.dart';
import '../sim/match.dart';
import '../updates.dart';
import '../wear.dart';
import 'careers.dart';
import 'contracts.dart';
import 'power.dart';
import 'reports.dart';
import 'schedule.dart';
import 'scouting.dart';
import 'trades.dart';

// This file holds the League's data. What the League does is split by subject
// into these parts, each an extension on it; docs/code-guide.md has the map.
part 'league_clubs.dart';
part 'league_orders.dart';
part 'league_trading.dart';
part 'league_roster.dart';
part 'league_scouting.dart';
part 'league_draft.dart';
part 'league_prospects.dart';
part 'league_careers.dart';
part 'league_staff.dart';
part 'league_commands.dart';
part 'league_saving.dart';
part 'league_clock.dart';
part 'league_season.dart';
part 'league_offseason.dart';
part 'league_news.dart';

/// Bump when the generator, simulation or league rules change. Stored results
/// are unaffected; only a round that was in progress would play out differently.
const engineVersion = 34;

/// Condition everyone gets back between one game and the next, before staff
/// and facilities add to it.
const recoveryPerGame = 13.5;

/// Condition a goalie loses by playing a whole game: well over what comes
/// back before the next, so a backup has to take turns.
const goalieWear = 28.0;

/// Which roles a saved world knows about.
const _roleSet = 3;

/// Layout of [League.toState].
const _stateVersion = 1;

const _newsPerClub = 40;

/// How many league trade reports the league news keeps, apart from the rest.
const _tradeNewsKept = 30;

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
    // A new world starts with a draft, before its first season.
    bool startingDraft = false,
    // Clubs start unnamed, and the bots take the mascots nobody picked.
    bool openClubs = false,
  }) {
    final generated = generateLeague(secret, config.teamCount,
        salaryCap: config.salaryCap, openClubs: openClubs);
    final league = League._(secret, config, generated.teams, generated.vault)
      ..openClubs = openClubs;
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
    for (final team in league.teams) {
      league._computerHires(team);
    }
    league._attachScouting();
    league._refreshAskingPrices();
    if (startingDraft) {
      league._startingDraft(config.firstRoundDelayMinutes * minute);
      // A new league of open clubs waits for its managers before anything
      // counts down.
      league.launched = !openClubs;
    } else {
      league._buildSeason(config.firstRoundDelayMinutes * minute);
      league._newDraftClass();
      league._addClubProspects();
      for (final team in league.teams) {
        league._chooseWhoMovesOn(team, 0);
      }
    }
    for (final team in league.teams) {
      league._assistantLines(team);
    }
    return league;
  }

  League._(this.secret, this.config, this.teams, this._vault);

  final String secret;

  final LeagueConfig config;

  final List<Team> teams;

  final RatingsVault _vault;

  /// Clubs run by a person.
  final Set<String> managed = {};

  /// True in a league whose clubs are named by their managers and the bots
  /// (see [openClubName]). Worlds saved before this was added are not open.
  bool openClubs = false;

  /// False while a new league waits to be started: managers join and build
  /// their clubs, and nothing counts down until every one of them has pressed
  /// Start league (see [_launch]).
  bool launched = true;

  int worldMs = 0;

  int season = 1;

  SeasonPhase phase = SeasonPhase.regular;

  final List<Round> rounds = [];

  final List<Series> series = [];

  int currentRoundIndex = 0;

  int _nextSeasonStart = 0;

  final List<NewsItem> news = [];

  /// The last game update whose changes went to every inbox.
  int announcedUpdate = latestGameUpdate;

  final List<Champion> champions = [];

  /// Awards given after each season, the history of every club, and the
  /// players the hall of fame has taken in.
  final List<SeasonAward> awards = [];

  final List<TeamSeason> teamSeasons = [];

  final List<HallOfFameEntry> hallOfFame = [];

  /// Players left unsigned, until free agency closes.
  final List<Player> freeAgents = [];

  /// Players cut or released since the last market closed. Nobody can see or
  /// sign them until the season ends, when they join [freeAgents].
  final List<Player> awaitingMarket = [];

  /// Team id to its bids, by free agent id. Each club's are private.
  final Map<String, Map<String, ContractTerms>> bids = {};

  /// Draft picks that have changed hands: pick id to the club that holds it.
  final Map<String, String> pickOwners = {};

  /// Numbers call-ups, so that each is a different person.
  int _callUps = 0;

  /// The next draft still to be held.
  int get firstDraftSeason => phase.betweenSeasons &&
          !(phase == SeasonPhase.draft && !(draft?.started ?? false))
      ? season + 1
      : season;

  PickBook get pickBook => PickBook(
      pickOwners, firstDraftSeason, [for (final t in teams) t.id]);

  /// Each managed club's recent game reviews, newest first.
  final Map<String, List<GameReview>> reviews = {};

  /// Totals at the last newsletter: by player, and each club's points.
  final Map<String, WeekMark> _weekMarks = {};

  final Map<String, int> _weekPoints = {};

  /// This season's draft class, from the first faceoff until the draft ends.
  final List<Prospect> prospects = [];

  /// What each managed club's scouts have gathered, by player.
  final Map<String, Map<String, Knowledge>> knowledge = {};

  /// The draft being held, or the last one held.
  Draft? draft;

  /// Trades waiting for a manager's answer.
  final List<TradeOffer> tradeOffers = [];

  int _nextOffer = 1;

  /// The year of staff, budgets and hiring. It turns over when free agency
  /// opens, ahead of the season it is named after.
  int get budgetYear =>
      phase == SeasonPhase.freeAgency || phase == SeasonPhase.finalCuts
          ? season + 1
          : season;

  /// Who [teamId] could hire this year.
  List<StaffMember> candidatesFor(String teamId) =>
      staffCandidates(secret, budgetYear, teamId);

  /// Counts changes to anything other than live clocks and scores.
  int revision = 0;

  void Function(int season, Round round, Fixture fixture)? onGameFinished;

  /// Fires between rounds, the only moments when [toState] is allowed.
  void Function()? onCheckpoint;

  Team team(String id) => teams.firstWhere((t) => t.id == id);

  /// Null between seasons.
  Round? get currentRound =>
      phase.betweenSeasons ? null : rounds[currentRoundIndex];

  /// Between seasons, the deadline for what is open: the draft starting or the
  /// pick on the clock, free agency opening, or the new season starting.
  int get nextSeasonStartMs => _nextSeasonStart;

  /// The deadline by which something new starts on its own; null while games
  /// are in progress, and before the league has been started.
  int? get nextStartMs {
    if (!launched) return null;
    final r = currentRound;
    if (r == null) return _nextSeasonStart;
    return r.opened ? null : r.startMs;
  }

  /// Managers who have asked to start what comes next.
  final Set<String> ready = {};

  /// Names what [play] would start, so that a repeated or late request cannot
  /// start the thing after it.
  String get roundKey =>
      leagueRoundKey(season, phase, currentRoundIndex, launched: launched);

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

  /// Each club's division this season: 0 for the first and 1 for the second.
  /// The clubs are drawn again every season, so the divisions change.
  Map<String, int> divisions() {
    final ids = [for (final t in teams) t.id]..sort();
    Rng.keyed(secret, 'divisions:$season').shuffle(ids);
    final size = ids.length ~/ divisionNames.length;
    return {for (final (i, id) in ids.indexed) id: i ~/ size};
  }

  /// The clubs in the power rankings, best first. See [powerRanking].
  List<String> powerOrder() => powerRanking(
        secret: secret,
        season: season,
        teams: teams,
        games: [
          for (final round in rounds)
            for (final f in round.games)
              if (f.series == null && f.result != null)
                (
                  home: f.homeId,
                  away: f.awayId,
                  homeGoals: f.result!.home.goals,
                  awayGoals: f.result!.away.goals,
                ),
        ],
      );

  List<(Player, Team)> leaders(num Function(StatLine) value,
          {int count = 10, bool goalies = false}) =>
      rankLeaders(teams, value, count: count, goalies: goalies);

  /// News for one club: its own mail and league-wide announcements.
  List<NewsItem> newsFor(String teamId) =>
      [for (final n in news) if (n.teamId == null || n.teamId == teamId) n];

  int get _regularRounds => config.regularGames;

  /// Loads a saved world, bringing an older save up to date (the loading itself
  /// is in league_saving.dart). [resultFor] supplies the stored result of each
  /// finished game this season.
  static League fromState(
    Map<String, dynamic> state, {
    required String secret,
    required MatchData Function(int season, String fixtureId) resultFor,
  }) =>
      _restoreLeague(state, secret: secret, resultFor: resultFor);
}
