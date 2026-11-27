import 'package:material_ui/material_ui.dart';
import 'package:hockey_core/hockey_core.dart';

import '../game_controller.dart';
import '../widgets/common.dart';

/// [teamId] is null for a free agent.
void openPlayer(BuildContext context, String playerId, String? teamId) {
  Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PlayerScreen(playerId: playerId, teamId: teamId)));
}

/// Takes ids, not objects: the league is replaced whenever the server sends a
/// newer one.
class PlayerScreen extends StatelessWidget {
  const PlayerScreen(
      {super.key, required this.playerId, required this.teamId});
  final String playerId;
  final String? teamId;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league;
    if (league == null) return const Scaffold();
    final team = teamId == null ? null : league.team(teamId!);
    final player = team != null
        ? team.maybePlayer(playerId)
        : league.freeAgents.where((p) => p.id == playerId).firstOrNull;
    if (player == null) {
      // Contracts or bidding ran out while this page was open.
      return Scaffold(
        appBar: AppBar(),
        body: Center(
            child: Text(team == null
                ? 'This player is no longer a free agent.'
                : 'This player has left the club.')),
      );
    }
    final mine = team?.id == league.userTeamId;
    final goalie = player.position == Position.g;
    // Between the seasons, the last one is already part of the history.
    final started = league.phase != SeasonPhase.freeAgency;
    final rows = <(String, String, StatLine)>[
      for (final h in player.history) (h.seasonLabel, h.teamName, h.stats),
      if (team != null && started)
        ('Season ${league.season}', team.name, player.season),
      if (team != null && player.playoffs.gp > 0)
        ('S${league.season} playoffs', team.name, player.playoffs),
    ];

    return Scaffold(
      appBar: AppBar(title: Text('#${player.number} ${player.name}')),
      body: PageList(children: [
        Panel(
          child: Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (team != null) TeamBadge(team),
              Text('${player.overall} OVR',
                  style: Theme.of(context).textTheme.headlineSmall),
              Text('${player.position.label}  •  Age ${player.age}'),
              RoleChip(player.role),
              Text('${player.role.label}: ${player.role.description}'),
            ],
          ),
        ),
        Panel(
          title: 'Contract',
          child: Text(team == null
              ? 'Free agent. Wants ${formatMoney(player.asking!.salary)} a '
                  'season. Length wanted, in seasons: ${player.asking!.years}.'
              : '${formatMoney(player.contract.salary)} per season, '
            '${player.contract.expiring ? 'last season' : '${player.contract.years} seasons left'}.'
            '${player.contract.extension == null ? '' : ' New deal: ${formatMoney(player.contract.extension!.salary)} for ${player.contract.extension!.years} more.'}',
          ),
        ),
        if (mine)
          Panel(
            title: 'In the room',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Condition: ${player.conditionLabel}'),
                if (player.injury != null) const Text('Currently injured.'),
                const SizedBox(height: 6),
                Text(player.traits.isEmpty
                    ? 'No standout personality traits.'
                    : 'Traits: ${player.traits.map((t) => t.label).join(', ')}'),
              ],
            ),
          ),
        Panel(
          title: 'Career statistics',
          child: StatTable(
            leftColumns: 2,
            columns: goalie
                ? const ['Season', 'Team', 'GP', 'W', 'L', 'OTL', 'SV%', 'GAA', 'SO']
                : const [
                    'Season', 'Team', 'GP', 'G', 'A', 'P', 'S', 'S%', '+/-',
                    'PIM', 'TOI/G',
                  ],
            rows: [
              for (final (season, club, s) in rows)
                goalie
                    ? [
                        season, club, s.gp, s.wins, s.losses, s.otLosses,
                        s.shotsAgainst == 0 ? '-' : s.savePct.toStringAsFixed(3),
                        s.toiSeconds == 0
                            ? '-'
                            : s.goalsAgainstAverage.toStringAsFixed(2),
                        s.shutouts,
                      ]
                    : [
                        season, club, s.gp, s.goals, s.assists, s.points,
                        s.shots, s.shootingPct.toStringAsFixed(1), s.plusMinus,
                        s.pim, s.toiPerGame,
                      ]
            ],
          ),
        ),
        const Text(
          'Overall is the only ability number shown: the skills behind it stay '
          'hidden. Statistics also depend on ice time, teammates, opposition '
          'and luck.',
        ),
      ]),
    );
  }
}
