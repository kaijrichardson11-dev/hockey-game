// ignore_for_file: avoid_print
/// Scouting and draft experiments through the real League engine.
///
/// Each seed plays a season and its draft. The subject club ('t0', claimed as a
/// manager) runs one of three scouting arms, and the draft picks for it are made
/// automatically (a manager who does not pick in time gets the pick made from
/// their scouts' reports, or from public statistics when they have none).
///   none     no scouts: picks come from public statistics
///   scouts1  five one-star scouts
///   scouts5  five five-star scouts
/// The script prints, for the subject's picks, the true overall of each player
/// drafted; for every pick in the league, the average true overall by pick
/// number; and how accurate the subject's scout ranges are at the start of the
/// draft. True overall is the engine's hidden rating, so this is a check the
/// game itself never shows a manager.
///
/// Run from the project root:
///   dart run docs/strategy-sims/draft_sims.dart none 1 200
import 'dart:io';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/models/operations.dart';

void main(List<String> args) {
  final arm = args.isEmpty ? 'none' : args[0];
  final first = args.length > 1 ? int.parse(args[1]) : 1;
  final last = args.length > 2 ? int.parse(args[2]) : 50;
  if (!const {'none', 'scouts1', 'scouts5'}.contains(arm)) {
    stderr.writeln('Arm must be none, scouts1 or scouts5');
    exit(1);
  }

  final subjectPicks = <int>[];
  final leaguePickByNumber = <int, List<int>>{};
  var watched = 0, available = 0, inRange = 0, hired = 0;
  final widths = <int>[];
  final errors = <double>[];

  for (var seed = first; seed <= last; seed++) {
    final league = League.create(secret: 'draft-$seed');
    league.applyCommand({'type': 'claim', 'team': 't0'});
    if (arm != 'none') {
      final candidates = league.scoutsFor('t0');
      candidates.sort((a, b) => arm == 'scouts5'
          ? b.stars.compareTo(a.stars)
          : a.stars.compareTo(b.stars));
      for (final s in candidates.take(5)) {
        try {
          league.applyCommand({
            'type': 'hireScout',
            'team': 't0',
            'candidate': s.id,
          });
          hired++;
        } catch (_) {
          // Not enough budget for this scout: hire the next one instead.
        }
      }
    }

    var guard = 0;
    while (league.phase != SeasonPhase.draft && guard++ < 400) {
      league.advanceTo(league.worldMs + 18 * hour);
    }
    // Scout ranges at the start of the draft, for the prospects still available.
    for (final p in league.available) {
      available++;
      final r = league.reportOn('t0', p.player);
      if (r == null) continue;
      watched++;
      widths.add(r.high - r.low);
    }
    final truth = {
      for (final p in league.prospects) p.id: p.player.overall,
    };
    for (final p in league.available) {
      final r = league.reportOn('t0', p.player);
      if (r == null) continue;
      final t = truth[p.id]!;
      if (t >= r.low && t <= r.high) inRange++;
      errors.add(((r.low + r.high) / 2 - t).abs());
    }

    while (league.phase == SeasonPhase.draft && guard++ < 400) {
      league.advanceTo(league.worldMs + 18 * hour);
    }
    final picks = league.draft?.picks ?? const <DraftPick>[];
    final drafted = {
      for (final t in league.teams)
        for (final p in t.prospects) p.id: p.overall,
    };
    for (final pick in picks) {
      final overall = drafted[pick.playerId] ?? truth[pick.playerId];
      if (overall == null) continue;
      leaguePickByNumber.putIfAbsent(pick.number, () => []).add(overall);
      if (pick.teamId == 't0') subjectPicks.add(overall);
    }
  }

  double mean(Iterable<num> xs) =>
      xs.isEmpty ? double.nan : xs.fold<double>(0, (a, b) => a + b) / xs.length;

  print('Arm $arm, seeds $first to $last, scouts hired $hired');
  print('Subject picks: ${subjectPicks.length}, mean true overall '
      '${mean(subjectPicks).toStringAsFixed(2)}');
  print('League picks by pick number (mean true overall, n):');
  final buckets = [
    (1, 1), (2, 4), (5, 8), (9, 16), (17, 24), (25, 32), (33, 40), (41, 48)
  ];
  for (final (lo, hi) in buckets) {
    final xs = [for (var n = lo; n <= hi; n++) ...?leaguePickByNumber[n]];
    print('  picks $lo-$hi: ${mean(xs).toStringAsFixed(2)} (n=${xs.length})');
  }
  print('Scout ranges at the start of the draft: prospects available '
      '$available, watched by subject $watched');
  if (watched > 0) {
    print('  mean range width ${mean(widths).toStringAsFixed(2)} points; '
        'true overall inside the range '
        '${(100 * inRange / watched).toStringAsFixed(1)}%; mean error of the '
        'range midpoint ${mean(errors).toStringAsFixed(2)} points');
  }
}
