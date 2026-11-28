// ignore_for_file: avoid_print
/// Per-game experiments on lines, role fit, team roles and the starting goalie.
/// Every condition starts from the same standard tactics, so the only change is
/// the one named. Each club is paired with its own unchanged self.
///
/// Run from the project root:
///   dart run docs/strategy-sims/lines_sims.dart <condition> [gamesPerOpponent]
import 'dart:io';

import 'package:hockey_core/src/line_jobs.dart';
import 'package:hockey_core/src/models/player.dart';
import 'package:hockey_core/src/models/team.dart';
import 'package:hockey_core/src/rng.dart';
import 'package:hockey_core/src/synergy.dart';

import 'common.dart';
import 'tactics_sims.dart' show standard;

/// The on-ice score for one forward line [fwd] with pair [def], as the engine
/// judges it at even strength. Team Player traits are left out because only a
/// manager's own scouts could hint at them.
double _shiftScore(List<Player> fwd, List<Player> def, int i, int j) {
  final skaters = [...fwd, ...def];
  final roles = [for (final p in skaters) p.role];
  final duals = [
    for (final p in skaters)
      if (p.secondRole != null) (p.role, p.secondRole!)
  ];
  var outOfPos = 0;
  for (var s = 0; s < 3; s++) {
    if (fwd[s].position != lineSpots[s]) outOfPos++;
  }
  return synergyScore(roles, duals: duals) +
      .3 *
          (lineJobScore(LineSlot.forwards(i), [for (final p in fwd) p.role]) +
              lineJobScore(LineSlot.pair(j), [for (final p in def) p.role])) -
      outOfPositionPenalty * outOfPos;
}

/// Average on-ice score over all nine line-and-pair combinations.
double _layoutScore(List<List<Player>> lines, List<List<Player>> pairs) {
  var total = 0.0;
  for (var i = 0; i < 3; i++) {
    for (var j = 0; j < 3; j++) {
      total += _shiftScore(lines[i], pairs[j], i, j);
    }
  }
  return total / 9;
}

/// Writes a layout into the plan: [lines] are three lines of three in spot order.
void _write(Team t, List<List<Player>> lines, List<List<Player>> pairs) {
  for (var i = 0; i < 3; i++) {
    for (var s = 0; s < 3; s++) {
      t.plan.forwardLines[i][s] = lines[i][s].id;
    }
  }
  for (var j = 0; j < 3; j++) {
    for (var s = 0; s < 2; s++) {
      t.plan.defensePairs[j][s] = pairs[j][s].id;
    }
  }
}

/// Hill-climbs the dressed lineup over the pools, scoring roles and positions
/// only (never overall). [fwd] and [def] are ordered, with bench players last.
void _climb(Team t, List<Player> fwd, List<Player> def, Rng rng,
    {int iterations = 6000}) {
  List<List<Player>> lines(List<Player> f) =>
      [for (var i = 0; i < 3; i++) f.sublist(i * 3, i * 3 + 3)];
  List<List<Player>> pairs(List<Player> d) =>
      [for (var j = 0; j < 3; j++) d.sublist(j * 2, j * 2 + 2)];

  var f = [...fwd];
  var d = [...def];
  var best = _layoutScore(lines(f), pairs(d));
  final benchF = fwd.length - 9;
  final benchD = def.length - 6;
  for (var it = 0; it < iterations; it++) {
    final nf = [...f];
    final nd = [...d];
    final roll = rng.nextDouble();
    if (roll < .2 && benchF > 0) {
      // Bring a bench forward in.
      final out = rng.nextInt(9);
      final inn = 9 + rng.nextInt(benchF);
      nf[out] = f[inn];
      nf[inn] = f[out];
    } else if (roll < .4 && benchD > 0) {
      // Bring a bench defenseman in.
      final out = rng.nextInt(6);
      final inn = 6 + rng.nextInt(benchD);
      nd[out] = d[inn];
      nd[inn] = d[out];
    } else if (roll < .7) {
      // Swap two dressed forwards.
      final a = rng.nextInt(9), b = rng.nextInt(9);
      final tmp = nf[a];
      nf[a] = nf[b];
      nf[b] = tmp;
    } else {
      // Swap two dressed defensemen.
      final a = rng.nextInt(6), b = rng.nextInt(6);
      final tmp = nd[a];
      nd[a] = nd[b];
      nd[b] = tmp;
    }
    final score = _layoutScore(lines(nf), pairs(nd));
    if (score >= best) {
      best = score;
      f = nf;
      d = nd;
    }
  }
  _write(t, lines(f), pairs(d));
}

List<Player> _byRank(Iterable<Player> ps) =>
    ([...ps]..sort((a, b) => b.rank.compareTo(a.rank)));

void _rankIgnoringPositions(Team t, List<Player> fwd, List<Player> def) {
  _write(
    t,
    [for (var i = 0; i < 3; i++) fwd.sublist(i * 3, i * 3 + 3)],
    [for (var j = 0; j < 3; j++) def.sublist(j * 2, j * 2 + 2)],
  );
}

final conditions = <String, void Function(Team t)>{
  // Sanity check: a change that does nothing must print zero.
  'lines_base': (t) {},
  // Start the backup goalie instead of the starter.
  'goalie_backup_starts': (t) {
    final g = t.plan.goalies;
    final tmp = g[0];
    g[0] = g[1];
    g[1] = tmp;
  },
  // Remove captain, letters, quarterback and anchor.
  'no_team_roles': (t) => t.plan.roles.clear(),
  // Best nine forwards by overall in lines 1 to 3 in order, positions ignored.
  'lines_rank_ignore_position': (t) {
    final fwd = _byRank(t.roster.where((p) => p.position.isForward));
    final def = _byRank(t.roster.where((p) => p.position == Position.d));
    _rankIgnoringPositions(t, fwd.take(9).toList(), def.take(6).toList());
  },
  // Random lines, positions ignored: a floor for comparison.
  'lines_random': (t) {
    final rng = Rng.keyed('lines-random', t.id);
    final fwd = t.roster.where((p) => p.position.isForward).toList();
    final def = t.roster.where((p) => p.position == Position.d).toList();
    rng.shuffle(fwd);
    rng.shuffle(def);
    _rankIgnoringPositions(t, fwd.take(9).toList(), def.take(6).toList());
  },
  // Keep the best nine forwards and six defensemen; arrange them for fit.
  'lines_fit_top': (t) {
    final fwd = _byRank(t.roster.where((p) => p.position.isForward));
    final def = _byRank(t.roster.where((p) => p.position == Position.d));
    _climb(t, fwd.take(9).toList(), def.take(6).toList(),
        Rng.keyed('lines-fit-top', t.id));
  },
  // Any thirteen forwards and nine defensemen, arranged for fit, overall ignored.
  'lines_fit_only': (t) {
    final fwd = t.roster.where((p) => p.position.isForward).toList();
    final def = t.roster.where((p) => p.position == Position.d).toList();
    _climb(t, fwd, def, Rng.keyed('lines-fit-only', t.id));
  },
};

void main(List<String> args) {
  final name = args.isEmpty ? 'lines_base' : args[0];
  final per = args.length > 1 ? int.parse(args[1]) : 10;
  final change = conditions[name];
  if (change == null) {
    print('Unknown condition $name. Known: ${conditions.keys.join(', ')}');
    exit(1);
  }
  final base = pooledGames(per, change: standard);
  final alt = pooledGames(per, change: (t) {
    standard(t);
    change(t);
  });
  print(compare(name, base, alt));
  print(summary('  base', base));
  print(summary('  $name', alt));
}
