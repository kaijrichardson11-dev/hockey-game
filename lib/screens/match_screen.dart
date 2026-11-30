// A game, live or finished: the scoreboard, what happened and the statistics.
import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/shootout_view.dart';
import '../widgets/team_name.dart';
import 'player_screen.dart';
import 'review_view.dart';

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

  /// Whether the live shootout has already popped up on this screen.
  bool _poppedShootout = false;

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
    // Your own finished games come with a review, and it comes first.
    final review = match.finished ? league.reviewOf(widget.fixtureId) : null;
    final tabs = [
      if (review != null) 'Review',
      'Play-by-play',
      'Stats',
    ];
    String abbr(SideData s) => league.team(s.teamId).abbreviation;

    // A shootout in progress pops up by itself, once.
    if (match.wentToShootout && !match.finished && !_poppedShootout) {
      _poppedShootout = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          openShootout(this.context, widget.fixtureId, replay: false);
        }
      });
    }

    return DefaultTabController(
      // The review arrives as the game ends, adding a tab.
      key: ValueKey(tabs.length),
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
            // Games from before shootouts were played out have none to show.
            if (match.wentToShootout &&
                (!match.finished || match.shootout.isNotEmpty))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: FilledButton.tonalIcon(
                  onPressed: () => openShootout(context, widget.fixtureId,
                      replay: match.finished),
                  icon: const Icon(Icons.play_circle_outline),
                  label: Text(match.finished
                      ? 'Replay the shootout'
                      : 'Watch the shootout'),
                ),
              ),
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
                if (review != null) ReviewView(review),
                _playByPlay(league, match),
                _stats(context, league, match),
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

  /// Every number the game produced.
  Widget _stats(BuildContext context, LeagueView league, MatchData match) =>
      PageList(children: [
        Panel(
            title: 'Team comparison', child: _comparison(context, league, match)),
        Panel(title: 'Goals by period', child: _periods(league, match)),
        for (final side in [match.away, match.home]) ...[
          Panel(
            title: '${league.team(side.teamId).name}: skaters',
            child: _skaters(context, match, league.team(side.teamId)),
          ),
          Panel(
            title: '${league.team(side.teamId).name}: goalies',
            child: _goalies(context, match, league.team(side.teamId)),
          ),
        ]
      ]);

  Widget _comparison(
      BuildContext context, LeagueView league, MatchData match) {
    final sides = [match.away, match.home];
    // Each side's players, added together.
    final totals = [
      for (final side in sides)
        () {
          final sum = StatLine();
          for (final goalies in [false, true]) {
            for (final (id, _)
                in _played(match, league.team(side.teamId), goalies: goalies)) {
              sum.add(match.stats[id]!);
            }
          }
          return sum;
        }()
    ];
    String pct(num part, num whole) =>
        whole == 0 ? '-' : '${(part * 100 / whole).round()}%';
    final rows = <(String, String Function(int))>[
      ('Goals', (i) => '${sides[i].goals}'),
      ('Shots on goal', (i) => '${sides[i].shotsOnGoal}'),
      ('Shooting', (i) => pct(sides[i].goals, sides[i].shotsOnGoal)),
      ('Power play', (i) => '${sides[i].ppGoals} for ${sides[i].ppChances}'),
      (
        'Penalty kill',
        (i) => pct(sides[1 - i].ppChances - sides[1 - i].ppGoals,
            sides[1 - i].ppChances)
      ),
      (
        'Faceoffs won',
        (i) => '${totals[i].faceoffsWon} '
            '(${pct(totals[i].faceoffsWon, totals[i].faceoffsTaken)})'
      ),
      ('Penalty minutes', (i) => '${totals[i].pim}'),
      ('Hits', (i) => '${totals[i].hits}'),
      ('Blocked shots', (i) => '${totals[i].blocks}'),
      (
        'Save percentage',
        (i) => totals[i].shotsAgainst == 0
            ? '-'
            : totals[i].savePct.toStringAsFixed(3)
      ),
    ];
    return Table(
      columnWidths: const {0: FlexColumnWidth(), 1: FlexColumnWidth(1.6)},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(children: [
          Center(child: TeamBadge(league.team(sides[0].teamId), size: 24)),
          const SizedBox(),
          Center(child: TeamBadge(league.team(sides[1].teamId), size: 24)),
        ]),
        for (final (label, value) in rows)
          TableRow(children: [
            for (final (text, bold) in [
              (value(0), true),
              (label, false),
              (value(1), true),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(text,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontWeight: bold ? FontWeight.bold : null)),
              ),
          ]),
      ],
    );
  }

  /// A shootout win adds a goal to the final score but to no period.
  Widget _periods(LeagueView league, MatchData match) {
    final labels = <String>[for (var p = 1; p <= 3; p++) periodName(p)];
    final goals = [
      for (final e in match.events)
        if (e.type == EventType.goal) e
    ];
    for (final e in goals) {
      if (!labels.contains(e.periodLabel)) labels.add(e.periodLabel);
    }
    return StatTable(
      columns: ['Team', ...labels, 'Final'],
      rows: [
        for (final side in [match.away, match.home])
          [
            league.team(side.teamId).abbreviation,
            for (final label in labels)
              goals
                  .where((e) =>
                      e.teamId == side.teamId && e.periodLabel == label)
                  .length,
            side.goals,
          ]
      ],
    );
  }

  /// Who played for [team], as (player id, name). The game remembers this, so
  /// later trades change nothing. Games stored before it did go by the roster.
  List<(String, String)> _played(MatchData match, Team team,
          {required bool goalies}) =>
      match.players.isEmpty
          ? [
              for (final p in team.roster)
                if ((p.position == Position.g) == goalies &&
                    match.stats[p.id] != null)
                  (p.id, p.shortName)
            ]
          : [
              for (final e in match.players.entries)
                if (e.value.teamId == team.id && e.value.isGoalie == goalies)
                  (e.key, e.value.name)
            ];

  /// Opens a player wherever they are now.
  void _open(BuildContext context, LeagueView league, String id, Team then) {
    final now =
        league.teams.where((t) => t.maybePlayer(id) != null).firstOrNull;
    openPlayer(
        context,
        id,
        now?.id ??
            (league.freeAgents.any((p) => p.id == id) ? null : then.id));
  }

  Widget _skaters(BuildContext context, MatchData match, Team team) {
    final league = GameScope.of(context).league!;
    final players = _played(match, team, goalies: false);
    int score((String, String) p) =>
        match.stats[p.$1]!.points * 1000 +
        match.stats[p.$1]!.toiSeconds ~/ 10;
    players.sort((a, b) => score(b).compareTo(score(a)));
    return StatTable(
      columns: const [
        'Skater', 'G', 'A', 'P', '+/-', 'S', 'S%', 'PIM', 'HIT', 'BLK', //
        'FO', 'TOI',
      ],
      onTap: (i) => _open(context, league, players[i].$1, team),
      rows: [
        for (final (id, name) in players)
          () {
            final s = match.stats[id]!;
            return <Object>[
              name,
              s.goals,
              s.assists,
              s.points,
              s.plusMinus,
              s.shots,
              s.shots == 0 ? '-' : '${s.shootingPct.round()}%',
              s.pim,
              s.hits,
              s.blocks,
              s.faceoffsTaken == 0
                  ? '-'
                  : '${s.faceoffsWon}/${s.faceoffsTaken}',
              clockText(s.toiSeconds),
            ];
          }()
      ],
    );
  }

  Widget _goalies(BuildContext context, MatchData match, Team team) {
    final league = GameScope.of(context).league!;
    final goalies = _played(match, team, goalies: true);
    return StatTable(
      columns: const ['Goalie', 'SA', 'SV', 'GA', 'SV%', 'TOI'],
      onTap: (i) => _open(context, league, goalies[i].$1, team),
      rows: [
        for (final (id, name) in goalies)
          () {
            final s = match.stats[id]!;
            return <Object>[
              name,
              s.shotsAgainst,
              s.saves,
              s.goalsAgainst,
              s.shotsAgainst == 0 ? '-' : s.savePct.toStringAsFixed(3),
              clockText(s.toiSeconds),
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
          TeamName(team,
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

    // The band fills the width, but the scoreboard itself sits in the middle
    // and never spreads further than a scoreboard should.
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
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
        ),
      ),
    );
  }
}
