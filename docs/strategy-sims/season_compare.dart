// ignore_for_file: avoid_print
/// Pairs two season_sims.dart CSV files by seed and prints the difference.
///
/// Run from the project root:
///   dart run docs/strategy-sims/season_compare.dart base.csv other.csv
import 'dart:io';
import 'dart:math' as math;

List<List<num>> _read(String path) {
  final lines = File(path).readAsLinesSync().skip(1).where((l) => l.trim().isNotEmpty);
  return [
    for (final l in lines)
      [for (final v in l.split(',')) num.parse(v)]
  ];
}

// Columns: seed,points,wins,gf,ga,goalieShots,goalieGoals,backupStarts
(double, double) _meanSe(List<double> xs) {
  final n = xs.length;
  final mean = xs.reduce((a, b) => a + b) / n;
  final sd = math.sqrt(xs.fold(0.0, (a, b) => a + (b - mean) * (b - mean)) / (n - 1));
  return (mean, sd / math.sqrt(n));
}

void main(List<String> args) {
  final base = _read(args[0]);
  final alt = _read(args[1]);
  final bySeed = {for (final r in base) r[0]: r};
  final pairs = [
    for (final r in alt)
      if (bySeed[r[0]] != null) (bySeed[r[0]]!, r)
  ];
  final n = pairs.length;

  void report(String label, double Function((List<num>, List<num>)) f) {
    final d = [for (final p in pairs) f(p)];
    final (m, se) = _meanSe(d);
    print('$label: ${m.toStringAsFixed(3)} ± ${(1.96 * se).toStringAsFixed(3)}');
  }

  print('Seasons paired: $n');
  final baseAvgPts = pairs.map((p) => p.$1[1].toDouble()).reduce((a, b) => a + b) / n;
  print('Base average points: ${baseAvgPts.toStringAsFixed(2)} of 30');
  report('Points change per season', (p) => p.$2[1] - p.$1[1].toDouble());
  report('Win change (percentage points)',
      (p) => (p.$2[2] - p.$1[2]) * 100 / 15);
  report('Goal differential change per game',
      (p) => ((p.$2[3] - p.$2[4]) - (p.$1[3] - p.$1[4])) / 15);
  report('Save % change (points)', (p) {
    final altSave = 1 - p.$2[6] / p.$2[5];
    final baseSave = 1 - p.$1[6] / p.$1[5];
    return (altSave - baseSave) * 100;
  });
  report('Backup-goalie starts change per season',
      (p) => p.$2[7] - p.$1[7].toDouble());
}
