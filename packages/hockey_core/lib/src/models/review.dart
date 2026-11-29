/// What a manager is told after one of their games. Private to the club.
library;

/// What a game took out of one player.
class Fatigue {
  const Fatigue(this.playerId, this.name, this.before, this.after);
  final String playerId;
  final String name;

  /// Condition going in and coming out, 0 to 100.
  final int before;
  final int after;

  List<Object> toJson() => [playerId, name, before, after];

  static Fatigue fromJson(Object? json) {
    final v = json as List;
    return Fatigue(v[0] as String, v[1] as String, v[2] as int, v[3] as int);
  }
}

/// Someone healthy who sat a game out.
class Rested {
  const Rested(
      this.playerId, this.name, this.condition, this.byNextGame, this.saved);
  final String playerId;
  final String name;

  /// Condition after the game, which sitting out left alone.
  final int condition;

  /// Condition once the rest before the next game is counted.
  final int byNextGame;

  /// How much less tired they are than if they had played.
  final int saved;

  List<Object> toJson() => [playerId, name, condition, byNextGame, saved];

  static Rested fromJson(Object? json) {
    final v = json as List;
    return Rested(v[0] as String, v[1] as String, v[2] as int, v[3] as int,
        v[4] as int);
  }
}

class GameReview {
  const GameReview({
    required this.fixtureId,
    required this.title,
    required this.headline,
    required this.good,
    required this.improve,
    required this.stories,
    required this.sitting,
    required this.fatigue,
    this.lineNotes = const [],
    this.best = const [],
    this.rested = const [],
    this.decisive = '',
  });

  final String fixtureId;

  /// What decided the game, in one sentence with the numbers behind it.
  final String decisive;

  /// Which game: "Round 4".
  final String title;
  final String headline;

  /// A few things that went well, and a few to work on.
  final List<String> good;
  final List<String> improve;

  /// Anything worth talking about.
  final List<String> stories;

  /// How each line and pair did, and the three who played best.
  final List<String> lineNotes;
  final List<String> best;

  /// Healthy players who sat out, the most tired first.
  final List<Rested> rested;

  /// Who was rested or hurt, and who played instead.
  final List<String> sitting;

  /// Everyone who played, most worn out first.
  final List<Fatigue> fatigue;

  Map<String, dynamic> toJson() => {
        'fixture': fixtureId,
        'title': title,
        'headline': headline,
        'decisive': decisive,
        'good': good,
        'improve': improve,
        'stories': stories,
        'sitting': sitting,
        'lines': lineNotes,
        'best': best,
        'rested': [for (final f in rested) f.toJson()],
        'fatigue': [for (final f in fatigue) f.toJson()],
      };

  static GameReview fromJson(Map<String, dynamic> j) {
    List<String> strings(String key) =>
        [...((j[key] as List?) ?? const []).cast<String>()];
    return GameReview(
      fixtureId: j['fixture'] as String,
      title: j['title'] as String,
      headline: j['headline'] as String,
      decisive: (j['decisive'] as String?) ?? '',
      good: strings('good'),
      improve: strings('improve'),
      stories: strings('stories'),
      sitting: strings('sitting'),
      lineNotes: strings('lines'),
      best: strings('best'),
      rested: [
        for (final r in (j['rested'] as List?) ?? const []) Rested.fromJson(r)
      ],
      fatigue: [for (final f in j['fatigue'] as List) Fatigue.fromJson(f)],
    );
  }
}
