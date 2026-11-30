// Games: results around the league, and your own schedule.
import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/team_name.dart';
import 'match_screen.dart';

class GamesScreen extends StatelessWidget {
  const GamesScreen({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 2,
        child: Column(children: [
          TabBar(tabs: [Tab(text: 'Around the league'), Tab(text: 'My schedule')]),
          Expanded(child: TabBarView(children: [_LeagueGames(), _MySchedule()])),
        ]),
      );
}

class _GameRow extends StatelessWidget {
  const _GameRow(this.round, this.fixture);
  final RoundView round;
  final FixtureView fixture;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final away = league.team(fixture.awayId);
    final home = league.team(fixture.homeId);
    final mine = fixture.involves(league.userTeamId);
    final String status;
    if (fixture.started) {
      status = fixture.clockLabel!;
    } else if (round.index != league.currentRound?.index) {
      status = 'Upcoming';
    } else if (!round.opened) {
      status = 'Not started';
    } else {
      // Only one game is live at a time. Games without a manager are not
      // played live: their results arrive once the live games are over.
      final managed = league.managers.containsKey(fixture.homeId) ||
          league.managers.containsKey(fixture.awayId);
      status = managed ? 'Up next' : 'Result after the live games';
    }
    Widget teamLine(Team team, int? goals) => Row(children: [
          TeamBadge(team, size: 20),
          const SizedBox(width: 8),
          Expanded(
              child: TeamName(team, overflow: TextOverflow.ellipsis)),
          Text('${goals ?? ''}',
              style: Theme.of(context).textTheme.titleMedium),
        ]);

    return Card(
      shape: mine
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Theme.of(context).colorScheme.primary))
          : null,
      child: InkWell(
        onTap:
            fixture.started ? () => openMatch(context, fixture.id) : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${round.label}  •  $status',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              teamLine(away, fixture.awayGoals),
              const SizedBox(height: 4),
              teamLine(home, fixture.homeGoals),
            ],
          ),
        ),
      ),
    );
  }
}

class _LeagueGames extends StatefulWidget {
  const _LeagueGames();

  @override
  State<_LeagueGames> createState() => _LeagueGamesState();
}

class _LeagueGamesState extends State<_LeagueGames> {
  /// Null follows whatever round is current.
  int? chosen;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    // A new league has no schedule until its starting draft is over.
    if (league.rounds.isEmpty) {
      return const PageList(children: [
        Panel(
          title: 'No games yet',
          child: Text('The schedule comes out once the starting draft is over.'),
        ),
      ]);
    }
    final current =
        league.currentRound?.index ?? league.rounds.length - 1;
    final index = (chosen ?? current).clamp(0, league.rounds.length - 1);
    final round = league.rounds[index];
    return PageList(children: [
      Row(children: [
        IconButton(
          onPressed: index == 0 ? null : () => setState(() => chosen = index - 1),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(round.label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
          onPressed: index >= league.rounds.length - 1
              ? null
              : () => setState(() => chosen = index + 1),
          icon: const Icon(Icons.chevron_right),
        ),
        TextButton(
          onPressed: () => setState(() => chosen = null),
          child: const Text('Current'),
        ),
      ]),
      for (final f in round.games) _GameRow(round, f),
    ]);
  }
}

class _MySchedule extends StatelessWidget {
  const _MySchedule();

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final mine = [
      for (final r in league.rounds)
        for (final f in r.games)
          if (f.involves(league.userTeamId)) (r, f)
    ];
    final upcoming = mine.where((g) => g.$2.status != GameStatus.finished);
    final played = mine
        .where((g) => g.$2.status == GameStatus.finished)
        .toList()
        .reversed;
    return PageList(children: [
      if (league.rounds.isEmpty)
        const Text('No games yet. The schedule comes out once the starting '
            'draft is over.')
      else if (upcoming.isEmpty)
        const Text('No games left on your schedule.'),
      for (final (r, f) in upcoming) _GameRow(r, f),
      if (played.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child:
              Text('Results', style: Theme.of(context).textTheme.titleMedium),
        ),
      for (final (r, f) in played) _GameRow(r, f),
    ]);
  }
}
