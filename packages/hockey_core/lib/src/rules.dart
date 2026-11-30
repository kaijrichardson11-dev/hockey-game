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

part 'rules_salary_cap.dart';
part 'rules_trades.dart';
part 'rules_free_agency.dart';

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
