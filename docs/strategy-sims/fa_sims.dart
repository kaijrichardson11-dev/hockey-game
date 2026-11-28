// ignore_for_file: avoid_print
/// Free agency experiments through the real League engine. Each seed plays a
/// season, then the subject club ('t0', claimed as a manager) makes sealed bids
/// on the best free agents it is allowed to bid for. A bid's salary is a
/// multiple of the player's hidden asking price, and its length is the asking
/// length moved by 0 or one year. Every bid is checked with the game's own
/// validateBid, so only legal bids are placed. Refused bids are reported too.
///
/// Prints CSV for a range of seeds, so runs can be sharded and then summarised
/// with fa_summary.dart:
///   dart run docs/strategy-sims/fa_sims.dart <firstSeed> <lastSeed> > shard.csv
import 'dart:io';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/models/contract.dart';
import 'package:hockey_core/src/models/player.dart';
import 'package:hockey_core/src/rules.dart';

const multiples = [.95, 1.0, 1.05, 1.10, 1.25];
const yearOffsets = [0, 1, -1];

void main(List<String> args) {
  final first = args.isEmpty ? 1 : int.parse(args[0]);
  final last = args.length > 1 ? int.parse(args[1]) : first;
  print('kind,seed,overall,askSalary,yearOff,mult,bidSalary,won,reason');
  for (var seed = first; seed <= last; seed++) {
    final league = League.create(secret: 'fa-$seed');
    league.applyCommand({'type': 'claim', 'team': 't0'});
    var guard = 0;
    while (league.phase != SeasonPhase.freeAgency && guard++ < 400) {
      league.advanceTo(league.worldMs + 18 * hour);
    }
    final team = league.team('t0');
    final pool = league.freeAgents.take(12).toList();
    final placed = <(Player, String)>[];
    var k = 0;
    for (final p in pool) {
      final ask = p.asking!;
      final mult = multiples[(seed + k) % multiples.length];
      final yearOff = yearOffsets[(seed * 7 + k) % yearOffsets.length];
      final years = (ask.years + yearOff).clamp(1, maxContractYears);
      final salary = ((ask.salary * mult) / salaryStep).round() * salaryStep;
      final problem = validateBid(team, league.freeAgents,
          league.bids['t0'] ?? const <String, ContractTerms>{}, p,
          ContractTerms(salary, years), league.config.salaryCap);
      if (problem != null) {
        print('refused,$seed,${p.overall},${ask.salary},$yearOff,$mult,'
            '$salary,0,"${problem.replaceAll(',', ';')}"');
        continue;
      }
      league.applyCommand({
        'type': 'bid',
        'team': 't0',
        'player': p.id,
        'salary': salary,
        'years': years,
      });
      placed.add((p, '${p.overall},${ask.salary},$yearOff,$mult,$salary'));
      k++;
    }
    league.advanceTo(league.worldMs + 18 * hour);
    final signed = {for (final p in league.team('t0').roster) p.id};
    for (final (p, row) in placed) {
      print('bid,$seed,$row,${signed.contains(p.id) ? 1 : 0},');
    }
  }
}
