// Management > Finances: this year's budget, and next year's as things stand.
import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';

class _Amounts extends StatelessWidget {
  const _Amounts(this.rows, {required this.total});
  final List<(String, int)> rows;
  final (String, int) total;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, int amount, [TextStyle? style]) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(label, style: style)),
            Text(formatMoney(amount), style: style),
          ]),
        );
    return Column(children: [
      for (final (label, amount) in rows) row(label, amount),
      const Divider(),
      row(total.$1, total.$2, Theme.of(context).textTheme.titleSmall),
    ]);
  }
}

class FinancesTab extends StatelessWidget {
  const FinancesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final team = league.userTeam;
    final ops = team.operations;
    final cap = league.config.salaryCap;
    final note = Theme.of(context).textTheme.bodySmall;

    return PageList(children: [
      Panel(
        title: 'This year\'s budget',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Amounts(
              [
                ('Budget', ops.allowance),
                ('Staff wages', -ops.wagesSpent),
                ('Facility upgrades', -ops.upgradeSpent),
              ],
              total: ('Left to spend', ops.left),
            ),
            Text(
              'Pays for staff and facilities. What you do not spend does not '
              'carry over. A new year starts when free agency opens.',
              style: note,
            ),
          ],
        ),
      ),
      Panel(
        title: 'Player salaries',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Amounts(
              [
                ('Salary cap', cap),
                ('Salaries', -(payroll(team) - deadMoney(team))),
                ('Cut players', -deadMoney(team)),
              ],
              total: ('Cap room', cap - payroll(team)),
            ),
            Text('Salaries are paid separately and never come out of your '
                'budget.', style: note),
          ],
        ),
      ),
      _NextBudget(league: league),
    ]);
  }
}

class _NextBudget extends StatelessWidget {
  const _NextBudget({required this.league});
  final LeagueView league;

  @override
  Widget build(BuildContext context) {
    final note = Theme.of(context).textTheme.bodySmall;
    // Once the new year has begun, the next one waits on a new season.
    if (league.phase == SeasonPhase.freeAgency ||
        league.phase == SeasonPhase.finalCuts) {
      return const Panel(
        title: 'Next year\'s budget',
        child: Text('Decided by how the coming season goes.'),
      );
    }
    final team = league.userTeam;
    final arena = (team.operations.level(Facility.arena) - 1) *
        arenaBonusPerLevel;
    final rank =
        league.standings().indexWhere((t) => t.id == team.id) + 1;
    final finish = nextAllowance(
            rank: rank,
            teamCount: league.teams.length,
            seriesWon: 0,
            champion: false,
            arenaLevel: 1) -
        baseAllowance;
    final total = league.projectedAllowance;
    final played = league.teams.any((t) => t.record.gp > 0);

    return Panel(
      title: 'Next year\'s budget, so far',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Amounts(
            [
              ('Every club gets', baseAllowance),
              if (played) ('For finishing ${ordinal(rank)}', finish),
              ('For playoff success', total - baseAllowance - finish - arena),
              ('From your arena', arena),
            ],
            total: (
              'If the season ended now',
              played ? total : total - finish
            ),
          ),
          Text(
            'A higher place in the regular season pays more, up to '
            '${formatMoney(2000)}. Each playoff series won adds '
            '${formatMoney(500)}, and the title another ${formatMoney(500)}.',
            style: note,
          ),
        ],
      ),
    );
  }
}
