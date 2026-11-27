import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import 'player_screen.dart';

void openMatch(BuildContext context, String fixtureId) {
  Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MatchScreen(fixtureId: fixtureId)));
}

class MatchScreen extends StatefulWidget {
  const MatchScreen({super.key, required this.fixtureId});
  final String fixtureId;

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  bool keyOnly = false;
  late final GameController _game = GameScope.read(context);

  @override
  void initState() {
    super.initState();
    _game.watch(widget.fixtureId);
  }

  @override
  void dispose() {
    _game.unwatch(widget.fixtureId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league;
    final match = game.game(widget.fixtureId);
    if (league == null || match == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    // Managers watch: every decision was made on the planning screen.
    final locked = match.involves(league.userTeamId) && !match.finished;
    const tabs = ['Play-by-play', 'Box score'];
    String abbr(SideData s) => league.team(s.teamId).abbreviation;

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text('${abbr(match.away)} at ${abbr(match.home)}'),
          actions: [
            if (!match.finished && game.devMode)
              TextButton.icon(
                onPressed: () => reportOrder(context, game.finishRound()),
                icon: const Icon(Icons.fast_forward),
                label: const Text('Sim to end (test)'),
              ),
          ],
          bottom: TabBar(tabs: [for (final t in tabs) Tab(text: t)]),
        ),
        body: Column(
          children: [
            Scoreboard(match: match),
            if (locked)
              const Padding(
                padding: EdgeInsets.all(6),
                child: Text(
                    'Your plan is locked for this game. Changes apply from '
                    'the next one.',
                    textAlign: TextAlign.center),
              ),
            Expanded(
              child: TabBarView(children: [
                _playByPlay(league, match),
                _boxScore(context, league, match),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _playByPlay(LeagueView league, MatchData match) {
    // Games nobody had a stake in are stored with key moments only.
    final hasFull = match.events.any((e) => !e.isKeyMoment);
    final events = [
      for (final e in match.events.reversed)
        if (!keyOnly || e.isKeyMoment) e
    ];
    String score(GameEvent e) =>
        '${league.team(match.away.teamId).abbreviation} ${e.awayScore}  -  '
        '${league.team(match.home.teamId).abbreviation} ${e.homeScore}';

    return PageList(children: [
      if (hasFull)
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: const Text('Key moments only'),
            selected: keyOnly,
            onSelected: (v) => setState(() => keyOnly = v),
          ),
        )
      else
        const Text('Key moments'),
      const SizedBox(height: 8),
      for (final e in events)
        ListTile(
          dense: true,
          leading: SizedBox(
              width: 64,
              child: Text(
                  '${e.periodLabel} ${match.clockFor(e.periodSecondsLeft)}')),
          title: Text(
            e.text,
            style: e.type == EventType.goal
                ? const TextStyle(fontWeight: FontWeight.bold)
                : null,
          ),
          trailing: e.teamId == null
              ? null
              : TeamBadge(league.team(e.teamId!), size: 20),
          subtitle: e.type == EventType.goal ? Text(score(e)) : null,
        ),
    ]);
  }

  Widget _boxScore(
          BuildContext context, LeagueView league, MatchData match) =>
      PageList(children: [
        for (final side in [match.away, match.home]) ...[
          Panel(
            title: league.team(side.teamId).name,
            child: _skaters(context, match, league.team(side.teamId)),
          ),
          Panel(child: _goalies(context, match, league.team(side.teamId))),
        ]
      ]);

  Widget _skaters(BuildContext context, MatchData match, Team team) {
    final players = [
      for (final p in team.roster)
        if (p.position != Position.g && match.stats[p.id] != null) p
    ];
    int score(Player p) => match.stats[p.id]!.points * 1000 +
        match.stats[p.id]!.toiSeconds ~/ 10;
    players.sort((a, b) => score(b).compareTo(score(a)));
    return StatTable(
      columns: const [
        'Skater', 'G', 'A', 'S', '+/-', 'PIM', 'HIT', 'BLK', 'TOI',
      ],
      onTap: (i) => openPlayer(context, players[i].id, team.id),
      rows: [
        for (final p in players)
          () {
            final s = match.stats[p.id]!;
            return <Object>[
              p.shortName, s.goals, s.assists, s.shots, s.plusMinus, s.pim,
              s.hits, s.blocks, clockText(s.toiSeconds),
            ];
          }()
      ],
    );
  }

  Widget _goalies(BuildContext context, MatchData match, Team team) {
    final goalies = [
      for (final p in team.roster)
        if (p.position == Position.g && match.stats[p.id] != null) p
    ];
    return StatTable(
      columns: const ['Goalie', 'SA', 'SV', 'GA', 'SV%'],
      onTap: (i) => openPlayer(context, goalies[i].id, team.id),
      rows: [
        for (final p in goalies)
          () {
            final s = match.stats[p.id]!;
            return <Object>[
              p.shortName, s.shotsAgainst, s.saves, s.goalsAgainst,
              s.shotsAgainst == 0 ? '-' : s.savePct.toStringAsFixed(3),
            ];
          }()
      ],
    );
  }
}

class Scoreboard extends StatelessWidget {
  const Scoreboard({super.key, required this.match});
  final MatchData match;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final league = GameScope.of(context).league!;
    Widget column(SideData side) {
      final team = league.team(side.teamId);
      return Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TeamBadge(team, size: 30),
          const SizedBox(height: 4),
          Text(team.name,
              textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
          Text('Shots ${side.shotsOnGoal}', style: theme.textTheme.bodySmall),
          Text(
            [
              if (!match.finished)
                for (final p in side.penalties)
                  '${team.player(p.playerId).lastName} '
                      '${match.clockFor(p.secondsLeft)}',
              if (side.goaliePulled && !match.finished) 'Goalie pulled',
            ].join('  '),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.error),
            textAlign: TextAlign.center,
          ),
        ]),
      );
    }

    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          column(match.away),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${match.away.goals}  -  ${match.home.goals}',
                style: theme.textTheme.displaySmall),
            Text(match.clockLabel, style: theme.textTheme.titleMedium),
          ]),
          column(match.home),
        ]),
      ),
    );
  }
}
