import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/club_widgets.dart';
import '../widgets/common.dart';
import '../widgets/start_button.dart';
import '../widgets/links.dart';
import '../theme/club_look.dart';
import '../widgets/role_icon.dart';
import '../widgets/team_name.dart';
import 'scouting_tab.dart';

class DevelopmentScreen extends StatelessWidget {
  const DevelopmentScreen({super.key, this.initialTab});

  /// The tab a shortcut asked for.
  final int? initialTab;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    return DefaultTabController(
      length: 5,
      // On draft day the draft room comes first.
      initialIndex:
          initialTab ?? (league.phase == SeasonPhase.draft ? 1 : 0),
      child: const Column(children: [
        TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          tabs: [
            Tab(text: 'Minor leagues'),
            Tab(text: 'Draft'),
            Tab(text: 'My prospects'),
            Tab(text: 'Progress'),
            Tab(text: 'Scouting'),
          ],
        ),
        Expanded(
          child: TabBarView(children: [
            _LeaguesTab(),
            DraftTab(),
            _ProspectsTab(),
            _ProgressTab(),
            LeagueScoutingTab(),
          ]),
        ),
      ]),
    );
  }
}

/// A prospect's season in one line.
String _juniorLine(Position position, StatLine s) {
  if (s.gp == 0) return 'No games yet';
  return position == Position.g
      ? '${s.gp} GP  •  ${s.wins}-${s.losses}  •  '
          '${s.savePct.toStringAsFixed(3)} SV%  •  '
          '${s.goalsAgainstAverage.toStringAsFixed(2)} GAA'
      : '${s.gp} GP  •  ${s.goals} G  ${s.assists} A  ${s.points} P  •  '
          '${s.plusMinus >= 0 ? '+' : ''}${s.plusMinus}';
}

/// Orders the best looking prospects first: by report where there is one,
/// then by statistics.
List<Prospect> _ranked(LeagueView league, Iterable<Prospect> prospects) {
  double scouted(Prospect p) {
    final r = league.reports[p.id];
    return r == null
        ? -1
        : (r.low + r.high) * .45 + (r.futureLow + r.futureHigh) * .55;
  }

  double stats(Prospect p) {
    final s = p.player.season;
    if (s.gp == 0) return 0;
    return p.player.position == Position.g
        ? (s.savePct - .85) * 10
        : s.points / s.gp;
  }

  return [...prospects]..sort((a, b) {
      final byReport = scouted(b).compareTo(scouted(a));
      if (byReport != 0) return byReport;
      final byStats = stats(b).compareTo(stats(a));
      return byStats != 0 ? byStats : a.id.compareTo(b.id);
    });
}

class _ProspectRow extends StatelessWidget {
  const _ProspectRow(this.prospect);
  final Prospect prospect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = prospect.player;
    return Container(
      decoration: BoxDecoration(
        border: Border(
            bottom: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      child: ActionRow(
        key: ValueKey('prospect-${prospect.id}'),
        children: [
          Text(
              '${p.name}  '
              '${p.position.code}  •  age ${p.age}',
              style: theme.textTheme.titleSmall),
          Text(
              '${p.role.label}  •  ${prospect.club}, '
              '${minorLeagues[prospect.league].short}',
              style: theme.textTheme.bodySmall),
          Text(_juniorLine(p.position, p.season),
              style: theme.textTheme.bodySmall),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: ScoutFindings(p),
          ),
        ],
      ),
    );
  }
}

class _LeaguesTab extends StatefulWidget {
  const _LeaguesTab();

  @override
  State<_LeaguesTab> createState() => _LeaguesTabState();
}

class _LeaguesTabState extends State<_LeaguesTab> {
  int selected = 0;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    if (league.draftClass.isEmpty) {
      return const PageList(children: [
        Panel(
          title: 'Between classes',
          child: Text('A new class of prospects arrives with the next '
              'season.'),
        ),
      ]);
    }
    final info = minorLeagues[selected];
    final here = league.draftClass.where((p) => p.league == selected);
    final note = Theme.of(context).textTheme.bodySmall;

    return PageList(children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < minorLeagues.length; i++)
            ChoiceChip(
              label: Text(minorLeagues[i].short),
              selected: selected == i,
              onSelected: (_) => setState(() => selected = i),
            ),
        ]),
      ),
      Panel(
        title: info.name,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Statistics are public. Leagues differ in strength, so the same '
              'numbers do not mean the same thing everywhere. Only your own '
              'scouts estimate ability, and the truth is somewhere in each '
              'range.',
              style: note,
            ),
            const SizedBox(height: 6),
            for (final p in _ranked(league, here)) _ProspectRow(p),
          ],
        ),
      ),
    ]);
  }
}

enum _Group {
  all('All'),
  forwards('Forwards'),
  defense('Defense'),
  goalies('Goalies');

  const _Group(this.label);
  final String label;

  bool shows(Position p) => switch (this) {
        all => true,
        forwards => p.isForward,
        defense => p == Position.d,
        goalies => p == Position.g,
      };
}

class DraftTab extends StatefulWidget {
  const DraftTab({super.key});

  @override
  State<DraftTab> createState() => _DraftTabState();
}

class _DraftTabState extends State<DraftTab> {
  _Group group = _Group.all;

  /// The pick being sent, so that it cannot be sent twice.
  String? sending;

  Future<void> _take(Prospect prospect) async {
    final game = GameScope.read(context);
    final yes = await confirmAction(
      context,
      title: 'Draft ${prospect.player.name}?',
      message: 'This is your pick. It cannot be changed.',
      action: 'Draft',
    );
    if (!yes || !mounted) return;
    setState(() => sending = prospect.id);
    await reportOrder(context, game.draftPick(prospect.id));
    if (mounted) setState(() => sending = null);
  }

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final draft = league.draft;
    if (league.phase != SeasonPhase.draft || draft == null) {
      return PageList(children: [
        const Panel(
          title: 'The draft',
          child: Text(
              'Held after each final. There are $draftRounds rounds. Clubs '
              'that missed the playoffs pick first, worst first, and the '
              'champion picks last.'),
        ),
        if (draft != null && draft.done) _Results(draft: draft),
      ]);
    }
    return draft.started
        ? _liveDraft(context, league, draft)
        : _beforeDraft(context, league, draft);
  }

  /// Before the draft: how many picks the club has, and who holds every pick.
  Widget _beforeDraft(BuildContext context, LeagueView league, Draft draft) {
    // The order is shown once the league has started and the clubs have names.
    if (!league.launched) {
      return const PageList(children: [
        Panel(title: 'Starting draft', child: LeagueLobby()),
      ]);
    }
    final owners = _owners(league, draft);
    final teams = league.teams.length;
    final mine = [
      for (var i = 0; i < owners.length; i++)
        if (owners[i] == league.userTeamId) i + 1
    ];
    return PageList(children: [
      Panel(
        title: draft.starting ? 'Starting draft' : 'Season ${draft.season} draft',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              mine.isEmpty
                  ? 'You have no picks in this draft.'
                  : 'You have ${mine.length} '
                      '${mine.length == 1 ? 'pick' : 'picks'}, at '
                      '${mine.map(ordinal).join(', ')} overall.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            if (draft.starting) ...[
              const Text('The order is a snake: each club picks once a round, '
                  'and every other round runs the other way.'),
              const SizedBox(height: 4),
            ],
            Text(
                'Once it starts, you have '
                '${_clock(league.config.draftPickSeconds * 1000)} for each '
                'pick. Out of time, the pick is made for you from what your '
                'scouts know.'),
            const SizedBox(height: 4),
            Text('Left alone, it starts in '
                '${formatWait(league.nextSeasonStartMs - league.worldMs)}.'),
            const SizedBox(height: 8),
            const StartButton(label: 'Start the draft'),
          ],
        ),
      ),
      for (var round = 0; round < draft.order.length ~/ teams; round++)
        Panel(
          title: 'Round ${round + 1}',
          child: Column(children: [
            for (var slot = 0; slot < teams; slot++)
              _OrderRow(
                league: league,
                pick: round * teams + slot + 1,
                owner: owners[round * teams + slot],
                origin: draft.order[round * teams + slot],
              ),
          ]),
        ),
    ]);
  }

  /// The draft under way: the clock, the picks so far, and who is left.
  Widget _liveDraft(BuildContext context, LeagueView league, Draft draft) {
    final theme = Theme.of(context);
    final onClock = draft.onClock;
    final myTurn = onClock == league.userTeamId;
    final number = draft.picks.length + 1;
    final round = draft.picks.length ~/ league.teams.length + 1;
    final left = league.nextSeasonStartMs - league.worldMs;
    final total = league.config.draftPickSeconds * 1000;
    final clock = onClock == null ? null : league.team(onClock);
    final look = clock == null ? null : clubLook(clock);
    final base = look?.standard ?? theme.colorScheme.primaryContainer;
    final ink = look?.on(base) ?? theme.colorScheme.onPrimaryContainer;

    return PageList(children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
              colors: [base, Color.lerp(base, Colors.black, .3)!]),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ROUND $round  •  PICK $number OF ${draft.order.length}',
              style: theme.textTheme.labelMedium?.copyWith(
                  color: ink,
                  letterSpacing: .8,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Row(children: [
            if (clock != null) ...[
              TeamBadge(clock, size: 48),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    myTurn
                        ? 'You are on the clock'
                        : clock == null
                            ? 'The draft is over'
                            : 'On the clock: ${clock.name}',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(color: ink, fontWeight: FontWeight.w800),
                  ),
                  Text(_clock(left),
                      style: theme.textTheme.displaySmall?.copyWith(
                          color: ink,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: total <= 0 ? 0 : (left / total).clamp(0.0, 1.0).toDouble(),
              minHeight: 8,
              color: ink,
              backgroundColor: ink.withAlpha(60),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Panel(
        title: 'Picks so far',
        child: draft.picks.isEmpty
            ? const Text('No picks yet.')
            : Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in draft.picks.reversed.take(12))
                  _PickTile(league: league, pick: p),
              ]),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final g in _Group.values)
            ChoiceChip(
              label: Text(g.label),
              selected: group == g,
              onSelected: (_) => setState(() => group = g),
            ),
        ]),
      ),
      Panel(
        title: 'Available (${league.available.length})',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final p in _ranked(
                league,
                league.available
                    .where((p) => group.shows(p.player.position))))
              _ProspectCard(
                p,
                action: myTurn
                    ? FilledButton.tonal(
                        onPressed: sending == null ? () => _take(p) : null,
                        child: const Text('Draft'),
                      )
                    : null,
              ),
          ],
        ),
      ),
    ]);
  }
}

/// The club holding each pick, in order. Before the draft starts a pick may
/// have changed hands. A mock draft and the starting draft ignore trades.
List<String> _owners(LeagueView league, Draft draft) {
  if (draft.mock || draft.starting) return draft.order;
  final book = league.pickBook;
  return [
    for (var i = 0; i < draft.order.length; i++)
      book.ownerOf(
          PickRef(draft.season, i ~/ league.teams.length + 1, draft.order[i])),
  ];
}

/// One pick in the order of a draft that has not started.
class _OrderRow extends StatelessWidget {
  const _OrderRow({
    required this.league,
    required this.pick,
    required this.owner,
    required this.origin,
  });
  final LeagueView league;
  final int pick;

  /// The club holding the pick, and the club it was first for.
  final String owner;
  final String origin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = owner == league.userTeamId;
    final team = league.team(owner);
    return Container(
      key: ValueKey('pick-$pick'),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: mine ? theme.colorScheme.primaryContainer : null,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        SizedBox(
          width: 44,
          child: Text('$pick',
              style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        TeamBadge(team, size: 22),
        const SizedBox(width: 10),
        Expanded(child: TeamName(team, overflow: TextOverflow.ellipsis)),
        if (owner != origin)
          Text('from ${league.team(origin).abbreviation}',
              style: theme.textTheme.bodySmall),
        if (mine)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text('yours',
                style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }
}

/// A pick made during the draft, as a small tile on the pick board.
class _PickTile extends StatelessWidget {
  const _PickTile({required this.league, required this.pick});
  final LeagueView league;
  final DraftPick pick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final team = league.team(pick.teamId);
    final mine = pick.teamId == league.userTeamId;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: mine
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('#${pick.number}',
            style: theme.textTheme.labelLarge
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(width: 8),
        TeamBadge(team, size: 18),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(pick.name, style: theme.textTheme.bodyMedium),
            Text(
                '${pick.position.code}  •  ${team.abbreviation}'
                '${pick.automatic ? '  •  time ran out' : ''}',
                style: theme.textTheme.bodySmall),
          ],
        ),
      ]),
    );
  }
}

/// A prospect in the draft room: who they are, what scouts make of them, and
/// the pick button when it is your turn.
class _ProspectCard extends StatelessWidget {
  const _ProspectCard(this.prospect, {this.action});
  final Prospect prospect;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = prospect.player;
    return Container(
      key: ValueKey('prospect-${prospect.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        RoleIcons(p, size: 26),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${p.name}  ${p.position.code}  •  age ${p.age}',
                  style: theme.textTheme.titleSmall),
              Text(
                  '${p.role.label}  •  ${prospect.club}, '
                  '${minorLeagues[prospect.league].short}',
                  style: theme.textTheme.bodySmall),
              Text(_juniorLine(p.position, p.season),
                  style: theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              ScoutFindings(p),
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(width: 8), action!],
      ]),
    );
  }
}

/// Minutes and seconds left on the pick clock.
String _clock(int ms) {
  final seconds = (ms < 0 ? 0 : ms) ~/ 1000;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

Widget _pickLine(LeagueView league, DraftPick p) => Text(
      '${p.number}. ${league.team(p.teamId).name}: ${p.name} '
      '(${p.position.code})${p.automatic ? ', picked on time-out' : ''}',
      style: p.teamId == league.userTeamId
          ? const TextStyle(fontWeight: FontWeight.bold)
          : null,
    );

class _Results extends StatelessWidget {
  const _Results({required this.draft});
  final Draft draft;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    return Panel(
      title: draft.starting
          ? 'Starting draft results'
          : 'Season ${draft.season} draft results',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final p in draft.picks) _pickLine(league, p)],
      ),
    );
  }
}

/// Which way the club's players are heading, as far as its scouts can tell.
class _ProgressTab extends StatelessWidget {
  const _ProgressTab();

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final team = league.userTeam;
    final people = [...team.roster, ...team.prospects]
      ..sort((a, b) => b.rank.compareTo(a.rank));

    Widget group(String title, IconData icon, Trend trend) {
      final shown = [
        for (final p in people)
          if ((p.report?.trend ?? Trend.unknown) == trend) p
      ];
      return Panel(
        title: '$title (${shown.length})',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (shown.isEmpty) const Text('Nobody here.'),
            for (final p in shown)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(icon, size: 16),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                            '${p.name}  ${p.position.code}  •  ${p.age}'
                            '${team.prospects.contains(p) ? '  •  prospect' : ''}'),
                      ),
                    ]),
                    ScoutFindings(p),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    final watching =
        team.operations.scouts.any((s) => s.task == ScoutTask.ownTeam);
    return PageList(children: [
      Panel(
        title: 'What your scouts see',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Nobody is told an exact overall. Your estimates start wide and '
              'narrow as scouts watch, and form moves them. Which way someone '
              'is heading shows after a few looks.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (!watching)
              const Prompt(
                  'Nobody is watching your own players. Give a scout the "Our '
                  'players" job.',
                  link: 'scouts'),
          ],
        ),
      ),
      group('Improving', Icons.trending_up, Trend.rising),
      group('Slipping', Icons.trending_down, Trend.falling),
      group('Holding steady', Icons.trending_flat, Trend.steady),
      group('Not clear yet', Icons.more_horiz, Trend.unknown),
    ]);
  }
}

class _ProspectsTab extends StatelessWidget {
  const _ProspectsTab();

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league!;
    final team = league.userTeam;
    final theme = Theme.of(context);
    final players = [...team.prospects]
      ..sort((a, b) => b.rank.compareTo(a.rank));
    final playing = league.isPlaying(team.id);

    Future<void> callUp(Player p) async {
      final out = makesWay(team, p)!;
      final yes = await confirmAction(
        context,
        title: 'Call up ${p.name}?',
        message: 'They sign for ${formatMoney(minSalary)} for '
            '$entryContractYears seasons. ${out.name} (${overallText(out)}, '
            '${formatMoney(out.contract.salary)}) makes way and leaves the '
            'league.',
        action: 'Call up',
      );
      if (yes && context.mounted) {
        await reportOrder(context, game.callUp(p.id));
      }
    }

    Future<void> release(Player p) async {
      final yes = await confirmAction(
        context,
        title: 'Release ${p.name}?',
        message: 'They leave your prospect list for good.',
        action: 'Release',
      );
      if (yes && context.mounted) {
        await reportOrder(context, game.releaseProspect(p.id));
      }
    }

    return PageList(children: [
      Panel(
        title: 'My prospects',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Players you drafted, outside your $rosterSize-man roster. Your '
              'scouts judge them. A called-up player replaces your lowest-rated '
              'player in the same group earning ${formatMoney(depthSalary)} '
              'or less. Anyone still here at age $prospectAgeLimit leaves. '
              'Prospects improve on their own, here as well as on the '
              'roster.',
              style: theme.textTheme.bodySmall,
            ),
            if (players.isEmpty)
              const ActionRow(
                  children: [Text('Nobody yet. Draft some prospects.')]),
            for (final p in players)
              () {
                final blocked = playing
                    ? 'Your club is playing.'
                    : validateCallUp(
                        team, p, league.config.salaryCap, league.phase);
                final last = p.history.lastOrNull;
                return ActionRow(
                  key: ValueKey('mine-${p.id}'),
                  action: Wrap(spacing: 8, children: [
                    TextButton(
                        onPressed: () => release(p),
                        child: const Text('Release')),
                    FilledButton.tonal(
                      onPressed: blocked == null ? () => callUp(p) : null,
                      child: const Text('Call up'),
                    ),
                  ]),
                  children: [
                    Text(
                        '${p.name}  ${p.position.code}  •  '
                        'age ${p.age}',
                        style: theme.textTheme.titleSmall),
                    Text(p.role.label, style: theme.textTheme.bodySmall),
                    ScoutFindings(p),
                    if (last != null)
                      Wrap(children: [
                        ClubNameText(last.teamName,
                            style: theme.textTheme.bodySmall),
                        Text(': ${_juniorLine(p.position, last.stats)}',
                            style: theme.textTheme.bodySmall),
                      ]),
                    if (blocked != null)
                      Text(blocked,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: theme.colorScheme.error)),
                  ],
                );
              }(),
          ],
        ),
      ),
    ]);
  }
}
