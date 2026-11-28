/// How many drafts ahead picks can be traded.
const tradableDrafts = 3;

const _pickPrefix = 'pick:';

/// One club's pick in one round of one season's draft, whoever owns it now.
class PickRef {
  const PickRef(this.season, this.round, this.originalId);
  final int season;
  final int round;

  /// The club whose finish decides where in the round it falls.
  final String originalId;

  /// How a pick is named in a trade.
  String get id => '$_pickPrefix$season:$round:$originalId';

  static PickRef? parse(String id) {
    if (!id.startsWith(_pickPrefix)) return null;
    final parts = id.substring(_pickPrefix.length).split(':');
    if (parts.length != 3) return null;
    final season = int.tryParse(parts[0]);
    final round = int.tryParse(parts[1]);
    if (season == null || round == null) return null;
    return PickRef(season, round, parts[2]);
  }
}

/// What it takes to know who owns which pick: [owners] lists only those that
/// have changed hands, and [firstSeason] is the next draft still to be held.
class PickBook {
  const PickBook(this.owners, this.firstSeason, this.teamIds);
  final Map<String, String> owners;
  final int firstSeason;
  final List<String> teamIds;

  String ownerOf(PickRef pick) => owners[pick.id] ?? pick.originalId;

  /// Whether this is a real pick that can still change hands.
  bool tradable(PickRef p, int rounds) =>
      p.season >= firstSeason &&
      p.season < firstSeason + tradableDrafts &&
      p.round >= 1 &&
      p.round <= rounds &&
      teamIds.contains(p.originalId);

  /// Every tradable pick [teamId] holds, soonest and earliest first.
  List<PickRef> heldBy(String teamId, int rounds) => [
        for (var s = firstSeason; s < firstSeason + tradableDrafts; s++)
          for (var r = 1; r <= rounds; r++)
            for (final original in teamIds)
              if (ownerOf(PickRef(s, r, original)) == teamId)
                PickRef(s, r, original)
      ];
}

/// "Season 2, 1st round", with whose it was if it has moved.
String pickName(PickRef p, String Function(String teamId) club,
    [String? holder]) {
  final round = const ['1st', '2nd', '3rd'][p.round - 1];
  return 'Season ${p.season} $round round pick'
      '${holder == p.originalId ? '' : ' (from ${club(p.originalId)})'}';
}

/// A trade one manager has offered another. Only the two clubs are told.
class TradeOffer {
  const TradeOffer(this.id, this.fromId, this.toId, this.give, this.get,
      {this.cashGive = 0, this.cashGet = 0});
  final String id;
  final String fromId;
  final String toId;

  /// Player or pick ids leaving [fromId] and [toId] respectively.
  final List<String> give;
  final List<String> get;

  /// Money in thousands: what [fromId] adds to the trade, and what [toId] does.
  final int cashGive;
  final int cashGet;

  bool involves(String teamId) => fromId == teamId || toId == teamId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'from': fromId,
        'to': toId,
        'give': give,
        'get': get,
        'cashGive': cashGive,
        'cashGet': cashGet,
      };

  static TradeOffer fromJson(Map<String, dynamic> j) => TradeOffer(
      j['id'] as String,
      j['from'] as String,
      j['to'] as String,
      (j['give'] as List).cast(),
      (j['get'] as List).cast(),
      cashGive: j['cashGive'] as int? ?? 0,
      cashGet: j['cashGet'] as int? ?? 0);
}

/// The most money one side of a trade may add, in thousands.
const maxTradeCash = 20000;

/// What came of proposing a trade: done, turned down, or waiting for the other
/// manager.
enum TradeOutcome { done, refused, waiting }

class TradeReply {
  const TradeReply(this.outcome, this.message);
  final TradeOutcome outcome;
  final String message;
}
