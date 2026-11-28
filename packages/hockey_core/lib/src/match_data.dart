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
        : shootout
            ? 'Shootout'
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

/// How a shootout attempt ended.
enum ShotResult { goal, save, miss, post }

/// Real seconds before the first shootout attempt, between attempts and after
/// the last, so that a shootout can be followed as it happens.
const shootoutIntroSeconds = 3.0;
const shootoutShotSeconds = 3.6;

/// How many attempts each side has before it is sudden death.
const shootoutRounds = 3;

/// One attempt in a shootout. Places are measured against the goal: across it,
/// 0 is the left post and 1 the right; down it, 0 is the crossbar and 1 the
/// ice. Anything outside 0 to 1 missed the net.
class ShootoutShot {
  const ShootoutShot(this.teamId, this.shooter, this.goalie, this.result,
      this.x, this.y, this.keeperX, this.keeperY);

  final String teamId;

  /// Names as they were: first initial and last name.
  final String shooter;
  final String goalie;
  final ShotResult result;

  /// Where the puck went.
  final double x;
  final double y;

  /// Where the goalie reached.
  final double keeperX;
  final double keeperY;

  bool get scored => result == ShotResult.goal;

  List<Object> toJson() =>
      [teamId, shooter, goalie, result.name, x, y, keeperX, keeperY];

  static ShootoutShot fromJson(Object? json) {
    final v = json as List;
    double at(int i) => (v[i] as num).toDouble();
    return ShootoutShot(v[0] as String, v[1] as String, v[2] as String,
        ShotResult.values.byName(v[3] as String), at(4), at(5), at(6), at(7));
  }
}

/// Who someone was playing for in a particular game. Kept with the game, so
/// that its box score survives trades and departures.
class Appearance {
  const Appearance(this.teamId, this.name, this.isGoalie);
  final String teamId;

  /// First initial and last name.
  final String name;
  final bool isGoalie;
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
    this.players = const {},
    this.shootout = const [],
  });

  /// Everyone with statistics, by player id. Empty for games stored before
  /// this was recorded.
  final Map<String, Appearance> players;

  /// Shootout attempts so far, in order.
  final List<ShootoutShot> shootout;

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
        'shots': [for (final s in shootout) s.toJson()],
        'players': {
          for (final e in players.entries)
            e.key: [e.value.teamId, e.value.name, e.value.isGoalie]
        },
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
        shootout: [
          for (final s in (j['shots'] as List?) ?? const [])
            ShootoutShot.fromJson(s)
        ],
        players: {
          for (final e in ((j['players'] as Map?) ?? const {}).entries)
            e.key as String: Appearance((e.value as List)[0] as String,
                e.value[1] as String, e.value[2] as bool)
        },
      );
}
