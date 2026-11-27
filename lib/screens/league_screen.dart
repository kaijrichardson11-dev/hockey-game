import 'package:material_ui/material_ui.dart';
import 'package:hockey_core/hockey_core.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import 'player_screen.dart';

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
    return PageList(children: [
      Panel(
        child: StatTable(
          leftColumns: 3,
          columns: const [
            '#', 'Team', 'Manager', 'GP', 'W', 'L', 'OTL', 'PTS', 'GF', 'GA', 'DIFF', 'PP%',
          ],
          highlight: (i) => table[i].id == league.userTeamId,
          rows: [
            for (var i = 0; i < table.length; i++)
              () {
                final t = table[i];
                final r = t.record;
                return <Object>[
                  '${i + 1}${i < league.config.playoffTeams ? ' •' : ''}',
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    TeamBadge(t, size: 22),
                    const SizedBox(width: 6),
                    Text(t.name),
                  ]),
                  league.managers[t.id] ?? 'Computer',
                  r.gp, r.wins, r.losses, r.otLosses, r.points,
                  r.goalsFor, r.goalsAgainst, r.goalDiff,
                  r.ppPct.toStringAsFixed(1),
                ];
              }()
          ],
        ),
      ),
      Text('• Playoff position (top ${league.config.playoffTeams})'),
    ]);
  }
}

class _Leaders extends StatelessWidget {
  const _Leaders();

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;

    Widget board(String title, String column, num Function(StatLine) value,
        {bool goalies = false, String Function(StatLine)? text}) {
      final list = league.leaders(value, goalies: goalies);
      return Panel(
        title: title,
        child: list.isEmpty
            ? const Text('No games played yet.')
            : StatTable(
                leftColumns: 2,
                columns: ['Player', 'Team', 'GP', column],
                highlight: (i) => list[i].$2.id == league.userTeamId,
                onTap: (i) => openPlayer(context, list[i].$1.id, list[i].$2.id),
                rows: [
                  for (final (p, t) in list)
                    [
                      p.name,
                      TeamBadge(t, size: 22),
                      p.season.gp,
                      text?.call(p.season) ?? '${value(p.season)}',
                    ]
                ],
              ),
      );
    }

    return PageList(children: [
      board('Points', 'P', (s) => s.points),
      board('Goals', 'G', (s) => s.goals),
      board('Assists', 'A', (s) => s.assists),
      board('Save percentage', 'SV%', (s) => s.savePct,
          goalies: true, text: (s) => s.savePct.toStringAsFixed(3)),
      board('Goalie wins', 'W', (s) => s.wins, goalies: true),
    ]);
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
          child: Text('The top ${league.config.playoffTeams} teams qualify. '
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
      Panel(
        title: 'Champions',
        child: league.champions.isEmpty
            ? const Text('Nobody has lifted the cup yet.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final c in league.champions.reversed)
                    Text('Season ${c.season}: ${c.teamName}'),
                ],
              ),
      ),
    ]);
  }
}
