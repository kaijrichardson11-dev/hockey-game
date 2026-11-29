import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';

/// The league's awards, hall of fame and records, for the history tab.
List<Widget> historyPanels(BuildContext context, LeagueView league) {
  final theme = Theme.of(context);
  final body = theme.textTheme.bodyMedium;
  final note = theme.textTheme.bodySmall;
  final seasons = {for (final a in league.awards) a.season}.toList()
    ..sort((a, b) => b.compareTo(a));

  return [
    Panel(
      title: 'Awards',
      child: league.awards.isEmpty
          ? const Text('Awards are given at the end of each season.')
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final season in seasons) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Season $season',
                      style: theme.textTheme.titleSmall),
                ),
                for (final a in league.awards.where((a) => a.season == season))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                        '${a.title}: ${a.name}, ${a.teamName}. ${a.detail}.',
                        style: body),
                  ),
              ],
            ]),
    ),
    Panel(
      title: 'Hall of fame',
      child: league.hallOfFame.isEmpty
          ? const Text('Players join when they retire, having won an award or '
              'scored $hallOfFamePoints points in their career.')
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final h in league.hallOfFame.reversed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${h.name}  ${h.position}',
                        style: theme.textTheme.titleSmall),
                    Text('Retired after season ${h.season}, last with '
                        '${h.lastTeam}', style: note),
                    Text(
                        '${h.games} games: ${h.goals} goals, ${h.assists} '
                        'assists, ${h.points} points'
                        '${h.awards > 0 ? '  •  ${h.awards} award${h.awards == 1 ? '' : 's'}' : ''}',
                        style: body),
                  ]),
                ),
            ]),
    ),
    Panel(
      title: 'Records',
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _records(league, body)),
    ),
  ];
}

List<Widget> _records(LeagueView league, TextStyle? style) {
  final out = <Widget>[];
  if (league.teamSeasons.isNotEmpty) {
    final best =
        league.teamSeasons.reduce((a, b) => b.points > a.points ? b : a);
    out.add(Text(
        'Most points in a season: ${best.points}, ${best.teamName} in season '
        '${best.season}.',
        style: style));
  }
  final titles = <String, int>{};
  for (final c in league.champions) {
    titles.update(c.teamName, (n) => n + 1, ifAbsent: () => 1);
  }
  if (titles.isNotEmpty) {
    final top = titles.entries.reduce((a, b) => b.value > a.value ? b : a);
    out.add(Text('Most titles: ${top.key}, ${top.value}.', style: style));
  }
  final awards = <String, (String, int)>{};
  for (final a in league.awards) {
    final before = awards[a.playerId];
    awards[a.playerId] = (a.name, (before?.$2 ?? 0) + 1);
  }
  if (awards.isNotEmpty) {
    final top = awards.values.reduce((a, b) => b.$2 > a.$2 ? b : a);
    out.add(Text('Most awards: ${top.$1}, ${top.$2}.', style: style));
  }
  if (out.isEmpty) {
    out.add(const Text('Records appear once a season has ended.'));
  }
  return out;
}

/// One club's own history: its titles, and how each season went.
Widget franchisePanel(BuildContext context, LeagueView league, String teamId) {
  final seasons = league.teamSeasons
      .where((s) => s.teamId == teamId)
      .toList()
    ..sort((a, b) => b.season.compareTo(a.season));
  final titles = league.champions.where((c) => c.teamId == teamId).length;
  return Panel(
    title: 'Franchise history',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titles == 0
            ? 'No titles yet.'
            : titles == 1
                ? '1 title.'
                : '$titles titles.'),
        if (seasons.isEmpty)
          const Text('Each season is added here when it ends.')
        else
          for (final s in seasons)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  'Season ${s.season}: ${s.wins}-${s.losses}-${s.otLosses}, '
                  '${s.points} points. ${s.result}.'),
            ),
      ],
    ),
  );
}
