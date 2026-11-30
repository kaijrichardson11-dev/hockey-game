/// Minor leagues, scouts and the draft, as far as anyone may see them. What a
/// prospect can really do stays on the server.
library;

import 'player.dart';

/// A junior league and the clubs in it.
class MinorLeague {
  const MinorLeague(this.name, this.short, this.clubs);
  final String name;
  final String short;
  final List<String> clubs;
}

const minorLeagues = [
  MinorLeague('Northern Junior League', 'North',
      ['Birch Bay', 'Timber Hill', 'Snowfield', 'Elk Crossing']),
  MinorLeague('Atlantic Prospect League', 'Atlantic',
      ['Gull Point', 'Saltmarsh', 'Beacon Hill', 'Tidewater']),
  MinorLeague('Prairie Hockey League', 'Prairie',
      ['Wheatland', 'Coulee', 'Dry Creek', 'Windmill City']),
  MinorLeague('Great Lakes Juniors', 'Lakes',
      ['Port Alder', 'Sable Bay', 'Ferry Landing', 'Lockport']),
  MinorLeague('Nordic Elite Juniors', 'Nordic',
      ['Fjordvik', 'Granholm', 'Kivisalo', 'Nordby']),
  MinorLeague('Pacific Development League', 'Pacific',
      ['Cascade', 'Redwood', 'Harbor Mist', 'Summit Ridge']),
];

const draftRounds = 3;

/// A new world's starting draft is twice as long as the yearly one.
const startingDraftRounds = draftRounds * 2;

/// A prospect leaves a club's list on reaching this age without a call-up.
const prospectAgeLimit = 23;

/// What a called-up prospect signs for.
const entryContractYears = 3;

/// This season's draft class: public facts only, apart from who they are.
class Prospect {
  Prospect(this.player, this.league, this.club);

  /// [Player.season] holds the statistics in the minor league. The overall is
  /// left at zero in anything sent to a manager.
  final Player player;

  /// Index into [minorLeagues].
  final int league;
  final String club;

  String get id => player.id;
}

/// How many players a scout rated [stars] watches after each round: one for
/// each star, so a five-star scout looks at five.
int scoutPace(int stars) => stars;

/// Which way scouts think a player is heading.
enum Trend { unknown, rising, steady, falling }

/// What one club's scouts think of a player. Nobody is ever told an exact
/// overall: the truth lies somewhere in each range.
class ScoutReport {
  const ScoutReport(
      this.low, this.high, this.futureLow, this.futureHigh, this.visits,
      {this.trend = Trend.unknown,
      this.strengths = const [],
      this.weakness,
      this.shortOfIceTime = false,
      this.mightMove = false,
      this.goodValue = false});

  /// Ability today.
  final int low;
  final int high;

  /// The best they may become. Zero until a scout has watched them.
  final int futureLow;
  final int futureHigh;

  /// How many times the scouts have watched them.
  final int visits;

  final Trend trend;

  /// Skills that stand out, and one that lags. Known after a second look.
  final List<String> strengths;
  final String? weakness;

  /// For a rival's player: good enough to play more than they do, and likely
  /// to be had in a trade.
  final bool shortOfIceTime;
  final bool mightMove;

  /// For a rival's player: paid well under what their ability is worth, so a
  /// trade for them would be a good deal.
  final bool goodValue;

  /// The middle of the range, for putting players in order.
  int get mid => (low + high + 1) ~/ 2;

  bool get knowsFuture => futureHigh > 0;

  List<Object?> toJson() => [
        low,
        high,
        futureLow,
        futureHigh,
        visits,
        trend.name,
        strengths,
        weakness,
        shortOfIceTime,
        mightMove,
        goodValue,
      ];

  static ScoutReport fromJson(Object? json) {
    final v = json as List;
    return ScoutReport(
        v[0] as int, v[1] as int, v[2] as int, v[3] as int, v[4] as int,
        trend: Trend.values.byName(v[5] as String),
        strengths: (v[6] as List).cast(),
        weakness: v[7] as String?,
        shortOfIceTime: v[8] as bool,
        mightMove: v[9] as bool,
        goodValue: v.length > 10 && v[10] as bool);
  }
}

class DraftPick {
  const DraftPick(
      this.number, this.teamId, this.playerId, this.name, this.position,
      {this.automatic = false});

  /// 1 is the first pick of the draft.
  final int number;
  final String teamId;
  final String playerId;
  final String name;
  final Position position;

  /// Made for a manager whose time ran out.
  final bool automatic;

  List<Object> toJson() =>
      [number, teamId, playerId, name, position.name, automatic];

  static DraftPick fromJson(Object? json) {
    final v = json as List;
    return DraftPick(v[0] as int, v[1] as String, v[2] as String,
        v[3] as String, Position.values.byName(v[4] as String),
        automatic: v[5] as bool);
  }
}

class Draft {
  Draft(this.season, this.order,
      {this.started = false,
      List<DraftPick>? picks,
      this.mock = false,
      this.starting = false})
      : picks = picks ?? [];

  /// The draft a new world starts with, before its first season. Its picks are
  /// not traded, and its order is fixed when it begins.
  final bool starting;

  /// The season whose prospects are being picked.
  final int season;

  /// The club for every pick, in turn.
  final List<String> order;
  final List<DraftPick> picks;
  bool started;

  /// A test draft: every club picks once a round, whatever has been traded.
  final bool mock;

  bool get done => picks.length >= order.length;

  /// Whose turn it is, once the draft is under way.
  String? get onClock => started && !done ? order[picks.length] : null;

  Map<String, dynamic> toJson() => {
        'season': season,
        'order': order,
        'started': started,
        'mock': mock,
        'starting': starting,
        'picks': [for (final p in picks) p.toJson()],
      };

  static Draft fromJson(Map<String, dynamic> j) => Draft(
        j['season'] as int,
        (j['order'] as List).cast(),
        started: j['started'] as bool,
        mock: (j['mock'] as bool?) ?? false,
        starting: (j['starting'] as bool?) ?? false,
        picks: [for (final p in j['picks'] as List) DraftPick.fromJson(p)],
      );
}
