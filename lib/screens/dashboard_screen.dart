import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/links.dart';
import '../widgets/start_button.dart';
import '../widgets/team_name.dart';
import 'match_screen.dart';
import 'plan_screen.dart';

/// Who is hurt, how long each will miss, and that a replacement plays for them
/// in the lineup until they are back.
class _InjuryReport extends StatelessWidget {
  const _InjuryReport({
    required this.league,
    required this.injured,
    required this.round,
  });
  final LeagueView league;
  final List<Player> injured;
  final int round;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sorted = [...injured]
      ..sort((a, b) => b.returnRound.compareTo(a.returnRound));
    return Panel(
      title: 'Injury report (${injured.length})',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'A replacement plays for each injured player in the lineup until '
            'they are back.',
            style: theme.textTheme.bodySmall,
          ),
          for (final p in sorted)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${p.name}  ${p.position.code}',
                          style: theme.textTheme.titleSmall),
                      Text(p.injury ?? 'Injured',
                          style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                Text(
                  () {
                    final out = p.returnRound - round;
                    return '$out ${out == 1 ? 'game' : 'games'} out';
                  }(),
                  style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w700),
                ),
              ]),
            ),
          TextButton(
            onPressed: () => openLink(context, 'lines'),
            child: Text(linkLabel('lines')),
          ),
        ],
      ),
    );
  }
}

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
        .where((p) => p.returnRound <= round && p.condition < tiredBelow)
        .toList();

    final offers =
        league.tradeOffers.where((o) => o.toId == team.id).length;
    final openJobs = StaffRole.values.length - team.operations.staff.length;
    // Staff and scouts to sign again before the season.
    final expiring = team.operations.expiring.length;
    // Morale matters only while there is still a deal to make.
    final unhappy = league.phase == SeasonPhase.freeAgency ||
            league.phase == SeasonPhase.finalCuts
        ? const <Player>[]
        : [
            for (final p in team.roster)
              if (p.contract.unsigned && p.morale < 50) p
          ];
    final attention = injured.isNotEmpty ||
        unhappy.isNotEmpty ||
        tired.isNotEmpty ||
        _unsigned(league) > 0 ||
        offers > 0 ||
        openJobs > 0 ||
        expiring > 0 ||
        !team.linesChosen;

    return PageList(children: [
      Panel(
        child: Row(children: [
          TeamBadge(team, size: 44),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TeamName(team,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(
                            color: Theme.of(context).colorScheme.tertiary,
                            fontWeight: FontWeight.w800)),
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
      else if (!league.launched)
        const Panel(title: 'Before the league starts', child: LeagueLobby())
      else if (league.phase == SeasonPhase.draft)
        Panel(
          // A new league's starting draft comes before any champion.
          title: league.draft?.starting ?? false ? 'Starting draft' : 'Draft day',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (league.draft?.starting ?? false)
                const Text('Before the first season, every club drafts in a '
                    'snake: one pick each round, and every other round runs '
                    'the other way.')
              else
                Wrap(children: [
                  ClubNameText(league.champions.last.teamName),
                  const Text(' won the title.'),
                ]),
              const SizedBox(height: 4),
              if (!league.drafting) ...[
                Prompt(
                    'Left alone, the draft starts in '
                    '${formatWait(league.nextSeasonStartMs - league.worldMs)}.',
                    link: 'draft'),
                const SizedBox(height: 8),
                const StartButton(label: 'Start the draft'),
              ] else
                Prompt(
                  league.draft!.onClock == team.id
                      ? 'You are on the clock. Make your pick within '
                          '${formatWait(league.nextSeasonStartMs - league.worldMs)}.'
                      : 'The draft is under way.',
                  link: 'draft',
                  urgent: league.draft!.onClock == team.id,
                ),
            ],
          ),
        )
      else if (league.phase == SeasonPhase.finalCuts)
        Panel(
          title: 'Final cuts',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Prompt(
                payroll(team) > league.config.salaryCap
                    ? 'You are ${formatMoney(payroll(team) - league.config.salaryCap)} '
                        'over the salary cap. Cut or trade to get under.'
                    : 'You are under the salary cap.',
                link: 'contracts',
                urgent: payroll(team) > league.config.salaryCap,
              ),
              Text('At the deadline, in '
                  '${formatWait(league.nextSeasonStartMs - league.worldMs)}, '
                  'any club still over has players cut for it.'),
              if (payroll(team) <= league.config.salaryCap) ...[
                const SizedBox(height: 8),
                StartButton(label: 'Start season ${league.season + 1}'),
              ],
            ],
          ),
        )
      else if (league.phase == SeasonPhase.freeAgency)
        Panel(
          title: 'Free agency',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Prompt(
                  'Free agents on the market: ${league.freeAgents.length}. '
                  'Your bids: ${league.bids.length}.',
                  link: 'freeAgency'),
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
              Wrap(children: [
                ClubNameText(league.champions.last.teamName),
                Text(' won the title. Re-sign your players in Management. Left '
                    'alone, free agency opens in '
                    '${formatWait(league.nextSeasonStartMs - league.worldMs)}.'),
              ]),
              if (_leaving(team).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Prompt(
                    'Last chance: ${_leaving(team).map((p) => p.shortName).join(', ')} '
                    'will leave when free agency opens.',
                    link: 'contracts',
                    urgent: true,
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
      if (injured.isNotEmpty)
        _InjuryReport(league: league, injured: injured, round: round),
      if (attention)
        Panel(
          title: 'Needs attention',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (offers > 0)
                Prompt('Trade offers waiting for you: $offers.',
                    link: 'trades'),
              if (!league.userTeam.linesChosen)
                const Prompt(
                    'Your lines are not set yet: everyone is on the bench.',
                    link: 'lines',
                    urgent: true),
              if (openJobs > 0)
                Prompt('Open jobs on your staff: $openJobs.', link: 'staff'),
              if (expiring > 0)
                Prompt(
                    'Staff and scout contracts that are up: $expiring. '
                    'Re-sign them before the season, or they leave.',
                    link: 'staff',
                    urgent: true),
              if (unhappy.isNotEmpty)
                Prompt(
                    'Unhappy and unsigned: ${[
                      for (final p in unhappy)
                        '${p.shortName}${p.refusesToResign ? ' (wants out)' : ''}'
                    ].join(', ')}.',
                    link: 'contracts'),
              if (_unsigned(league) > 0)
                Prompt(
                    'Unsigned after this season: ${unsignedPlayers(team)} '
                    'player${unsignedPlayers(team) == 1 ? '' : 's'}.',
                    link: 'contracts'),
              for (final p in tired)
                Row(children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('${p.shortName} is tired'),
                        ConditionBar(p.condition, width: 60),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => openLink(context, 'lines'),
                    child: Text(linkLabel('lines')),
                  ),
                ]),
            ],
          ),
        ),
      if (league.reviews.firstOrNull case final review?)
        Panel(
          title: 'Last game: ${review.title}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(review.headline),
              for (final line in [
                ...review.stories.take(1),
                ...review.good.take(1),
                ...review.improve.take(1),
              ])
                Text('•  $line', style: Theme.of(context).textTheme.bodySmall),
              TextButton(
                onPressed: () => openLink(context, 'game:${review.fixtureId}'),
                child: Text(linkLabel('game')),
              ),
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
    ]);
  }

  /// Players who can still be re-signed. Nobody can during free agency.
  int _unsigned(LeagueView league) => league.phase == SeasonPhase.freeAgency ||
          league.phase == SeasonPhase.finalCuts
      ? 0
      : unsignedPlayers(league.userTeam);

  /// Players certain to go: marked to leave, or unsigned with nothing to
  /// re-sign them.
  List<Player> _leaving(Team team) => [
        for (final p in team.roster)
          if (p.contract.unsigned &&
              (p.contract.letGo ||
                  p.refusesToResign ||
                  !team.plan.automation.autoResign))
            p
      ];

  String _withRecord(Team t) =>
      '${t.name} (${t.record.wins}-${t.record.losses}-${t.record.otLosses})';
}
