import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/team_name.dart';

/// The whole league at a glance: how the clubs are running, what is in the
/// news, and who has been honoured lately.
class WorldScreen extends StatelessWidget {
  const WorldScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final theme = Theme.of(context);
    // The power rankings weigh more than the table: see powerRanking.
    final power = league.powerOrder.isEmpty
        ? league.standings()
        : [for (final id in league.powerOrder) league.team(id)];
    final news = [
      for (final n in league.news)
        if (n.teamId == null) n
    ].take(10).toList();
    final lastSeason = league.awards.isEmpty
        ? null
        : league.awards
            .map((a) => a.season)
            .reduce((a, b) => a > b ? a : b);
    final latest = [
      for (final a in league.awards)
        if (a.season == lastSeason) a
    ];
    final hall = league.hallOfFame.reversed.take(3).toList();

    Widget rankRow(int index, Team team) {
      final r = team.record;
      final diff = r.goalDiff;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(
            width: 26,
            child: Text('${index + 1}', style: theme.textTheme.labelLarge),
          ),
          TeamBadge(team, size: 22),
          const SizedBox(width: 8),
          Expanded(child: TeamName(team, overflow: TextOverflow.ellipsis)),
          SizedBox(
            width: 60,
            child: Text('${r.wins}-${r.losses}-${r.otLosses}',
                textAlign: TextAlign.right),
          ),
          SizedBox(
            width: 40,
            child: Text('${diff > 0 ? '+' : ''}$diff',
                textAlign: TextAlign.right),
          ),
          SizedBox(
            width: 84,
            child: Text(_form(league, team), textAlign: TextAlign.right),
          ),
        ]),
      );
    }

    return PageList(children: [
      Panel(
        title: 'Power rankings',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Ranked by how each club has played, not only its points: who it '
              'beat, goals for and against, roster strength, and recent form. '
              'Form is the last five games, most recent first.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            for (final (i, team) in power.indexed) rankRow(i, team),
          ],
        ),
      ),
      Panel(
        title: 'League news',
        child: news.isEmpty
            ? const Text('Nothing in the news yet.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final n in news)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        '${formatWorldTime(n.timeMs)}  ${n.text}',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                ],
              ),
      ),
      if (lastSeason != null)
        Panel(
          title: 'Awards, season $lastSeason',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final a in latest)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '${a.title}: ${a.name}, ${a.teamName}. ${a.detail}.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
            ],
          ),
        ),
      Panel(
        title: 'Hall of fame',
        child: hall.isEmpty
            ? const Text('No one has retired into the hall of fame yet.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final h in hall)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${h.name}, ${h.position}, last with ${h.lastTeam}: '
                        '${h.points} points in ${h.games} games.',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  Text(
                    'The full history is on the League tab.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
      ),
      Panel(
        title: 'Still to come',
        child: Text(
          'Several leagues with rankings of their own, and international '
          'competitions. The server runs one league at the moment.',
          style: theme.textTheme.bodySmall,
        ),
      ),
    ]);
  }
}

/// The last five results of [team], most recent first, as W and L.
String _form(LeagueView league, Team team) {
  final letters = [
    for (final won in league.formOf(team.id)) won ? 'W' : 'L',
  ];
  return letters.isEmpty ? '-' : letters.join(' ');
}
