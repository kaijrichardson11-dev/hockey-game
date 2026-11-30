part of 'development_screen.dart';

// Development > Minor leagues, My prospects and Progress. Imports are in
// development_screen.dart.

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
