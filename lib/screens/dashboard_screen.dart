import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/start_button.dart';
import 'match_screen.dart';
import 'plan_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league!;
    final team = league.userTeam;
    final record = team.record;
    final rank = league.standings().indexWhere((t) => t.id == team.id) + 1;
    final mine = game.myGame;
    final live = mine != null && !mine.finished ? mine : null;
    final next = league.nextFixtureFor(team.id);
    final results = league.resultsFor(team.id).take(5).toList();
    final round = league.currentRound?.index ?? 0;
    // With no games left, last season's injuries and tiredness do not matter.
    final squad =
        league.phase.betweenSeasons ? const <Player>[] : team.roster;
    final injured = squad.where((p) => p.returnRound > round).toList();
    final tired = squad
        .where((p) => p.returnRound <= round && p.condition < 70)
        .toList();

    return PageList(children: [
      Panel(
        child: Row(children: [
          TeamBadge(team, size: 44),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(team.name,
                    style: Theme.of(context).textTheme.headlineSmall),
                Text('Season ${league.season}  •  ${league.phase.label}'),
                Text('${record.wins}-${record.losses}-${record.otLosses}, '
                    '${record.points} pts, ${ordinal(rank)} of '
                    '${league.teams.length}'
                    '${team.championships > 0 ? '  •  ${team.championships} title(s)' : ''}'),
              ],
            ),
          ),
        ]),
      ),
      if (live != null)
        Panel(
          title: 'Live now',
          child: InkWell(
            onTap: () => openMatch(context, live.id),
            child: Column(children: [
              Scoreboard(match: live),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => openMatch(context, live.id),
                icon: const Icon(Icons.sports_hockey),
                label: const Text('Watch'),
              ),
            ]),
          ),
        )
      else if (next != null)
        Panel(
          title: 'Next game: ${next.$1.label}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                TeamBadge(league.team(next.$2.awayId), size: 36),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Text('at'),
                ),
                TeamBadge(league.team(next.$2.homeId), size: 36),
              ]),
              const SizedBox(height: 8),
              Text('${_withRecord(league.team(next.$2.awayId))} at '
                  '${_withRecord(league.team(next.$2.homeId))}'),
              const SizedBox(height: 4),
              Text((league.currentRound?.opened ?? false)
                  ? 'Starts when the game in progress ends.'
                  : 'Starts when you say. Left alone, it starts in '
                      '${formatWait(next.$1.startMs - league.worldMs)}.'),
              if (league.ready.isNotEmpty && !league.ready.contains(team.id))
                const Text('Another manager is ready and waiting for you.'),
              if (league.ready.contains(team.id))
                Text('You are ready. Waiting for ${waitingFor(league)}.'),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => openPlan(context, next.$2.id),
                icon: const Icon(Icons.assignment),
                label: const Text('Plan this game'),
              ),
            ],
          ),
        )
      else if (league.phase == SeasonPhase.freeAgency)
        Panel(
          title: 'Free agency',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Free agents on the market: ${league.freeAgents.length}. '
                  'Your bids: ${league.bids.length}. Bid in Management.'),
              const SizedBox(height: 4),
              Text('Left alone, bidding closes and season '
                  '${league.season + 1} gets ready in '
                  '${formatWait(league.nextSeasonStartMs - league.worldMs)}.'),
              const SizedBox(height: 8),
              StartButton(
                  label:
                      'Close bidding and start season ${league.season + 1}'),
            ],
          ),
        )
      else if (league.phase == SeasonPhase.offseason)
        Panel(
          title: 'Offseason',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${league.champions.last.teamName} won the title. '
                  'Re-sign your players in Management. Left alone, free agency '
                  'opens in '
                  '${formatWait(league.nextSeasonStartMs - league.worldMs)}.'),
              if (_leaving(team).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Last chance: ${_leaving(team).map((p) => p.shortName).join(', ')} '
                    'will leave when free agency opens. See Management.',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.error),
                  ),
                ),
              if (team.plan.automation.autoResign &&
                  unsignedPlayers(team) > _leaving(team).length)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Other unsigned players will be re-signed '
                      'automatically if there is cap room.'),
                ),
              const SizedBox(height: 8),
              const StartButton(label: 'Open free agency'),
            ],
          ),
        )
      else
        Panel(
          title: 'No game scheduled',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Your season is over, or your next opponent is not '
                  'yet decided.'),
              const SizedBox(height: 8),
              if (league.currentRound!.opened)
                const Text('Other games are being played.')
              else
                const StartButton(label: 'Play the next round'),
            ],
          ),
        ),
      if (injured.isNotEmpty || tired.isNotEmpty || _unsigned(league) > 0)
        Panel(
          title: 'Needs attention',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_unsigned(league) > 0)
                Text('Unsigned after this season: ${unsignedPlayers(team)} '
                    'player${unsignedPlayers(team) == 1 ? '' : 's'}. '
                    'See Management.'),
              for (final p in injured)
                Text('${p.name} is injured. Games to miss: '
                    '${p.returnRound - round}.'),
              if (tired.isNotEmpty)
                Text('Tired: ${tired.map((p) => p.shortName).join(', ')}.'),
            ],
          ),
        ),
      if (results.isNotEmpty)
        Panel(
          title: 'Recent results',
          child: Column(children: [
            for (final (r, f) in results)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${league.team(f.awayId).name} ${f.awayGoals} at '
                    '${league.team(f.homeId).name} ${f.homeGoals}'),
                subtitle: Text('${r.label}  •  ${f.clockLabel}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openMatch(context, f.id),
              ),
          ]),
        ),
      Panel(
        title: 'Inbox',
        child: league.news.isEmpty
            ? const Text('Nothing new.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in league.news.take(15))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                          '${formatWorldTime(item.timeMs)}  —  ${item.text}'),
                    ),
                ],
              ),
      ),
    ]);
  }

  /// Players who can still be re-signed. Nobody can during free agency.
  int _unsigned(LeagueView league) => league.phase == SeasonPhase.freeAgency
      ? 0
      : unsignedPlayers(league.userTeam);

  /// Players certain to go: marked to leave, or unsigned with nothing to
  /// re-sign them.
  List<Player> _leaving(Team team) => [
        for (final p in team.roster)
          if (p.contract.unsigned &&
              (p.contract.letGo || !team.plan.automation.autoResign))
            p
      ];

  String _withRecord(Team t) =>
      '${t.name} (${t.record.wins}-${t.record.losses}-${t.record.otLosses})';
}
