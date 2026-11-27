// ignore_for_file: avoid_print
// Reports payrolls, expiring contracts and what happens over several
// offseasons. Run from packages/hockey_core:  dart run tool/contracts.dart
import 'package:hockey_core/engine.dart';

void main() {
  final league = League.create(secret: 'money');
  final cap = league.config.salaryCap;
  String average(Iterable<num> v) =>
      (v.fold<num>(0, (a, b) => a + b) / v.length).toStringAsFixed(0);

  for (var year = 1; year <= 6; year++) {
    final pay = [for (final t in league.teams) payroll(t)]..sort();
    final players = [for (final t in league.teams) ...t.roster];
    final expiring = players.where((p) => p.contract.expiring).toList();
    // What it would cost each club to keep everyone at the asking price.
    final keepAll = [
      for (final t in league.teams)
        nextSeasonMinimum(t) +
            t.roster
                .where((p) => p.contract.unsigned)
                .fold(0, (s, p) => s + p.asking!.salary - minSalary)
    ];
    print('Season ${league.season}: payroll ${formatMoney(pay.first)} to '
        '${formatMoney(pay.last)} (average '
        '${formatMoney(int.parse(average(pay)))}), cap ${formatMoney(cap)}');
    print('  salaries ${formatMoney(int.parse(average(players.map((p) => p.contract.salary))))} '
        'average, top ${formatMoney(players.map((p) => p.contract.salary).reduce((a, b) => a > b ? a : b))}; '
        'overall ${average(players.map((p) => p.overall))} average; '
        '${expiring.length ~/ 16} expiring per club');
    print('  clubs that cannot keep everyone: '
        '${keepAll.where((c) => c > cap).length} of 16');
    while (league.season == year) {
      league.advanceTo(league.worldMs + 18 * hour);
    }
    for (final t in league.teams) {
      if (payroll(t) > cap) print('  OVER THE CAP: ${t.name}');
    }
  }
}
