// ignore_for_file: avoid_print
// Checks the quick season model in lab.dart against the full league engine:
// minutes by line, how tired a club on default settings is, and whether a club
// run like the others scores like an average one. From packages/hockey_core:
//   dart run tool/strategy/check_model.dart
import 'package:hockey_core/engine.dart';

import 'lab.dart';

double _mean(Iterable<num> v) => v.fold(0.0, (a, b) => a + b) / v.length;

void main() async {
  // Minutes per line, with all three lines rolling.
  final forward = [0.0, 0.0, 0.0], pair = [0.0, 0.0, 0.0];
  var games = 0;
  var points = 0;
  for (var s = 0; s < 40; s++) {
    final field = Field.make('toi-$s');
    for (var g = 0; g < 8; g++) {
      final home = field.teams[g * 2], away = field.teams[g * 2 + 1];
      home.plan.tactics.usage = LineUsage.balanced;
      away.plan.tactics.usage = LineUsage.balanced;
      final sim = playGame(home, away, field.vault, 'toi-$s-$g');
      points += sim.wentToOvertime ? 3 : 2;
      for (final side in [sim.home, sim.away]) {
        games++;
        for (var l = 0; l < 3; l++) {
          for (final id in side.lineup.plan.forwardLines[l]) {
            forward[l] += (sim.stats[id]?.toiSeconds ?? 0) / 60 / 3;
          }
          for (final id in side.lineup.plan.defensePairs[l]) {
            pair[l] += (sim.stats[id]?.toiSeconds ?? 0) / 60 / 2;
          }
        }
      }
    }
  }
  String show(List<double> v) =>
      v.map((x) => (x / games).toStringAsFixed(1)).join(', ');
  print('minutes by forward line: ${show(forward)}');
  print('minutes by defense pair: ${show(pair)}');
  print('an average club wins ${(points / games * 22).toStringAsFixed(1)} '
      'points in 22 games');

  Future<void> model(String label, SeasonLine Function(int) play) async {
    final rows = await spread(640, (i) => play(i).toList(), chunk: 16);
    print('model, $label: points ${_mean(rows.map((r) => r[0])).toStringAsFixed(1)}, '
        'injuries ${_mean(rows.map((r) => r[2])).toStringAsFixed(1)}, '
        'skater condition ${_mean(rows.map((r) => r[3])).toStringAsFixed(1)}');
  }

  await model('plain tactics, no staff', _noStaff);
  await model('plain tactics, two star staff', _plain);
  await model('own coaching style, two star staff', _ownStyle);

  // The same in the full engine: a new league, one manager who changes nothing.
  final full = await spread(160, _fullSeason, chunk: 1);
  print('full engine: points ${_mean(full.map((r) => r[0])).toStringAsFixed(1)}, '
      'injuries ${_mean(full.map((r) => r[1])).toStringAsFixed(1)}, '
      'skater condition ${_mean(full.map((r) => r[2])).toStringAsFixed(1)}');
}

SeasonLine _noStaff(int i) =>
    playSeason('check-${i ~/ 16}', i % 16, Style(), staff: const [0, 0, 0]);

SeasonLine _plain(int i) => playSeason('check-${i ~/ 16}', i % 16, Style());

SeasonLine _ownStyle(int i) {
  final secret = 'check-${i ~/ 16}';
  final own = Field.make(secret).teams[i % 16].plan.tactics;
  return playSeason(secret, i % 16, Style(tactics: own, usage: own.usage));
}

/// Points, injuries and the average condition of dressed skaters at faceoff for
/// the managed club's first season.
List<num> _fullSeason(int i) {
  final league = League.create(secret: 'check-full-$i')..claim('t0');
  final club = league.team('t0');
  var conditionSum = 0.0, count = 0, injuries = 0;
  while (league.season == 1 && league.phase == SeasonPhase.regular) {
    final next = league.nextStartMs;
    // Open the round, look at who is about to dress, then let it play out.
    if (next != null && next > league.worldMs) {
      league.advanceTo(next);
    }
    final sim = league.liveFixtureFor('t0')?.sim;
    if (sim != null) {
      for (final id in sim.side('t0').lineup.dressed) {
        final p = club.player(id);
        if (p.position == Position.g) continue;
        conditionSum += p.condition;
        count++;
      }
    }
    final before = {for (final p in club.roster) p.id: p.returnRound};
    league.advanceTo(league.worldMs + 5 * minute);
    for (final p in club.roster) {
      if (p.returnRound > (before[p.id] ?? 0)) injuries++;
    }
  }
  return [club.record.points, injuries, conditionSum / count];
}
