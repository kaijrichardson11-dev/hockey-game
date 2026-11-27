import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/fit_rating.dart';
import '../widgets/start_button.dart';
import '../widgets/tactics_editor.dart';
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

    return Scaffold(
      appBar: AppBar(title: Text('Game plan: ${round.label}')),
      body: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < _twoColumns) {
          return PageList(
              children: [header, lines, tactics, automation, scouting]);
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
                          children: [lines, scouting],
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
            Text(t.name,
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
    final league = GameScope.of(context).league!;
    final team = league.userTeam;
    final plan = team.plan;
    final theme = Theme.of(context);
    final round = league.currentRound?.index ?? 0;

    Widget row(String name, List<String> ids) {
      final players = [for (final id in ids) team.player(id)];
      final fit = synergyFor(players.map((p) => p.role),
          teamPlayers: players
              .where((p) => p.traits.contains(Trait.teamPlayer))
              .length);
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          SizedBox(width: 52, child: Text(name)),
          Expanded(
            child: Text(
              players.map((p) => '${p.lastName} ${p.role.code}').join('  ·  '),
              style: theme.textTheme.bodySmall,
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
      ...plan.forwardLines.expand((l) => l),
      ...plan.defensePairs.expand((l) => l),
      plan.goalies.first,
    ].map(team.player);
    final rest = plan.automation.restBelowCondition;
    final warnings = <String>[
      for (final p in dressed)
        if (p.returnRound > round)
          '${p.name} is injured. A replacement will play.'
        else if (p.position != Position.g && rest > 0 && p.condition < rest)
          '${p.name} is tired and will be rested.'
        else if (p.condition < 70)
          '${p.name} is tired.',
    ];
    final starter = team.player(plan.goalies.first);

    return Panel(
      title: 'Your lines',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < plan.forwardLines.length; i++)
            row('Line ${i + 1}', plan.forwardLines[i]),
          for (var i = 0; i < plan.defensePairs.length; i++)
            row('Pair ${i + 1}', plan.defensePairs[i]),
          Text('Goalie: ${starter.name} (${starter.role.label})'),
          for (final warning in [
            if (GameScope.of(context).emptySlots > 0)
              'Your line changes have empty spots and are not saved. The last '
                  'full lineup, shown here, will play.',
            ...warnings,
          ])
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('•  $warning',
                  style: TextStyle(color: theme.colorScheme.error)),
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
                  p.name, RoleChip(p.role), p.overall, stats(p).gp, stats(p).goals,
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
                leftColumns: 2,
                columns: const ['Player', 'Style', 'OVR', 'GP', 'SV%'],
                onTap: (i) => openPlayer(context, goalies[i].id, opponent.id),
                rows: [
                  for (final p in goalies)
                    [
                      p.name,
                      RoleChip(p.role),
                      p.overall,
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
