/// League rules and types shared by the server and the app. Nothing here may
/// depend on hidden ratings.
library;

import 'dart:math' as math;

import 'models/contract.dart';
import 'models/operations.dart';
import 'models/player.dart';
import 'models/scouting.dart';
import 'models/trade.dart';
import 'models/team.dart';

const minute = 60 * 1000;
const hour = 60 * minute;

/// The two divisions. Which clubs share one is drawn again every season.
const divisionNames = ['East', 'West'];

/// How many clubs from each division go to the playoffs.
const divisionPlayoffSpots = 3;


class LeagueConfig {
  const LeagueConfig({
    this.teamCount = 16,
    this.roundRobinCycles = 1,
    this.divisionSchedule = true,
    this.playoffTeams = 8,
    this.seriesLength = 3,
    this.roundIntervalMinutes = 24 * 60,
    this.firstRoundDelayMinutes = 24 * 60,
    this.periodRealSeconds = 20,
    this.salaryCap = 104000,
    this.draftPickSeconds = 120,
  })  : assert(teamCount % 2 == 0),
        assert(playoffTeams <= teamCount),
        assert(playoffTeams & (playoffTeams - 1) == 0),
        assert(seriesLength % 2 == 1),
        assert(periodRealSeconds > 0),
        // Leave room between rounds for the match and some planning.
        assert(roundIntervalMinutes * 60 >= periodRealSeconds * 6);

  final int teamCount;
  final int roundRobinCycles;

  /// Whether clubs play their own division twice and the other division once.
  /// Saved worlds that predate this keep the round robin they were built with.
  final bool divisionSchedule;
  final int playoffTeams;
  final int seriesLength;

  /// Regular-season games each club plays.
  int get regularGames => divisionSchedule
      // Fourteen in the division and eight in the other, for sixteen clubs.
      ? (teamCount ~/ 2 - 1) * 2 + teamCount ~/ 2
      : (teamCount - 1) * roundRobinCycles;

  /// A day between games: a 22 game season takes a little over three weeks,
  /// before the playoffs. Between seasons each step waits as long.
  final int roundIntervalMinutes;
  final int firstRoundDelayMinutes;

  /// Real seconds each 20-minute period takes. 1200 is real time; 20 makes a
  /// match last about a minute.
  final int periodRealSeconds;

  /// The most a club may pay its players per season, in thousands.
  final int salaryCap;

  /// How long a manager has to make a draft pick before it is made for them.
  final int draftPickSeconds;

  int get matchMs => periodRealSeconds * 3 * 1000;

  int get roundInterval => roundIntervalMinutes * minute;

  Map<String, dynamic> toJson() => {
        'teams': teamCount,
        'cycles': roundRobinCycles,
        'division': divisionSchedule,
        'playoffTeams': playoffTeams,
        'series': seriesLength,
        'interval': roundIntervalMinutes,
        'delay': firstRoundDelayMinutes,
        'period': periodRealSeconds,
        'cap': salaryCap,
        'pick': draftPickSeconds,
      };

  static LeagueConfig fromJson(Map<String, dynamic> j) => LeagueConfig(
        teamCount: j['teams'] as int,
        roundRobinCycles: j['cycles'] as int,
        divisionSchedule: j['division'] as bool? ?? false,
        playoffTeams: j['playoffTeams'] as int,
        seriesLength: j['series'] as int,
        roundIntervalMinutes: j['interval'] as int,
        firstRoundDelayMinutes: j['delay'] as int,
        periodRealSeconds: j['period'] as int? ?? 20,
        salaryCap: j['cap'] as int? ?? 60000,
        draftPickSeconds: j['pick'] as int? ?? 120,
      );
}

/// After the playoffs come the [draft], then [offseason], the last chance to
/// re-sign, then [freeAgency], when clubs bid for everyone who was left
/// unsigned. If a manager's club is then over the salary cap, [finalCuts]
/// gives it time to get under before the season.
enum SeasonPhase {
  regular('Regular season'),
  playoffs('Playoffs'),
  draft('Draft'),
  offseason('Offseason'),
  freeAgency('Free agency'),
  finalCuts('Final cuts');

  const SeasonPhase(this.label);
  final String label;

  /// Whether the season's games are over.
  bool get betweenSeasons => index >= draft.index;

  /// Whether the contracts in force are for a season already played, so only
  /// next season's salary cap matters.
  bool get seasonSpent => this == draft || this == offseason;
}

class Series {
  Series(this.id, this.stage, this.highId, this.lowId, this.highSeed,
      this.lowSeed, this.length);
  final String id;
  final int stage;
  final String highId;
  final String lowId;
  final int highSeed;
  final int lowSeed;
  final int length;
  int highWins = 0;
  int lowWins = 0;

  bool get decided => math.max(highWins, lowWins) > length ~/ 2;
  String get winnerId => highWins > lowWins ? highId : lowId;
  int get winnerSeed => highWins > lowWins ? highSeed : lowSeed;

  Map<String, dynamic> toJson() => {
        'id': id,
        'stage': stage,
        'high': highId,
        'low': lowId,
        'highSeed': highSeed,
        'lowSeed': lowSeed,
        'length': length,
        'highWins': highWins,
        'lowWins': lowWins,
      };

  static Series fromJson(Map<String, dynamic> j) => Series(
        j['id'] as String,
        j['stage'] as int,
        j['high'] as String,
        j['low'] as String,
        j['highSeed'] as int,
        j['lowSeed'] as int,
        j['length'] as int,
      )
        ..highWins = j['highWins'] as int
        ..lowWins = j['lowWins'] as int;
}

class NewsItem {
  NewsItem(this.timeMs, this.text,
      [this.teamId, this.link, this.lines = const []]);
  final int timeMs;
  final String text;

  /// The club this is addressed to, or null for league-wide news.
  final String? teamId;

  /// Where in the app to go about this, such as "lines" or "game:s1-r0-g2".
  final String? link;

  /// Stories under a headline, as in the weekly newsletter.
  final List<String> lines;

  Map<String, dynamic> toJson() => {
        't': timeMs,
        'text': text,
        'team': teamId,
        if (link != null) 'link': link,
        if (lines.isNotEmpty) 'lines': lines,
      };

  static NewsItem fromJson(Map<String, dynamic> j) => NewsItem(
      j['t'] as int,
      j['text'] as String,
      j['team'] as String?,
      j['link'] as String?,
      [...((j['lines'] as List?) ?? const []).cast<String>()]);
}

/// How many regular season rounds each weekly newsletter covers.
const roundsPerWeek = 5;

class Champion {
  Champion(this.season, this.teamId, this.teamName);
  final int season;
  final String teamId;
  final String teamName;

  Map<String, dynamic> toJson() =>
      {'season': season, 'team': teamId, 'name': teamName};

  static Champion fromJson(Map<String, dynamic> j) => Champion(
      j['season'] as int, j['team'] as String, j['name'] as String);
}

String playoffStageName(int playoffTeams, int stage) {
  final remaining = playoffTeams >> stage;
  return switch (remaining) {
    2 => 'Final',
    4 => 'Semifinals',
    8 => 'Quarterfinals',
    _ => 'Round of $remaining',
  };
}

List<Team> sortStandings(Iterable<Team> teams) {
  final table = [...teams];
  table.sort((a, b) {
    final x = a.record, y = b.record;
    for (final d in [
      y.points - x.points,
      y.wins - x.wins,
      y.goalDiff - x.goalDiff,
      y.goalsFor - x.goalsFor,
    ]) {
      if (d != 0) return d;
    }
    return a.id.compareTo(b.id);
  });
  return table;
}

/// Where a club stands in the race for the playoffs.
enum PlayoffRace { clinched, alive, eliminated }

/// The clubs that make the playoffs, in standings order: the top
/// [divisionPlayoffSpots] of each division, then the best records of the rest
/// until [playoffTeams] clubs are in.
List<Team> playoffQualifiers(
    List<Team> table, Map<String, int> divisionOf, int playoffTeams) {
  final chosen = <String>{};
  for (var division = 0; division < divisionNames.length; division++) {
    chosen.addAll(table
        .where((t) => divisionOf[t.id] == division)
        .take(divisionPlayoffSpots)
        .map((t) => t.id));
  }
  for (final t in table) {
    if (chosen.length >= playoffTeams) break;
    chosen.add(t.id);
  }
  return [for (final t in table) if (chosen.contains(t.id)) t];
}

/// Each club's place in the playoff race. [table] is in standings order, and
/// each club plays [games] regular-season games in all. A club has clinched
/// when it is sure to be in the top [divisionPlayoffSpots] of its division, or
/// in the top [playoffTeams] overall. It is out when it is sure not to be in
/// its division's top few, and more clubs than the wildcard places allow are
/// sure to finish ahead of it. Once every club has played, the table decides.
Map<String, PlayoffRace> playoffRace(List<Team> table,
    {required int games,
    required int playoffTeams,
    required Map<String, int> divisionOf}) {
  if (table.every((t) => t.record.gp >= games)) {
    final chosen = {
      for (final t in playoffQualifiers(table, divisionOf, playoffTeams)) t.id
    };
    return {
      for (final t in table)
        t.id: chosen.contains(t.id)
            ? PlayoffRace.clinched
            : PlayoffRace.eliminated,
    };
  }
  int most(Team t) {
    final left = games - t.record.gp;
    return t.record.points + 2 * (left > 0 ? left : 0);
  }

  int least(Team t) => t.record.points;

  // Playoff places that go to clubs outside the divisions' top few.
  final wildcards = playoffTeams - divisionNames.length * divisionPlayoffSpots;

  PlayoffRace raceOf(Team t) {
    final others = [for (final o in table) if (o.id != t.id) o];
    final mates = [
      for (final o in others)
        if (divisionOf[o.id] == divisionOf[t.id]) o
    ];
    final levelInDivision = mates.where((o) => most(o) >= least(t)).length;
    if (levelInDivision < divisionPlayoffSpots) return PlayoffRace.clinched;
    final level = others.where((o) => most(o) >= least(t)).length;
    if (level < playoffTeams) return PlayoffRace.clinched;
    // A club that qualifies has at most playoffTeams - 1 clubs above it, plus
    // at most wildcards - 1 non-qualifiers above it, so more than that is out.
    final aheadInDivision = mates.where((o) => least(o) > most(t)).length;
    final ahead = others.where((o) => least(o) > most(t)).length;
    final out = aheadInDivision >= divisionPlayoffSpots &&
        ahead >= playoffTeams + wildcards - 1;
    return out ? PlayoffRace.eliminated : PlayoffRace.alive;
  }

  return {for (final t in table) t.id: raceOf(t)};
}

/// The budget [team] would get if the year ended with the standings and playoff
/// [series] as they are.
int allowanceAfterSeason(
    Team team, List<Team> standings, List<Series> series, int playoffTeams) {
  final won = [
    for (final s in series)
      if (s.decided && s.winnerId == team.id) s
  ];
  // The final is the one series of the last stage.
  final stages = playoffTeams.bitLength - 1;
  return nextAllowance(
    rank: standings.indexWhere((t) => t.id == team.id) + 1,
    teamCount: standings.length,
    seriesWon: won.length,
    champion: won.any((s) => s.stage == stages - 1),
    arenaLevel: team.operations.level(Facility.arena),
  );
}

List<(Player, Team)> rankLeaders(
    Iterable<Team> teams, num Function(StatLine) value,
    {int count = 10, bool goalies = false, bool playoffs = false}) {
  StatLine of(Player p) => playoffs ? p.playoffs : p.season;
  final most = teams.fold(0,
      (m, t) => math.max(m, t.roster.fold(0, (n, p) => math.max(n, of(p).gp))));
  final list = [
    for (final t in teams)
      for (final p in t.roster)
        if ((p.position == Position.g) == goalies &&
            of(p).gp > 0 &&
            // Rate stats need a meaningful sample.
            (!goalies || of(p).gp >= (most * .3).ceil()))
          (p, t)
  ];
  list.sort((a, b) {
    final d = value(of(b.$1)).compareTo(value(of(a.$1)));
    if (d != 0) return d;
    final games = of(a.$1).gp.compareTo(of(b.$1).gp);
    return games != 0 ? games : a.$1.id.compareTo(b.$1.id);
  });
  return list.take(count).toList();
}

/// Returns a reason [plan] cannot be used by [team], or null when it is valid.
/// Orders come from untrusted clients, so shape and ranges are checked too: the
/// engine indexes into these values.
String? validatePlan(Team team, GamePlan plan) {
  bool shaped(List<List<String>> g, int rows, int cols) =>
      g.length == rows && g.every((r) => r.length == cols);
  if (!shaped(plan.forwardLines, 3, 3) ||
      !shaped(plan.defensePairs, 3, 2) ||
      plan.goalies.length != 2) {
    return 'The lineup has the wrong number of lines or slots.';
  }
  final t = plan.tactics;
  final shadow = t.shadowLine;
  if (t.pressure < 1 ||
      t.pressure > 5 ||
      t.physicality < 1 ||
      t.physicality > 3 ||
      (shadow != null && (shadow < 0 || shadow > 2)) ||
      t.pullGoalieAt < 0 ||
      t.pullGoalieAt > 1200) {
    return 'A tactical setting is out of range.';
  }
  final auto = plan.automation;
  if (auto.restBelowCondition < 0 ||
      auto.restBelowCondition > 100 ||
      auto.rotateGoalieAfter < 0 ||
      auto.rotateGoalieAfter > 100) {
    return 'An automation setting is out of range.';
  }

  String? check(Iterable<String> ids, bool Function(Player) fits, String what) {
    final seen = <String>{};
    for (final id in ids) {
      final p = team.maybePlayer(id);
      if (p == null) return '$what has an empty or unknown slot.';
      if (!fits(p)) return '${p.name} cannot play in $what.';
      if (!seen.add(id)) return '${p.name} is listed twice in $what.';
    }
    return null;
  }

  if (plan.shootout.length > shootoutPicks ||
      plan.shootout.toSet().length != plan.shootout.length) {
    return 'The shootout order takes up to $shootoutPicks different skaters.';
  }
  for (final id in plan.shootout) {
    final p = team.maybePlayer(id);
    if (p == null || p.position == Position.g) {
      return 'Only your skaters can be in the shootout order.';
    }
  }
  final letters = <String>{};
  for (final e in plan.roles.entries) {
    final p = team.maybePlayer(e.value);
    if (p == null || p.position == Position.g) {
      return 'The ${e.key.label.toLowerCase()} has to be one of your skaters.';
    }
    if (e.key.isLetter && !letters.add(e.value)) {
      return '${p.name} cannot wear two letters.';
    }
  }
  return check(plan.forwardLines.expand((l) => l), (p) => p.position.isForward,
          'the forward lines') ??
      check(plan.defensePairs.expand((l) => l), (p) => p.position == Position.d,
          'the defense pairs') ??
      check(plan.goalies, (p) => p.position == Position.g, 'the goalies');
}

/// Identifies the round (or step between seasons) waiting to be started.
String leagueRoundKey(int season, SeasonPhase phase, int roundIndex,
        {bool launched = true}) =>
    !launched
        ? '$season:lobby'
        : phase.betweenSeasons
            ? '$season:${phase.name}'
            : '$season:$roundIndex';

// ------------------------------------------------------------ the salary cap

/// How far past the cap a club may commit between seasons. It must be back
/// under the cap itself before the season starts.
int capCeiling(int cap) => cap + cap ~/ 4;

/// What cut players cost [season] seasons from now.
int deadMoney(Team team, [int season = 0]) => team.deadCap.fold(
    0, (sum, d) => sum + (d.amounts.length > season ? d.amounts[season] : 0));

/// This season's salaries, including what cut players still cost.
int payroll(Team team) =>
    team.roster.fold(0, (sum, p) => sum + p.contract.salary) +
    deadMoney(team);

/// Money already promised for next season.
int committedNextSeason(Team team) => team.roster.fold(0, (sum, p) {
      final c = p.contract;
      return sum + (c.extension?.salary ?? (c.expiring ? 0 : c.salary));
    }) + deadMoney(team, 1);

/// Players with nothing signed for next season.
int unsignedPlayers(Team team) =>
    team.roster.where((p) => p.contract.unsigned).length;

/// The least next season can cost: every unsigned spot has to be filled by
/// someone, at the minimum salary or more.
int nextSeasonMinimum(Team team) =>
    committedNextSeason(team) + unsignedPlayers(team) * minSalary;

/// No single player may take more than this.
int maxSalary(int cap) => cap ~/ 5;

/// The most that can be offered to [player] without next season passing the
/// ceiling, counting every other open spot at the minimum.
int maxOffer(Team team, Player player, int cap) {
  final rest = nextSeasonMinimum(team) - minSalary;
  return math.min(capCeiling(cap) - rest, maxSalary(cap));
}

/// Returns why [terms] cannot be offered to [player], or null when they can.
String? validateOffer(
    Team team, Player player, ContractTerms terms, int cap) {
  final contract = player.contract;
  if (!contract.expiring) {
    return 'Only players in the last season of a contract can be re-signed.';
  }
  if (contract.extension != null) {
    return '${player.name} has already signed a new deal.';
  }
  if (player.refusesToResign) {
    return '${player.name} is too unhappy to talk about a new deal.';
  }
  if (contract.talksOver) {
    return '${player.name} will not talk again this season.';
  }
  if (terms.years < 1 || terms.years > maxContractYears) {
    return 'Contracts run for 1 to $maxContractYears seasons.';
  }
  if (terms.salary < minSalary || terms.salary > maxSalary(cap)) {
    return 'Salaries run from ${formatMoney(minSalary)} to '
        '${formatMoney(maxSalary(cap))}.';
  }
  if (terms.salary > maxOffer(team, player, cap)) {
    return 'That would put next season more than '
        '${formatMoney(capCeiling(cap) - cap)} over the salary cap.';
  }
  final next = [
    for (final p in team.roster)
      if (p.id == player.id)
        terms.salary
      else
        p.contract.extension?.salary ??
            (p.contract.expiring ? minSalary : p.contract.salary)
  ];
  final total = next.fold(0, (a, b) => a + b) + deadMoney(team, 1);
  if (total - cuttable(next) > cap) return _noWayBack;
  return null;
}

// -------------------------------------------------------------------- cuts

/// What cutting [player] leaves on the cap, season by season: half of what
/// their contract still owes, including a new deal already signed.
List<int> deadFromCutting(Player player) {
  final c = player.contract;
  return [
    for (var i = 0; i < c.years; i++) deadShare(c.salary),
    if (c.extension != null)
      for (var i = 0; i < c.extension!.years; i++)
        deadShare(c.extension!.salary),
  ];
}

/// This season's payroll after cutting [player], with a call-up in the spot.
int payrollAfterCut(Team team, Player player) =>
    payroll(team) -
    player.contract.salary +
    deadShare(player.contract.salary) +
    minSalary;

/// How much of [salary] a club must still count if it does its best to be rid
/// of it: the whole thing, or what a cut leaves plus a call-up.
int leastCost(int salary) => math.min(salary, deadShare(salary) + minSalary);

/// How much cutting could take off a payroll made of [salaries].
int cuttable(Iterable<int> salaries) =>
    salaries.fold(0, (sum, s) => sum + s - leastCost(s));

const _noWayBack =
    'You could not get back under the cap afterwards, even by cutting.';

/// Returns why [player] cannot be cut, or null when they can.
String? validateCut(Team team, Player player, int cap, SeasonPhase phase) {
  final now = payroll(team);
  final limit = phase.betweenSeasons && phase != SeasonPhase.finalCuts
      ? capCeiling(cap)
      : cap;
  // The season just played no longer counts against anything.
  if (!phase.seasonSpent &&
      payrollAfterCut(team, player) > math.max(limit, now)) {
    return 'Cutting them would cost more than it saves, and there is no cap '
        'room for that.';
  }
  return null;
}

// ------------------------------------------------------------------ trades

/// The most players and picks either club may send in one trade.
const maxTradePlayers = 5;

/// How many unanswered offers a manager may have out at once.
const maxOpenOffers = 5;

/// The fewest and most players a roster may hold in each group, so that a full
/// lineup with a spare can always be dressed.
const rosterLimits = {
  Position.c: (11, 15),
  Position.d: (8, 11),
  Position.g: (2, 3),
};

/// What a trade does to one club's roster. Rosters stay the same size, so a
/// club taking more players than it sends releases depth players to make room,
/// and one taking fewer brings up call-ups.
class TradeRoster {
  const TradeRoster(this.released, this.callUps, this.payroll, this.nextSeason);

  /// Who is let go to make room.
  final List<Player> released;

  /// The positions call-ups will fill.
  final List<Position> callUps;

  final int payroll;
  final int nextSeason;
}

/// Works out [club]'s side of sending [out] for [back]. Returns it, or the
/// reason it cannot be done.
(TradeRoster?, String?) tradeRoster(
    Team club, List<Player> out, List<Player> back) {
  final staying = [
    for (final p in club.roster)
      if (!out.contains(p)) p
  ];
  int count(Position group, Iterable<Position> positions) =>
      positions.where((p) => sameGroup(p, group)).length;
  List<Position> positions(Iterable<Player> players) =>
      [for (final p in players) p.position];

  final released = <Player>[];
  var extra = back.length - out.length;
  if (extra > 0) {
    final spare = [
      for (final p in staying)
        if (p.contract.salary <= depthSalary) p
    ]..sort((a, b) => a.rank != b.rank
        ? a.rank.compareTo(b.rank)
        : a.id.compareTo(b.id));
    for (final p in spare) {
      if (extra == 0) break;
      final group = p.position.isForward ? Position.c : p.position;
      final left = count(group, positions([...staying, ...back]));
      if (left <= rosterLimits[group]!.$1) continue;
      staying.remove(p);
      released.add(p);
      extra--;
    }
    if (extra > 0) {
      return (
        null,
        'The ${club.name} have no room. To take an extra player they must be '
            'able to release someone earning ${formatMoney(depthSalary)} or '
            'less.'
      );
    }
  }

  final callUps = <Position>[];
  var short = out.length - back.length;
  if (short > 0) {
    // First replace those who leave without a like player coming in.
    final unmatched = positions(back);
    final gone = <Position>[];
    for (final p in out) {
      final match = unmatched.indexWhere((x) => sameGroup(x, p.position));
      if (match < 0) {
        gone.add(p.position);
      } else {
        unmatched.removeAt(match);
      }
    }
    for (final p in [...gone, ...positions(out)].take(short)) {
      callUps.add(p);
    }
  }

  final shape = [...positions(staying), ...positions(back), ...callUps];
  for (final entry in rosterLimits.entries) {
    final n = count(entry.key, shape);
    final (fewest, most) = entry.value;
    if (n < fewest || n > most) {
      final name = _plural(groupName(entry.key));
      return (
        null,
        'The ${club.name} would have $n $name. A club needs $fewest to $most.'
      );
    }
  }

  final after = [...staying, ...back];
  final fill = callUps.length * minSalary;
  return (
    TradeRoster(
      released,
      callUps,
      after.fold(0, (s, p) => s + p.contract.salary) +
          fill +
          deadMoney(club),
      after.fold(0, (s, p) {
            final c = p.contract;
            return s +
                (c.extension?.salary ?? (c.expiring ? minSalary : c.salary));
          }) +
          fill +
          deadMoney(club, 1),
    ),
    null
  );
}

/// Returns why [from] cannot send [give] to [to] in return for [get], or null
/// when the trade is allowed. Each is a list of player and pick ids. A trade
/// may never push a club further over the limit that applies at this time of
/// year.
String? validateTrade(Team from, Team to, List<String> give, List<String> get,
    int cap, SeasonPhase phase, PickBook picks,
    {int cashGive = 0, int cashGet = 0, bool partnerBudget = true}) {
  if (from.id == to.id) return 'Choose another club to trade with.';
  if (cashGive < 0 ||
      cashGet < 0 ||
      cashGive > maxTradeCash ||
      cashGet > maxTradeCash) {
    return 'Money in a trade is up to ${formatMoney(maxTradeCash)} each way.';
  }
  // Money alone can stand for one side of the trade.
  if ((give.isEmpty && cashGive == 0) || (get.isEmpty && cashGet == 0)) {
    return 'Choose something from each club.';
  }
  if (cashGive > from.operations.left) {
    return 'The ${from.name} cannot afford ${formatMoney(cashGive)}.';
  }
  // Another club's budget is private: the app cannot see it, so it passes
  // [partnerBudget] false and the server checks it.
  if (partnerBudget && cashGet > to.operations.left) {
    return 'The ${to.name} cannot afford ${formatMoney(cashGet)}.';
  }
  if (give.length > maxTradePlayers || get.length > maxTradePlayers) {
    return 'A trade can move $maxTradePlayers players and picks each way at '
        'most.';
  }
  bool holds(Team club, String id) {
    final pick = PickRef.parse(id);
    return pick == null
        ? club.maybePlayer(id) != null
        : picks.tradable(pick, draftRounds) && picks.ownerOf(pick) == club.id;
  }

  if (give.toSet().length != give.length ||
      get.toSet().length != get.length ||
      !give.every((id) => holds(from, id)) ||
      !get.every((id) => holds(to, id))) {
    return 'One of those is no longer that club\'s to trade.';
  }
  List<Player> players(Team club, List<String> ids) => [
        for (final id in ids)
          if (PickRef.parse(id) == null) club.player(id)
      ];
  final out = players(from, give);
  final back = players(to, get);

  final spending = phase.betweenSeasons && phase != SeasonPhase.finalCuts
      ? capCeiling(cap)
      : cap;
  for (final (club, leaving, arriving) in [(from, out, back), (to, back, out)]) {
    final (result, problem) = tradeRoster(club, leaving, arriving);
    if (result == null) return problem;
    final over = !phase.seasonSpent &&
        result.payroll > math.max(spending, payroll(club));
    final overNext = result.nextSeason >
        math.max(capCeiling(cap), nextSeasonMinimum(club));
    if (over || overNext) {
      return 'The ${club.name} would be too far over the salary cap.';
    }
  }
  return null;
}

// --------------------------------------------------------------- call-ups

/// Who would make way for [prospect]: the lowest-rated player in the same
/// group earning [depthSalary] or less. Null when there is nobody.
Player? makesWay(Team team, Player prospect) =>
    replaceable(team, prospect.position).firstOrNull;

/// Returns why [team] cannot call up [prospect], or null when it can.
String? validateCallUp(
    Team team, Player prospect, int cap, SeasonPhase phase) {
  final out = makesWay(team, prospect);
  if (out == null) {
    return 'Nobody can make way: a called-up prospect replaces a '
        '${groupName(prospect.position)} earning '
        '${formatMoney(depthSalary)} or less.';
  }
  final before = nextSeasonMinimum(team);
  final after = before -
      (out.contract.extension?.salary ??
          (out.contract.expiring ? minSalary : out.contract.salary)) +
      minSalary;
  if (after > math.max(capCeiling(cap), before) ||
      (!phase.seasonSpent &&
          payroll(team) - out.contract.salary + minSalary >
              math.max(phase.betweenSeasons && phase != SeasonPhase.finalCuts ? capCeiling(cap) : cap, payroll(team)))) {
    return 'There is no room under the salary cap.';
  }
  return null;
}

// ------------------------------------------------------------- free agency

/// Rosters are full, so a signed free agent takes the place of someone earning
/// no more than this, such as a call-up holding an open spot.
const depthSalary = 1000;

/// How many players every club carries.
const rosterSize = 24;

/// How a full roster divides: forwards, defensemen and goalies.
const rosterForwards = 13;
const rosterDefense = 9;
const rosterGoalies = 2;

/// Forwards can stand in for each other; defensemen and goalies cannot.
bool sameGroup(Position a, Position b) =>
    a == b || (a.isForward && b.isForward);

String groupName(Position p) => p.isForward
    ? 'forward'
    : p == Position.d
        ? 'defenseman'
        : 'goalie';

/// Who a free agent at [position] could replace, in the order they would go:
/// the lowest overall first.
List<Player> replaceable(Team team, Position position,
        [Set<String> keep = const {}]) =>
    [
      for (final p in team.roster)
        if (sameGroup(p.position, position) &&
            p.contract.salary <= depthSalary &&
            !keep.contains(p.id))
          p
    ]..sort((a, b) => a.rank != b.rank
        ? a.rank.compareTo(b.rank)
        : a.id.compareTo(b.id));

/// The highest next season's payroll can reach, whichever of [bids] win.
int payrollWithBids(Team team, List<(Player, ContractTerms)> bids) {
  var total = payroll(team);
  for (final group in [Position.c, Position.d, Position.g]) {
    final salaries = [
      for (final (p, terms) in bids)
        if (sameGroup(p.position, group)) terms.salary
    ]..sort((a, b) => b.compareTo(a));
    final out = replaceable(team, group);
    // Any number of them may win; the dearest ones are the worst case.
    var extra = 0, worst = 0;
    for (var i = 0; i < salaries.length && i < out.length; i++) {
      extra += salaries[i] - out[i].contract.salary;
      worst = math.max(worst, extra);
    }
    total += worst;
  }
  return total;
}

/// Pairs each of [bids] (free agent id to offer) with its player.
List<(Player, ContractTerms)> bidList(
        Iterable<Player> freeAgents, Map<String, ContractTerms> bids) =>
    [
      for (final p in freeAgents)
        if (bids[p.id] != null) (p, bids[p.id]!)
    ];

/// Returns why [team] cannot bid [terms] for [player], or null when it can.
/// [bids] are its bids so far; a new bid for [player] replaces the old one.
/// Every bid must fit at once, so that all of them could win.
String? validateBid(
    Team team,
    Iterable<Player> freeAgents,
    Map<String, ContractTerms> bids,
    Player player,
    ContractTerms terms,
    int cap) {
  if (terms.years < 1 || terms.years > maxContractYears) {
    return 'Contracts run for 1 to $maxContractYears seasons.';
  }
  if (terms.salary < minSalary || terms.salary > maxSalary(cap)) {
    return 'Salaries run from ${formatMoney(minSalary)} to '
        '${formatMoney(maxSalary(cap))}.';
  }
  final all = bidList(freeAgents, {...bids, player.id: terms});
  final wanted =
      all.where((b) => sameGroup(b.$1.position, player.position)).length;
  final spots = replaceable(team, player.position).length;
  if (wanted > spots) {
    final name = groupName(player.position);
    return spots == 0
        ? 'You have no spot for a $name. A free agent can only replace '
            'someone earning ${formatMoney(depthSalary)} or less.'
        : 'You can bid for $spots ${spots == 1 ? name : _plural(name)} at '
            'most. Withdraw another bid first.';
  }
  if (payrollWithBids(team, all) > capCeiling(cap)) {
    return 'If all your bids won, you would be too far over the salary cap.';
  }
  if (payrollWithBids(team, all) -
          cuttable([
            for (final p in team.roster) p.contract.salary,
            for (final (_, offer) in all) offer.salary,
          ]) >
      cap) {
    return _noWayBack;
  }

  return null;
}

String _plural(String group) =>
    group == 'defenseman' ? 'defensemen' : '${group}s';

/// The most that can be bid for [player] alongside the other [bids], or null
/// when no bid is possible at all.
int? maxBid(Team team, Iterable<Player> freeAgents,
    Map<String, ContractTerms> bids, Player player, int cap) {
  for (var s = maxSalary(cap); s >= minSalary; s -= salaryStep) {
    if (validateBid(
            team, freeAgents, bids, player, ContractTerms(s, 1), cap) ==
        null) {
      return s;
    }
  }
  return null;
}
