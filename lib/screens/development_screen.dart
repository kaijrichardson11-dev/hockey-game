import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/club_widgets.dart';
import '../widgets/common.dart';
import '../widgets/start_button.dart';
import '../widgets/links.dart';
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

/// This season's whole class in one list, best first as far as anyone at this
/// club can tell.
class _TopProspects extends StatefulWidget {
  const _TopProspects();

  @override
  State<_TopProspects> createState() => _TopProspectsState();
}

class _TopProspectsState extends State<_TopProspects> {
  _Group group = _Group.all;
  bool all = false;

  static const _shown = 20;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final list = _ranked(league,
        league.draftClass.where((p) => group.shows(p.player.position)));
    final watching = league.userTeam.operations.scouts
        .any((s) => s.task == ScoutTask.prospects);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!watching)
        const Panel(
          child: Prompt(
              'Nobody is scouting prospects. Give a scout the "Prospects" job.',
              link: 'scouts'),
        ),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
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
        title: 'Top prospects',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Scouted players come first, by what they are and may become. '
              'The rest are in order of their statistics.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (list.isEmpty)
              const ActionRow(children: [
                Text('A new class arrives with the next season.')
              ]),
            for (final (i, p) in list.take(all ? list.length : _shown).indexed)
              _ProspectRow(p, number: i + 1),
            if (!all && list.length > _shown)
              TextButton(
                onPressed: () => setState(() => all = true),
                child: Text('Show all ${list.length}'),
              ),
          ],
        ),
      ),
    ]);
  }
}

class _ProspectRow extends StatelessWidget {
  const _ProspectRow(this.prospect, {this.action, this.number});
  final Prospect prospect;
  final Widget? action;

  /// Where they stand on the top prospects list.
  final int? number;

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
        action: action,
        children: [
          Text(
              '${number == null ? '' : '$number.  '}${p.name}  '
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
        const _TopProspects(),
        if (draft != null && draft.done) _Results(draft: draft),
      ]);
    }
    if (!draft.started) {
      // Picks may have changed hands: show who will make each one.
      final book = league.pickBook;
      final all = [
        for (var i = 0; i < draft.order.length; i++)
          book.ownerOf(PickRef(
              draft.season, i ~/ league.teams.length + 1, draft.order[i]))
      ];
      final first = all.take(league.teams.length).toList();
      final mine = [
        for (var i = 0; i < all.length; i++)
          if (all[i] == league.userTeamId) i + 1
      ];
      return PageList(children: [
        Panel(
          title: 'Season ${draft.season} draft',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  '${mine.isEmpty ? 'You have no picks this year' : 'Your picks: ${mine.map(ordinal).join(', ')} overall'}. '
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
        const _TopProspects(),
        Panel(
          title: 'Order in each round',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < first.length; i++)
                Text(
                  '${i + 1}. ${league.team(first[i]).name}',
                  style: first[i] == league.userTeamId
                      ? const TextStyle(fontWeight: FontWeight.bold)
                      : null,
                ),
            ],
          ),
        ),
      ]);
    }

    final onClock = draft.onClock;
    final myTurn = onClock == league.userTeamId;
    final number = draft.picks.length + 1;
    final round = draft.picks.length ~/ league.teams.length + 1;
    final left = league.nextSeasonStartMs - league.worldMs;

    return PageList(children: [
      Panel(
        title: 'Round $round  •  pick $number of ${draft.order.length}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (onClock != null)
              Text(
                myTurn
                    ? 'You are on the clock: ${_clock(left)} left.'
                    : 'On the clock: the ${league.team(onClock).name}, '
                        '${_clock(left)} left.',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            for (final p in draft.picks.reversed.take(5)) _pickLine(league, p),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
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
        title: 'Available',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final p in _ranked(
                league,
                league.available
                    .where((p) => group.shows(p.player.position))))
              _ProspectRow(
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
      title: 'Season ${draft.season} draft results',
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
