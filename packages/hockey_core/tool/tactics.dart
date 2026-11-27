// ignore_for_file: avoid_print
// Checks that tactical systems counter each other as their descriptions claim.
// Prints goals per game for each offense against each defense.
// Run from packages/hockey_core:  dart run tool/tactics.dart [games]
import 'package:hockey_core/src/generator.dart';
import 'package:hockey_core/src/models/team.dart';
import 'package:hockey_core/src/rng.dart';
import 'package:hockey_core/src/sim/match.dart';

void main(List<String> args) {
  final n = args.isEmpty ? 3000 : int.parse(args.first);
  final league = generateLeague('tactics', 16);
  print('offense vs defense   ${DefenseSystem.values.map((d) => d.name.padLeft(10)).join()}');
  for (final off in OffenseSystem.values) {
    final row = StringBuffer(off.name.padRight(20));
    for (final def in DefenseSystem.values) {
      var scored = 0, allowed = 0;
      for (var i = 0; i < n; i++) {
        final a = league.teams[i % 16];
        final b = league.teams[(i + 1 + i ~/ 16 % 15) % 16];
        a.plan.tactics
          ..offense = off
          ..defense = DefenseSystem.zone;
        b.plan.tactics
          ..offense = OffenseSystem.balanced
          ..defense = def;
        final sim = MatchSim(id: 'x$i', home: a, away: b, vault: league.vault,
            rng: Rng.keyed('tactics', 'x$i'), round: 0, isPlayoff: false)
          ..runToEnd();
        scored += sim.home.goals;
        allowed += sim.away.goals;
      }
      row.write('  ${(scored / n).toStringAsFixed(2)}/${(allowed / n).toStringAsFixed(2)}'.padLeft(10).padRight(10));
    }
    print(row);
  }
}
