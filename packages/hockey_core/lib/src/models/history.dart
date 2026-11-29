/// What a league remembers once seasons are over: the awards given after each
/// season, how each club did, and the players the hall of fame has taken in.
library;

/// The games a player must have played in a season to win an award.
const awardGames = 8;

/// The points a career needs to reach the hall of fame without an award.
const hallOfFamePoints = 200;

/// An award given after a season to the player the league's statistics pick.
class SeasonAward {
  const SeasonAward(
      this.season, this.title, this.playerId, this.name, this.teamName,
      this.detail);

  final int season;

  /// For example "Scoring champion".
  final String title;
  final String playerId;
  final String name;

  /// The club the player was with when the season ended.
  final String teamName;

  /// The numbers behind it, for example "58 points in 15 games".
  final String detail;

  Map<String, dynamic> toJson() => {
        'season': season,
        'title': title,
        'player': playerId,
        'name': name,
        'team': teamName,
        'detail': detail,
      };

  static SeasonAward fromJson(Map<String, dynamic> j) => SeasonAward(
        j['season'] as int,
        j['title'] as String,
        j['player'] as String,
        j['name'] as String,
        j['team'] as String,
        j['detail'] as String,
      );
}

/// How a club did in one season.
class TeamSeason {
  const TeamSeason(this.season, this.teamId, this.teamName, this.wins,
      this.losses, this.otLosses, this.points, this.result);

  final int season;
  final String teamId;
  final String teamName;
  final int wins;
  final int losses;
  final int otLosses;
  final int points;

  /// "Champions", "Lost in the final", "Lost in the playoffs" or "Missed the
  /// playoffs".
  final String result;

  Map<String, dynamic> toJson() => {
        'season': season,
        'team': teamId,
        'name': teamName,
        'wins': wins,
        'losses': losses,
        'otLosses': otLosses,
        'points': points,
        'result': result,
      };

  static TeamSeason fromJson(Map<String, dynamic> j) => TeamSeason(
        j['season'] as int,
        j['team'] as String,
        j['name'] as String,
        j['wins'] as int,
        j['losses'] as int,
        j['otLosses'] as int,
        j['points'] as int,
        j['result'] as String,
      );
}

/// A retired player the hall of fame has taken in: someone who won an award,
/// or who scored two hundred points over a career.
class HallOfFameEntry {
  const HallOfFameEntry(this.season, this.playerId, this.name, this.position,
      this.lastTeam, this.games, this.goals, this.assists, this.awards);

  /// The season they retired after.
  final int season;
  final String playerId;
  final String name;

  /// A position code, such as "C" or "G".
  final String position;

  /// The club they last played for.
  final String lastTeam;
  final int games;
  final int goals;
  final int assists;

  /// How many awards they won.
  final int awards;

  int get points => goals + assists;

  Map<String, dynamic> toJson() => {
        'season': season,
        'player': playerId,
        'name': name,
        'position': position,
        'team': lastTeam,
        'games': games,
        'goals': goals,
        'assists': assists,
        'awards': awards,
      };

  static HallOfFameEntry fromJson(Map<String, dynamic> j) => HallOfFameEntry(
        j['season'] as int,
        j['player'] as String,
        j['name'] as String,
        j['position'] as String,
        j['team'] as String,
        j['games'] as int,
        j['goals'] as int,
        j['assists'] as int,
        j['awards'] as int,
      );
}
