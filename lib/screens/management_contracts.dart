part of 'management_screen.dart';

// Management > Contracts: the salary cap, re-signing and cutting. In free agency
// and final cuts it also shows the market. Imports are in management_screen.dart.

class _ContractsTab extends StatelessWidget {
  const _ContractsTab();

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league!;
    final team = league.userTeam;
    final cap = league.config.salaryCap;
    final expiring = team.roster.where((p) => p.contract.expiring).toList()
      ..sort((a, b) => b.overall.compareTo(a.overall));
    final everyone = [...team.roster]
      ..sort((a, b) => b.contract.salary.compareTo(a.contract.salary));

    final market = league.phase == SeasonPhase.freeAgency;
    final cutting = league.phase == SeasonPhase.finalCuts;
    final over = payroll(team) - cap;

    return PageList(children: [
      if (market) ...[
        _MarketCapPanel(league: league),
        const FreeAgentsPanel(),
      ] else if (cutting) ...[
        _MarketCapPanel(league: league),
        Panel(
          title: 'Final cuts',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(over > 0
                  ? 'You are ${formatMoney(over)} over the cap. Cut players '
                      'below or trade until you are under. At the deadline, '
                      'players are cut for you.'
                  : 'You are under the cap and ready for the season.'),
              Text('Deadline in '
                  '${formatWait(league.nextSeasonStartMs - league.worldMs)}.'),
              if (over <= 0) ...[
                const SizedBox(height: 8),
                StartButton(label: 'Start season ${league.season + 1}'),
              ],
            ],
          ),
        ),
      ] else ...[
        _CapPanel(team: team, cap: cap),
        Panel(
          title: 'Expiring after this season',
          child: expiring.isEmpty
              ? const Text('Nobody is in the last season of a contract.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                      for (final p in expiring) _ExpiringRow(p),
                    ]),
        ),
        Panel(
          title: 'When the season ends',
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Re-sign my players automatically'),
            subtitle: const Text(
                'This overpays: about 15% more than each player hopes for, '
                'which is well above what you could talk them down to. It '
                'signs your best first and never goes over the cap. Players '
                'you let go are skipped. Anyone left unsigned becomes a free '
                'agent, and a young call-up holds the spot.'),
            value: team.plan.automation.autoResign,
            onChanged: (v) => reportOrder(
                context, game.editPlan((p) => p.automation.autoResign = v)),
          ),
        ),
      ],
      Panel(
        title: 'All contracts',
        child: StatTable(
          leftColumns: 1,
          columns: const [
            'Player', 'OVR', 'Age', 'Salary', 'Seasons left', 'New deal',
            'Morale', '',
          ],
          onTap: (i) => openPlayer(context, everyone[i].id, team.id),
          rows: [
            for (final p in everyone)
              [
                p.name,
                overallText(p),
                p.age,
                formatMoney(p.contract.salary),
                p.contract.years,
                p.contract.extension == null
                    ? '-'
                    : describeTerms(p.contract.extension!),
                moraleLabel(p.morale),
                _CutButton(p),
              ]
          ],
        ),
      ),
    ]);
  }
}

/// Releases a player, after saying what it will cost.
class _CutButton extends StatelessWidget {
  const _CutButton(this.player);
  final Player player;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league!;
    final team = league.userTeam;
    final blocked = league.isPlaying(team.id)
        ? 'Your club is playing.'
        : validateCut(team, player, league.config.salaryCap, league.phase);

    Future<void> cut() async {
      final dead = deadFromCutting(player);
      final change = payrollAfterCut(team, player) - payroll(team);
      // The prospects who can take the spot: those at the same position group.
      final eligible = [
        for (final p in team.prospects)
          if (sameGroup(p.position, player.position)) p
      ];
      final String? pick;
      if (eligible.isNotEmpty) {
        // The manager picks which prospect moves up.
        final chosen = await showDialog<String>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Cut ${player.name}?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Pick the prospect who takes the spot. '
                    '${formatMoney(dead.first)} a season stays on your cap.'),
                const SizedBox(height: 8),
                for (final p in eligible)
                  Card(
                    child: ListTile(
                      key: ValueKey('take-${p.id}'),
                      title: Text('${p.name}  ${p.position.code}  •  ${p.age}'),
                      subtitle: Text(p.report == null
                          ? 'Not watched by your scouts yet'
                          : 'Your scouts rate them ${p.report!.low}-'
                              '${p.report!.high}'),
                      onTap: () => Navigator.pop(context, p.id),
                    ),
                  ),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel')),
            ],
          ),
        );
        if (chosen == null || !context.mounted) return;
        pick = chosen;
      } else {
        // No prospect plays this position: a free player takes the spot.
        final yes = await confirmAction(
          context,
          title: 'Cut ${player.name}?',
          message: '${formatMoney(dead.first)} a season stays on your cap for '
              '${_seasons(dead.length)}. No prospect plays this position, so '
              'a free player who is really poor takes the spot. Payroll now '
              '${change <= 0 ? 'falls by ${formatMoney(-change)}' : 'rises by ${formatMoney(change)}'}. '
              'This cannot be undone.',
          action: 'Cut',
        );
        if (!yes || !context.mounted) return;
        pick = null;
      }
      await reportOrder(context, game.cut(player.id, prospectId: pick));
    }

    return Tooltip(
      message: blocked ?? 'Release ${player.name}',
      child: TextButton(
        key: ValueKey('cut-${player.id}'),
        onPressed: blocked == null ? cut : null,
        child: const Text('Cut'),
      ),
    );
  }
}

/// What cut players still cost.
class _DeadMoney extends StatelessWidget {
  const _DeadMoney(this.team);
  final Team team;

  @override
  Widget build(BuildContext context) => team.deadCap.isEmpty
      ? const SizedBox()
      : Text(
          'Includes cut players: ${[
            for (final d in team.deadCap)
              '${d.name} ${formatMoney(d.amounts.first)} '
                  '(${_seasons(d.amounts.length)} left)'
          ].join(', ')}.',
          style: Theme.of(context).textTheme.bodySmall,
        );
}

String _room(int room) => room >= 0
    ? '${formatMoney(room)} unused.'
    : '${formatMoney(-room)} over the cap.';

/// A bar of the salary cap. What is filled is spoken for, and what is empty is
/// the room left, matching the figure in [note].
class _CapBar extends StatelessWidget {
  const _CapBar(this.label, this.used, this.cap, this.note, {this.held = 0});
  final String label;
  final int used;
  final int cap;
  final String note;

  /// Money not signed yet but needed, such as the minimum salary for each open
  /// spot. It shows paler than what is signed.
  final int held;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = used + held > cap ? colors.error : colors.secondary;
    Widget bar(int amount, Color fill, [Color? track]) =>
        LinearProgressIndicator(
          value: math.min(1, amount / cap),
          minHeight: 10,
          borderRadius: BorderRadius.circular(5),
          color: fill,
          backgroundColor: track,
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('$label: ${formatMoney(used)} of ${formatMoney(cap)}'),
          const SizedBox(height: 4),
          Stack(children: [
            if (held > 0) ...[
              bar(used + held, color.withValues(alpha: .45)),
              bar(used, color, Colors.transparent),
            ] else
              bar(used, color),
          ]),
          const SizedBox(height: 4),
          Text(note, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _CapPanel extends StatelessWidget {
  const _CapPanel({required this.team, required this.cap});
  final Team team;
  final int cap;

  @override
  Widget build(BuildContext context) {
    final now = payroll(team);
    final committed = committedNextSeason(team);
    final open = unsignedPlayers(team);
    final room = cap - nextSeasonMinimum(team);

    return Panel(
      title: 'Salary cap',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CapBar('This season', now, cap, _room(cap - now)),
          _DeadMoney(team),
          const SizedBox(height: 8),
          _CapBar(
            'Next season, signed so far',
            committed,
            cap,
            open == 0
                ? _room(room)
                : '$open spot${open == 1 ? '' : 's'} still open. Counting each '
                    'at the ${formatMoney(minSalary)} minimum (the pale part): '
                    '${_room(room)}',
            held: nextSeasonMinimum(team) - committed,
          ),
          Text(
            'Between seasons you may commit up to '
            '${formatMoney(capCeiling(cap))}, but you must be back under '
            '${formatMoney(cap)} before the new season, by cutting or '
            'trading.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// One line of a negotiation list: who the player is, how things stand, and
/// what can be done.
class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    super.key,
    required this.player,
    required this.teamId,
    required this.detail,
    required this.status,
    required this.color,
    this.actions = const [],
  });

  final Player player;

  /// Null for a free agent.
  final String? teamId;
  final String detail;
  final String status;
  final Color color;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
            bottom: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          InkWell(
            onTap: () => openPlayer(context, player.id, teamId),
            child: SizedBox(
              width: 300,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      '${overallText(player)}  ${player.name}  '
                      '${player.position.code}  •  age ${player.age}',
                      style: theme.textTheme.titleSmall),
                  Text(detail, style: theme.textTheme.bodySmall),
                  Text(status,
                      style:
                          theme.textTheme.bodySmall?.copyWith(color: color)),
                ],
              ),
            ),
          ),
          if (actions.isNotEmpty) Wrap(spacing: 8, children: actions),
        ],
      ),
    );
  }
}

class _ExpiringRow extends StatelessWidget {
  const _ExpiringRow(this.player);
  final Player player;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final team = game.league!.userTeam;
    final theme = Theme.of(context);
    final contract = player.contract;
    final signed = contract.extension;
    final last = contract.turnedDown.lastOrNull;

    final String status;
    final Color color;
    if (signed != null) {
      status = 'Re-signed: ${describeTerms(signed)}';
      color = const Color(0xFF66BB6A);
    } else if (contract.movingOn) {
      status = 'Moving on after this season. Trade them or lose them.';
      color = theme.colorScheme.error;
    } else if (contract.letGo) {
      status = 'Leaving when the season ends';
      color = theme.colorScheme.error;
    } else if (player.refusesToResign) {
      status = 'Too unhappy to talk about a new deal';
      color = theme.colorScheme.error;
    } else if (contract.talksOver) {
      status = 'Will not talk again this season';
      color = const Color(0xFFFFA726);
    } else {
      status = last == null
          ? 'No offer made yet'
          : 'Turned down ${describeTerms(last)}';
      color = theme.colorScheme.onSurface;
    }

    return _PlayerRow(
      key: ValueKey('expiring-${player.id}'),
      player: player,
      teamId: team.id,
      detail: 'Now ${formatMoney(contract.salary)}  •  morale: '
          '${moraleLabel(player.morale)}',
      status: status,
      color: color,
      actions: [
        // Someone moving on has nothing left to talk about.
        if (signed == null && !contract.movingOn) ...[
          TextButton(
            onPressed: () => reportOrder(
                context, game.setLetGo(player.id, !contract.letGo)),
            child: Text(contract.letGo ? 'Keep after all' : 'Let go'),
          ),
          FilledButton.tonal(
            onPressed: !contract.talksOver && !player.refusesToResign
                ? () => showDialog<void>(
                      context: context,
                      builder: (_) => OfferDialog(playerId: player.id),
                    )
                : null,
            child: const Text('Make an offer'),
          ),
        ],
      ],
    );
  }
}
