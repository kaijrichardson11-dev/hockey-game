// Shared pieces for the strategy studies in this folder.
//
// The rule for every strategy here: it decides only from what a manager can see
// (scouts' estimates, line scores out of 10, their own players' condition and
// traits, public facts). The hidden true ratings only ever decide the games.
//
// Nothing here touches server/data or the running game.
import 'dart:isolate';
import 'dart:math' as math;

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/generator.dart';
import 'package:hockey_core/src/league/scouting.dart';
import 'package:hockey_core/src/lineup.dart';
import 'package:hockey_core/src/models/ratings.dart';
import 'package:hockey_core/src/rng.dart';
import 'package:hockey_core/src/scale.dart';
import 'package:hockey_core/src/wear.dart';

/// How well a club knows its own players.
enum Sight {
  /// No scouts: wide ranges, which is what a new manager gets.
  rough,

  /// Each player watched twice by a three star scout, about where an
  /// "our players" scout gets a club by mid season.
  scouted,

  /// The true ratings. No manager ever has this: it only shows the ceiling.
  truth,
}

Knowledge? _knowledge(Sight s) =>
    s == Sight.scouted ? (Knowledge()..watched(3)..watched(3)) : null;

/// Gives [team] its own view of its players. Estimates are fixed for the study.
void setSight(String secret, Team team, RatingsVault vault, Sight sight) {
  for (final p in team.roster) {
    if (sight == Sight.truth) {
      p.assess = null;
      continue;
    }
    final report =
        scoutReport(secret, team.id, p, vault[p.id]!, _knowledge(sight));
    p.assess = () => report;
  }
}

/// The assistant coach's lines, keeping tactics and automation.
void assistantLines(Team t, {int round = 0}) {
  final picked = autoPlan(t, round: round);
  t.plan = GamePlan(
    forwardLines: picked.forwardLines,
    defensePairs: picked.defensePairs,
    goalies: picked.goalies,
    powerPlay: picked.powerPlay,
    penaltyKill: picked.penaltyKill,
    roles: picked.roles,
    shootout: picked.shootout,
    tactics: t.plan.tactics,
    automation: t.plan.automation,
  );
}

/// Sixteen clubs made the way a new league makes them, with their coaching
/// styles. Computer clubs see their own players as their scouts would.
class Field {
  Field(this.secret, this.teams, this.vault);
  final String secret;
  final List<Team> teams;
  final RatingsVault vault;

  factory Field.make(String secret, {Sight bots = Sight.scouted}) {
    final g = generateLeague(secret, 16, salaryCap: 104000);
    final rng = Rng.keyed(secret, 'coaches');
    for (final team in g.teams) {
      final t = team.plan.tactics;
      t.offense = rng.pick(OffenseSystem.values);
      t.defense = rng.pick(DefenseSystem.values);
      t.pressure = rng.range(2, 4);
      t.physicality = rng.range(1, 3);
      t.usage = rng.pick(LineUsage.values);
    }
    for (final t in g.teams) {
      setSight(secret, t, g.vault, bots);
      assistantLines(t);
    }
    return Field(secret, g.teams, g.vault);
  }
}

/// The settings a club starts every test with unless the test changes them.
Tactics plainTactics() => Tactics()
  ..offense = OffenseSystem.balanced
  ..defense = DefenseSystem.zone
  ..pressure = 3
  ..physicality = 2
  ..usage = LineUsage.balanced
  ..shadowLine = null
  ..pullGoalieAt = 90;

void setTactics(Team t, Tactics tactics) {
  final c = t.plan.tactics;
  c
    ..offense = tactics.offense
    ..defense = tactics.defense
    ..pressure = tactics.pressure
    ..physicality = tactics.physicality
    ..usage = tactics.usage
    ..shadowLine = tactics.shadowLine
    ..pullGoalieAt = tactics.pullGoalieAt;
}

// ----------------------------------------------------------------- line picking

final Map<String, int> _scores = {};

/// The line score out of 10 that the lines screen shows for [unit].
int lineScore(List<Player> unit, LineSlot slot) {
  final oop = slot.defense
      ? 0
      : playersOutOfPosition([for (final p in unit) p.position]);
  final key = StringBuffer('${slot.defense ? 'd' : 'f'}${slot.index}:$oop');
  var players = 0;
  for (final p in unit) {
    key.write(',${p.role.index}/${p.secondRole?.index ?? ''}');
    if (p.traits.contains(Trait.teamPlayer)) players++;
  }
  key.write(';$players');
  return _scores.putIfAbsent(
      key.toString(),
      () => synergyFor(
            unit.map((p) => p.role),
            slot: slot,
            teamPlayers: players,
            duals: [
              for (final p in unit)
                if (p.secondRole != null) (p.role, p.secondRole!)
            ],
            outOfPosition: oop,
          ).rating);
}

/// How much ice each line and pair gets when all three roll, times three.
const _forwardWeight = [1.08, 1.02, .90];
const _pairWeight = [1.11, 1.02, .87];

/// Arranges [pool] into lines of [size] to make the most of
/// "estimated overall + [fit] points for every point of line score".
List<Player> _arrange(List<Player> pool, int size, bool defense, double fit,
    double Function(Player) value, int restarts) {
  final lines = 3;
  final slots = lines * size;
  final weight = defense ? _pairWeight : _forwardWeight;
  double scoreLine(List<Player> a, int line) {
    final unit = a.sublist(line * size, line * size + size);
    var sum = 0.0;
    for (final p in unit) {
      sum += value(p);
    }
    final slot =
        defense ? LineSlot.pair(line) : LineSlot.forwards(line);
    return weight[line] * (sum + fit * lineScore(unit, slot));
  }

  List<Player>? best;
  var bestScore = double.negativeInfinity;
  final rng = math.Random(pool.length * 31 + size);
  for (var attempt = 0; attempt < restarts; attempt++) {
    final a = [...pool];
    if (attempt > 0) a.shuffle(rng);
    final parts = [for (var l = 0; l < lines; l++) scoreLine(a, l)];
    var improved = true;
    while (improved) {
      improved = false;
      for (var i = 0; i < slots; i++) {
        for (var j = i + 1; j < a.length; j++) {
          final li = i ~/ size;
          final lj = j < slots ? j ~/ size : -1;
          final t = a[i];
          a[i] = a[j];
          a[j] = t;
          final ni = scoreLine(a, li);
          final nj = lj >= 0 && lj != li ? scoreLine(a, lj) : null;
          final gain = ni -
              parts[li] +
              (nj == null ? 0 : nj - parts[lj]);
          if (gain > 1e-9) {
            parts[li] = ni;
            if (nj != null) parts[lj] = nj;
            improved = true;
          } else {
            a[j] = a[i];
            a[i] = t;
          }
        }
      }
    }
    final total = parts.fold(0.0, (x, y) => x + y);
    if (total > bestScore) {
      bestScore = total;
      best = a;
    }
  }
  return best!.sublist(0, slots);
}

/// Puts [team]'s lines together by hand: the best mix of [value] and line
/// score, with [fit] overall points counted for each point of line score.
/// Those in [rested] sit unless there is nobody else. With [onlyBest], only
/// the nine forwards and six defensemen rated highest are rearranged.
void pickLines(Team team, double fit,
    {double Function(Player)? value,
    Set<String> rested = const {},
    int round = 0,
    bool onlyBest = false,
    int restarts = 3,
    bool pickGoalie = true}) {
  final worth = value ?? (Player p) => p.rank.toDouble();
  List<Player> pool(bool Function(Player) test, int need) {
    final healthy = [
      for (final p in team.roster)
        if (test(p) && p.returnRound <= round) p
    ]..sort((a, b) {
        final c = worth(b).compareTo(worth(a));
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    var ready = [
      for (final p in healthy)
        if (!rested.contains(p.id)) p
    ];
    for (final p in healthy) {
      if (ready.length >= need) break;
      if (!ready.contains(p)) ready.add(p);
    }
    // With too many hurt, they still have to be listed.
    for (final p in team.roster) {
      if (ready.length >= need) break;
      if (test(p) && !ready.contains(p)) ready.add(p);
    }
    if (onlyBest) ready = ready.take(need).toList();
    return ready;
  }

  final forwards = _arrange(pool((p) => p.position.isForward, 9), 3, false,
      fit, worth, restarts);
  final defense = _arrange(pool((p) => p.position == Position.d, 6), 2, true,
      fit, worth, restarts);
  for (var l = 0; l < 3; l++) {
    team.plan.forwardLines[l] = [
      for (var s = 0; s < 3; s++) forwards[l * 3 + s].id
    ];
    team.plan.defensePairs[l] = [
      for (var s = 0; s < 2; s++) defense[l * 2 + s].id
    ];
  }
  if (pickGoalie) {
    final goalies = [
      for (final p in team.roster)
        if (p.position == Position.g) p
    ]..sort((a, b) {
        final healthy =
            (a.returnRound <= round ? 0 : 1) - (b.returnRound <= round ? 0 : 1);
        return healthy != 0 ? healthy : worth(b).compareTo(worth(a));
      });
    team.plan.goalies
      ..clear()
      ..addAll([goalies[0].id, goalies[1].id]);
  }
  team.plan.roles.clear();
  team.plan.shootout.clear();
  fillRoles(team, team.plan);
}

/// The average of the six line scores [team]'s lines screen would show.
double averageScore(Team team) {
  var sum = 0;
  for (var l = 0; l < 3; l++) {
    sum += lineScore(
        [for (final id in team.plan.forwardLines[l]) team.player(id)],
        LineSlot.forwards(l));
    sum += lineScore(
        [for (final id in team.plan.defensePairs[l]) team.player(id)],
        LineSlot.pair(l));
  }
  return sum / 6;
}

/// What a skater or goalie is worth tonight, once tiredness has taken its toll.
/// The tiredness rule is the engine's, in sim/match.dart.
double tonightValue(Player p) {
  final c = p.condition;
  final factor = p.position == Position.g
      ? 1 + (c - goalieUsual) * goalieTiring
      : c >= tiredBelow
          ? 1 - (100 - c) * skaterTiring
          : 1 - (100 - tiredBelow) * skaterTiring -
              (tiredBelow - c) * exhaustedTiring;
  return (p.rank - ratingLift) * factor + ratingLift;
}

// ---------------------------------------------------------------------- matches

/// One regular season game, played to the end.
MatchSim playGame(Team home, Team away, RatingsVault vault, String key,
    {Map<String, double>? wear, int round = 0}) {
  return MatchSim(
    id: key,
    home: home,
    away: away,
    vault: vault,
    rng: Rng.keyed('strategy-lab', key),
    round: round,
    isPlayoff: false,
    wear: wear,
  )..runToEnd();
}

/// Totals over a batch of games, from the subject's side.
class Tally {
  int games = 0;
  int points = 0;
  int wins = 0;
  int diff = 0;
  double fit = 0;
  int fits = 0;

  void add(MatchSim sim, bool home) {
    final mine = home ? sim.home : sim.away;
    final theirs = home ? sim.away : sim.home;
    games++;
    diff += mine.goals - theirs.goals;
    if (mine.goals > theirs.goals) {
      wins++;
      points += 2;
    } else if (sim.wentToOvertime) {
      points += 1;
    }
  }

  void merge(Tally o) {
    games += o.games;
    points += o.points;
    wins += o.wins;
    diff += o.diff;
    fit += o.fit;
    fits += o.fits;
  }

  List<num> toList() => [games, points, wins, diff, fit, fits];
  static Tally fromList(List<num> v) => Tally()
    ..games = v[0].toInt()
    ..points = v[1].toInt()
    ..wins = v[2].toInt()
    ..diff = v[3].toInt()
    ..fit = v[4].toDouble()
    ..fits = v[5].toInt();

  /// Points won as a share of the points there were.
  double get pointsPct => points * 50 / games;
  double get winPct => wins * 100 / games;
  double get goalDiff => diff / games;
}

/// Plays [subject] against every other club in [field], [games] each, home and
/// away in turn, every game fresh. The same keys give the same dice, so two
/// settings are compared like for like.
Tally againstField(Field field, int subject, int games) {
  final tally = Tally();
  final me = field.teams[subject];
  for (var j = 0; j < field.teams.length; j++) {
    if (j == subject) continue;
    final other = field.teams[j];
    for (var g = 0; g < games; g++) {
      final home = g.isEven;
      final sim = playGame(home ? me : other, home ? other : me, field.vault,
          '${field.secret}:$subject:$j:$g');
      tally.add(sim, home);
    }
  }
  return tally;
}

// ------------------------------------------------------------------- statistics

class Estimate {
  Estimate(this.mean, this.half);
  final double mean;

  /// Half the width of a 95% interval.
  final double half;

  static Estimate of(List<double> xs) {
    final n = xs.length;
    final mean = xs.fold(0.0, (a, b) => a + b) / n;
    var squares = 0.0;
    for (final x in xs) {
      squares += (x - mean) * (x - mean);
    }
    final se = n < 2 ? 0.0 : math.sqrt(squares / (n - 1) / n);
    return Estimate(mean, 1.96 * se);
  }

  String signed([int places = 1]) =>
      '${mean >= 0 ? '+' : ''}${mean.toStringAsFixed(places)} '
      '±${half.toStringAsFixed(places)}';
}

// --------------------------------------------------------------------- parallel

/// How many cores a study may use. The live game runs on this PC, so some are
/// always left free.
const workers = 6;

/// Runs [work] for every number below [count], on [workers] cores at once.
Future<List<R>> spread<R>(int count, R Function(int) work,
    {int chunk = 4}) async {
  final out = List<R?>.filled(count, null);
  var next = 0;
  Future<void> run() async {
    while (next < count) {
      final from = next;
      final to = math.min(count, from + chunk);
      next = to;
      final part = await _runChunk(work, from, to);
      out.setRange(from, to, part);
    }
  }

  await Future.wait([for (var i = 0; i < workers; i++) run()]);
  return out.cast<R>();
}

Future<List<R>> _runChunk<R>(R Function(int) work, int from, int to) =>
    Isolate.run(() => [for (var i = from; i < to; i++) work(i)]);

// ------------------------------------------------------------------ one season

/// How a club is run over a season, in the quick season model.
class Style {
  Style({
    this.rest = tiredBelow,
    this.rotate = 4,
    this.usage = LineUsage.balanced,
    this.fit,
    this.everyGame = false,
    this.tonightAware = false,
    this.sitBelow = 0,
    this.goalieByTonight = false,
    this.tactics,
  });

  /// The automation settings: rest tired skaters below this, and start the
  /// backup after this many straight starts.
  final int rest;
  final int rotate;
  final LineUsage usage;

  /// Null leaves the assistant coach's lines. Otherwise lines are put together
  /// by hand, counting this many overall points per point of line score.
  final double? fit;

  /// Rebuild the lines before every game.
  final bool everyGame;

  /// When rebuilding, judge players as tired as they are tonight.
  final bool tonightAware;

  /// When rebuilding, sit skaters below this condition.
  final int sitBelow;

  /// Start whichever goalie is better tonight, tiredness counted.
  final bool goalieByTonight;

  final Tactics? tactics;
}

class SeasonLine {
  SeasonLine(this.points, this.diff, this.injuries, this.condition);
  final int points;
  final int diff;
  final int injuries;

  /// Average condition of the skaters who dressed, at faceoff.
  final double condition;
  List<num> toList() => [points, diff, injuries, condition];
}

const seasonGames = 22;

/// Minutes a skater plays in each line and pair when all three roll, measured
/// from the engine. Used to tire out the clubs the subject is not playing.
const _forwardMinutes = [21.7, 20.4, 16.7];
const _pairMinutes = [23.3, 21.7, 14.7];

bool _swapGoalies(Team t, int round) {
  final saved = t.playingPlan;
  final limit = saved.automation.rotateGoalieAfter;
  final starter = t.player(saved.goalies[0]);
  if (limit > 0 && starter.consecutiveStarts >= limit) return true;
  final rest = saved.automation.restBelowCondition;
  final backup = t.player(saved.goalies[1]);
  return rest > 0 &&
      starter.condition < goalieRestBelow &&
      backup.condition > starter.condition &&
      backup.returnRound <= round;
}

void _endStarts(Team t, String starter) {
  for (final p in t.roster) {
    if (p.position == Position.g) {
      p.consecutiveStarts = p.id == starter ? p.consecutiveStarts + 1 : 0;
    }
  }
}

/// A season of [seasonGames] for one club, with tiredness, injuries and goalie
/// rotation carried from game to game as the league does it. Every club has a
/// two star coach, trainer and doctor, about what computer clubs hire. Clubs
/// the subject is not playing are tired out without playing their games.
SeasonLine playSeason(String secret, int subject, Style style,
    {Sight sight = Sight.scouted,
    Sight bots = Sight.scouted,
    List<int> staff = const [2, 2, 2],
    int training = 1,
    int medical = 1}) {
  final field = Field.make(secret, bots: bots);
  final me = field.teams[subject];
  for (final t in field.teams) {
    for (final role in StaffRole.values) {
      final stars = t == me ? staff[role.index] : 2;
      if (stars > 0) {
        t.operations.staff[role] =
            StaffMember('${t.id}-${role.name}', 'Staff', role, stars);
      }
    }
  }
  setSight(secret, me, field.vault, sight);
  assistantLines(me);
  me.operations.levels[Facility.training] = training;
  me.operations.levels[Facility.medical] = medical;
  setTactics(me, style.tactics ?? plainTactics());
  me.plan.tactics.usage = style.usage;
  me.plan.automation
    ..restBelowCondition = style.rest
    ..rotateGoalieAfter = style.rotate;
  if (style.fit != null) pickLines(me, style.fit!);

  final rng = Rng.keyed(secret, 'lab-schedule:$subject');
  final others = [
    for (var j = 0; j < 16; j++)
      if (j != subject) j
  ];
  final first = [...others];
  final again = [...others];
  rng.shuffle(first);
  rng.shuffle(again);
  final opponents = [...first, ...again.take(seasonGames - first.length)];

  var points = 0, diff = 0, injuries = 0;
  var conditionSum = 0.0, conditionCount = 0;
  for (var r = 0; r < seasonGames; r++) {
    if (r > 0) {
      for (final t in field.teams) {
        for (final p in t.roster) {
          p.condition = math.min(100,
              p.condition + recoveryPerGame + t.operations.recoveryBonus);
        }
      }
    }
    if (r % 5 == 0 && r > 0) {
      for (final t in field.teams) {
        if (t != me) assistantLines(t, round: r);
      }
    }
    // A manager who has not picked lines gets the assistant's latest before
    // every game, as a new club does in the league.
    if (style.fit == null && !style.everyGame && r > 0) {
      assistantLines(me, round: r);
    }
    if (style.everyGame) {
      final sit = {
        for (final p in me.roster)
          if (p.position != Position.g && p.condition < style.sitBelow) p.id
      };
      pickLines(me, style.fit ?? 0,
          value: style.tonightAware ? tonightValue : null,
          rested: sit,
          round: r,
          restarts: 1,
          pickGoalie: !style.goalieByTonight);
    }
    if (style.goalieByTonight) {
      final goalies = [
        for (final p in me.roster)
          if (p.position == Position.g) p
      ]..sort((a, b) {
          final healthy =
              (a.returnRound <= r ? 0 : 1) - (b.returnRound <= r ? 0 : 1);
          return healthy != 0
              ? healthy
              : tonightValue(b).compareTo(tonightValue(a));
        });
      me.plan.goalies
        ..clear()
        ..addAll([goalies[0].id, goalies[1].id]);
    }

    final opponent = field.teams[opponents[r]];
    final home = r.isEven;
    final h = home ? me : opponent;
    final a = home ? opponent : me;
    final key = '$secret:s$subject:r$r';
    final wear = {
      ...wearFactors(secret, key, h.id, h.roster),
      ...wearFactors(secret, key, a.id, a.roster),
    };
    final sim = MatchSim(
      id: key,
      home: h,
      away: a,
      vault: field.vault,
      rng: Rng.keyed('strategy-lab', key),
      round: r,
      isPlayoff: false,
      wear: wear,
      homeSwapGoalies: _swapGoalies(h, r),
      awaySwapGoalies: _swapGoalies(a, r),
    );
    // Condition at faceoff of those about to play.
    final mine = home ? sim.home : sim.away;
    for (final id in mine.lineup.dressed) {
      final p = me.player(id);
      if (p.position == Position.g) continue;
      conditionSum += p.condition;
      conditionCount++;
    }
    sim.runToEnd();

    final scored = (home ? sim.home : sim.away).goals;
    final allowed = (home ? sim.away : sim.home).goals;
    diff += scored - allowed;
    if (scored > allowed) {
      points += 2;
    } else if (sim.wentToOvertime) {
      points += 1;
    }

    for (final side in [sim.home, sim.away]) {
      final t = side.team;
      final starter = sim.startingGoalies[identical(side, sim.home) ? 0 : 1];
      for (final p in t.roster) {
        final line = sim.stats[p.id];
        if (line != null) {
          if (p.position == Position.g) {
            p.condition = math.max(
                0, p.condition - line.toiSeconds / 3600 * goalieWear);
          } else {
            final w = (p.role == Role.ironManD ? ironManTiring : 1.0) *
                (wear[p.id] ?? 1.0);
            p.condition =
                math.max(0, p.condition - line.toiSeconds / 60 * .78 * w);
          }
        }
        final out = sim.injuries[p.id];
        if (out != null) {
          p.returnRound = r + 1 + out;
          if (t == me) injuries++;
        }
      }
      _endStarts(t, starter);
    }

    // Everyone else's night, without playing it out.
    for (final t in field.teams) {
      if (t == me || t == opponent) continue;
      final swap = _swapGoalies(t, r);
      final lineup = resolveLineup(t, t.plan, unavailableFor(t, r),
          swapGoalies: swap);
      final tired = wearFactors(secret, '$key:${t.id}', t.id, t.roster);
      void play(String id, double minutes) {
        final p = t.player(id);
        final w = (p.role == Role.ironManD ? ironManTiring : 1.0) *
            (tired[id] ?? 1.0);
        p.condition = math.max(0, p.condition - minutes * .78 * w);
      }

      for (var l = 0; l < 3; l++) {
        for (final id in lineup.plan.forwardLines[l]) {
          play(id, _forwardMinutes[l]);
        }
        for (final id in lineup.plan.defensePairs[l]) {
          play(id, _pairMinutes[l]);
        }
      }
      final g = t.player(lineup.plan.goalies[0]);
      g.condition = math.max(0, g.condition - goalieWear);
      _endStarts(t, g.id);
    }
  }
  return SeasonLine(points, diff, injuries,
      conditionCount == 0 ? 100 : conditionSum / conditionCount);
}
