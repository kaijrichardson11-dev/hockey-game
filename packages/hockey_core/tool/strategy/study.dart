// ignore_for_file: avoid_print
// First study: how to build lines, and when to rest players. From
// packages/hockey_core:  dart run tool/strategy/study.dart
import 'lab.dart';

/// null: the assistant's lines. Negative: only the best 18, arranged for line
/// score. Otherwise overall points counted per point of line score.
const List<(String, double?)> lineChoices = [
  ('assistant lines (default)', null),
  ('best 18 by estimate, rearranged for line score', -1),
  ('by hand, 1 line point = 1 overall', 1),
  ('by hand, 1 line point = 3 overall', 3),
  ('by hand, 1 line point = 6 overall', 6),
  ('by hand, 1 line point = 12 overall', 12),
  ('line score only, any players', 1000),
];

List<num> _lines(int i, double? fit, Sight sight) {
  final secret = 'lines-${i ~/ 16}';
  final subject = i % 16;
  final field = Field.make(secret);
  final me = field.teams[subject];
  setSight(secret, me, field.vault, sight);
  assistantLines(me);
  setTactics(me, plainTactics());
  if (fit != null) {
    pickLines(me, fit < 0 ? 1000 : fit, onlyBest: fit < 0);
  }
  final t = againstField(field, subject, 4);
  return [t.pointsPct, t.goalDiff, averageScore(me)];
}

final List<(String, Style)> restChoices = [
  ('rest below 50 (default)', Style()),
  ('never rest', Style(rest: 0)),
  ('rest below 30', Style(rest: 30)),
  ('rest below 60', Style(rest: 60)),
  ('rest below 70', Style(rest: 70)),
  ('rest below 80', Style(rest: 80)),
  ('rest below 90', Style(rest: 90)),
  ('hand lines once (3)', Style(fit: 3)),
  (
    'hand lines every game (3), judging tiredness',
    Style(
        fit: 3,
        everyGame: true,
        tonightAware: true,
        goalieByTonight: true,
        rest: 0,
        rotate: 0)
  ),
];

List<num> _season(int i, int choice) =>
    playSeason('rest-${i ~/ 16}', i % 16, restChoices[choice].$2).toList();

double _mean(Iterable<num> v) => v.fold(0.0, (a, b) => a + b) / v.length;

Future<List<List<num>>> _runLines(int c, Sight sight) {
  final fit = lineChoices[c].$2;
  return spread(256, (i) => _lines(i, fit, sight), chunk: 8);
}

Future<List<List<num>>> _runSeason(int c) =>
    spread(640, (i) => _season(i, c), chunk: 16);

void main() async {
  for (final sight in [Sight.rough, Sight.scouted]) {
    print('LINES, own players ${sight.name} '
        '(share of points won, fresh games, 15360 per row)');
    List<List<num>>? base;
    for (var c = 0; c < lineChoices.length; c++) {
      final rows = await _runLines(c, sight);
      base ??= rows;
      final diff = Estimate.of([
        for (var i = 0; i < rows.length; i++)
          (rows[i][0] - base[i][0]).toDouble()
      ]);
      print('  ${lineChoices[c].$1}: ${_mean(rows.map((r) => r[0])).toStringAsFixed(1)}% '
          '(${diff.signed()}), line score '
          '${_mean(rows.map((r) => r[2])).toStringAsFixed(1)}');
    }
  }
  print('SEASONS of 22 games (points; change against the default, 640 each)');
  List<List<num>>? base;
  for (var c = 0; c < restChoices.length; c++) {
    final rows = await _runSeason(c);
    base ??= rows;
    final diff = Estimate.of([
      for (var i = 0; i < rows.length; i++)
        (rows[i][0] - base[i][0]).toDouble()
    ]);
    print('  ${restChoices[c].$1}: ${_mean(rows.map((r) => r[0])).toStringAsFixed(1)} '
        '(${diff.signed()}), injuries ${_mean(rows.map((r) => r[2])).toStringAsFixed(1)}, '
        'condition ${_mean(rows.map((r) => r[3])).toStringAsFixed(0)}');
  }
}
