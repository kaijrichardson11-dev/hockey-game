// The plan for one game: lines, tactics, resting rules, the opponent and starting
// the game.
import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/role_icon.dart';
import '../widgets/links.dart';
import '../widgets/fit_rating.dart';
import '../widgets/start_button.dart';
import '../widgets/tactics_editor.dart';
import '../widgets/team_name.dart';
import 'lines_editor.dart';
import 'match_screen.dart';
import 'player_screen.dart';

void openPlan(BuildContext context, String fixtureId) {
  Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PlanScreen(fixtureId: fixtureId)));
}

/// Everything a manager decides before one game, on one page. Nothing can be
/// changed once the puck drops.
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key, required this.fixtureId});
  final String fixtureId;

  /// From this width the page splits into two columns.
  static const _twoColumns = 900.0;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league;
    if (league == null) return const Scaffold();
    RoundView? round;
    FixtureView? fixture;
    for (final r in league.rounds) {
      for (final f in r.games) {
        if (f.id == fixtureId) (round, fixture) = (r, f);
      }
    }
    if (round == null || fixture == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Game plan')),
        body: const Center(child: Text('That game is no longer scheduled.')),
      );
    }
    if (fixture.started) return _started(context, fixture);

    final home = fixture.homeId == league.userTeamId;
    final opponent = league.team(home ? fixture.awayId : fixture.homeId);
    final waiting = league.currentRound?.opened ?? false;

    final header = _Header(
        round: round, opponent: opponent, home: home, waiting: waiting);
    final lines = _LinesSummary(home: home);
    const tactics = Panel(title: 'Tactics', child: TacticsEditor());
    const automation =
        Panel(title: 'Rest and rotation', child: AutomationEditor());
    final scouting = _Scouting(opponent: opponent);
    final matchup = _Matchup(opponent: opponent);

    return Scaffold(
      appBar: AppBar(title: Text('Game plan: ${round.label}')),
      body: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < _twoColumns) {
          return PageList(
              children: [header, lines, tactics, automation, matchup, scouting]);
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [lines, matchup, scouting],
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [tactics, automation],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      }),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              const Text('Changes save as you make them. The plan locks at '
                  'faceoff.'),
              if (waiting)
                const Text('Your game starts when the one in progress ends.')
              else
                Builder(builder: (context) {
                  final navigator = Navigator.of(context);
                  return StartButton(
                    label: 'Start game',
                    // This screen may already show "locked" by now, so go
                    // through the navigator to reach the game.
                    onStarted: (id) => navigator.pushReplacement(
                        MaterialPageRoute<void>(
                            builder: (_) => MatchScreen(fixtureId: id))),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _started(BuildContext context, FixtureView fixture) => Scaffold(
        appBar: AppBar(title: const Text('Game plan')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                fixture.status == GameStatus.live
                    ? 'The puck has dropped. Your plan is locked.'
                    : 'This game has been played.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                        builder: (_) => MatchScreen(fixtureId: fixtureId))),
                icon: const Icon(Icons.sports_hockey),
                label: Text(fixture.status == GameStatus.live
                    ? 'Watch the game'
                    : 'See the result'),
              ),
            ]),
          ),
        ),
      );
}

String _standing(LeagueView league, Team t) {
  final place = league.standings().indexWhere((s) => s.id == t.id) + 1;
  return '${t.record.wins}-${t.record.losses}-${t.record.otLosses}, '
      '${ordinal(place)}';
}

class _Header extends StatelessWidget {
  const _Header({
    required this.round,
    required this.opponent,
    required this.home,
    required this.waiting,
  });

  final RoundView round;
  final Team opponent;
  final bool home;
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final theme = Theme.of(context);
    Widget club(Team t, String where) => Expanded(
          child: Column(children: [
            TeamBadge(t, size: 56),
            const SizedBox(height: 6),
            TeamName(t,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium),
            Text('$where  •  ${_standing(league, t)}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall),
          ]),
        );

    return Panel(
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          club(league.userTeam, home ? 'Home' : 'Away'),
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Text('vs', style: theme.textTheme.headlineSmall),
          ),
          club(opponent, home ? 'Away' : 'Home'),
        ]),
        const SizedBox(height: 10),
        Text(
          waiting
              ? 'Faces off after the game now in progress.'
              : 'Starts when you say. Left alone, it starts in '
                  '${formatWait(round.startMs - league.worldMs)}.',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall,
        ),
      ]),
    );
  }
}

/// The lineup at a glance, its problems, and the way to change it.
class _LinesSummary extends StatelessWidget {
  const _LinesSummary({required this.home});
  final bool home;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league!;
    final team = league.userTeam;
    final plan = team.plan;
    // What plays the next game: lines set for it alone, or else the usual ones.
    final shown = team.tonight ?? plan;
    final theme = Theme.of(context);

    Widget row(String name, List<String> ids, LineSlot slot) {
      final players = [for (final id in ids) team.player(id)];
      final fit = fitFor(players, slot);
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          SizedBox(width: 52, child: Text(name)),
          Expanded(
            child: Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final p in players)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    RoleIcons(p, size: 18),
                    const SizedBox(width: 3),
                    Text(p.lastName, style: theme.textTheme.bodySmall),
                  ]),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('${fit.rating}/10',
              style: TextStyle(
                  color: ratingColor(fit.rating),
                  fontWeight: FontWeight.bold)),
        ]),
      );
    }

    final dressed = [
      ...shown.forwardLines.expand((l) => l),
      ...shown.defensePairs.expand((l) => l),
      shown.goalies.first,
    ].map(team.player);
    final rest = plan.automation.restBelowCondition;
    final warnings = <String>[
      for (final p in dressed)
        if (league.gamesOut(p) > 0)
          '${p.name} is injured. A replacement will play.'
        else if (p.position != Position.g && rest > 0 && p.condition < rest)
          '${p.name} is tired and will be rested.'
        else if (p.condition < tiredBelow)
          '${p.name} is tired.',
    ];
    final starter = team.player(shown.goalies.first);

    // A new club's lines are still the manager's to build.
    if (!team.linesChosen) {
      return Panel(
        title: 'Your lines',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Everyone is on the bench. Put your lines together before you '
              'start. If the game starts by itself first, your assistant coach '
              'picks them, going by your scouts.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('Lines')),
                          body: const LinesEditor()))),
              icon: const Icon(Icons.edit),
              label: const Text('Edit lines'),
            ),
          ],
        ),
      );
    }

    return Panel(
      title: team.tonight == null ? 'Your lines' : 'Lines for this game',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < shown.forwardLines.length; i++)
            row('Line ${i + 1}', shown.forwardLines[i], LineSlot.forwards(i)),
          for (var i = 0; i < shown.defensePairs.length; i++)
            row('Pair ${i + 1}', shown.defensePairs[i], LineSlot.pair(i)),

          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Goalie: ${starter.name}'),
              ConditionBar(starter.condition, width: 60),
            ],
          ),
          for (final warning in [
            if (GameScope.of(context).emptySlots > 0)
              'Your line changes have empty spots and are not saved. The last '
                  'full lineup, shown here, will play.',
            ...warnings,
          ])
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Prompt(warning, link: 'lines', urgent: true),
            ),
          const SizedBox(height: 10),
          if (team.tonight != null) ...[
            Text(
              'These lines are for this game only. Your usual lines play '
              'again after it.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () => reportOrder(context, game.submitTonight(null)),
              icon: const Icon(Icons.undo),
              label: const Text('Use the usual lines'),
            ),
            const SizedBox(height: 8),
          ],
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('Lines')),
                          body: const LinesEditor()))),
              icon: const Icon(Icons.edit),
              label: const Text('Edit lines'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('Lines for this game')),
                          body: const LinesEditor(tonight: true)))),
              icon: const Icon(Icons.swap_horiz),
              label: Text(team.tonight == null
                  ? 'Change lines for this game'
                  : 'Change them again'),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            home
                ? 'You are at home, so your line matchup works every time.'
                : 'You are away, so your line matchup works about half the '
                    'time.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Scouting extends StatelessWidget {
  const _Scouting({required this.opponent});
  final Team opponent;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final results = league.resultsFor(opponent.id).take(5);
    final form = [
      for (final (_, f) in results)
        () {
          final theirs = f.homeId == opponent.id ? f.homeGoals! : f.awayGoals!;
          final other = f.homeId == opponent.id ? f.awayGoals! : f.homeGoals!;
          return '${theirs > other ? 'W' : 'L'} $theirs-$other';
        }()
    ];

    // Before anyone has played, last season is the only guide.
    final seasonStarted = opponent.roster.any((p) => p.season.gp > 0);
    StatLine stats(Player p) => seasonStarted
        ? p.season
        : p.history.isEmpty
            ? StatLine()
            : p.history.last.stats;
    final scorers = opponent.roster
        .where((p) => p.position != Position.g)
        .toList()
      ..sort((a, b) => stats(b).points != stats(a).points
          ? stats(b).points.compareTo(stats(a).points)
          : stats(b).goals.compareTo(stats(a).goals));
    final threats = scorers.take(5).toList();
    final goalies = opponent.roster
        .where((p) => p.position == Position.g)
        .toList()
      ..sort((a, b) => stats(b).gp.compareTo(stats(a).gp));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: seasonStarted
              ? 'Their top scorers'
              : 'Their top scorers (last season, possibly elsewhere)',
          child: StatTable(
            leftColumns: 2,
            columns: const ['Player', 'Role', 'OVR', 'GP', 'G', 'A', 'P'],
            onTap: (i) => openPlayer(context, threats[i].id, opponent.id),
            rows: [
              for (final p in threats)
                [
                  p.name, RoleIcons(p), RatingTag(p), stats(p).gp, stats(p).goals,
                  stats(p).assists, stats(p).points,
                ]
            ],
          ),
        ),
        Panel(
          title: 'Their goalies and form',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatTable(
                leftColumns: 1,
                columns: const ['Player', 'OVR', 'GP', 'SV%'],
                onTap: (i) => openPlayer(context, goalies[i].id, opponent.id),
                rows: [
                  for (final p in goalies)
                    [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(p.name),
                        const SizedBox(width: 6),
                        RoleIcons(p, size: 18),
                      ]),
                      RatingTag(p),
                      stats(p).gp,
                      stats(p).shotsAgainst == 0
                          ? '-'
                          : stats(p).savePct.toStringAsFixed(3),
                    ]
                ],
              ),
              const SizedBox(height: 8),
              Text(form.isEmpty
                  ? 'No games played yet this season.'
                  : 'Recent: ${form.join('   ')}  (newest first)'),
            ],
          ),
        ),
      ],
    );
  }
}

/// Both clubs side by side: their numbers, what they lean on and what is going
/// on there.
class _Matchup extends StatelessWidget {
  const _Matchup({required this.opponent});
  final Team opponent;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final theme = Theme.of(context);
    final clubs = [league.userTeam, opponent];
    final profiles = [for (final t in clubs) teamProfile(league, t)];

    Widget cell(String text, {bool bold = false, TextStyle? style}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text(text,
              textAlign: TextAlign.center,
              style: style ??
                  TextStyle(fontWeight: bold ? FontWeight.bold : null)),
        );
    Widget value(TeamStat stat) => cell(
        stat.rank == null
            ? stat.value
            : '${stat.value}  (${ordinal(stat.rank!)})',
        bold: (stat.rank ?? 99) <= 4);

    Widget about(int i) => Panel(
          title: i == 0 ? 'Your club' : 'Opponent',
          trailing: TeamName(clubs[i],
              style: theme.textTheme.titleMedium,
              overflow: TextOverflow.ellipsis),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (heading, lines) in [
                ('What they focus on', profiles[i].focus),
                ('Storylines', profiles[i].stories),
              ]) ...[
                Text(i == 0
                    ? heading.replaceFirst('they focus', 'you focus')
                    : heading, style: theme.textTheme.labelLarge),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('•  $line'),
                  ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          title: 'Team stats',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Table(
                columnWidths: const {1: FlexColumnWidth(1.3)},
                defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                children: [
                  TableRow(children: [
                    Center(child: TeamBadge(clubs[0], size: 24)),
                    const SizedBox(),
                    Center(child: TeamBadge(clubs[1], size: 24)),
                  ]),
                  for (var r = 0; r < profiles[0].stats.length; r++)
                    TableRow(children: [
                      value(profiles[0].stats[r]),
                      cell(profiles[0].stats[r].label,
                          style: theme.textTheme.bodySmall),
                      value(profiles[1].stats[r]),
                    ]),
                ],
              ),
              Text('Where each ranks in the league is in brackets.',
                  style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        about(1),
        about(0),
      ],
    );
  }
}
