// The match simulation. It plays full 20 minute periods; the league fits them into
// about a minute of real time. Server only. After changing it, check the balance
// with tool/balance.dart and tool/tactics.dart.
import 'dart:math' as math;

import '../lineup.dart';
import '../match_data.dart';
import '../models/player.dart';
import '../models/ratings.dart';
import '../models/team.dart';
import '../rng.dart';
import '../scale.dart';
import '../synergy.dart';
import 'events.dart';

const periodSeconds = 1200;

/// How much line fit counts at even strength. A unit's roles and the jobs of
/// its line and pair are measured against an ordinary unit, [_ordinaryFit],
/// and the difference is scaled by [_fitWeight]; an ordinary one gives
/// [_ordinaryEffect]. So scoring stays where it was, while a well built lineup
/// wins clearly more and a badly built one clearly less: arranging the same
/// players well rather than badly moves wins by about a third. Check with
/// tool/impact.dart.
const _fitWeight = 1.5;
const _ordinaryFit = .0688;
const _ordinaryEffect = .0196;

class PenaltyState {
  PenaltyState(this.playerId, this.minutes) : secondsLeft = minutes * 60;
  final String playerId;
  final int minutes;
  int secondsLeft;
}

class MatchSide {
  MatchSide._(Team team, Set<String> unavailable, bool swapGoalies, bool isHome,
      int round)
      : this._locked(team, team.playingPlan.copy(), unavailable, swapGoalies, isHome, {
          for (final p in team.roster)
            if (p.returnRound > round) p.id
        });

  MatchSide._locked(this.team, this._plan, this.unavailable, this.swapGoalies,
      this.isHome, this.hurt)
      : coachBoost = team.operations.coachBoost,
        injuryRisk = team.operations.injuryRisk,
        quickHealing = team.operations.quickHealing,
        lineup = resolveLineup(team, _plan, unavailable,
            swapGoalies: swapGoalies, hurt: hurt);

  /// Those who cannot play at all.
  final Set<String> hurt;

  final Team team;

  // What staff and facilities were worth at faceoff.
  final double coachBoost;
  final double injuryRisk;
  final double quickHealing;

  /// The plan as it stood at faceoff. Later changes wait for the next game.
  final GamePlan _plan;
  final Set<String> unavailable;
  final bool swapGoalies;
  final bool isHome;
  GameLineup lineup;

  /// Whoever holds [role], if they are on the ice.
  Player? wearing(TeamRole role) {
    final id = lineup.plan.roles[role];
    for (final p in skaters) {
      if (p.id == id) return p;
    }
    return null;
  }

  void _relineup() {
    lineup =
        resolveLineup(team, _plan, unavailable,
            swapGoalies: swapGoalies, hurt: hurt);
  }

  int goals = 0;
  int shotsOnGoal = 0;
  int ppGoals = 0;
  int ppChances = 0;
  final List<PenaltyState> penalties = [];

  bool goaliePulled = false;

  int lineIndex = 0;
  int pairIndex = 0;
  int ppUnit = 0;
  int pkUnit = 0;
  int shiftStart = 0;
  int shiftLength = 45;
  final List<double> lineTime = [0, 0, 0];
  final List<double> pairTime = [0, 0, 0];

  List<Player> skaters = [];
  /// Role fit of the five on the ice, as a score the engine adds to its odds.
  double synergy = 0;

  final Map<String, double> energy = {};
  final Map<String, double> form = {};

  Tactics get tactics => _plan.tactics;
  String get goalieId => lineup.plan.goalies[0];
}

class _Pending {
  const _Pending(this.zone);

  /// Faceoff location from the home side's point of view.
  final int zone;
}

/// A steppable, deterministic game. Given the same seed and the same plans at
/// faceoff, it always produces the same result, no matter how the calls to
/// [runUntil] are sliced.
class MatchSim {
  MatchSim({
    required this.id,
    required Team home,
    required Team away,
    required RatingsVault vault,
    required Rng rng,
    required this.round,
    required this.isPlayoff,
    Set<String>? homeOut,
    Set<String>? awayOut,
    bool homeSwapGoalies = false,
    bool awaySwapGoalies = false,
    this.periodRealSeconds = periodSeconds,
    this.wear,
  })  : _vault = vault,
        _rng = rng,
        home = MatchSide._(home, homeOut ?? unavailableFor(home, round),
            homeSwapGoalies, true, round),
        away = MatchSide._(away, awayOut ?? unavailableFor(away, round),
            awaySwapGoalies, false, round) {
    for (final side in [this.home, this.away]) {
      final lead = side.team.roster.any((p) => p.traits.contains(Trait.leader))
          ? .006
          : 0.0;
      for (final p in side.team.roster) {
        final spread = p.traits.contains(Trait.consistent) ? .012 : .035;
        side.form[p.id] = (1 + _rng.gaussian(0, spread) + lead +
                (side.isHome ? .008 : 0))
            .clamp(.9, 1.1);
        side.energy[p.id] = 100;
      }
    }
    _startingGoalies = [this.home.goalieId, this.away.goalieId];
    _emit(EventType.period, 'Opening faceoff.');
    _pending = const _Pending(1);
  }

  final String id;
  final int round;
  final bool isPlayoff;

  /// How fast each skater tires in this game, as a multiple of the usual.
  final Map<String, double>? wear;

  /// How long a 20-minute period takes to play out, for the displayed clock.
  final int periodRealSeconds;
  final MatchSide home;
  final MatchSide away;
  final RatingsVault _vault;
  final Rng _rng;

  int elapsed = 0;
  int period = 1;
  int periodSecondsLeft = periodSeconds;
  bool finished = false;
  bool wentToOvertime = false;
  bool wentToShootout = false;

  final List<GameEvent> events = [];
  final Map<String, StatLine> stats = {};

  /// Player id to the number of rounds they will miss.
  final Map<String, int> injuries = {};

  late final List<String> _startingGoalies;
  List<String> get startingGoalies => _startingGoalies;

  late MatchSide _att = home;
  int _zone = 1;
  int _setup = 0;
  bool _rush = false;
  Player? _carrier;
  final List<String> _chain = [];
  _Pending? _pending;

  MatchSide get _def => identical(_att, home) ? away : home;
  MatchSide other(MatchSide s) => identical(s, home) ? away : home;
  MatchSide side(String teamId) => home.team.id == teamId ? home : away;

  bool get _threeOnThree => period > 3 && !isPlayoff;

  String get clockLabel => gameClockLabel(
        finished: finished,
        overtime: wentToOvertime,
        shootout: wentToShootout,
        period: period,
        secondsLeft: displaySeconds(periodSecondsLeft, periodRealSeconds),
      );

  /// What a spectator can see of the game right now.
  MatchData snapshot({bool keyEventsOnly = false}) {
    SideData side(MatchSide s) => SideData(
          teamId: s.team.id,
          goals: s.goals,
          shotsOnGoal: s.shotsOnGoal,
          ppGoals: s.ppGoals,
          ppChances: s.ppChances,
          penalties: [
            for (final p in s.penalties)
              PenaltyData(p.playerId, p.secondsLeft)
          ],
          goaliePulled: s.goaliePulled,
        );
    return MatchData(
      id: id,
      elapsed: elapsed,
      period: period,
      periodSecondsLeft: periodSecondsLeft,
      finished: finished,
      wentToOvertime: wentToOvertime,
      wentToShootout: wentToShootout,
      home: side(home),
      away: side(away),
      events: [
        for (final e in events)
          if (!keyEventsOnly || e.isKeyMoment) e
      ],
      stats: stats,
      injuries: injuries,
      startingGoalies: startingGoalies,
      periodRealSeconds: periodRealSeconds,
      shootout: [...shootoutShots],
      players: {
        for (final s in [home, away])
          for (final p in s.team.roster)
            if (stats.containsKey(p.id))
              p.id: Appearance(s.team.id, p.shortName, p.position == Position.g)
      },
    );
  }

  StatLine statsFor(String playerId) =>
      stats.putIfAbsent(playerId, StatLine.new);

  void runUntil(int targetSeconds) {
    while (!finished && elapsed < targetSeconds) {
      // Each shootout attempt waits until its moment has fully arrived.
      if (_shootingOut && elapsed + _shootoutWait > targetSeconds) break;
      _step();
    }
  }

  void runToEnd() => runUntil(1 << 30);

  // ----------------------------------------------------------------- ratings

  // The engine's odds are built around a typical player of 64, from before the
  // spread of ratings was widened: the extra height comes off, and the extra
  // distance between players stays.
  final Map<String, Ratings> _inPlay = {};
  Ratings _r(Player p) =>
      _inPlay[p.id] ??= _vault[p.id]!.shifted(-ratingLift);

  double _attr(MatchSide s, Player p, Attr a) => _modified(s, p, _r(p)[a]);

  double _modified(MatchSide s, Player p, double raw) {
    var v = raw * s.form[p.id]! * (.80 + .20 * s.energy[p.id]! / 100);
    // A tired skater plays worse, and much worse once below half. A goalie
    // feels every bit of it.
    v *= p.position == Position.g
        ? 1 + (p.condition - goalieUsual) * goalieTiring
        : p.condition >= tiredBelow
            ? 1 - (100 - p.condition) * skaterTiring
            : 1 -
                (100 - tiredBelow) * skaterTiring -
                (tiredBelow - p.condition) * exhaustedTiring;
    v *= 1 + s.coachBoost;
    if (p.traits.contains(Trait.clutch) &&
        (isPlayoff ||
            (period >= 3 && (home.goals - away.goals).abs() <= 1))) {
      v *= 1.05;
    }
    return v;
  }

  double _comp(MatchSide s, Player p, double Function(Ratings) f) =>
      _modified(s, p, f(_r(p)));

  double _unit(MatchSide s, double Function(Ratings) f) {
    var sum = 0.0;
    for (final p in s.skaters) {
      sum += _comp(s, p, f);
    }
    return s.skaters.isEmpty ? 40 : sum / s.skaters.length;
  }

  // ------------------------------------------------------------------- units

  int _penalized(MatchSide s) => math.min(2, s.penalties.length);

  /// Skaters allowed, before counting an extra attacker.
  int _manpower(MatchSide s) {
    if (_threeOnThree) {
      return 3 + math.max(0, _penalized(other(s)) - _penalized(s));
    }
    return 5 - _penalized(s);
  }

  void _setUnits() {
    _setUnit(home);
    _setUnit(away);
    if (_carrier != null && !_att.skaters.contains(_carrier)) _carrier = null;
  }

  void _setUnit(MatchSide s) {
    final plan = s.lineup.plan;
    final mine = _manpower(s);
    final theirs = _manpower(other(s));
    final line = plan.forwardLines[s.lineIndex];
    final pair = plan.defensePairs[s.pairIndex];

    List<String> ids;
    if (mine > theirs && !_threeOnThree) {
      ids = [...plan.powerPlay[s.ppUnit]];
    } else if (mine < theirs && !_threeOnThree) {
      final pk = plan.penaltyKill[s.pkUnit];
      ids = mine >= 4 ? [...pk] : [pk[0], pk[2], pk[3]];
    } else if (mine >= 5) {
      ids = [...line, ...pair];
    } else if (mine == 4) {
      ids = [line[1], line[2], ...pair];
    } else {
      ids = [line[1], line[2], pair[0]];
    }

    final boxed = {for (final p in s.penalties) p.playerId};
    // Someone too tired to be first choice still plays if the lineup had to
    // keep them. The hurt never do.
    bool sitsOut(String id) =>
        injuries.containsKey(id) ||
        (s.unavailable.contains(id) &&
            (!s.lineup.dressed.contains(id) ||
                s.team.player(id).returnRound > round));
    ids.removeWhere((i) => boxed.contains(i) || sitsOut(i));
    final want = mine + (s.goaliePulled ? 1 : 0);
    if (ids.length > want) ids = ids.sublist(0, want);
    if (ids.length < want) {
      final bench = [
        for (final l in plan.forwardLines) ...l,
        for (final l in plan.defensePairs) ...l,
      ];
      for (final i in bench) {
        if (ids.length >= want) break;
        if (!ids.contains(i) && !boxed.contains(i)) ids.add(i);
      }
    }
    s.skaters = [for (final i in ids) s.team.player(i)];

    final roles = [for (final p in s.skaters) p.role];
    final even = mine == theirs && mine == 5;
    s.synergy = synergyScore(roles,
        duals: [
          for (final p in s.skaters)
            if (p.secondRole != null) (p.role, p.secondRole!)
        ],
        teamPlayers: s.skaters
            .where((p) => p.traits.contains(Trait.teamPlayer))
            .length);
    if (even) {
      // At even strength each line and pair also has its job to do, counted
      // in full, as in the line scores managers see.
      final jobs = lineJobScore(LineSlot.forwards(s.lineIndex), roles) +
          lineJobScore(LineSlot.pair(s.pairIndex), roles);
      s.synergy = _ordinaryEffect +
          _fitWeight * (s.synergy + jobs - _ordinaryFit);
    }
    // Letters lift whoever shares the ice. The quarterback runs a power play.
    final captain = s.wearing(TeamRole.captain);
    if (captain != null) {
      s.synergy += captain.traits.contains(Trait.leader) ? .012 : .008;
    }
    for (final role in const [TeamRole.assistant1, TeamRole.assistant2]) {
      if (s.wearing(role) != null) s.synergy += .004;
    }
    if (mine > theirs && s.wearing(TeamRole.quarterback) != null) {
      s.synergy += .02;
    }
    if (even) {
      // A forward on the wrong side, or off center, plays worse.
      for (var i = 0; i < line.length && i < lineSpots.length; i++) {
        final player = s.team.maybePlayer(line[i]);
        if (player != null && player.position != lineSpots[i]) {
          s.synergy -= outOfPositionPenalty * _fitWeight;
        }
      }
    }
  }

  int _nextByShare(List<double> time, List<double> shares, int current) {
    final total = time.fold(0.0, (a, b) => a + b) + 45;
    var best = current;
    var bestScore = double.negativeInfinity;
    for (var i = 0; i < time.length; i++) {
      if (i == current) continue;
      final score = shares[i] * total - time[i];
      if (score > bestScore) {
        bestScore = score;
        best = i;
      }
    }
    return best;
  }

  void _changeShift(MatchSide s) {
    final played = (elapsed - s.shiftStart).toDouble();
    s.lineTime[s.lineIndex] += played;
    s.pairTime[s.pairIndex] += played;
    const pairShares = {
      LineUsage.balanced: [.37, .34, .29],
      LineUsage.topHeavy: [.43, .35, .22],
      LineUsage.ride: [.48, .37, .15],
    };
    s.lineIndex = _nextByShare(s.lineTime, s.tactics.usage.shares, s.lineIndex);
    s.pairIndex =
        _nextByShare(s.pairTime, pairShares[s.tactics.usage]!, s.pairIndex);
    s.ppUnit = 1 - s.ppUnit;
    s.pkUnit = 1 - s.pkUnit;
    s.shiftStart = elapsed;
    s.shiftLength = 38 + _rng.nextInt(16);
  }

  /// Send the chosen line out against the opposing top line. The home side has
  /// last change; the visitors only get the matchup some of the time.
  void _applyMatchups() {
    for (final s in [away, home]) {
      final shadow = s.tactics.shadowLine;
      if (shadow == null || other(s).lineIndex != 0) continue;
      if (s.isHome || _rng.chance(.5)) s.lineIndex = shadow;
    }
  }

  // ------------------------------------------------------------------- clock

  void _step() {
    if (_shootingOut) {
      _stepShootout();
      return;
    }
    if (_pending != null) {
      _faceoff(_pending!.zone);
      _pending = null;
    }
    final dt = math.min(3 + _rng.nextInt(5), periodSecondsLeft);
    elapsed += dt;
    periodSecondsLeft -= dt;

    var strengthChanged = false;
    for (final s in [home, away]) {
      _accrue(s, dt);
      for (final pen in s.penalties) {
        pen.secondsLeft -= dt;
      }
      final before = s.penalties.length;
      s.penalties.removeWhere((p) => p.secondsLeft <= 0);
      if (s.penalties.length != before) strengthChanged = true;
    }

    _updatePulled();
    if (strengthChanged) _setUnits();
    // Nothing can happen once the buzzer has sounded.
    if (periodSecondsLeft > 0) _play();
    // A sudden-death goal ends the game from inside the play.
    if (finished) return;

    if (periodSecondsLeft <= 0) {
      _endPeriod();
      return;
    }
    // Changes on the fly. A side pinned in its own end cannot get off.
    var changed = false;
    for (final s in [home, away]) {
      final pinned = identical(s, _def) && _zone == 2;
      if (!pinned && elapsed - s.shiftStart >= s.shiftLength) {
        _changeShift(s);
        changed = true;
      }
    }
    if (changed) _setUnits();
  }

  void _accrue(MatchSide s, int dt) {
    final onIce = {for (final p in s.skaters) p.id};
    for (final p in s.skaters) {
      statsFor(p.id).toiSeconds += dt;
    }
    if (!s.goaliePulled) statsFor(s.goalieId).toiSeconds += dt;
    final intensity = 1 +
        (s.tactics.pressure - 3) * .08 +
        (s.tactics.physicality - 2) * .08 +
        (s.tactics.defense == DefenseSystem.forecheck ? .12 : 0);
    for (final p in s.team.roster) {
      if (p.position == Position.g) continue;
      final e = s.energy[p.id]!;
      final stamina = _r(p)[Attr.endurance];
      // An Iron Man barely feels a long shift. Some skaters tire faster or
      // slower on a given night.
      final drain = (p.role == Role.ironManD ? ironManTiring : 1.0) *
          (wear?[p.id] ?? 1.0);
      final next = onIce.contains(p.id)
          ? e - dt * .55 * intensity * drain * (1.5 - stamina / 130)
          : e + dt * .30 * (.5 + stamina / 130);
      s.energy[p.id] = next.clamp(20.0, 100.0);
    }
  }

  void _updatePulled() {
    var changed = false;
    for (final s in [home, away]) {
      final deficit = other(s).goals - s.goals;
      final automatic = period == 3 &&
          s.tactics.pullGoalieAt > 0 &&
          deficit >= 1 &&
          deficit <= 2 &&
          periodSecondsLeft <= s.tactics.pullGoalieAt;
      final wanted = automatic;
      if (!wanted && s.goaliePulled) {
        s.goaliePulled = false;
        changed = true;
      } else if (wanted &&
          !s.goaliePulled &&
          identical(_att, s) &&
          _zone >= 1) {
        s.goaliePulled = true;
        changed = true;
        _emit(EventType.info, 'Goalie pulled for an extra attacker.', s.team.id);
      }
    }
    if (changed) _setUnits();
  }

  void _endPeriod() {
    _emit(EventType.period, 'End of ${periodName(period)}.');
    if (period >= 3 && home.goals != away.goals) {
      _finish();
      return;
    }
    if (period >= 4 && !isPlayoff) {
      _startShootout();
      periodSecondsLeft = 0;
      return;
    }
    period++;
    if (period > 3) wentToOvertime = true;
    periodSecondsLeft = _threeOnThree ? 300 : periodSeconds;
    for (final s in [home, away]) {
      for (final id in s.energy.keys.toList()) {
        s.energy[id] = 100;
      }
    }
    _pending = const _Pending(1);
  }

  // ----------------------------------------------------------------- shootout
  //
  // Played one attempt at a time, with real time between them, so that anyone
  // watching sees it unfold and nobody learns the result early.

  final List<ShootoutShot> shootoutShots = [];
  bool _shootingOut = false;

  /// Engine seconds that pass in [real] seconds of watching.
  int _engineTime(double real) =>
      math.max(1, (real * periodSeconds / periodRealSeconds).round());

  /// How long until the next thing happens in the shootout.
  int get _shootoutWait => _engineTime(
      shootoutShots.isEmpty ? shootoutIntroSeconds : shootoutShotSeconds);

  void _startShootout() {
    wentToShootout = true;
    _shootingOut = true;
    _emit(EventType.period, 'The game goes to a shootout.');
  }

  int _taken(MatchSide s) =>
      shootoutShots.where((shot) => shot.teamId == s.team.id).length;
  int _made(MatchSide s) => shootoutShots
      .where((shot) => shot.teamId == s.team.id && shot.scored)
      .length;

  /// The winner, once nothing left to happen can change it.
  MatchSide? get _shootoutWinner {
    final h = _taken(home), a = _taken(away);
    final hg = _made(home), ag = _made(away);
    if (h <= shootoutRounds && a <= shootoutRounds) {
      if (hg > ag + shootoutRounds - a) return home;
      if (ag > hg + shootoutRounds - h) return away;
      return null;
    }
    // Sudden death: both sides get their turn.
    if (h != a || hg == ag) return null;
    return hg > ag ? home : away;
  }

  /// The manager's order first, then everyone else who is dressed, best first.
  /// Nobody goes twice until all have gone once.
  List<Player> _shooters(MatchSide s) {
    final dressed = [
      for (final id in [
        ...s.lineup.plan.forwardLines.expand((l) => l),
        ...s.lineup.plan.defensePairs.expand((l) => l),
      ])
        if (!injuries.containsKey(id) && !s.hurt.contains(id))
          if (s.team.maybePlayer(id) case final p?) p
    ];
    final chosen = [
      for (final id in s.lineup.plan.shootout)
        ...dressed.where((p) => p.id == id)
    ];
    final others = [
      for (final p in dressed)
        if (!chosen.contains(p)) p
    ]..sort((a, b) => a.rank != b.rank
        ? b.rank - a.rank
        : a.id.compareTo(b.id));
    return [...chosen, ...others];
  }

  void _stepShootout() {
    elapsed += _shootoutWait;
    final decided = _shootoutWinner;
    if (decided != null) {
      final high = math.max(_made(home), _made(away));
      final low = math.min(_made(home), _made(away));
      decided.goals++;
      // Not a goal by anyone, so it counts in no period.
      _emit(EventType.period,
          '${decided.team.name} win the shootout $high-$low.', decided.team.id);
      _finish();
      return;
    }
    // The visitors shoot first.
    final s = _taken(away) <= _taken(home) ? away : home;
    final order = _shooters(s);
    final shooter = order[_taken(s) % order.length];
    final goalie = other(s).team.player(other(s).goalieId);
    final edge = _comp(s, shooter, (r) => r.shooting) -
        _comp(other(s), goalie, (r) => r.goaltending);
    final shot = _aim(s, shooter, goalie,
        scored: _rng.chance((.32 + edge * .005).clamp(.1, .6)));
    shootoutShots.add(shot);
    final told = switch (shot.result) {
      ShotResult.goal => '${shooter.shortName} scores on ${goalie.shortName}!',
      ShotResult.save => '${goalie.shortName} stops ${shooter.shortName}.',
      ShotResult.miss => '${shooter.shortName} misses the net.',
      ShotResult.post => '${shooter.shortName} rings it off the iron.',
    };
    _emit(EventType.info, 'Shootout: $told', s.team.id);
  }

  /// Decides where an attempt went, to match whether it went in.
  ShootoutShot _aim(MatchSide s, Player shooter, Player goalie,
      {required bool scored}) {
    double between(double low, double high) =>
        (low + _rng.nextDouble() * (high - low));
    double tidy(double v) => (v * 100).roundToDouble() / 100;
    ShootoutShot shot(ShotResult result, double x, double y, double keeperX,
            double keeperY) =>
        ShootoutShot(s.team.id, shooter.shortName, goalie.shortName, result,
            tidy(x), tidy(y), tidy(keeperX), tidy(keeperY));
    if (scored) {
      // Into a corner, with the goalie reaching the wrong way or too short.
      final left = _rng.chance(.5);
      final x = left ? between(.07, .27) : between(.73, .93);
      final y = _rng.chance(.5) ? between(.1, .3) : between(.7, .9);
      final fooled = _rng.chance(.6);
      return shot(ShotResult.goal, x, y,
          fooled == left ? between(.62, .78) : between(.38, .46), .65);
    }
    final how = _rng.nextDouble();
    if (how < .7) {
      final x = between(.22, .78), y = between(.3, .85);
      return shot(ShotResult.save, x, y, x, y);
    }
    final side = _rng.nextInt(3); // left, right or over the top
    final wide = how < .88;
    final out = wide ? between(.09, .24) : 0.0;
    final x = side == 0
        ? -out
        : side == 1
            ? 1 + out
            : between(.12, .88);
    final y = side == 2 ? -out : between(.15, .85);
    return shot(wide ? ShotResult.miss : ShotResult.post, x, y,
        between(.38, .62), between(.5, .75));
  }

  void _finish() {
    finished = true;
    final winner = home.goals > away.goals ? home : away;
    for (final s in [home, away]) {
      for (final line in [...stats.keys]) {
        final p = s.team.maybePlayer(line);
        if (p != null && stats[line]!.toiSeconds > 0) stats[line]!.gp = 1;
      }
      final g = statsFor(s.goalieId)..gp = 1;
      if (identical(s, winner)) {
        g.wins = 1;
      } else if (wentToOvertime && !isPlayoff) {
        g.otLosses = 1;
      } else {
        g.losses = 1;
      }
      final onlyGoalie = s.team.roster
              .where((p) => p.position == Position.g && stats[p.id] != null)
              .length ==
          1;
      if (onlyGoalie && g.goalsAgainst == 0) g.shutouts = 1;
    }
    _emit(EventType.period,
        'Final: ${home.team.abbreviation} ${home.goals}, ${away.team.abbreviation} ${away.goals}.');
  }

  // -------------------------------------------------------------------- play

  void _emit(EventType type, String text, [String? teamId]) {
    events.add(GameEvent(
      elapsed: elapsed,
      period: period,
      periodSecondsLeft: periodSecondsLeft,
      type: type,
      text: text,
      teamId: teamId,
      homeScore: home.goals,
      awayScore: away.goals,
    ));
  }

  void _possess(MatchSide s, int zone, {Player? carrier, bool rush = false}) {
    if (!identical(s, _att)) _chain.clear();
    _att = s;
    _zone = zone;
    _setup = 0;
    _rush = rush;
    _carrier = carrier;
  }

  void _stoppage(int homeZone) {
    _pending = _Pending(homeZone);
    _chain.clear();
    _setup = 0;
    _rush = false;
    _carrier = null;
  }

  /// Converts a zone seen by [s] into the home side's point of view.
  int _homeZone(MatchSide s, int zone) => identical(s, home) ? zone : 2 - zone;

  void _faceoff(int homeZone) {
    for (final s in [home, away]) {
      if (elapsed - s.shiftStart >= 25) _changeShift(s);
      if (homeZone == (s.isHome ? 0 : 2)) {
        s.goaliePulled = false;
      }
    }
    _applyMatchups();
    _setUnits();

    Player center(MatchSide s) => s.skaters.reduce(
        (a, b) => _r(a)[Attr.faceoff] + (a.position == Position.c ? 15 : 0) >=
                _r(b)[Attr.faceoff] + (b.position == Position.c ? 15 : 0)
            ? a
            : b);
    final h = center(home);
    final a = center(away);
    final edge = _attr(home, h, Attr.faceoff) - _attr(away, a, Attr.faceoff);
    final homeWins = _rng.chance((.5 + edge * .006).clamp(.25, .75));
    statsFor(h.id).faceoffsTaken++;
    statsFor(a.id).faceoffsTaken++;
    final winner = homeWins ? home : away;
    statsFor(homeWins ? h.id : a.id).faceoffsWon++;
    _chain.clear();
    _possess(winner, identical(winner, home) ? homeZone : 2 - homeZone,
        carrier: homeWins ? h : a);
  }

  Player _anyone(MatchSide s, double Function(Player) weight) =>
      _rng.weighted(s.skaters, weight);

  Player _carrierWeighted(MatchSide s, {Player? not}) => _anyone(s, (p) {
        if (p == not) return 0;
        var w = switch (p.role) {
          Role.playmaker => 1.6,
          Role.speedster => 1.35,
          Role.offensiveD => 1.1,
          Role.puckMover => _zone == 0 ? 1.5 : 1.25,
          Role.twoWay => 1.1,
          _ => 1.0,
        };
        if (p.position == Position.d && _zone == 0) w *= 1.4;
        return w;
      });

  Player _checker(MatchSide s) => _anyone(s, (p) {
        final defender = p.position == Position.d;
        return (_zone == 2 ? (defender ? 1.5 : 1.0) : 1.0) *
            switch (p.role) {
              Role.defensiveForward => 1.3,
              Role.grinder => 1.2,
              _ => 1.0,
            };
      });

  void _play() {
    if (_checkPenalty()) return;
    if (_carrier == null || !_att.skaters.contains(_carrier)) {
      _carrier = _carrierWeighted(_att);
    }
    if (_checkHit()) return;
    if (_def.goaliePulled && _zone < 2 && _rng.chance(.07)) {
      _emptyNetAttempt();
      return;
    }
    switch (_zone) {
      case 0:
        _breakout();
      case 1:
        _neutral();
      default:
        _offensiveZone();
    }
  }

  bool _checkPenalty() {
    for (final s in [home, away]) {
      final physical = const [0.72, 1.0, 1.36][s.tactics.physicality - 1];
      final rate = .0044 * physical * (identical(s, _def) ? 1.25 : .75);
      if (!_rng.chance(rate)) continue;
      // Keep at least three skaters; a third penalty is simply not called.
      if (s.penalties.length >= 2) return false;
      final boxed = {for (final p in s.penalties) p.playerId};
      final candidates =
          s.skaters.where((p) => !boxed.contains(p.id)).toList();
      if (candidates.isEmpty) return false;
      final offender = _rng.weighted(candidates, (p) {
        var w = math.max(8.0, 100 - _r(p)[Attr.discipline]);
        if (p.traits.contains(Trait.hothead)) w *= 2.2;
        return w;
      });
      final major = offender.role == Role.enforcer && _rng.chance(.06);
      final minutes = major ? 5 : 2;
      final call = major
          ? 'fighting'
          : _rng.pick(const [
              'tripping', 'hooking', 'slashing', 'high-sticking',
              'interference', 'holding', 'roughing', 'cross-checking',
            ]);
      s.penalties.add(PenaltyState(offender.id, minutes));
      statsFor(offender.id).pim += minutes;
      final benefit = other(s);
      _setUnits();
      if (_manpower(benefit) > _manpower(s)) benefit.ppChances++;
      _emit(EventType.penalty,
          'Penalty: ${offender.name}, $minutes min for $call.', s.team.id);
      _stoppage(_homeZone(benefit, 2));
      return true;
    }
    return false;
  }

  bool _checkHit() {
    final physical = const [0.55, 1.0, 1.6][_def.tactics.physicality - 1];
    if (!_rng.chance(.07 * physical)) return false;
    final hitter = _anyone(_def, (p) {
      var w = math.pow(_r(p)[Attr.strength] / 64, 3).toDouble();
      if (p.role == Role.enforcer || p.role == Role.bruiserD) w *= 1.8;
      if (p.role == Role.grinder) w *= 1.35;
      return w;
    });
    final target = _carrier!;
    statsFor(hitter.id).hits++;
    _def.energy[hitter.id] = math.max(20, _def.energy[hitter.id]! - 2);
    _att.energy[target.id] = math.max(20, _att.energy[target.id]! - 4);
    if (_rng.chance(.12)) {
      _emit(EventType.hit, '${hitter.shortName} flattens ${target.shortName}.',
          _def.team.id);
    }
    final fragile = target.traits.contains(Trait.injuryProne) ? 2.5 : 1.0;
    if (_rng.chance(.0022 * fragile * physical * _att.injuryRisk)) {
      _injure(_att, target);
      // An injury blows the play dead.
      if (_pending != null) return true;
    }

    final edge = _attr(_def, hitter, Attr.strength) -
        _comp(_att, target, (r) => r.physical);
    // An enforcer on the ice makes opponents think twice.
    final protected = _att.skaters.any((p) => p.role == Role.enforcer) ? .06 : 0;
    if (_rng.chance((.30 + edge * .006 - protected).clamp(.05, .65))) {
      _possess(_def, 2 - _zone);
      return true;
    }
    return false;
  }

  void _injure(MatchSide s, Player p) {
    if (injuries.containsKey(p.id)) return;
    final healthy = s.team.roster.where((x) =>
        x.position.isForward == p.position.isForward &&
        x.position != Position.g &&
        !s.unavailable.contains(x.id));
    // Never thin a position group below what a lineup needs.
    if (healthy.length <= (p.position.isForward ? 9 : 6)) return;
    var out = 1 + (_rng.chance(.3) ? _rng.range(2, 6) : _rng.nextInt(2));
    if (out > 1 && s.quickHealing > 0 && _rng.chance(s.quickHealing)) out--;
    injuries[p.id] = out;
    s.hurt.add(p.id);
    s.unavailable.add(p.id);
    s._relineup();
    _emit(EventType.injury, '${p.name} leaves the game injured.', s.team.id);
    _setUnits();
    _stoppage(_homeZone(_att, _zone));
  }

  void _breakout() {
    final c = _carrier!;
    final d = _checker(_def);
    final move = _comp(_att, c, (r) => r.passing) * .45 +
        _comp(_att, c, (r) => r.skating) * .25 +
        _unit(_att, (r) => r.passing) * .3;
    final press = _comp(_def, d, (r) => r[Attr.interceptions]) * .5 +
        _unit(_def, (r) => r.skating) * .5;
    var p = .82 + (move - press) * .004 + _att.synergy * .45;
    final forecheck = _def.tactics.defense == DefenseSystem.forecheck;
    if (forecheck) {
      p -= .11;
      if (_att.tactics.offense == OffenseSystem.rush) p += .045;
    } else if (_def.tactics.defense == DefenseSystem.trap) {
      p += .045;
    }
    p -= (_def.tactics.pressure - 3) * .015;

    if (_rng.chance(p.clamp(.45, .95))) {
      final next = _carrierWeighted(_att, not: c);
      _pass(c, next);
      _zone = 1;
      // Beating the forecheck leaves the defense short.
      _rush = forecheck && _rng.chance(.2);
    } else if (_rng.chance(.12)) {
      _stoppage(_homeZone(_att, 0));
    } else {
      _possess(_def, 2, carrier: d, rush: forecheck && _rng.chance(.5));
    }
  }

  void _neutral() {
    final c = _carrier!;
    final attack = _comp(_att, c, (r) => r.skating) * .4 +
        _comp(_att, c, (r) => r.passing) * .3 +
        _unit(_att, (r) => r.playmaking) * .3;
    final resist = _unit(_def, (r) => r.defending) * .7 +
        _unit(_def, (r) => r.skating) * .3;
    final trap = _def.tactics.defense == DefenseSystem.trap;
    final rushing = _att.tactics.offense == OffenseSystem.rush;
    var p = .61 + (attack - resist) * .005 + _att.synergy * .5;
    if (trap) p -= rushing ? .16 : .085;
    if (rushing) p += .01;
    if (rushing && _def.tactics.defense == DefenseSystem.forecheck) p += .05;
    p += (_att.tactics.pressure - 3) * .012;

    if (_rng.chance(p.clamp(.2, .9))) {
      _zone = 2;
      var odds = rushing ? .17 : .11;
      if (c.role == Role.speedster) odds += .09;
      _rush = _rush || _rng.chance(odds);
    } else if (_rng.chance(.35)) {
      // Dump and chase.
      if (_rng.chance(.43)) {
        _zone = 2;
        _setup = 0;
        _rush = false;
        _chain.clear();
        _carrier = _carrierWeighted(_att);
      } else {
        _possess(_def, 0);
      }
    } else {
      _possess(_def, 1,
          rush: _rng.chance((trap ? .13 : .2) + (rushing ? .18 : 0)));
    }
  }

  void _pass(Player from, Player to) {
    _chain.remove(from.id);
    _chain.add(from.id);
    if (_chain.length > 3) _chain.removeAt(0);
    _carrier = to;
  }

  void _offensiveZone() {
    final off = _att.tactics.offense;
    final system = _def.tactics.defense;
    var shootOdds = .168 +
        _setup * .035 +
        (_att.tactics.pressure - 3) * .028 +
        (off == OffenseSystem.shootOnSight ? .115 : 0) +
        (off == OffenseSystem.cycle ? -.04 : 0) +
        (_rush ? .2 : 0);
    if (_manpower(_att) > _manpower(_def)) shootOdds -= .01;
    if (_rng.chance(shootOdds)) {
      _shoot();
      return;
    }

    final c = _carrier!;
    final to = _carrierWeighted(_att, not: c);
    final d = _checker(_def);
    final make = _comp(_att, c, (r) => r.playmaking) * .6 +
        _unit(_att, (r) => r.passing) * .4;
    final stop = _comp(_def, d, (r) => r[Attr.interceptions]) * .4 +
        _unit(_def, (r) => r.defending) * .6;
    var p = .74 + (make - stop) * .005 + _att.synergy * .8;
    if (system == DefenseSystem.zone) p += .045;
    if (system == DefenseSystem.manToMan) {
      p -= off == OffenseSystem.cycle ? .11 : .055;
    }
    if (off == OffenseSystem.cycle) p += .035;
    if (_manpower(_att) > _manpower(_def)) p += .06;

    if (_rng.chance(p.clamp(.35, .95))) {
      _pass(c, to);
      _setup = math.min(3, _setup + 1);
      if (system == DefenseSystem.manToMan && _rng.chance(.25)) {
        _setup = math.min(3, _setup + 1);
      }
      if (_rng.chance(.6)) _rush = false;
    } else if (_rng.chance(.2)) {
      _stoppage(_homeZone(_att, 1));
    } else if (_rng.chance(.18)) {
      _possess(_def, 1, carrier: d, rush: _rng.chance(.35));
    } else {
      _possess(_def, 0, carrier: d);
    }
  }

  void _shoot() {
    final att = _att;
    final def = _def;
    final off = att.tactics.offense;
    final system = def.tactics.defense;
    var shooter = _anyone(att, (p) {
      final base = switch (p.role) {
        Role.sharpshooter => 1.55,
        Role.netFront => 1.45,
        Role.powerForward => 1.25,
        Role.speedster => 1.1,
        Role.twoWay => 1.0,
        Role.playmaker => .75,
        Role.defensiveForward => .7,
        Role.enforcer => .55,
        Role.offensiveD => .8,
        Role.grinder => .9,
        Role.puckMover => .65,
        _ => .45,
      };
      return p == _carrier ? base * 1.45 : base;
    });
    if (_carrier != null && shooter != _carrier) _pass(_carrier!, shooter);
    _carrier = shooter;
    _chain.remove(shooter.id);

    var blockOdds =
        .21 * math.pow(_unit(def, (r) => r[Attr.blocking]) / 64, 1.5);
    if (system == DefenseSystem.zone) {
      blockOdds += off == OffenseSystem.shootOnSight ? .02 : .06;
    }
    if (_rush) blockOdds *= .6;
    if (_rng.chance(blockOdds.clamp(.08, .42))) {
      final blocker = _anyone(
          def, (p) => math.pow(_r(p)[Attr.blocking] / 64, 4).toDouble());
      statsFor(blocker.id).blocks++;
      if (_rng.chance(.08)) {
        _emit(EventType.block,
            '${blocker.shortName} blocks ${shooter.shortName}.', def.team.id);
      }
      if (_rng.chance(.5)) {
        _possess(def, 0, carrier: blocker);
      } else {
        _setup = 0;
        _carrier = null;
      }
      return;
    }

    final accuracy = _attr(att, shooter, Attr.shotAccuracy);
    if (_rng.chance((.23 - (accuracy - 64) * .003).clamp(.09, .38))) {
      if (_rng.chance(.55)) {
        _setup = 0;
        _rush = false;
        _carrier = null;
      } else {
        _possess(def, 0);
      }
      return;
    }

    statsFor(shooter.id).shots++;
    att.shotsOnGoal++;

    var quality = 1.0 + _setup * .13;
    if (_rush) quality *= 1.32;
    if (shooter.position == Position.d) quality *= .55;
    if (att.skaters.any((p) => p.role == Role.netFront && p != shooter)) {
      quality *= 1.09;
    }
    if (off == OffenseSystem.cycle && _setup >= 2) quality *= 1.09;
    if (off == OffenseSystem.shootOnSight) quality *= .76;
    if (system == DefenseSystem.zone) quality *= .91;
    if (system == DefenseSystem.manToMan && _setup >= 2) quality *= 1.12;
    if (system == DefenseSystem.forecheck && _rush) quality *= 1.06;
    quality *= 1 + att.synergy * 1.2;
    // The penalty-kill anchor keeps shooters to the outside.
    if (_manpower(def) < _manpower(att) &&
        def.wearing(TeamRole.anchor) != null) {
      quality *= .9;
    }
    quality *= 1 - (_unit(def, (r) => r.defending) - 64) * .006;
    quality *= 1 +
        (att.tactics.pressure - 3) * .025 +
        (def.tactics.pressure - 3) * .035;
    if (_manpower(att) > _manpower(def)) quality *= 1.95;
    // Three-on-three leaves acres of open ice.
    if (_threeOnThree) quality *= 1.7;
    // Tied teams turn cautious late; teams chasing the game press.
    if (period == 3) {
      if (att.goals == def.goals && periodSecondsLeft < 600) quality *= .78;
      if (att.goals < def.goals) quality *= 1.08;
    }

    if (def.goaliePulled) {
      if (_rng.chance(.7)) {
        _goal(shooter, emptyNet: true);
      } else {
        _possess(def, 0);
      }
      return;
    }

    final goalie = def.team.player(def.goalieId);
    final edge = _comp(att, shooter, (r) => r.shooting) -
        _comp(def, goalie, (r) => r.goaltending);
    // The base chance keeps scoring true to hockey with backups playing their
    // share of games.
    final odds = (.087 * quality * math.exp(edge / 40)).clamp(.012, .55);
    statsFor(goalie.id).shotsAgainst++;
    if (_rng.chance(odds)) {
      statsFor(goalie.id).goalsAgainst++;
      _goal(shooter);
      return;
    }

    final dangerous = quality >= 1.35;
    if (_rng.chance(dangerous ? .35 : .07)) {
      _emit(
          EventType.shot,
          dangerous
              ? '${goalie.shortName} robs ${shooter.shortName}!'
              : '${goalie.shortName} stops ${shooter.shortName}.',
          att.team.id);
    }
    final spill =
        .15 * math.exp((64 - _attr(def, goalie, Attr.reboundControl)) / 45);
    if (_rng.chance(spill.clamp(.05, .35))) {
      _pass(shooter, _carrierWeighted(att, not: shooter));
      _setup = math.max(_setup, 2);
      _rush = false;
    } else if (_rng.chance(.5)) {
      _stoppage(_homeZone(att, 2));
    } else {
      _possess(def, 0);
    }
  }

  void _emptyNetAttempt() {
    final shooter = _carrier!;
    if (_rng.chance(.38)) {
      statsFor(shooter.id).shots++;
      _att.shotsOnGoal++;
      _chain.remove(shooter.id);
      _goal(shooter, emptyNet: true);
    } else {
      _stoppage(_homeZone(_att, 0));
    }
  }

  void _goal(Player scorer, {bool emptyNet = false}) {
    final att = _att;
    final def = _def;
    final attStrength = _manpower(att);
    final defStrength = _manpower(def);
    final powerPlay = attStrength > defStrength;
    final shortHanded = attStrength < defStrength;

    att.goals++;
    statsFor(scorer.id).goals++;
    final assists = <Player>[];
    final onIce = {for (final p in att.skaters) p.id: p};
    for (final id in _chain.reversed) {
      final helper = onIce[id];
      if (helper == null || id == scorer.id) continue;
      if (!_rng.chance(assists.isEmpty ? .93 : .72)) break;
      assists.add(helper);
      statsFor(id).assists++;
      if (assists.length == 2) break;
    }
    if (!powerPlay) {
      for (final p in att.skaters) {
        statsFor(p.id).plusMinus++;
      }
      for (final p in def.skaters) {
        statsFor(p.id).plusMinus--;
      }
    }

    final tags = [
      if (powerPlay) 'power play',
      if (shortHanded) 'shorthanded',
      if (emptyNet) 'empty net',
    ];
    final help = assists.isEmpty
        ? 'unassisted'
        : 'from ${assists.map((p) => p.shortName).join(' and ')}';
    _emit(
        EventType.goal,
        'GOAL! ${scorer.name} ($help)'
        '${tags.isEmpty ? '' : ', ${tags.join(', ')}'}.',
        att.team.id);

    if (powerPlay) {
      att.ppGoals++;
      final minors = def.penalties.where((p) => p.minutes == 2).toList();
      if (minors.isNotEmpty) {
        minors.sort((a, b) => a.secondsLeft.compareTo(b.secondsLeft));
        def.penalties.remove(minors.first);
      }
    }
    if (period > 3) {
      _emit(EventType.period, 'Sudden death: the game is over.');
      _finish();
      return;
    }
    if (att.goals >= def.goals) att.goaliePulled = false;
    _stoppage(1);
  }
}
