/// League rules and types shared by the server and the app. Nothing here may
/// depend on hidden ratings.
library;

import 'dart:math' as math;

import 'models/contract.dart';
import 'models/player.dart';
import 'models/team.dart';

const minute = 60 * 1000;
const hour = 60 * minute;


class LeagueConfig {
  const LeagueConfig({
    this.teamCount = 16,
    this.roundRobinCycles = 2,
    this.playoffTeams = 8,
    this.seriesLength = 3,
    this.roundIntervalMinutes = 18 * 60,
    this.firstRoundDelayMinutes = 18 * 60,
    this.periodRealSeconds = 20,
    this.salaryCap = 60000,
  })  : assert(teamCount % 2 == 0),
        assert(playoffTeams <= teamCount),
        assert(playoffTeams & (playoffTeams - 1) == 0),
        assert(seriesLength % 2 == 1),
        assert(periodRealSeconds > 0),
        // Leave room between rounds for the match and some planning.
        assert(roundIntervalMinutes * 60 >= periodRealSeconds * 6);

  final int teamCount;
  final int roundRobinCycles;
  final int playoffTeams;
  final int seriesLength;

  /// 18 hours gives a season of about one month with the other defaults.
  final int roundIntervalMinutes;
  final int firstRoundDelayMinutes;

  /// Real seconds each 20-minute period takes. 1200 is real time; 20 makes a
  /// match last about a minute.
  final int periodRealSeconds;

  /// The most a club may pay its players per season, in thousands.
  final int salaryCap;

  int get matchMs => periodRealSeconds * 3 * 1000;

  int get roundInterval => roundIntervalMinutes * minute;

  Map<String, dynamic> toJson() => {
        'teams': teamCount,
        'cycles': roundRobinCycles,
        'playoffTeams': playoffTeams,
        'series': seriesLength,
        'interval': roundIntervalMinutes,
        'delay': firstRoundDelayMinutes,
        'period': periodRealSeconds,
        'cap': salaryCap,
      };

  static LeagueConfig fromJson(Map<String, dynamic> j) => LeagueConfig(
        teamCount: j['teams'] as int,
        roundRobinCycles: j['cycles'] as int,
        playoffTeams: j['playoffTeams'] as int,
        seriesLength: j['series'] as int,
        roundIntervalMinutes: j['interval'] as int,
        firstRoundDelayMinutes: j['delay'] as int,
        periodRealSeconds: j['period'] as int? ?? 20,
        salaryCap: j['cap'] as int? ?? 60000,
      );
}

/// After the playoffs come two steps: [offseason], the last chance to re-sign,
/// then [freeAgency], when clubs bid for everyone who was left unsigned.
enum SeasonPhase {
  regular('Regular season'),
  playoffs('Playoffs'),
  offseason('Offseason'),
  freeAgency('Free agency');

  const SeasonPhase(this.label);
  final String label;

  /// Whether the season's games are over.
  bool get betweenSeasons => this == offseason || this == freeAgency;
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
  NewsItem(this.timeMs, this.text, [this.teamId]);
  final int timeMs;
  final String text;

  /// The club this is addressed to, or null for league-wide news.
  final String? teamId;

  Map<String, dynamic> toJson() => {'t': timeMs, 'text': text, 'team': teamId};

  static NewsItem fromJson(Map<String, dynamic> j) => NewsItem(
      j['t'] as int, j['text'] as String, j['team'] as String?);
}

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
  if (!shaped(plan.forwardLines, 4, 3) ||
      !shaped(plan.defensePairs, 3, 2) ||
      plan.goalies.length != 2 ||
      !shaped(plan.powerPlay, 2, 5) ||
      !shaped(plan.penaltyKill, 2, 4)) {
    return 'The lineup has the wrong number of lines or slots.';
  }
  final t = plan.tactics;
  final shadow = t.shadowLine;
  if (t.pressure < 1 ||
      t.pressure > 5 ||
      t.physicality < 1 ||
      t.physicality > 3 ||
      (shadow != null && (shadow < 0 || shadow > 3)) ||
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

  bool skater(Player p) => p.position != Position.g;
  return check(plan.forwardLines.expand((l) => l), (p) => p.position.isForward,
          'the forward lines') ??
      check(plan.defensePairs.expand((l) => l), (p) => p.position == Position.d,
          'the defense pairs') ??
      check(plan.goalies, (p) => p.position == Position.g, 'the goalies') ??
      [
        for (final u in plan.powerPlay) check(u, skater, 'the power play'),
        for (final u in plan.penaltyKill) check(u, skater, 'the penalty kill'),
      ].whereType<String>().firstOrNull;
}

/// Identifies the round (or step between seasons) waiting to be started.
String leagueRoundKey(int season, SeasonPhase phase, int roundIndex) =>
    phase.betweenSeasons ? '$season:${phase.name}' : '$season:$roundIndex';

// ------------------------------------------------------------ the salary cap

/// This season's salaries.
int payroll(Team team) =>
    team.roster.fold(0, (sum, p) => sum + p.contract.salary);

/// Salaries already promised for next season.
int committedNextSeason(Team team) => team.roster.fold(0, (sum, p) {
      final c = p.contract;
      return sum + (c.extension?.salary ?? (c.expiring ? 0 : c.salary));
    });

/// Players with nothing signed for next season.
int unsignedPlayers(Team team) =>
    team.roster.where((p) => p.contract.unsigned).length;

/// The least next season can cost: every unsigned spot has to be filled by
/// someone, at the minimum salary or more.
int nextSeasonMinimum(Team team) =>
    committedNextSeason(team) + unsignedPlayers(team) * minSalary;

/// No single player may take more than this.
int maxSalary(int cap) => cap ~/ 5;

/// The most that can be offered to [player] while leaving room to fill every
/// other spot.
int maxOffer(Team team, Player player, int cap) {
  final rest = nextSeasonMinimum(team) - minSalary;
  return math.min(cap - rest, maxSalary(cap));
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
  if (contract.rejections >= maxRejections) {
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
    return "That would not leave room under next season's salary cap.";
  }
  return null;
}

// ------------------------------------------------------------- free agency

/// Rosters are full, so a signed free agent takes the place of someone earning
/// no more than this, such as a call-up holding an open spot.
const depthSalary = 1000;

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
    ]..sort((a, b) => a.overall != b.overall
        ? a.overall.compareTo(b.overall)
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
  if (payrollWithBids(team, all) > cap) {
    return 'If all your bids won, you would be over the salary cap.';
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
