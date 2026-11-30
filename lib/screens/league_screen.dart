// League: standings, leaders, and the playoffs and history.
import 'package:material_ui/material_ui.dart';
import 'package:hockey_core/hockey_core.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/team_name.dart';
import 'history_panels.dart';
import 'player_screen.dart';
import 'team_page.dart';

class LeagueScreen extends StatelessWidget {
  const LeagueScreen({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 3,
        child: Column(children: [
          TabBar(tabs: [
            Tab(text: 'Standings'),
            Tab(text: 'Leaders'),
            Tab(text: 'Playoffs & history'),
          ]),
          Expanded(
            child: TabBarView(
                children: [_Standings(), _Leaders(), _Playoffs()]),
          ),
        ]),
      );
}

class _Standings extends StatelessWidget {
  const _Standings();

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final table = league.standings();
    final playoffs = {
      for (final t in playoffQualifiers(
          table, league.divisions, league.config.playoffTeams))
        t.id
    };
    String manager(Team t) => league.managers[t.id] ?? 'Computer';
    final race = playoffRace(
      table,
      games: league.config.regularGames,
      playoffTeams: league.config.playoffTeams,
      divisionOf: league.divisions,
    );
    String formKey(Team t) =>
        [for (final won in league.formOf(t.id)) won ? 'W' : 'L'].join();

    // One table per division, in the order of the standings.
    Widget division(int index) {
      final clubs = [
        for (final t in table)
          if (league.divisions[t.id] == index) t
      ];
      return Panel(
        title: '${divisionNames[index]} division',
        child: StatTable(
          leftColumns: 3,
          columns: const [
            '#', 'Team', 'Manager', 'GP', 'W', 'L', 'OTL', 'PTS', 'GF', 'GA',
            'DIFF', 'PP%', 'Form',
          ],
          highlight: (i) => clubs[i].id == league.userTeamId,
          // Tap a club to see its roster and your scouts' view of it.
          onTap: (i) => openTeam(context, clubs[i].id),
          keys: [
            for (var i = 0; i < clubs.length; i++)
              () {
                final t = clubs[i];
                final r = t.record;
                return <Comparable<dynamic>?>[
                  i + 1, t.name, manager(t), r.gp, r.wins, r.losses,
                  r.otLosses, r.points, r.goalsFor, r.goalsAgainst,
                  r.goalDiff, r.ppPct, formKey(t),
                ];
              }()
          ],
          rows: [
            for (var i = 0; i < clubs.length; i++)
              () {
                final t = clubs[i];
                final r = t.record;
                return <Object>[
                  '${i + 1}${playoffs.contains(t.id) ? ' •' : ''}',
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    TeamBadge(t, size: 22),
                    const SizedBox(width: 6),
                    TeamName(t),
                    if (race[t.id] != PlayoffRace.alive)
                      _RaceMark(race[t.id] == PlayoffRace.clinched),
                  ]),
                  manager(t),
                  r.gp, r.wins, r.losses, r.otLosses, r.points,
                  r.goalsFor, r.goalsAgainst, r.goalDiff,
                  r.ppPct.toStringAsFixed(1),
                  _Form(league.formOf(t.id)),
                ];
              }()
          ],
        ),
      );
    }

    return PageList(children: [
      for (var index = 0; index < divisionNames.length; index++)
        division(index),
      Text('• Playoff spot: the top $divisionPlayoffSpots in each division and '
          'the two best records of the rest. Clinched: the playoffs are '
          'certain. Eliminated: out of playoff contention.'),
    ]);
  }
}

/// Whether a club has clinched the playoffs, or been eliminated from them.
class _RaceMark extends StatelessWidget {
  const _RaceMark(this.clinched);
  final bool clinched;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // A solid label, so that it can be read whatever the club's colours are.
    return Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: clinched ? colors.tertiary : colors.error,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        clinched ? 'Clinched' : 'Eliminated',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: clinched ? colors.onTertiary : colors.onError,
            fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// The last five games of a club, as W or L, most recent first.
class _Form extends StatelessWidget {
  const _Form(this.wins);
  final List<bool> wins;

  @override
  Widget build(BuildContext context) {
    if (wins.isEmpty) return const Text('-');
    final colors = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final won in wins)
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Text(
            won ? 'W' : 'L',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: won ? conditionColor(100) : colors.error),
          ),
        ),
    ]);
  }
}

/// Cards in rows of three, each row centred, so a short last row sits in the
/// middle. A narrower window gets two across, or one.
class _CardGrid extends StatelessWidget {
  const _CardGrid({required this.children});
  final List<Widget> children;

  static const _gap = 12.0;
  static const _minWidth = 220.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          var across = 1;
          for (final n in const [3, 2]) {
            if (box.maxWidth >= n * _minWidth + (n - 1) * _gap) {
              across = n;
              break;
            }
          }
          final width = (box.maxWidth - (across - 1) * _gap) / across;
          return Column(children: [
            for (var i = 0; i < children.length; i += across)
              Padding(
                padding: const EdgeInsets.only(bottom: _gap),
                child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final (j, child)
                          in children.skip(i).take(across).indexed) ...[
                        if (j > 0) const SizedBox(width: _gap),
                        SizedBox(width: width, child: child),
                      ],
                    ]),
              ),
          ]);
        },
      );
}

/// The top ten in one category, as a card. Tap a player or a club.
class _LeaderCard extends StatelessWidget {
  const _LeaderCard({
    required this.league,
    required this.title,
    required this.value,
    this.goalies = false,
    this.text,
    this.qualifies,
  });

  final LeagueView league;
  final String title;
  final num Function(StatLine) value;
  final bool goalies;
  final String Function(StatLine)? text;

  /// A rate stat needs a sample: only players who qualify are ranked.
  final bool Function(StatLine)? qualifies;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = league
        .leaders(value, goalies: goalies)
        .where((e) => qualifies?.call(e.$1.season) ?? true)
        .take(10)
        .toList();
    return SizedBox(
      child: Panel(
        title: title,
        child: list.isEmpty
            ? const Text('No games played yet.')
            : Column(children: [
                for (final (i, (p, t)) in list.indexed)
                  InkWell(
                    onTap: () => openPlayer(context, p.id, t.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        SizedBox(
                          width: 22,
                          child: Text('${i + 1}',
                              style: theme.textTheme.labelLarge?.copyWith(
                                  color: theme.colorScheme.secondary,
                                  fontWeight: FontWeight.w800)),
                        ),
                        Expanded(
                          child: Text(p.name,
                              overflow: TextOverflow.ellipsis,
                              style: i == 0
                                  ? const TextStyle(
                                      fontWeight: FontWeight.bold)
                                  : null),
                        ),
                        InkWell(
                          onTap: () => openTeam(context, t.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TeamBadge(t, size: 18),
                                  const SizedBox(width: 4),
                                  Text(t.abbreviation,
                                      style: theme.textTheme.labelLarge),
                                ]),
                          ),
                        ),
                        SizedBox(
                          width: 56,
                          child: Text(
                            text?.call(p.season) ?? '${value(p.season)}',
                            textAlign: TextAlign.right,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ]),
                    ),
                  ),
              ]),
      ),
    );
  }
}

class _Leaders extends StatelessWidget {
  const _Leaders();

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    return PageList(children: [
      _CardGrid(children: [
        _LeaderCard(league: league, title: 'Points', value: (s) => s.points),
        _LeaderCard(league: league, title: 'Goals', value: (s) => s.goals),
        _LeaderCard(league: league, title: 'Assists', value: (s) => s.assists),
        _LeaderCard(
            league: league, title: 'Plus/minus', value: (s) => s.plusMinus),
        _LeaderCard(
            league: league,
            title: 'Shooting %',
            value: (s) => s.shootingPct,
            qualifies: (s) => s.shots >= 10,
            text: (s) => '${s.shootingPct.toStringAsFixed(1)}%'),
        _LeaderCard(league: league, title: 'Shots', value: (s) => s.shots),
        _LeaderCard(league: league, title: 'Hits', value: (s) => s.hits),
        _LeaderCard(league: league, title: 'Blocks', value: (s) => s.blocks),
        _LeaderCard(
            league: league,
            title: 'Penalty minutes',
            value: (s) => s.pim),
        _LeaderCard(
            league: league,
            title: 'Save %',
            value: (s) => s.savePct,
            goalies: true,
            text: (s) => s.savePct.toStringAsFixed(3)),
        // Lower is better, so the ranking uses the negative.
        _LeaderCard(
            league: league,
            title: 'Goals against average',
            value: (s) => -s.goalsAgainstAverage,
            goalies: true,
            text: (s) => s.goalsAgainstAverage.toStringAsFixed(2)),
        _LeaderCard(
            league: league,
            title: 'Goalie wins',
            value: (s) => s.wins,
            goalies: true),
        _LeaderCard(
            league: league,
            title: 'Shutouts',
            value: (s) => s.shutouts,
            goalies: true),
      ]),
      Panel(
        title: 'Team stats',
        child: _TeamStats(league),
      ),
    ]);
  }
}

/// Every club's season totals, sortable.
class _TeamStats extends StatelessWidget {
  const _TeamStats(this.league);
  final LeagueView league;

  @override
  Widget build(BuildContext context) {
    final table = league.standings();
    final totals = [for (final t in table) TeamTotals(t)];
    return StatTable(
      leftColumns: 1,
      columns: const [
        'Team', 'GP', 'W', 'L', 'OTL', 'PTS', 'GF', 'GA', 'DIFF', 'PP%',
        'Shots for', 'Shots against', 'Hits', 'Blocks', 'FO%',
      ],
      highlight: (i) => table[i].id == league.userTeamId,
      onTap: (i) => openTeam(context, table[i].id),
      keys: [
        for (var i = 0; i < table.length; i++)
          () {
            final t = table[i];
            final r = t.record;
            final x = totals[i];
            return <Comparable<dynamic>?>[
              t.name, r.gp, r.wins, r.losses, r.otLosses, r.points,
              r.goalsFor, r.goalsAgainst, r.goalDiff, r.ppPct, x.shots,
              x.shotsAgainst, x.hits, x.blocks, x.faceoffPct,
            ];
          }()
      ],
      rows: [
        for (var i = 0; i < table.length; i++)
          () {
            final t = table[i];
            final r = t.record;
            final x = totals[i];
            return <Object>[
              Row(mainAxisSize: MainAxisSize.min, children: [
                TeamBadge(t, size: 22),
                const SizedBox(width: 6),
                TeamName(t),
              ]),
              r.gp, r.wins, r.losses, r.otLosses, r.points,
              r.goalsFor, r.goalsAgainst, r.goalDiff,
              r.ppPct.toStringAsFixed(1),
              x.shots, x.shotsAgainst, x.hits, x.blocks,
              x.faceoffPct.toStringAsFixed(1),
            ];
          }()
      ],
    );
  }
}

class _Playoffs extends StatelessWidget {
  const _Playoffs();

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final stages = {for (final s in league.series) s.stage};
    return PageList(children: [
      if (league.series.isEmpty)
        Panel(
          title: 'Playoffs',
          child: Text('The top $divisionPlayoffSpots in each division and the two '
              'best records of the rest qualify. '
              'Series are best of ${league.config.seriesLength}.'),
        ),
      for (final stage in stages)
        Panel(
          title: league.stageName(stage),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in league.series.where((s) => s.stage == stage))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '(${s.highSeed}) ${league.team(s.highId).name}  '
                    '${s.highWins} - ${s.lowWins}  '
                    '${league.team(s.lowId).name} (${s.lowSeed})'
                    '${s.decided ? '  ✓' : ''}',
                  ),
                ),
            ],
          ),
        ),
      ...historyPanels(context, league),
      Panel(
        title: 'Champions',
        child: league.champions.isEmpty
            ? const Text('Nobody has lifted the cup yet.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final c in league.champions.reversed)
                    Wrap(children: [
                      Text('Season ${c.season}: '),
                      ClubNameText(c.teamName),
                    ]),
                ],
              ),
      ),
    ]);
  }
}
