part of 'management_screen.dart';

// The free agent market. Imports are in management_screen.dart.

/// The cap while bidding: contracts are already those of the coming season.
class _MarketCapPanel extends StatelessWidget {
  const _MarketCapPanel({required this.league});
  final LeagueView league;

  @override
  Widget build(BuildContext context) {
    final team = league.userTeam;
    final cap = league.config.salaryCap;
    final now = payroll(team);
    final worst =
        payrollWithBids(team, bidList(league.freeAgents, league.bids));

    return Panel(
      title: 'Salary cap',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CapBar('Season ${league.season + 1}, signed so far', now, cap,
              _room(cap - now)),
          if (league.bids.isNotEmpty)
            _CapBar('At most, with your bids', worst, cap, _room(cap - worst)),
          _DeadMoney(team),
          Text(
            'You may go as high as ${formatMoney(capCeiling(cap))} while '
            'bidding. Anything over ${formatMoney(cap)} must be cut or traded '
            'away before the season.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

enum _MarketFilter {
  all('All'),
  forwards('Forwards'),
  defense('Defense'),
  goalies('Goalies');

  const _MarketFilter(this.label);
  final String label;

  bool shows(Position p) => switch (this) {
        all => true,
        forwards => p.isForward,
        defense => p == Position.d,
        goalies => p == Position.g,
      };
}

class FreeAgentsPanel extends StatefulWidget {
  const FreeAgentsPanel({super.key});

  @override
  State<FreeAgentsPanel> createState() => _FreeAgentsPanelState();
}

class _FreeAgentsPanelState extends State<FreeAgentsPanel> {
  _MarketFilter filter = _MarketFilter.all;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final theme = Theme.of(context);
    final players = [
      for (final p in league.freeAgents)
        if (filter.shows(p.position)) p
    ]..sort((a, b) {
        if (a.rank != b.rank) return b.rank - a.rank;
        // The unwatched go by what they used to earn.
        return a.previousSalary != b.previousSalary
            ? b.previousSalary - a.previousSalary
            : a.lastName.compareTo(b.lastName);
      });

    return Panel(
      title: 'Free agents',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Offers are secret, and you can change yours until bidding closes. '
            'Then each player takes the offer they like best, if any is good '
            'enough. Other clubs are bidding too. A player you sign replaces '
            'your lowest-rated player in the same group (forwards, defense or '
            'goalies) who earns ${formatMoney(depthSalary)} or less.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Text('Left alone, bidding closes in '
              '${formatWait(league.nextSeasonStartMs - league.worldMs)}.'),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: StartButton(
                label: 'Close bidding and start season ${league.season + 1}'),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final f in _MarketFilter.values)
              ChoiceChip(
                label: Text(f.label),
                selected: filter == f,
                onSelected: (_) => setState(() => filter = f),
              ),
          ]),
          const SizedBox(height: 4),
          if (players.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Nobody is available.'),
            ),
          for (final p in players) _FreeAgentRow(p),
        ],
      ),
    );
  }
}

class _FreeAgentRow extends StatelessWidget {
  const _FreeAgentRow(this.player);
  final Player player;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final bid = game.league!.bids[player.id];
    final theme = Theme.of(context);
    // Someone who chose to leave your club will not come back to it.
    final leftYou = player.movedOnFrom == game.league!.userTeamId;

    return _PlayerRow(
      key: ValueKey('free-${player.id}'),
      player: player,
      teamId: null,
      detail: '${player.role.label}  •  earned '
          '${formatMoney(player.previousSalary)}',
      status: leftYou
          ? 'Chose to move on from your club'
          : bid == null
              ? 'No bid from you'
              : 'Your bid: ${describeTerms(bid)}',
      color: bid == null
          ? theme.colorScheme.onSurfaceVariant
          : const Color(0xFF66BB6A),
      actions: [
        if (bid != null)
          TextButton(
            onPressed: () =>
                reportOrder(context, game.withdrawBid(player.id)),
            child: const Text('Withdraw'),
          ),
        if (!leftYou)
          FilledButton.tonal(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => BidDialog(playerId: player.id),
            ),
            child: Text(bid == null ? 'Bid' : 'Change bid'),
          ),
      ],
    );
  }
}
