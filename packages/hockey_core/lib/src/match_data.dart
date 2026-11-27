/// A picture of one game at one moment: what spectators can see. The server
/// sends these to the app and stores finished ones in the database.
library;

import 'codec.dart';
import 'models/player.dart';
import 'sim/events.dart';

String gameClockLabel({
  required bool finished,
  required bool overtime,
  required bool shootout,
  required int period,
  required int secondsLeft,
}) =>
    finished
        ? (shootout
            ? 'Final (SO)'
            : overtime
                ? 'Final (OT)'
                : 'Final')
        : '${periodName(period)} ${clockText(secondsLeft)}';

String clockText(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// Converts engine time to the clock people see. The engine plays 20-minute
/// periods; a period may take far less real time than that, and the displayed
/// clock counts real seconds.
int displaySeconds(int engineSeconds, int periodRealSeconds) =>
    (engineSeconds * periodRealSeconds / 1200).ceil();

class PenaltyData {
  const PenaltyData(this.playerId, this.secondsLeft);
  final String playerId;
  final int secondsLeft;
}

class SideData {
  const SideData({
    required this.teamId,
    required this.goals,
    required this.shotsOnGoal,
    required this.ppGoals,
    required this.ppChances,
    required this.penalties,
    required this.goaliePulled,
  });

  final String teamId;
  final int goals;
  final int shotsOnGoal;
  final int ppGoals;
  final int ppChances;
  final List<PenaltyData> penalties;
  final bool goaliePulled;


  Map<String, dynamic> toJson() => {
        'team': teamId,
        'goals': goals,
        'sog': shotsOnGoal,
        'ppg': ppGoals,
        'ppc': ppChances,
        'penalties': [
          for (final p in penalties) [p.playerId, p.secondsLeft]
        ],
        'pulled': goaliePulled,
      };

  static SideData fromJson(Map<String, dynamic> j) => SideData(
        teamId: j['team'] as String,
        goals: j['goals'] as int,
        shotsOnGoal: j['sog'] as int,
        ppGoals: j['ppg'] as int,
        ppChances: j['ppc'] as int,
        penalties: [
          for (final p in j['penalties'] as List)
            PenaltyData((p as List)[0] as String, p[1] as int)
        ],
        goaliePulled: j['pulled'] as bool,
      );
}

class MatchData {
  const MatchData({
    required this.id,
    required this.elapsed,
    required this.period,
    required this.periodSecondsLeft,
    required this.finished,
    required this.wentToOvertime,
    required this.wentToShootout,
    required this.home,
    required this.away,
    required this.events,
    required this.stats,
    required this.injuries,
    required this.startingGoalies,
    required this.periodRealSeconds,
  });

  final String id;
  final int elapsed;
  final int period;
  final int periodSecondsLeft;
  final bool finished;
  final bool wentToOvertime;
  final bool wentToShootout;
  final SideData home;
  final SideData away;
  final List<GameEvent> events;
  final Map<String, StatLine> stats;

  /// Player id to the number of games they will miss.
  final Map<String, int> injuries;

  /// Home then away.
  final List<String> startingGoalies;

  final int periodRealSeconds;

  /// [engineSeconds] as the displayed clock shows them.
  String clockFor(int engineSeconds) =>
      clockText(displaySeconds(engineSeconds, periodRealSeconds));

  String get clockLabel => gameClockLabel(
        finished: finished,
        overtime: wentToOvertime,
        shootout: wentToShootout,
        period: period,
        secondsLeft: displaySeconds(periodSecondsLeft, periodRealSeconds),
      );

  bool involves(String teamId) =>
      home.teamId == teamId || away.teamId == teamId;
  SideData side(String teamId) => home.teamId == teamId ? home : away;
  SideData other(SideData s) => identical(s, home) ? away : home;

  Map<String, dynamic> toJson() => {
        'id': id,
        'elapsed': elapsed,
        'period': period,
        'left': periodSecondsLeft,
        'finished': finished,
        'ot': wentToOvertime,
        'so': wentToShootout,
        'home': home.toJson(),
        'away': away.toJson(),
        'events': [for (final e in events) e.toJson()],
        'stats': {
          for (final e in stats.entries) e.key: statsToJson(e.value)
        },
        'injuries': injuries,
        'starters': startingGoalies,
        'periodSeconds': periodRealSeconds,
      };

  static MatchData fromJson(Map<String, dynamic> j) => MatchData(
        id: j['id'] as String,
        elapsed: j['elapsed'] as int,
        period: j['period'] as int,
        periodSecondsLeft: j['left'] as int,
        finished: j['finished'] as bool,
        wentToOvertime: j['ot'] as bool,
        wentToShootout: j['so'] as bool,
        home: SideData.fromJson((j['home'] as Map).cast()),
        away: SideData.fromJson((j['away'] as Map).cast()),
        events: [
          for (final e in j['events'] as List)
            GameEvent.fromJson(e)
        ],
        stats: {
          for (final e in (j['stats'] as Map).entries)
            e.key as String: statsFromJson(e.value)
        },
        injuries: (j['injuries'] as Map).cast<String, int>(),
        startingGoalies: (j['starters'] as List).cast<String>(),
        periodRealSeconds: j['periodSeconds'] as int,
      );
}
