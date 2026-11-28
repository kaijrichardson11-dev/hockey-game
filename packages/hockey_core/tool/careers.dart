// ignore_for_file: avoid_print
// Follows a league through many seasons to check that ability, ageing and
// morale stay in balance. Run from packages/hockey_core:
//   dart run tool/careers.dart [seasons]
import 'package:hockey_core/engine.dart';

void main(List<String> args) {
  final seasons = args.isEmpty ? 12 : int.parse(args.first);
  for (final secret in ['careers', 'again']) {
    final league = League.create(secret: secret);
    print('--- $secret');
    for (var year = 0; year < seasons; year++) {
      final season = league.season;
      while (!league.phase.betweenSeasons) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      final players = [for (final t in league.teams) ...t.roster];
      final overalls = [for (final p in players) p.overall]..sort();
      final regulars = [
        for (final t in league.teams)
          ...([for (final p in t.roster) p.overall]
                ..sort((a, b) => b - a))
              .take(20)
      ];
      final ages = [for (final p in players) p.age]..sort();
      double mean(List<int> v) => v.fold(0, (a, b) => a + b) / v.length;
      final moods = {
        for (final label in ['Happy', 'Content', 'Unhappy', 'Wants out'])
          label: players.where((p) => moraleLabel(p.morale) == label).length
      };
      final risers = players.where((p) => p.change >= 3).length;
      final fallers = players.where((p) => p.change <= -3).length;
      print('S$season: avg ${mean(overalls).toStringAsFixed(1)} '
          '(top 20 a club ${mean(regulars).toStringAsFixed(1)}), '
          'best ${overalls.last}, 80+ ${overalls.where((o) => o >= 80).length}, '
          'age ${mean(ages).toStringAsFixed(1)} (oldest ${ages.last}, '
          '35+ ${ages.where((a) => a >= 35).length}), '
          'up3 $risers down3 $fallers');
      print('    morale $moods');
      while (league.phase != SeasonPhase.freeAgency) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      // A whole year's change, summer included.
      String spread(Iterable<Player> group) {
        final c = [for (final p in group) p.change]..sort();
        if (c.isEmpty) return '-';
        int at(double q) => c[(q * (c.length - 1)).round()];
        return 'median ${at(.5)}, top tenth ${at(.9)}, best ${c.last}, '
            'worst ${c.first}';
      }

      final everyone = [
        for (final t in league.teams) ...[...t.roster, ...t.prospects]
      ];
      print('    year: up to 22: ${spread(everyone.where((p) => p.age <= 23))}'
          ' | 33 up: ${spread(everyone.where((p) => p.age >= 34))}');
      while (league.season == season) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      for (final t in league.teams) {
        if (payroll(t) > league.config.salaryCap) {
          print('    OVER THE CAP: ${t.name}');
        }
      }
    }
  }
}
