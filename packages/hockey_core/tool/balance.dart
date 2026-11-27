// ignore_for_file: avoid_print
// Simulates whole seasons and prints league-wide averages for tuning.
// Run from packages/hockey_core:  dart run tool/balance.dart [seasons]
import 'package:hockey_core/engine.dart';

void main(List<String> args) {
  final seeds = args.isEmpty ? 4 : int.parse(args.first);
  var games = 0, goals = 0, shots = 0, sa = 0, ga = 0, pim = 0, ot = 0, so = 0;
  var ppg = 0, ppc = 0, hits = 0, blocks = 0, injuries = 0, homeWins = 0;
  final topPoints = <int>[], topGoals = <int>[], bestPts = <int>[];
  final worstPts = <int>[];
  final clock = Stopwatch()..start();

  for (var seed = 1; seed <= seeds; seed++) {
    final league = League.create(secret: 'balance-$seed');
    while (league.phase == SeasonPhase.regular) {
      league.advanceTo(league.worldMs + 18 * hour);
    }
    // The final regular round has closed, so these tables are complete.
    for (final r in league.rounds.where((r) => r.label.startsWith('Round '))) {
      for (final f in r.games) {
        final s = f.result!;
        games++;
        goals += s.home.goals + s.away.goals;
        shots += s.home.shotsOnGoal + s.away.shotsOnGoal;
        ppg += s.home.ppGoals + s.away.ppGoals;
        ppc += s.home.ppChances + s.away.ppChances;
        injuries += s.injuries.length;
        if (s.wentToOvertime) ot++;
        if (s.wentToShootout) so++;
        if (s.home.goals > s.away.goals) homeWins++;
        for (final line in s.stats.values) {
          sa += line.shotsAgainst;
          ga += line.goalsAgainst;
          pim += line.pim;
          hits += line.hits;
          blocks += line.blocks;
        }
      }
    }
    topPoints.add(league.leaders((s) => s.points).first.$1.season.points);
    topGoals.add(league.leaders((s) => s.goals).first.$1.season.goals);
    final table = league.standings();
    bestPts.add(table.first.record.points);
    worstPts.add(table.last.record.points);
  }

  String per(int v) => (v / games / 2).toStringAsFixed(2);
  print('Games: $games in ${clock.elapsedMilliseconds} ms');
  print('Per team per game: goals ${per(goals)}, shots ${per(shots)}, '
      'PIM ${per(pim)}, hits ${per(hits)}, blocks ${per(blocks)}, '
      'PP chances ${per(ppc)}');
  print('Save %: ${(1 - ga / sa).toStringAsFixed(3)}');
  print('PP %: ${(ppg * 100 / ppc).toStringAsFixed(1)}');
  print('Overtime: ${(ot * 100 / games).toStringAsFixed(1)}%, '
      'shootout: ${(so * 100 / games).toStringAsFixed(1)}%, '
      'home wins: ${(homeWins * 100 / games).toStringAsFixed(1)}%');
  print('Injuries per game: ${(injuries / games).toStringAsFixed(2)}');
  print('Season leaders: points $topPoints, goals $topGoals');
  print('Standings points: best $bestPts, worst $worstPts');
}
