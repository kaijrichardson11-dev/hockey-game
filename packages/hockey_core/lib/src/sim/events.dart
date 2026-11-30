// What happens in a game, as recorded for the play-by-play.
enum EventType { period, goal, shot, block, hit, penalty, injury, info }

class GameEvent {
  GameEvent({
    required this.elapsed,
    required this.period,
    required this.periodSecondsLeft,
    required this.type,
    required this.text,
    this.teamId,
    this.homeScore = 0,
    this.awayScore = 0,
  });

  final int elapsed;
  final int period;
  final int periodSecondsLeft;
  final EventType type;
  final String text;
  final String? teamId;
  final int homeScore;
  final int awayScore;

  List<Object?> toJson() => [
        elapsed,
        period,
        periodSecondsLeft,
        type.name,
        text,
        teamId,
        homeScore,
        awayScore,
      ];

  static GameEvent fromJson(Object? json) {
    final v = json as List;
    return GameEvent(
      elapsed: v[0] as int,
      period: v[1] as int,
      periodSecondsLeft: v[2] as int,
      type: EventType.values.byName(v[3] as String),
      text: v[4] as String,
      teamId: v[5] as String?,
      homeScore: v[6] as int,
      awayScore: v[7] as int,
    );
  }

  bool get isKeyMoment =>
      type == EventType.goal ||
      type == EventType.penalty ||
      type == EventType.injury ||
      type == EventType.period;

  String get clock =>
      '${periodSecondsLeft ~/ 60}:${(periodSecondsLeft % 60).toString().padLeft(2, '0')}';

  String get periodLabel => periodName(period);
}

String periodName(int period) => period <= 3
    ? 'P$period'
    : period == 4
        ? 'OT'
        : '${period - 3}OT';
