import 'package:material_ui/material_ui.dart';
import 'package:hockey_core/hockey_core.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/role_icon.dart';
import '../widgets/team_name.dart';

/// [teamId] is null for a free agent.
void openPlayer(BuildContext context, String playerId, String? teamId) {
  Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PlayerScreen(playerId: playerId, teamId: teamId)));
}

/// Sends the club's scouts to a player for the next game.
class _ScoutingOrders extends StatelessWidget {
  const _ScoutingOrders(this.player);
  final Player player;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final ops = game.league!.userTeam.operations;
    final theme = Theme.of(context);
    final hired = ops.scouts.isNotEmpty;
    final order = ops.focus.where((f) => f.playerId == player.id).firstOrNull;
    final scout = order == null
        ? null
        : ops.scouts.where((s) => s.id == order.scoutId).firstOrNull;
    final priority = ops.priorities.contains(player.id);
    final queued = order != null || priority;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (order != null)
        Text('Next game: ${order.looks} ${order.looks == 1 ? 'look' : 'looks'} '
            'from ${scout?.name ?? 'a scout'}.'),
      if (priority) const Text('Priority: first in line for the next game.'),
      if (!queued)
        Text(
          hired
              ? 'Your scouts are not watching this player.'
              : 'Hire a scout to watch this player.',
          style: theme.textTheme.bodySmall,
        ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
          onPressed: !hired || order != null
              ? null
              : () => reportOrder(context, game.scoutNow(player.id)),
          icon: const Icon(Icons.visibility),
          label: const Text('Scout now'),
        ),
        OutlinedButton.icon(
          onPressed: !hired || priority
              ? null
              : () => reportOrder(context, game.scoutPriority(player.id)),
          icon: const Icon(Icons.flag_outlined),
          label: const Text('Priority for next game'),
        ),
        if (queued)
          TextButton(
            onPressed: () => reportOrder(context, game.scoutCancel(player.id)),
            child: const Text('Cancel'),
          ),
      ]),
      const SizedBox(height: 6),
      Text(
        'Scout now takes two looks in the next game from your best scout. '
        'Priority only puts this player first in line.',
        style: theme.textTheme.bodySmall,
      ),
    ]);
  }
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
    final started = league.phase != SeasonPhase.freeAgency &&
        league.phase != SeasonPhase.finalCuts;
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
              RatingTag(player, size: 20),
              Text('${player.position.label}  •  Age ${player.age}'),
              RoleIcon(player.role),
              Text('${player.role.label}: ${player.role.description}'),
              if (player.secondRole != null) ...[
                RoleIcon(player.secondRole!),
                Text(
                  'Two skills: ${player.role.label} and '
                  '${player.secondRole!.label}. Rare, and lines get more '
                  'from them.',
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
        Panel(
          title: 'Contract',
          child: Text(team == null
              ? 'Free agent. Earned ${formatMoney(player.previousSalary)} a '
                  'season before.'
              : '${formatMoney(player.contract.salary)} per season, '
            '${player.contract.expiring ? 'last season' : '${player.contract.years} seasons left'}.'
            '${player.contract.extension == null ? '' : ' New deal: ${formatMoney(player.contract.extension!.salary)} for ${player.contract.extension!.years} more.'}',
          ),
        ),
        Panel(
          title: 'Scouting',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ScoutFindings(player),
              const SizedBox(height: 12),
              _ScoutingOrders(player),
            ],
          ),
        ),
        if (mine)
          Panel(
            title: 'In the room',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const Text('Condition  '),
                  ConditionBar(player.condition, width: 150, height: 10),
                ]),
                Text(
                  'Playing wears players down, and tired players play worse. '
                  'They recover between games.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (league.gamesOut(player) > 0)
                  const Text('Currently injured.'),
                Text('Morale: ${moraleLabel(player.morale)}'),
                if (player.contract.movingOn)
                  Text(
                    'Will move on when this contract ends, and will not '
                    're-sign.',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w600),
                  ),
                if (player.wantsTrade)
                  Text(
                    'Has asked to be traded.',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w600),
                  ),
                Text(
                  'Morale changes what a player asks to re-sign, whether they '
                  'will, and whether they ask to be traded. It follows ice '
                  'time, winning, pay and contract talks.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                if (player.traits.isEmpty)
                  const Text('No standout personality traits.'),
                for (final t in player.traits)
                  Text('${t.label}: ${t.description}'),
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
                        season, ClubNameText(club), s.gp, s.wins, s.losses,
                        s.otLosses,
                        s.shotsAgainst == 0 ? '-' : s.savePct.toStringAsFixed(3),
                        s.toiSeconds == 0
                            ? '-'
                            : s.goalsAgainstAverage.toStringAsFixed(2),
                        s.shutouts,
                      ]
                    : [
                        season, ClubNameText(club), s.gp, s.goals, s.assists,
                        s.points, s.shots, s.shootingPct.toStringAsFixed(1),
                        s.plusMinus, s.pim, s.toiPerGame,
                      ]
            ],
          ),
        ),
        const Text(
          'Nobody is told an exact overall: ratings are your scouts\' '
          'estimates. Statistics also depend on ice time, teammates, '
          'opposition and luck.',
        ),
      ]),
    );
  }
}
