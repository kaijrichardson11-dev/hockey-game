// Team: the roster and the lines.
import 'package:material_ui/material_ui.dart';
import 'package:hockey_core/hockey_core.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/role_icon.dart';
import 'lines_editor.dart';
import 'player_screen.dart';

class TeamScreen extends StatelessWidget {
  const TeamScreen({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 2,
        child: Column(children: [
          TabBar(tabs: [
            Tab(text: 'Roster'),
            Tab(text: 'Lines'),
          ]),
          Expanded(
            child: TabBarView(
                // Sideways drags move players on the lines tab.
                physics: NeverScrollableScrollPhysics(),
                children: [RosterView(), LinesEditor()]),
          ),
        ]),
      );
}

class RosterView extends StatelessWidget {
  const RosterView({super.key});

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final team = league.userTeam;
    final round = league.currentRound?.index ?? 0;
    Widget status(Player p) => p.returnRound > round
        ? Text('Injured (${p.returnRound - round})',
            style: TextStyle(color: Theme.of(context).colorScheme.error))
        : ConditionBar(p.condition, width: 70);
    List<Player> group(bool Function(Player) test) =>
        team.roster.where(test).toList()
          ..sort((a, b) => b.season.points != a.season.points
              ? b.season.points.compareTo(a.season.points)
              : a.lastName.compareTo(b.lastName));
    final skaters = group((p) => p.position != Position.g);
    final goalies = group((p) => p.position == Position.g);

    return PageList(children: [
      Panel(
        title: 'Skaters',
        child: StatTable(
          leftColumns: 3,
          initialSort: 10,
          columns: const [
            'Player', 'Pos', 'Role', 'OVR', 'Trend', 'Ceiling', 'Age', 'GP', 'G',
            'A', 'P', '+/-', 'PIM',
            'TOI/G', 'Condition',
          ],
          onTap: (i) => openPlayer(context, skaters[i].id, team.id),
          keys: [
            for (final p in skaters)
              [
                p.name, p.position.code, p.role.label,
                p.report?.mid ?? p.overall, null,
                p.report?.futureHigh ?? 0, p.age, p.season.gp,
                p.season.goals, p.season.assists, p.season.points,
                p.season.plusMinus, p.season.pim,
                p.season.gp == 0 ? 0 : p.season.toiSeconds / p.season.gp,
                p.condition,
              ]
          ],
          rows: [
            for (final p in skaters)
              [
                p.name, p.position.code, RoleIcons(p), RatingTag(p),
                TrendIcon(p), CeilingTag(p),
                p.age, p.season.gp,
                p.season.goals, p.season.assists, p.season.points,
                p.season.plusMinus, p.season.pim, p.season.toiPerGame,
                status(p),
              ]
          ],
        ),
      ),
      Panel(
        title: 'Goalies',
        child: StatTable(
          leftColumns: 1,
          columns: const [
            'Player', 'OVR', 'Trend', 'Ceiling', 'Age', 'GP', 'W', 'L', 'SV%',
            'GAA',
            'Condition',
          ],
          onTap: (i) => openPlayer(context, goalies[i].id, team.id),
          keys: [
            for (final p in goalies)
              [
                p.name, p.report?.mid ?? p.overall, null,
                p.report?.futureHigh ?? 0, p.age, p.season.gp,
                p.season.wins, p.season.losses,
                p.season.shotsAgainst == 0 ? 0 : p.season.savePct,
                p.season.toiSeconds == 0 ? 0 : p.season.goalsAgainstAverage,
                p.condition,
              ]
          ],
          rows: [
            for (final p in goalies)
              [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(p.name),
                  const SizedBox(width: 6),
                  RoleIcons(p, size: 18),
                ]),
                RatingTag(p), TrendIcon(p), CeilingTag(p), p.age,
                p.season.gp,
                p.season.wins,
                p.season.losses,
                p.season.shotsAgainst == 0
                    ? '-'
                    : p.season.savePct.toStringAsFixed(3),
                p.season.toiSeconds == 0
                    ? '-'
                    : p.season.goalsAgainstAverage.toStringAsFixed(2),
                status(p),
              ]
          ],
        ),
      ),
    ]);
  }
}

