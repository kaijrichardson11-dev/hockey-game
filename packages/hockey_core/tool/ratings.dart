// ignore_for_file: avoid_print
// Shows how often random lineups reach each fit rating, and how many role
// pairings help or hurt. Run from packages/hockey_core:
//   dart run tool/ratings.dart
import 'dart:math';

import 'package:hockey_core/hockey_core.dart';

void main() {
  final helps = roleCombos.where((c) => c.value > 0).length;
  print('Pairings: $helps help, ${roleCombos.length - helps} hurt');
  final random = Random(1);
  for (final (name, forwards, defense) in const [
    ('Forward line', 3, 0),
    ('Defense pair', 0, 2),
    ('Five skaters', 3, 2),
  ]) {
    const samples = 20000;
    final counts = List.filled(11, 0);
    for (var i = 0; i < samples; i++) {
      final roles = [
        for (var f = 0; f < forwards; f++)
          Role.forwards[random.nextInt(Role.forwards.length)],
        for (var d = 0; d < defense; d++)
          Role.defense[random.nextInt(Role.defense.length)],
      ];
      counts[synergyFor(roles).rating]++;
    }
    String share(int n) => '${(n * 100 / samples).toStringAsFixed(1)}%';
    final high = counts.sublist(7).fold(0, (a, b) => a + b);
    print('$name: 7 or better ${share(high)}, 10 ${share(counts[10])}');
    print('  ${[for (var r = 1; r <= 10; r++) '$r:${share(counts[r])}'].join(' ')}');
  }
}
