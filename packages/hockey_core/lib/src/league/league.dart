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

/// Bump when the generator, simulation or league rules change. Stored results
/// are unaffected; only a round that was in progress would play out differently.
const engineVersion = 33;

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

  /// The first club nobody manages yet, which the next manager builds.
  String? get freeClubId => teams
      .where((t) => !managed.contains(t.id))
      .map((t) => t.id)
      .firstOrNull;

  /// Why [city] and [mascot] cannot name [teamId], or null when they can. Every
  /// city, mascot, code and colour belongs to one club, so the club's own names
  /// do not count against it.
  String? builderProblem(String teamId, String city, String mascot) {
    final pick = mascotNamed(mascot);
    if (!cities.contains(city) || pick == null) {
      return 'Pick a city and a mascot from the lists.';
    }
    if (openClubs && !logoMascots.contains(pick.name)) {
      return 'The ${pick.name} have no mascot yet.';
    }
    for (final t in teams) {
      if (t.id == teamId) continue;
      if (t.city == city) return 'The $city name is already taken.';
      if (t.nickname == pick.name) return 'The ${pick.name} are already taken.';
      if (t.abbreviation == clubCode(city, pick)) {
        return 'The ${clubCode(city, pick)} code is already taken.';
      }
      if (t.color == pick.primary) return 'That colour is already taken.';
    }
    return null;
  }

  /// A manager takes the first free club, rebuilt as [city] and [mascot]. The
  /// first manager to name something keeps it.
  Map<String, dynamic> claimBuilt(String city, String mascot) {
    final teamId = freeClubId;
    if (teamId == null) throw ArgumentError('Every club already has a manager.');
    final problem = builderProblem(teamId, city, mascot);
    if (problem != null) throw ArgumentError(problem);
    return _order({
      'type': 'claim',
      'team': teamId,
      'city': city,
      'mascot': mascot,
    });
  }

  /// Every city and mascot, and which club holds it, for the Team Builder.
  Map<String, dynamic> builderOptions() {
    // The club the next manager takes gives up its names when it is built, so
    // they are still free to choose.
    final next = freeClubId;
    String? holderOf(bool Function(Team) test) => teams
        .where((t) => t.id != next && test(t))
        .firstOrNull
        ?.name;
    return {
      'cities': [
        for (final c in cities)
          {'name': c, 'takenBy': holderOf((t) => t.city == c)},
      ],
      'mascots': [
        for (final m in mascots)
          {
            'name': m.name,
            'icon': m.icon,
            'palette': paletteOf(m),
            'takenBy': holderOf((t) => t.nickname == m.name),
            // A mascot without a logo is shown, but cannot be chosen yet.
            'noLogo': openClubs && !logoMascots.contains(m.name),
          },
      ],
    };
  }

  /// Names the clubs nobody has built, from the mascots nobody picked. Each gets
  /// a city nobody has and a code nobody else has. Does nothing once every club
  /// has a name.
  void _nameBots() {
    final open = [
      for (final t in teams)
        if (!managed.contains(t.id) && t.nickname == openClubName) t,
    ];
    if (open.isEmpty) return;
    final picked = {
      for (final t in teams)
        if (t.nickname != openClubName) t.nickname,
    };
    final mascotsLeft = [
      for (final m in mascots)
        if (logoMascots.contains(m.name) && !picked.contains(m.name)) m,
    ];
    final citiesLeft = [
      for (final c in cities)
        if (!teams.any((t) => t.city == c)) c,
    ];
    final codes = {
      for (final t in teams)
        if (t.nickname != openClubName) t.abbreviation,
    };
    final rng = Rng.keyed(secret, 'bots');
    rng.shuffle(mascotsLeft);
    rng.shuffle(citiesLeft);
    for (final t in open) {
      if (mascotsLeft.isEmpty || citiesLeft.isEmpty) break;
      final m = mascotsLeft.removeLast();
      final city = citiesLeft.firstWhere(
        (c) => !codes.contains(clubCode(c, m)),
        orElse: () => citiesLeft.first,
      );
      citiesLeft.remove(city);
      final code = clubCode(city, m);
      codes.add(code);
      t
        ..city = city
        ..nickname = m.name
        ..abbreviation = code
        ..color = m.primary
        ..mascot = m.name;
    }
  }

  /// A manager asks to start the next round now (or, between seasons, the
  /// next step). It starts at once when every manager with a game in it has
  /// asked; between seasons every manager must. If no manager has a game in a
  /// round, anyone may start it.
  Map<String, dynamic> play(String teamId, String key) {
    if (!managed.contains(teamId)) {
      throw ArgumentError('Only a manager can start games.');
    }
    if (phase == SeasonPhase.draft && (draft?.started ?? false)) {
      throw ArgumentError('The draft is under way.');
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
    if (phase == SeasonPhase.finalCuts &&
        payroll(team(teamId)) > config.salaryCap) {
      throw ArgumentError('Get under the salary cap first, or let the '
          'deadline cut players for you.');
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

  /// Sets the lines for [teamId]'s next game only, or clears them with null.
  /// The usual plan plays again once that game has been played.
  Map<String, dynamic> submitTonight(String teamId, GamePlan? plan) {
    if (plan != null) {
      final problem = validatePlan(team(teamId), plan);
      if (problem != null) throw ArgumentError(problem);
    }
    return _order({
      'type': 'tonight',
      'team': teamId,
      'plan': plan == null ? null : jsonDecode(jsonEncode(plan.toJson())),
    });
  }

  /// Sets the roles [teamId] needs. Scouts on other teams look at players in
  /// these roles first, and trade targets are those who fill them. Goalies can
  /// be needed too.
  Map<String, dynamic> setNeeds(String teamId, List<Role> roles) {
    final unique = roles.toSet().toList();
    if (unique.length > maxTeamNeeds) {
      throw ArgumentError('Pick up to $maxTeamNeeds roles.');
    }
    return _order({
      'type': 'needs',
      'team': teamId,
      'roles': [for (final r in unique) r.name],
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
    final reply = answerOffer(secret, season, player, offer).reply;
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
    if (phase == SeasonPhase.freeAgency || phase == SeasonPhase.finalCuts) {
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

  // ------------------------------------------------------------------ trades

  /// Why [from] and [to] cannot make this trade right now, or null.
  String? _tradeProblem(Team from, Team to, List<String> give, List<String> get,
      {int cashGive = 0, int cashGet = 0}) {
    for (final club in [from, to]) {
      if (liveFixtureFor(club.id) != null) {
        return 'The ${club.name} are playing. Try again after the game.';
      }
    }
    return validateTrade(from, to, give, get, config.salaryCap, phase, pickBook,
        cashGive: cashGive, cashGet: cashGet);
  }

  List<Player> _playersIn(Team club, List<String> ids) => [
        for (final id in ids)
          if (PickRef.parse(id) == null) club.player(id)
      ];

  /// Why the computer club [to] will not take [get] from it for [give].
  String? _computerAnswer(Team from, Team to, List<String> give, List<String> get,
      {int cashGive = 0, int cashGet = 0}) {
    final leaving = _playersIn(to, get);
    final arriving = _playersIn(from, give);
    final result = tradeRoster(to, leaving, arriving).$1!;
    final cap = config.salaryCap;
    // Computer clubs never go over the cap.
    if ((!phase.seasonSpent &&
            result.payroll > math.max(cap, payroll(to))) ||
        result.nextSeason > math.max(cap, nextSeasonMinimum(to))) {
      return 'The ${to.name} turn it down. They have no room under the cap.';
    }
    final table = standings();
    double worth(List<String> ids) => ids.fold(0, (sum, id) {
          final pick = PickRef.parse(id);
          if (pick == null) return sum;
          return sum +
              pickValue(secret, to.id, pick,
                  yearsAway: pick.season - firstDraftSeason,
                  rank: table.indexWhere((t) => t.id == pick.originalId) + 1,
                  teamCount: teams.length);
        });
    return computerRefusal(
      secret,
      to,
      leaving,
      arriving,
      after: [
        for (final p in to.roster)
          if (!leaving.contains(p) && !result.released.contains(p)) p,
        ...arriving,
      ],
      estimate: (p) => _clubEstimate(to.id, p),
      // Money counts for much the same as a salary saving: see [cashPoints].
      picksOut: worth(get) + cashGet * cashPoints,
      picksIn: worth(give) + cashGive * cashPoints,
    );
  }

  /// What [teamId]'s scouts make of [p]: the middle of their estimate. Until a
  /// scout has watched someone, the club goes by what their contract suggests.
  double _clubEstimate(String teamId, Player p) {
    final report = reportOn(teamId, p);
    return report == null ? salaryGuess(p) : report.mid.toDouble();
  }

  /// Proposes sending [give] to [otherId] for [get]. A computer club answers at
  /// once; a manager has to accept. A refusal changes nothing, so there is no
  /// order to store.
  (Map<String, dynamic>?, TradeReply) proposeTrade(
      String teamId, String otherId, List<String> give, List<String> get,
      {int cashGive = 0, int cashGet = 0}) {
    if (!managed.contains(teamId)) {
      throw ArgumentError('Only a manager can trade.');
    }
    if (!teams.any((t) => t.id == otherId)) {
      throw ArgumentError('There is no such club.');
    }
    final from = team(teamId);
    final to = team(otherId);
    final problem = _tradeProblem(from, to, give, get,
        cashGive: cashGive, cashGet: cashGet);
    if (problem != null) throw ArgumentError(problem);
    final body = {
      'team': teamId,
      'other': otherId,
      'give': [...give],
      'get': [...get],
      'cashGive': cashGive,
      'cashGet': cashGet,
    };

    if (managed.contains(otherId)) {
      if (tradeOffers.where((o) => o.fromId == teamId).length >=
          maxOpenOffers) {
        throw ArgumentError(
            'You have $maxOpenOffers offers waiting. Withdraw one first.');
      }
      return (
        _order({'type': 'propose', ...body}),
        TradeReply(TradeOutcome.waiting,
            'Your offer was sent to the ${to.name}.'),
      );
    }
    final refusal = _computerAnswer(from, to, give, get,
        cashGive: cashGive, cashGet: cashGet);
    if (refusal != null) {
      return (null, TradeReply(TradeOutcome.refused, refusal));
    }
    return (
      _order({'type': 'swap', ...body}),
      TradeReply(TradeOutcome.done, 'The ${to.name} accept the trade.'),
    );
  }

  /// Accepts or declines an offer made to [teamId].
  Map<String, dynamic> answerTrade(String teamId, String offerId, bool accept) {
    final offer = tradeOffers.where((o) => o.id == offerId).firstOrNull;
    if (offer == null || offer.toId != teamId) {
      throw ArgumentError('That offer is no longer open.');
    }
    if (accept) {
      final problem = _tradeProblem(
          team(offer.fromId), team(offer.toId), offer.give, offer.get,
          cashGive: offer.cashGive, cashGet: offer.cashGet);
      if (problem != null) throw ArgumentError(problem);
    }
    return _order({
      'type': 'answer',
      'team': teamId,
      'offer': offerId,
      'accept': accept,
    });
  }

  Map<String, dynamic> cancelTrade(String teamId, String offerId) {
    if (!tradeOffers.any((o) => o.id == offerId && o.fromId == teamId)) {
      throw ArgumentError('That offer is no longer open.');
    }
    return _order({'type': 'cancel', 'team': teamId, 'offer': offerId});
  }

  /// At the close of [round], each computer club due to propose a trade looks
  /// for one. A deal with another computer club happens at once, if that club
  /// takes it, and is reported in the league news. A manager's club gets it as
  /// an offer to accept or decline. A club only asks for a better player in
  /// return for a weaker one, going by its scouts' view of them.
  void _botTrades(Round round, int closedAt) {
    for (final club in teams) {
      if (managed.contains(club.id)) continue;
      final due = botTradeRounds(secret, season, club.id, _regularRounds);
      if (due.contains(round.index)) _proposeTrade(club, round.index, closedAt);
    }
  }

  /// [club] asks a few other clubs, in an order of its own, until one has a
  /// deal for it.
  void _proposeTrade(Team club, int roundIndex, int closedAt) {
    final order = [for (final t in teams) if (t.id != club.id) t];
    Rng.keyed(secret, 'bot-trade-target:$season:$roundIndex:${club.id}')
        .shuffle(order);
    for (final other in order.take(botTargetsTried)) {
      final deal = _botDeal(club, other);
      if (deal == null) continue;
      final (give, get, pick) = deal;
      final out = [give.id, if (pick != null) pick];
      final back = [get.id];
      if (managed.contains(other.id)) {
        tradeOffers.add(
            TradeOffer('o${_nextOffer++}', club.id, other.id, out, back));
        _post(closedAt, 'The ${club.name} have offered you a trade.', other.id,
            'trades');
      } else {
        _swap(club, other, out, back, closedAt);
      }
      return;
    }
  }

  /// A deal [club] would propose to [other]: one of [other]'s better players,
  /// for one of its own weaker ones in the same kind of position. It may add a
  /// draft pick, the least valuable first, to make the deal worth taking. A
  /// computer [other] has to take it too; a manager decides for their own club,
  /// so their offers always come with a pick.
  (Player, Player, String?)? _botDeal(Team club, Team other) {
    double rating(Player p) => _clubEstimate(club.id, p);
    final wanted = [...other.roster]
      ..sort((a, b) => rating(b).compareTo(rating(a)));
    // One pick a round: the latest draft of each, which is worth least.
    final held = pickBook.heldBy(club.id, draftRounds);
    final sweeteners = <String?>[];
    for (var round = draftRounds; round >= 1; round--) {
      final ofRound = [for (final p in held) if (p.round == round) p];
      if (ofRound.isNotEmpty) sweeteners.add(ofRound.last.id);
    }
    final extras = managed.contains(other.id)
        ? sweeteners
        : <String?>[null, ...sweeteners];
    for (final get in wanted.take(4)) {
      // The best of the club's own players who are still below [get], so the
      // other club's lineup loses as little as possible.
      final gives = [
        for (final p in club.roster)
          if (sameSpot(p, get) && rating(p) < rating(get)) p,
      ]..sort((a, b) => rating(b).compareTo(rating(a)));
      for (final give in gives.take(3)) {
        for (final pick in extras) {
          final out = [give.id, if (pick != null) pick];
          final back = [get.id];
          if (_tradeProblem(club, other, out, back) != null) continue;
          if (!managed.contains(other.id) &&
              _computerAnswer(club, other, out, back) != null) {
            continue;
          }
          return (give, get, pick);
        }
      }
    }
    return null;
  }

  /// Gives [player] a shirt number nobody at [club] is wearing.
  void _freeNumber(Team club, Player player) {
    final numbers = {for (final x in club.roster) x.number};
    if (numbers.contains(player.number)) {
      player.number = [for (var n = 2; n < 99; n++) n]
          .firstWhere((n) => !numbers.contains(n));
    }
  }

  /// A free player for a spot. [poor] ones are really weak: the last resort
  /// when a club has no prospect left to move up.
  Player _newCallUp(Team club, Position position, {bool poor = false}) =>
      _attach(generateCallUp(
        secret: secret,
        key: '$season:x${_callUps++}',
        position: position,
        team: club,
        teams: teams,
        vault: _vault,
        level: poor ? 40 : 55,
      )..asking = const ContractTerms(minSalary, 2));

  void _swap(Team from, Team to, List<String> give, List<String> get, int timeMs,
      {int cashGive = 0, int cashGet = 0}) {
    final out = _playersIn(from, give);
    final back = _playersIn(to, get);
    // Both sides are worked out before anyone moves.
    final mine = tradeRoster(from, out, back).$1!;
    final theirs = tradeRoster(to, back, out).$1!;

    String describe(Team owner, List<String> ids) => [
          for (final id in ids)
            if (PickRef.parse(id) case final pick?)
              'their ${pickName(pick, (c) => team(c).name, owner.id)}'
            else
              owner.player(id).name
        ].join(', ');
    final sent = [
      describe(from, give),
      if (cashGive > 0) formatMoney(cashGive),
    ].where((s) => s.isNotEmpty).join(', ');
    final received = [
      describe(to, get),
      if (cashGet > 0) formatMoney(cashGet),
    ].where((s) => s.isNotEmpty).join(', ');
    from.operations.cashNet += cashGet - cashGive;
    to.operations.cashNet += cashGive - cashGet;

    for (final (ids, club) in [(give, to), (get, from)]) {
      for (final id in ids) {
        final pick = PickRef.parse(id);
        if (pick == null) continue;
        if (pick.originalId == club.id) {
          pickOwners.remove(id);
        } else {
          pickOwners[id] = club.id;
        }
      }
    }

    from.roster.removeWhere(out.contains);
    to.roster.removeWhere(back.contains);
    for (final (club, leaving, arriving, change) in [
      (from, out, back, mine),
      (to, back, out, theirs)
    ]) {
      for (final p in change.released) {
        club.roster.remove(p);
        _release(club, p);
        if (managed.contains(club.id)) {
          _post(
              timeMs,
              '${p.name} was released to make room.'
              '${_marketStillToClose ? '' : ' ${p.name} joins free agency when the season ends.'}',
              club.id);
        }
      }
      for (final p in arriving) {
        _freeNumber(club, p);
        p.contract.letGo = false;
        p.consecutiveStarts = 0;
        _freshStart(p);
        p.asking = askingTerms(secret, season, p, config.salaryCap);
        club.roster.add(p);
      }
      final newcomers = [...arriving];
      for (final position in change.callUps) {
        final callUp = _newCallUp(club, position);
        club.roster.add(callUp);
        newcomers.add(callUp);
        if (managed.contains(club.id)) {
          _post(timeMs, '${callUp.name} was called up to fill the roster.',
              club.id);
        }
      }
      club.roster.sort((a, b) => a.lastName.compareTo(b.lastName));
      // A newcomer steps into the place of a departing player like them.
      final places = [...leaving, ...change.released];
      final heirs = <String, String>{};
      for (final p in newcomers) {
        final old = places.where((x) => sameGroup(x.position, p.position));
        if (old.isEmpty) continue;
        heirs[old.first.id] = p.id;
        places.remove(old.first);
      }
      _reline(club, heirs);
    }

    // Every trade is reported to the league here, and only here.
    _post(
        timeMs,
        'Trade: the ${from.name} send $sent to the ${to.name} for '
        '$received.',
        null,
        'trades');
    _dropStaleOffers();
    for (final club in [from, to]) {
      _dropBidsThatNoLongerFit(club, timeMs);
    }
  }

  /// Fits a club's lines to its roster after players have come and gone.
  /// [heirs] says who takes over a departed player's places. Computer clubs
  /// simply pick their best again.
  void _reline(Team t, [Map<String, String> heirs = const {}]) {
    final old = t.plan;
    if (managed.contains(t.id)) {
      t.plan = _refit(t, old, heirs);
      // Lines for one game follow the same changes.
      final tonight = t.tonight;
      if (tonight != null) t.tonight = _refit(t, tonight, heirs);
    } else {
      final fresh = autoPlan(t, round: currentRound?.index ?? 0);
      t.plan = GamePlan(
        forwardLines: fresh.forwardLines,
        defensePairs: fresh.defensePairs,
        goalies: fresh.goalies,
        powerPlay: fresh.powerPlay,
        penaltyKill: fresh.penaltyKill,
        roles: fresh.roles,
        shootout: fresh.shootout,
        tactics: old.tactics,
        automation: old.automation,
      );
    }
  }

  /// [saved] with departed players swapped for their [heirs], and then every
  /// spot that is empty or no longer on the roster filled from the roster.
  GamePlan _refit(Team t, GamePlan saved, Map<String, String> heirs) {
    final plan = saved.copy();
    for (final group in [
      plan.forwardLines,
      plan.defensePairs,
      [plan.goalies],
      plan.powerPlay,
      plan.penaltyKill,
    ]) {
      for (final line in group) {
        for (var i = 0; i < line.length; i++) {
          line[i] = heirs[line[i]] ?? line[i];
        }
      }
    }
    return resolveLineup(t, plan, const {}).plan;
  }

  /// Offers naming someone or something that has moved can never be accepted.
  void _dropStaleOffers() {
    final book = pickBook;
    bool holds(String teamId, String id) {
      final pick = PickRef.parse(id);
      return pick == null
          ? team(teamId).maybePlayer(id) != null
          : book.tradable(pick, draftRounds) && book.ownerOf(pick) == teamId;
    }

    tradeOffers.removeWhere((o) =>
        !o.give.every((id) => holds(o.fromId, id)) ||
        !o.get.every((id) => holds(o.toId, id)));
  }

  // -------------------------------------------------------------------- cuts

  /// Releases a player. Half of what their contract still owes stays on the
  /// cap. The manager picks one of their prospects to move up into the spot.
  /// With no prospects left, a free player who is really poor takes it.
  Map<String, dynamic> cut(String teamId, String playerId,
      {String? prospectId}) {
    final club = team(teamId);
    final player = club.maybePlayer(playerId);
    if (player == null) {
      throw ArgumentError('That player is not on your team.');
    }
    if (liveFixtureFor(teamId) != null) {
      throw ArgumentError('Your club is playing. Try again after the game.');
    }
    final problem = validateCut(club, player, config.salaryCap, phase);
    if (problem != null) throw ArgumentError(problem);
    final eligible = _prospectsFor(club, player);
    if (prospectId != null && !eligible.any((p) => p.id == prospectId)) {
      throw ArgumentError('That prospect cannot take this spot.');
    }
    if (prospectId == null && eligible.isNotEmpty) {
      throw ArgumentError('Pick one of your prospects to take the spot.');
    }
    return _order({
      'type': 'cut',
      'team': teamId,
      'player': playerId,
      'prospect': prospectId,
    });
  }

  /// A prospect moves up to the roster on the same contract as a call-up.
  Player _promoteProspect(Team club, Player player) {
    club.prospects.remove(player);
    _freshStart(player, 70);
    player
      ..contract = Contract(minSalary, entryContractYears)
      ..condition = 100;
    _freeNumber(club, player);
    return player;
  }

  /// The prospects who can take [player]'s spot: the same group, so that the
  /// roster keeps its forwards, defense and goalies.
  List<Player> _prospectsFor(Team club, Player player) => [
        for (final p in club.prospects)
          if (sameGroup(p.position, player.position)) p
      ];

  void _cut(Team club, String playerId, int timeMs,
      {bool forced = false, String? prospectId}) {
    final player = club.player(playerId);
    final dead = deadFromCutting(player);
    club.deadCap.add(DeadCap(player.name, dead));
    club.roster.remove(player);
    final eligible = _prospectsFor(club, player);
    final Player callUp;
    if (eligible.isEmpty) {
      // Out of prospects for this spot: a free player, and a really poor one.
      callUp = _newCallUp(club, player.position, poor: true);
    } else {
      // Unless a manager picked one, the best placed prospect moves up.
      callUp = _promoteProspect(
          club,
          prospectId == null
              ? eligible.reduce((a, b) => a.rank >= b.rank ? a : b)
              : eligible.firstWhere((p) => p.id == prospectId));
    }
    club.roster
      ..add(callUp)
      ..sort((a, b) => a.lastName.compareTo(b.lastName));
    if (managed.contains(club.id)) {
      _post(
          timeMs,
          '${forced ? 'Over the cap at the deadline, so ' : ''}'
          '${player.name} was cut. ${formatMoney(dead.first)} a season stays '
          'on your cap. ${callUp.name} takes the spot.'
          '${_marketStillToClose ? '' : ' ${player.name} joins free agency when the season ends.'}',
          club.id);
    }
    _release(club, player);
    _reline(club, {player.id: callUp.id});
    _dropStaleOffers();
    _dropBidsThatNoLongerFit(club, timeMs);
  }

  /// Whether the summer's market is open or about to be, so that someone let go
  /// now can still be bid for before it closes.
  bool get _marketStillToClose =>
      phase == SeasonPhase.offseason ||
      phase == SeasonPhase.freeAgency ||
      (phase == SeasonPhase.draft && !(draft?.starting ?? false));

  /// [player] has been cut or released by [club]. They become a free agent: at
  /// once if this summer's market has yet to close, and otherwise when the
  /// coming season ends.
  void _release(Team club, Player player) {
    // The games played for this club go on the record before they leave it.
    if (player.season.gp > 0) {
      player.history
          .add(SeasonRecord('Season $season', club.name, player.season));
    }
    player
      ..season = StatLine()
      ..playoffs = StatLine()
      ..previousSalary = player.contract.salary
      ..contract = Contract(minSalary, 1);
    _freshStart(player);
    if (_marketStillToClose) {
      player.asking = askingTerms(secret, season, player, config.salaryCap);
      freeAgents
        ..add(player)
        ..sort(_bestFirst);
    } else {
      awaitingMarket.add(player);
    }
  }

  int _bestFirst(Player a, Player b) => a.overall != b.overall
      ? b.overall.compareTo(a.overall)
      : a.id.compareTo(b.id);

  /// Cuts players for a club that is still over the cap, starting with those
  /// who save the most for the least talent.
  void _forceCuts(Team t) {
    while (payroll(t) > config.salaryCap) {
      Player? worst;
      var score = 0.0;
      for (final p in t.roster) {
        final saved = payroll(t) - payrollAfterCut(t, p);
        final talent = math.max(1, p.overall - 45);
        final value = saved / (talent * talent);
        if (value > score) {
          worst = p;
          score = value;
        }
      }
      if (worst == null) return;
      _cut(t, worst.id, _nextSeasonStart, forced: true);
    }
  }

  /// A trade can use up the room or the places a club's bids counted on. The
  /// newest go first.
  void _dropBidsThatNoLongerFit(Team t, int timeMs) {
    final mine = bids[t.id];
    if (mine == null) return;
    bool fits() {
      final all = bidList(freeAgents, mine);
      final cap = config.salaryCap;
      return all.every((b) =>
          validateBid(t, freeAgents, mine, b.$1, b.$2, cap) == null);
    }

    while (mine.isNotEmpty && !fits()) {
      final id = mine.keys.last;
      mine.remove(id);
      final player = freeAgents.firstWhere((p) => p.id == id);
      _post(
          timeMs,
          'Your bid for ${player.name} no longer fits and was withdrawn.',
          t.id,
          'freeAgency');
    }
  }

  // -------------------------------------------------------------- scouting

  /// The scouts [teamId] could hire this year.
  List<Scout> scoutsFor(String teamId) =>
      scoutCandidates(secret, budgetYear, teamId);

  /// What [teamId]'s scouts report, for each prospect they have watched.
  Map<String, ScoutReport> reportsFor(String teamId) => {
        for (final p in prospects)
          if (reportOn(teamId, p.player) case final report?) p.id: report
      };

  /// How [teamId]'s scouts see [p]. They always have a rough idea of their own
  /// players; anyone else is unknown until one of them has had a look.
  ScoutReport? reportOn(String teamId, Player p) {
    final mine = team(teamId);
    final own = mine.maybePlayer(p.id) != null ||
        mine.prospects.any((x) => x.id == p.id);
    final known = knowledge[teamId]?[p.id];
    final ratings = _vault[p.id];
    if ((!own && known == null) || ratings == null) return null;
    // Only a rival has a club to be prised away from.
    final holder = own
        ? null
        : teams.where((t) => t.maybePlayer(p.id) != null).firstOrNull;
    return scoutReport(secret, teamId, p, ratings, known,
        shortOfIceTime: holder != null && _shortOfIceTime(holder, p),
        mightMove: holder != null && _mightMove(holder, p));
  }

  /// Left out of the lineup while good enough to be in it.
  bool _shortOfIceTime(Team club, Player p) {
    final dressed = {
      ...club.plan.forwardLines.expand((l) => l),
      ...club.plan.defensePairs.expand((l) => l),
      ...club.plan.goalies.take(1),
    };
    if (dressed.contains(p.id)) return false;
    final inThere = [
      for (final x in club.roster)
        if (dressed.contains(x.id) && sameGroup(x.position, p.position))
          x.overall
    ];
    return inThere.isNotEmpty && p.overall >= inThere.reduce(math.min) - 3;
  }

  /// Unhappy, or in a last season and not part of the club's best lineup.
  bool _mightMove(Team club, Player p) =>
      p.wantsTrade ||
      p.morale < 45 ||
      (p.contract.expiring && !expectedRegulars(club).contains(p.id));

  /// Gives every player the way to ask how their own manager sees them, which
  /// is what that club goes by when ordering them.

  void _attachScouting() {
    for (final p in [
      for (final t in teams) ...[...t.roster, ...t.prospects],
      ...freeAgents,
      ...awaitingMarket,
      for (final x in prospects) x.player,
    ]) {
      _attach(p);
    }
  }

  Player _attach(Player p) {
    ScoutReport? own() {
      for (final id in managed) {
        final t = team(id);
        if (t.maybePlayer(p.id) != null ||
            t.prospects.any((x) => x.id == p.id)) {
          return reportOn(id, p);
        }
      }
      return null;
    }

    return p..assess = own;
  }


  /// Hires one of this year's scouts, who starts on the prospects.
  Map<String, dynamic> hireScout(String teamId, String candidateId) {
    final ops = team(teamId).operations;
    final scout =
        scoutsFor(teamId).where((s) => s.id == candidateId).firstOrNull;
    if (scout == null) throw ArgumentError('That scout is not available.');
    if (ops.scouts.any((s) => s.id == scout.id)) {
      throw ArgumentError('${scout.name} already works for you.');
    }
    if (ops.scouts.length >= maxScouts) {
      throw ArgumentError(
          'You can employ $maxScouts scouts. Let one go first.');
    }
    if (scout.wage > ops.left) {
      throw ArgumentError('There is not enough left in the budget.');
    }
    return _order(
        {'type': 'hireScout', 'team': teamId, 'candidate': candidateId});
  }

  Scout _scoutOf(String teamId, String scoutId) {
    final scout = team(teamId)
        .operations
        .scouts
        .where((s) => s.id == scoutId)
        .firstOrNull;
    if (scout == null) throw ArgumentError('That scout does not work for you.');
    return scout;
  }

  Map<String, dynamic> releaseScout(String teamId, String scoutId) {
    _scoutOf(teamId, scoutId);
    return _order({'type': 'releaseScout', 'team': teamId, 'scout': scoutId});
  }

  Map<String, dynamic> assignScout(
      String teamId, String scoutId, ScoutTask task) {
    _scoutOf(teamId, scoutId);
    return _order({
      'type': 'assignScout',
      'team': teamId,
      'scout': scoutId,
      'task': task.name,
    });
  }

  /// Asks for [scoutNowLooks] looks at [playerId] in the next game, from the
  /// club's best scout.
  Map<String, dynamic> scoutNow(String teamId, String playerId) {
    final ops = team(teamId).operations;
    if (ops.scouts.isEmpty) throw ArgumentError('Hire a scout first.');
    if (_playerNamed(playerId) == null) {
      throw ArgumentError('That player is not in the league.');
    }
    if (ops.focus.any((f) => f.playerId == playerId)) {
      throw ArgumentError('That player is already being scouted next game.');
    }
    return _order({'type': 'scoutNow', 'team': teamId, 'player': playerId});
  }

  /// Puts [playerId] first in line for the next game's scouting.
  Map<String, dynamic> scoutPriority(String teamId, String playerId) {
    final ops = team(teamId).operations;
    if (ops.scouts.isEmpty) throw ArgumentError('Hire a scout first.');
    if (_playerNamed(playerId) == null) {
      throw ArgumentError('That player is not in the league.');
    }
    return _order({'type': 'scoutPriority', 'team': teamId, 'player': playerId});
  }

  /// Drops any looks and any priority asked for on [playerId].
  Map<String, dynamic> scoutCancel(String teamId, String playerId) =>
      _order({'type': 'scoutCancel', 'team': teamId, 'player': playerId});

  /// One look by [teamId]'s scouts at [p], and what they now report.
  void _watch(String teamId, Player p, int stars) {
    final seen = knowledge[teamId] ??= {};
    final k = (seen[p.id] ??= Knowledge())..watched(stars);
    final ratings = _vault[p.id]!;
    // What the scouts now report, which the next look can only narrow.
    k.hold(scoutReport(secret, teamId, p, ratings, k),
        overall: p.overall, potential: ratings.potential);
  }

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
    _post(
        worldMs,
        'The starting draft is over. Season $season starts soon.',
        null,
        'draft');
  }

  void _newDraftClass() {
    _dropDraftClass(const {});
    prospects.addAll(generateDraftClass(
        secret: secret, season: season, teams: teams, vault: _vault));
    for (final x in prospects) {
      _attach(x.player);
    }
  }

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

  /// Each season some of a club's staff leave. Each member's chance is somewhere
  /// between 10 and 40 percent, set for the club that season.
  void _staffLeaves(Team t) {
    final chance =
        .1 + .3 * Rng.keyed(secret, 'staff-exit:$season:${t.id}').nextDouble();
    for (final role in StaffRole.values) {
      final member = t.operations.staff[role];
      if (member == null) continue;
      if (!Rng.keyed(secret, 'staff-leaves:$season:${t.id}:${role.name}')
          .chance(chance)) {
        continue;
      }
      t.operations.staff.remove(role);
      if (managed.contains(t.id)) {
        _post(
            _nextSeasonStart,
            '${member.name}, your ${role.label.toLowerCase()}, has left the '
            'club. Hire a replacement.',
            t.id,
            'staff');
      }
    }
  }

  /// Each club gains three prospects as a season begins, and managers are told.
  void _addClubProspects() {
    for (final t in teams) {
      final fresh = generateClubProspects(
          secret: secret, season: season, team: t, teams: teams, vault: _vault);
      t.prospects.addAll(fresh);
      for (final p in fresh) {
        _attach(p);
      }
      if (managed.contains(t.id)) {
        _post(
            _nextSeasonStart,
            'Three new prospects joined your list: '
            '${[for (final p in fresh) '${p.name} (${p.position.code})'].join(', ')}. '
            'Scouts will tell you more.',
            t.id,
            'draft');
      }
    }
  }

  /// Clears the class, apart from the ratings of those in [kept].
  void _dropDraftClass(Set<String> kept) {
    for (final p in prospects) {
      if (kept.contains(p.id)) continue;
      _vault.remove(p.id);
      for (final seen in knowledge.values) {
        seen.remove(p.id);
      }
    }
    prospects.clear();
  }

  /// After a round: the juniors play too, and managers' scouts keep watching.
  void _followProspects(int roundIndex, {required bool minorGames}) {
    if (minorGames) {
      for (final p in prospects) {
        playMinorGame(secret, season, roundIndex, p, _vault[p.id]!);
      }
    }
    // Computer clubs watch the league too, so that their trade judgments rest on
    // what their scouts have seen.
    for (final id in [for (final t in teams) t.id]) {
      final seen = knowledge[id] ??= {};
      final ops = team(id).operations;
      // How many looks each scout still has for this game.
      final room = {for (final s in ops.scouts) s.id: scoutPace(s.stars)};
      // Nobody is watched twice after the same round, except that a look a club
      // asked for is always given.
      final taken = <String>{};
      void look(Player p, Scout scout) {
        _watch(id, p, scout.stars);
        taken.add(p.id);
        room[scout.id] = room[scout.id]! - 1;
      }

      // First, the players the club asked about, by the scout it chose.
      for (final f in [...ops.focus]) {
        final scout = ops.scouts.where((s) => s.id == f.scoutId).firstOrNull;
        final p = _playerNamed(f.playerId);
        if (scout == null || p == null) {
          ops.focus.remove(f);
          continue;
        }
        while (f.looks > 0 && room[scout.id]! > 0) {
          look(p, scout);
          f.looks--;
        }
        if (f.looks == 0) ops.focus.remove(f);
      }

      // Then the priorities, each to the best scout with room.
      final byStars = [...ops.scouts]
        ..sort((a, b) => b.stars != a.stars
            ? b.stars - a.stars
            : a.id.compareTo(b.id));
      for (final pid in [...ops.priorities]) {
        final p = _playerNamed(pid);
        if (p == null || taken.contains(pid)) {
          ops.priorities.remove(pid);
          continue;
        }
        final scout = byStars.where((s) => room[s.id]! > 0).firstOrNull;
        if (scout == null) break;
        look(p, scout);
        ops.priorities.remove(pid);
      }

      // Whatever room is left goes to each scout's task.
      for (final scout in ops.scouts) {
        final pool = <Player>[
          ...switch (scout.task) {
            ScoutTask.prospects => [for (final x in prospects) x.player],
            ScoutTask.ownTeam => [...team(id).roster, ...team(id).prospects],
            ScoutTask.league => [
                for (final t in teams)
                  if (t.id != id) ...t.roster,
                ...freeAgents,
              ],
          }
        ].where((p) => !taken.contains(p.id)).toList();
        // Whoever has been watched least comes first. Among those, the ones
        // producing the most catch the eye, so nobody is gone back to before
        // everyone has been seen once.
        final turn = {
          for (final p in pool)
            p.id: (seen[p.id]?.visits ?? 0) * 10 -
                formOf(p) -
                // Roles the club needs are looked at four looks sooner.
                (ops.needs.contains(p.role) ? 40 : 0) +
                Rng.keyed(secret, 'route:$season:$roundIndex:$id:${p.id}')
                        .nextDouble() *
                    .8
        };
        pool.sort((a, b) => turn[a.id]!.compareTo(turn[b.id]!));
        for (final p in pool.take(room[scout.id]!)) {
          look(p, scout);
        }
      }
    }
  }

  // --------------------------------------------------------------- careers

  /// The club's most skilled scout, ties going to the lower id.
  Scout? _bestScout(Operations ops) {
    Scout? best;
    for (final s in ops.scouts) {
      if (best == null ||
          s.stars > best.stars ||
          (s.stars == best.stars && s.id.compareTo(best.id) < 0)) {
        best = s;
      }
    }
    return best;
  }

  /// Any player in the league: on a roster, a club's prospects, the draft
  /// class, or a free agent.
  Player? _playerNamed(String id) {
    for (final t in teams) {
      for (final p in [...t.roster, ...t.prospects]) {
        if (p.id == id) return p;
      }
    }
    for (final p in freeAgents) {
      if (p.id == id) return p;
    }
    for (final p in prospects) {
      if (p.id == id) return p.player;
    }
    return null;
  }

  int get _regularRounds => config.regularGames;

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
      ..dressedGames = 0;
  }

  void _publishNewsletter(int week, int timeMs) {
    final stories = newsletter(
      teams: teams,
      marks: _weekMarks,
      teamMarks: _weekPoints,
      prospects: [for (final p in prospects) (p.player, p.club)],
    );
    news.insert(
        0,
        NewsItem(timeMs, 'Weekly newsletter: week $week', null, null,
            stories));
    _trimNews(null);
    _markWeek();
  }

  void _markWeek() {
    for (final t in teams) {
      _weekPoints[t.id] = t.record.points;
      for (final p in t.roster) {
        _weekMarks[p.id] = WeekMark.of(p.season);
      }
    }
  }

  // ----------------------------------------------------------------- draft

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

  /// Every manager has pressed Start league. The clubs nobody built take their
  /// names, and the countdown to the starting draft begins.
  void _launch() {
    launched = true;
    ready.clear();
    _nameBots();
    _nextSeasonStart = worldMs + config.firstRoundDelayMinutes * minute;
    _post(
        worldMs,
        'The league has started. The computer clubs have picked their names, '
        'and the starting draft is next.',
        null,
        'draft');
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

  // -------------------------------------------------------------- call-ups

  Player _prospectOf(String teamId, String prospectId) {
    final player = team(teamId)
        .prospects
        .where((p) => p.id == prospectId)
        .firstOrNull;
    if (player == null) {
      throw ArgumentError('That player is not on your prospect list.');
    }
    return player;
  }

  /// Moves a prospect onto the roster on an entry contract. Whoever makes way
  /// leaves the league.
  Map<String, dynamic> callUp(String teamId, String prospectId) {
    final club = team(teamId);
    final player = _prospectOf(teamId, prospectId);
    if (liveFixtureFor(teamId) != null) {
      throw ArgumentError('Your club is playing. Try again after the game.');
    }
    final problem = validateCallUp(club, player, config.salaryCap, phase);
    if (problem != null) throw ArgumentError(problem);
    return _order({'type': 'callUp', 'team': teamId, 'player': prospectId});
  }

  Map<String, dynamic> releaseProspect(String teamId, String prospectId) {
    _prospectOf(teamId, prospectId);
    return _order(
        {'type': 'releaseProspect', 'team': teamId, 'player': prospectId});
  }

  void _callUp(Team club, String prospectId, int timeMs) {
    final player = club.prospects.firstWhere((p) => p.id == prospectId);
    final out = makesWay(club, player)!;
    club.prospects.remove(player);
    club.roster.remove(out);
    _vault.remove(out.id);
    final numbers = {for (final p in club.roster) p.number};
    if (numbers.contains(player.number)) {
      player.number = [for (var n = 2; n < 99; n++) n]
          .firstWhere((n) => !numbers.contains(n));
    }
    _freshStart(player, 70);
    player
      ..contract = Contract(minSalary, entryContractYears)
      ..condition = 100
      ..asking = askingTerms(secret, season, player, config.salaryCap);
    club.roster.add(player);
    club.roster.sort((a, b) => a.lastName.compareTo(b.lastName));
    _reline(club, {out.id: player.id});
    if (managed.contains(club.id)) {
      _post(
          timeMs,
          'You called up ${player.name}. ${out.name} made way.',
          club.id);
    }
    _dropStaleOffers();
    _dropBidsThatNoLongerFit(club, timeMs);
  }

  void _removeProspect(Team club, Player player) {
    club.prospects.remove(player);
    _vault.remove(player.id);
  }

  /// Prospects who have waited too long move on.
  void _expireProspects(Team t) {
    for (final p in [...t.prospects]) {
      if (p.age < prospectAgeLimit) continue;
      _removeProspect(t, p);
      if (managed.contains(t.id)) {
        _post(
            _nextSeasonStart,
            '${p.name} turned $prospectAgeLimit without a call-up and left '
            'your prospect list.',
            t.id);
      }
    }
  }

  /// Computer clubs call up whoever is clearly better than their depth.
  void _computerCallUps(Team t) {
    final ready = [...t.prospects]
      ..sort((a, b) => a.overall != b.overall
          ? b.overall.compareTo(a.overall)
          : a.id.compareTo(b.id));
    for (final p in ready) {
      final out = makesWay(t, p);
      if (out != null &&
          p.overall >= out.overall + 2 &&
          validateCallUp(t, p, config.salaryCap, phase) == null) {
        _callUp(t, p.id, _nextSeasonStart);
      }
    }
  }

  // -------------------------------------------------- staff and facilities

  /// Hires one of this year's candidates, replacing whoever had the job. The
  /// whole year's pay comes out of the budget, and none comes back.
  Map<String, dynamic> hire(String teamId, String candidateId) {
    final ops = team(teamId).operations;
    final member =
        candidatesFor(teamId).where((m) => m.id == candidateId).firstOrNull;
    if (member == null) {
      throw ArgumentError('That person is not available.');
    }
    if (ops.staff[member.role]?.id == member.id) {
      throw ArgumentError('${member.name} already works for you.');
    }
    if (member.wage > ops.left) {
      throw ArgumentError('There is not enough left in the budget.');
    }
    return _order({'type': 'hire', 'team': teamId, 'candidate': candidateId});
  }

  Map<String, dynamic> dismiss(String teamId, StaffRole role) {
    if (!team(teamId).operations.staff.containsKey(role)) {
      throw ArgumentError('Nobody holds that job.');
    }
    return _order({'type': 'dismiss', 'team': teamId, 'role': role.name});
  }

  Map<String, dynamic> upgrade(String teamId, Facility facility) {
    final ops = team(teamId).operations;
    final level = ops.level(facility);
    if (level >= maxFacilityLevel) {
      throw ArgumentError('The ${facility.label.toLowerCase()} is as good as '
          'it gets.');
    }
    if (upgradeCost(level) > ops.left) {
      throw ArgumentError('There is not enough left in the budget.');
    }
    return _order(
        {'type': 'upgrade', 'team': teamId, 'facility': facility.name});
  }

  void _hire(Operations ops, StaffMember member) {
    ops.staff[member.role] = member;
    ops.wagesSpent += member.wage;
  }

  void _upgrade(Operations ops, Facility facility) {
    final level = ops.level(facility);
    ops.upgradeSpent += upgradeCost(level);
    ops.levels[facility] = level + 1;
  }

  /// Computer clubs fill empty jobs, each within its share of the budget.
  void _computerHires(Team t) {
    final ops = t.operations;
    _computerScouts(t);
    final candidates = candidatesFor(t.id);
    for (final (role, share) in const [
      (StaffRole.coach, .3),
      (StaffRole.doctor, .18),
      (StaffRole.trainer, .18),
    ]) {
      if (ops.staff.containsKey(role)) continue;
      final limit = math.min(ops.left, (ops.allowance * share).round());
      StaffMember? best;
      for (final m in candidates) {
        if (m.role == role &&
            m.wage <= limit &&
            (best == null || m.stars > best.stars)) {
          best = m;
        }
      }
      if (best != null) _hire(ops, best);
    }
  }

  /// Computer clubs keep two scouts on the rest of the league, the best
  /// available. Their wages are not counted: a computer club's budget is not
  /// the manager's to see.
  void _computerScouts(Team t) {
    final ops = t.operations;
    final need = math.max(0, 2 - ops.scouts.length);
    if (need == 0) return;
    final employed = {for (final s in ops.scouts) s.id};
    final options = [
      for (final s in scoutsFor(t.id))
        if (!employed.contains(s.id)) s,
    ]..sort((a, b) => b.stars != a.stars
        ? b.stars - a.stars
        : a.id.compareTo(b.id));
    for (final scout in options.take(need)) {
      scout.task = ScoutTask.league;
      ops.scouts.add(scout);
    }
  }

  /// And then put what is left into their weakest buildings.
  void _computerBuilds(Team t) {
    final ops = t.operations;
    while (true) {
      final options = [
        for (final f in Facility.values)
          if (ops.level(f) < maxFacilityLevel &&
              upgradeCost(ops.level(f)) <= ops.left)
            f
      ]..sort((a, b) => ops.level(a) != ops.level(b)
          ? ops.level(a) - ops.level(b)
          : a.index - b.index);
      if (options.isEmpty) return;
      _upgrade(ops, options.first);
    }
  }

  /// The budget [t] would get if the year ended with things as they stand.
  int allowanceFor(Team t) => allowanceAfterSeason(
      t, standings(), series, config.playoffTeams);

  /// A new budget year. Unspent money lapses; staff stay on, as far as the new
  /// budget can pay them.
  void _renewBudgets(Map<String, int> allowances) {
    for (final t in teams) {
      final ops = t.operations
        ..allowance = allowances[t.id]!
        ..upgradeSpent = 0
        ..cashNet = 0;
      // Computer clubs hire afresh each year, as their budgets change.
      if (!managed.contains(t.id)) ops.staff.clear();
      ops.wagesSpent = ops.staff.values.fold(0, (sum, m) => sum + m.wage) +
          ops.scouts.fold(0, (sum, s) => sum + s.wage);
      while (ops.left < 0 &&
          (ops.staff.isNotEmpty || ops.scouts.isNotEmpty)) {
        // The dearest go first, staff and scouts alike.
        final people = [
          for (final m in ops.staff.values)
            (m.wage, m.name, m.role.label.toLowerCase(),
                () => ops.staff.remove(m.role)),
          for (final s in ops.scouts)
            (s.wage, s.name, 'scout', () => ops.scouts.remove(s)),
        ];
        final (wage, name, job, leave) =
            people.reduce((a, b) => b.$1 > a.$1 ? b : a);
        leave();
        ops.wagesSpent -= wage;
        if (managed.contains(t.id)) {
          _post(
              _nextSeasonStart,
              'The new budget cannot pay $name, your $job, who has left.',
              t.id);
        }
      }
      if (managed.contains(t.id)) {
        _post(_nextSeasonStart,
            'Your new yearly budget is ${formatMoney(ops.allowance)}.', t.id,
            'staff');

      }
    }
  }

  Map<String, dynamic> _order(Map<String, dynamic> body) {
    final command = {'t': worldMs, ...body};
    applyCommand(command);
    _attachScouting();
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
          ..wagesSpent = 0;
        _post(worldMs, 'Welcome, GM. Check your lines before the next game.',
            teamId, 'lines');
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
        team(teamId)
            .operations
            .staff
            .remove(StaffRole.values.byName(c['role'] as String));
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

  /// Stretches one saved player, and what is remembered of them, onto the wider
  /// scale of ratings.
  static void _widen(Player p, RatingsVault vault) {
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
    // Computer clubs from before they scouted hire their scouts now.
    for (final t in league.teams) {
      if (!league.managed.contains(t.id)) league._computerScouts(t);
    }
    league._attachScouting();
    league._refreshAskingPrices();
    return league;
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

  // -------------------------------------------------------------------- time

  void advanceTo(int ms) {
    if (ms < worldMs) return;
    while (true) {
      if (phase == SeasonPhase.draft) {
        if (!_runDraft(ms)) break;
        revision++;
        onCheckpoint?.call();
        continue;
      }
      if (phase.betweenSeasons) {
        if (ms < _nextSeasonStart) break;
        // Orders are stamped with worldMs, so it must keep up with events.
        worldMs = math.max(worldMs, _nextSeasonStart);
        if (phase == SeasonPhase.offseason) {
          _openFreeAgency();
        } else if (phase == SeasonPhase.freeAgency) {
          _closeFreeAgency();
          _afterBidding();
        } else {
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
    if (openClubs) _nameBots();
    if (round.index > 0) {
      for (final t in teams) {
        for (final p in t.roster) {
          p.condition = math.min(
              100, p.condition + recoveryPerGame + t.operations.recoveryBonus);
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
      final saved = t.playingPlan;
      final limit = saved.automation.rotateGoalieAfter;
      final starter = t.player(saved.goalies[0]);
      if (limit > 0 && starter.consecutiveStarts >= limit) return true;
      // A worn-out starter sits, as tired skaters do, if the backup is
      // fresher and fit.
      final rest = saved.automation.restBelowCondition;
      final backup = t.player(saved.goalies[1]);
      return rest > 0 &&
          starter.condition < goalieRestBelow &&
          backup.condition > starter.condition &&
          backup.returnRound <= round.index;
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
      wear: {
        ...wearFactors(secret, f.id, home.id, home.roster),
        ...wearFactors(secret, f.id, away.id, away.roster),
      },
    );
  }

  void _applyResult(Fixture f, Round round, int endMs) {
    final sim = f.sim!;
    for (final side in [sim.home, sim.away]) {
      final t = side.team;
      final opponent = sim.other(side);
      final won = side.goals > opponent.goals;
      // What a review will compare against.
      final reviewed = managed.contains(t.id);
      final conditions = {
        if (reviewed)
          for (final p in t.roster) p.id: p.condition
      };
      final totals = {
        if (reviewed)
          for (final p in t.roster)
            p.id: statsFromJson(statsToJson(p.season))
      };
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
      final gameWear = wearFactors(secret, f.id, t.id, t.roster);
      final starter = sim.startingGoalies[identical(side, sim.home) ? 0 : 1];
      for (final p in t.roster) {
        final line = sim.stats[p.id];
        if (f.series == null && p.returnRound <= round.index) {
          p.healthyGames++;
          if (line != null) p.dressedGames++;
        }
        if (line != null) {
          (f.series == null ? p.season : p.playoffs).add(line);
          if (p.position == Position.g) {
            p.condition = math.max(
                0, p.condition - line.toiSeconds / 3600 * goalieWear);
          } else {
            // Some skaters tire faster or slower on a given night.
            final wear = (p.role == Role.ironManD ? ironManTiring : 1.0) *
                (gameWear[p.id] ?? 1.0);
            p.condition = math.max(
                0, p.condition - line.toiSeconds / 60 * .78 * wear);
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
                t.id,
                'lines');
          }
        }
      }
      if (reviewed) {
        final review = reviewGame(
          sim: sim,
          side: side,
          team: t,
          title: round.label,
          before: conditions,
          earlier: totals,
          recovery: recoveryPerGame + t.operations.recoveryBonus,
        );
        final mine = reviews[t.id] ??= [];
        mine.insert(0, review);
        if (mine.length > 12) mine.removeLast();
        _post(endMs, '${review.headline} Read the review.', t.id,
            'game:${f.id}');
        if (side.lineup.replacements.isNotEmpty) {
          _post(
              endMs,
              'Players had to sit out: ${review.sitting.join(' ')}',
              t.id,
              'lines');
        }
      }
      // Lines set for this game only give way to the usual ones.
      t.tonight = null;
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
    // Anyone who has joined since can be assessed like the rest.
    _attachScouting();
    _followProspects(round.index,
        minorGames: phase == SeasonPhase.regular);
    if (phase == SeasonPhase.regular) {
      _advanceCareers(round);
      _botTrades(round, closedAt);
      final played = round.index + 1;
      if (played % roundsPerWeek == 0) {
        _publishNewsletter(played ~/ roundsPerWeek, closedAt);
      }
    }
    currentRoundIndex++;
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
      final callUp = generateCallUp(
        secret: secret,
        key: '$season:${gone.id}',
        position: gone.position,
        team: t,
        teams: teams,
        vault: _vault,
      );
      t.roster[t.roster.indexOf(gone)] = callUp;
      gone
        ..previousSalary = gone.contract.salary
        ..contract = Contract(minSalary, 1);
      _freshStart(gone);
      freeAgents.add(gone);
      if (managed.contains(t.id)) {
        _post(
            _nextSeasonStart,
            '${gone.name} left the club and is a free agent. ${callUp.name} '
            'was called up to hold the spot.',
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
        final ContractTerms? offer;
        if (managed.contains(t.id)) {
          offer = bids[t.id]?[player.id];
        } else {
          final out = replaceable(t, player.position, arrived).firstOrNull;
          // A club with money to spare takes any step up, and pays for it.
          final flush = payroll(t) < config.salaryCap * .92;
          offer = out == null ||
                  player.overall < out.overall + (flush ? 0 : 2)
              ? null
              : computerBid(
                  secret,
                  season,
                  t.id,
                  player,
                  config.salaryCap - payroll(t) + out.contract.salary,
                  config.salaryCap,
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
      player.contract = Contract(terms.salary, terms.years);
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

  void _startNextSeason() {
    _weekMarks.clear();
    _weekPoints.clear();
    reviews.clear();
    phase = SeasonPhase.finalCuts;
    for (final t in teams) {
      _forceCuts(t);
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
      if (managed.contains(t.id)) _projectSeason(t, _nextSeasonStart);
    }
    _post(_nextSeasonStart, 'Season $season is under way.');
  }

  /// Puts the changes of every update not yet announced into each manager's
  /// inbox. Each update is announced once.
  void announceUpdates() {
    for (final u in gameUpdates) {
      if (u.id <= announcedUpdate) continue;
      news.insert(0, NewsItem(worldMs, u.title, null, null, u.changes));
    }
    announcedUpdate = latestGameUpdate;
    _trimNews(null);
  }

  void _post(int timeMs, String text, [String? teamId, String? link]) {
    news.insert(0, NewsItem(timeMs, text, teamId, link));
    _trimNews(teamId);
  }

  void _trimNews(String? teamId) {
    // Each inbox is trimmed on its own, so a busy league cannot crowd one out.
    // League trade reports have a shelf of their own, so a busy trade market
    // cannot push the newsletter out of the league news.
    var kept = 0;
    var trades = 0;
    news.removeWhere((n) {
      if (n.teamId != teamId) return false;
      if (teamId == null && n.link == 'trades') {
        return ++trades > _tradeNewsKept;
      }
      return ++kept > _newsPerClub;
    });
  }
}
