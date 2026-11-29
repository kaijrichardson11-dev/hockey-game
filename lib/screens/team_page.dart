import 'package:material_ui/material_ui.dart';
import 'package:hockey_core/hockey_core.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/role_icon.dart';
import 'history_panels.dart';
import 'player_screen.dart';

/// Opens a club's page: its record, its totals and its whole roster.
void openTeam(BuildContext context, String teamId) {
  Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TeamPage(teamId: teamId)));
}

/// A club's season totals, from its players' statistics.
class TeamTotals {
  TeamTotals(Team team) {
    for (final p in team.roster) {
      final s = p.season;
      if (p.position == Position.g) {
        shotsAgainst += s.shotsAgainst;
      } else {
        shots += s.shots;
        hits += s.hits;
        blocks += s.blocks;
        faceoffsWon += s.faceoffsWon;
        faceoffsTaken += s.faceoffsTaken;
      }
    }
  }

  int shots = 0;
  int shotsAgainst = 0;
  int hits = 0;
  int blocks = 0;
  int faceoffsWon = 0;
  int faceoffsTaken = 0;

  double get faceoffPct =>
      faceoffsTaken == 0 ? 0 : faceoffsWon * 100 / faceoffsTaken;
}

class TeamPage extends StatelessWidget {
  const TeamPage({super.key, required this.teamId});
  final String teamId;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final team = league.team(teamId);
    final mine = teamId == league.userTeamId;
    final record = team.record;
    final rank = league.standings().indexWhere((t) => t.id == teamId) + 1;
    final totals = TeamTotals(team);
    final theme = Theme.of(context);
    final manager = league.managers[teamId];
    // The best scorers first, then by name.
    final roster = [...team.roster]..sort((a, b) =>
        b.season.points != a.season.points
            ? b.season.points.compareTo(a.season.points)
            : a.lastName.compareTo(b.lastName));
    final round = league.currentRound?.index ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text(team.name)),
      body: PageList(children: [
        Panel(
          child: Row(children: [
            TeamBadge(team, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(team.name, style: theme.textTheme.titleLarge),
                Text(manager == null ? 'Computer club' : 'Managed by $manager'),
                Text('#$rank  •  ${record.wins}-${record.losses}-'
                    '${record.otLosses}  •  ${record.points} points'),
              ]),
            ),
          ]),
        ),
        franchisePanel(context, league, teamId),
        Panel(
          title: 'Team stats',
          child: StatTable(
            leftColumns: 0,
            columns: const [
              'GP', 'GF', 'GA', 'DIFF', 'PP%', 'Shots for', 'Shots against',
              'Hits', 'Blocks', 'FO%',
            ],
            rows: [
              [
                record.gp, record.goalsFor, record.goalsAgainst,
                record.goalDiff, record.ppPct.toStringAsFixed(1),
                totals.shots, totals.shotsAgainst, totals.hits,
                totals.blocks, totals.faceoffPct.toStringAsFixed(1),
              ]
            ],
          ),
        ),
        Panel(
          title: mine ? 'Roster' : 'Roster and our scouts',
          child: StatTable(
            leftColumns: 3,
            initialSort: 10,
            columns: const [
              'Player', 'Pos', 'Role', 'Rating', 'Ceiling', 'Trend', 'Age',
              'GP', 'G', 'A', 'P', '+/-', 'PIM', 'TOI/G', 'Condition',
            ],
            onTap: (i) => openPlayer(context, roster[i].id, team.id),
            keys: [
              for (final p in roster)
                [
                  p.name, p.position.code, p.role.label,
                  p.report?.mid ?? p.overall, null,
                  p.report?.futureHigh ?? 0, p.age, p.season.gp,
                  p.season.goals, p.season.assists, p.season.points,
                  p.season.plusMinus, p.season.pim,
                  p.season.gp == 0 ? 0 : p.season.toiSeconds / p.season.gp,
                  mine ? p.condition : null,
                ]
            ],
            rows: [
              for (final p in roster)
                [
                  p.name, p.position.code,
                  RoleIcons(p),
                  RatingTag(p),
                  CeilingTag(p),
                  TrendIcon(p),
                  p.age,
                  p.season.gp,
                  p.season.goals,
                  p.season.assists,
                  p.season.points,
                  p.season.plusMinus,
                  p.season.pim,
                  p.season.toiPerGame,
                  mine
                      ? (p.returnRound > round
                          ? Text('Injured (${p.returnRound - round})',
                              style: TextStyle(
                                  color: theme.colorScheme.error))
                          : ConditionBar(p.condition, width: 70))
                      : '-',
                ]
            ],
          ),
        ),
        if (!mine)
          Text(
            'Ratings are your scouts\' estimates. Each range narrows as they '
            'watch a player more. The ceiling is the best they may become.',
            style: theme.textTheme.bodySmall,
          ),
      ]),
    );
  }
}
