// ignore_for_file: avoid_print
/// Summarises the CSV written by fa_sims.dart.
///
/// Run from the project root:
///   dart run docs/strategy-sims/fa_summary.dart shard1.csv shard2.csv ...
import 'dart:io';

class _Bid {
  _Bid(this.overall, this.askSalary, this.yearOff, this.mult, this.salary,
      this.won);
  final int overall;
  final int askSalary;
  final int yearOff;
  final double mult;
  final int salary;
  final bool won;
}

String _pct(int won, int n) =>
    n == 0 ? '-' : '${(100 * won / n).toStringAsFixed(1)}%';

void main(List<String> files) {
  final bids = <_Bid>[];
  final refusals = <String, int>{};
  for (final path in files) {
    for (final line in File(path).readAsLinesSync().skip(1)) {
      if (line.trim().isEmpty) continue;
      final f = line.split(',');
      if (f[0] == 'refused') {
        final reason = f.sublist(8).join(',');
        final key = reason.split(' ').take(4).join(' ');
        refusals[key] = (refusals[key] ?? 0) + 1;
      } else if (f[0] == 'bid') {
        bids.add(_Bid(int.parse(f[2]), int.parse(f[3]), int.parse(f[4]),
            double.parse(f[5]), int.parse(f[6]), f[7] == '1'));
      }
    }
  }
  final won = bids.where((b) => b.won).toList();
  print('Bids placed: ${bids.length}, signed: ${won.length}');
  print('Refused bids (by first words of reason):');
  for (final e in refusals.entries) {
    print('  "${e.key}": ${e.value}');
  }
  print('');
  print('Salary as a multiple of the hidden asking price:');
  for (final m in [.95, 1.0, 1.05, 1.10, 1.25]) {
    final g = bids.where((b) => b.mult == m).toList();
    print('  x${m.toStringAsFixed(2)}: bids ${g.length}, signed '
        '${g.where((b) => b.won).length}, win rate '
        '${_pct(g.where((b) => b.won).length, g.length)}');
  }
  print('');
  print('Length compared with the asking length:');
  for (final y in [0, 1, -1]) {
    final g = bids.where((b) => b.yearOff == y).toList();
    final label = y == 0 ? 'asking length' : (y > 0 ? '+1 year' : '-1 year');
    print('  $label: bids ${g.length}, signed ${g.where((b) => b.won).length}, '
        'win rate ${_pct(g.where((b) => b.won).length, g.length)}');
  }
  print('');
  print('By true overall (managers only see scout ranges):');
  for (final band in [
    ('75 and up', 75, 200),
    ('65 to 74', 65, 75),
    ('under 65', 0, 65),
  ]) {
    final g = bids
        .where((b) => b.overall >= band.$2 && b.overall < band.$3)
        .toList();
    print('  ${band.$1}: bids ${g.length}, signed ${g.where((b) => b.won).length}, '
        'win rate ${_pct(g.where((b) => b.won).length, g.length)}');
  }
  final paid = won.fold<int>(0, (a, b) => a + b.salary);
  final asking = won.fold<int>(0, (a, b) => a + b.askSalary);
  print('');
  print('Signed players: paid ${paid}k in total against ${asking}k asking '
      '(ratio ${won.isEmpty ? '-' : (paid / asking).toStringAsFixed(3)})');
}
