import 'dart:math' as math;

import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/start_button.dart';
import 'player_screen.dart';

String _seasons(int years) => '$years season${years == 1 ? '' : 's'}';

String describeTerms(ContractTerms t) =>
    '${formatMoney(t.salary)} for ${_seasons(t.years)}';

class ManagementScreen extends StatelessWidget {
  const ManagementScreen({super.key});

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

    return PageList(children: [
      if (market) ...[
        _MarketCapPanel(league: league),
        const FreeAgentsPanel(),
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
                'Best first, at their asking price, while there is cap room. '
                'Players you let go are skipped. Anyone left unsigned becomes '
                'a free agent, and a young call-up holds the spot while clubs '
                'bid.'),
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
          ],
          onTap: (i) => openPlayer(context, everyone[i].id, team.id),
          rows: [
            for (final p in everyone)
              [
                p.name,
                p.overall,
                p.age,
                formatMoney(p.contract.salary),
                p.contract.years,
                p.contract.extension == null
                    ? '-'
                    : describeTerms(p.contract.extension!),
              ]
          ],
        ),
      ),
      const Panel(
        title: 'Coming later',
        child: Text('Trades, staff, facilities and finances.'),
      ),
    ]);
  }
}

class _CapBar extends StatelessWidget {
  const _CapBar(this.label, this.used, this.cap, this.note);
  final String label;
  final int used;
  final int cap;
  final String note;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$label: ${formatMoney(used)} of ${formatMoney(cap)}'),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: math.min(1, used / cap),
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 4),
            Text(note, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );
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
          _CapBar('This season', now, cap, '${formatMoney(cap - now)} unused.'),
          _CapBar(
            'Next season, signed so far',
            committed,
            cap,
            open == 0
                ? '${formatMoney(room)} unused.'
                : '$open spot${open == 1 ? '' : 's'} still open. Filling each '
                    'at the ${formatMoney(minSalary)} minimum leaves '
                    '${formatMoney(room)} to spend on top.',
          ),
        ],
      ),
    );
  }
}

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
              '${formatMoney(cap - now)} unused.'),
          if (league.bids.isNotEmpty)
            _CapBar('At most, with your bids', worst, cap,
                '${formatMoney(cap - worst)} left to bid with.'),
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
    ];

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
                      '${player.overall}  ${player.name}  '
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

class _FreeAgentRow extends StatelessWidget {
  const _FreeAgentRow(this.player);
  final Player player;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final bid = game.league!.bids[player.id];
    final theme = Theme.of(context);

    return _PlayerRow(
      key: ValueKey('free-${player.id}'),
      player: player,
      teamId: null,
      detail: '${player.role.label}  •  wants ${describeTerms(player.asking!)}',
      status: bid == null ? 'No bid from you' : 'Your bid: ${describeTerms(bid)}',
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
    final offersLeft = maxRejections - contract.rejections;

    final String status;
    final Color color;
    if (signed != null) {
      status = 'Re-signed: ${describeTerms(signed)}';
      color = const Color(0xFF66BB6A);
    } else if (contract.letGo) {
      status = 'Leaving when the season ends';
      color = theme.colorScheme.error;
    } else if (offersLeft <= 0) {
      status = 'Will not talk again this season';
      color = const Color(0xFFFFA726);
    } else {
      status = 'Wants ${describeTerms(player.asking!)}'
          '${contract.rejections > 0 ? '  •  $offersLeft offer${offersLeft == 1 ? '' : 's'} left' : ''}';
      color = theme.colorScheme.onSurface;
    }

    return _PlayerRow(
      key: ValueKey('expiring-${player.id}'),
      player: player,
      teamId: team.id,
      detail: 'Now ${formatMoney(contract.salary)}',
      status: status,
      color: color,
      actions: [
        if (signed == null) ...[
          TextButton(
            onPressed: () => reportOrder(
                context, game.setLetGo(player.id, !contract.letGo)),
            child: Text(contract.letGo ? 'Keep after all' : 'Let go'),
          ),
          FilledButton.tonal(
            onPressed: offersLeft > 0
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

/// Picks a salary between the minimum and [most], and a length.
class _TermsPicker extends StatelessWidget {
  const _TermsPicker({
    required this.salary,
    required this.most,
    required this.years,
    required this.onSalary,
    required this.onYears,
  });

  final int salary;
  final int most;
  final int years;
  final ValueChanged<int> onSalary;
  final ValueChanged<int> onYears;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
              tooltip: 'Lower the salary',
              onPressed: salary > minSalary
                  ? () => onSalary(salary - salaryStep)
                  : null,
              icon: const Icon(Icons.remove),
            ),
            SizedBox(
              width: 150,
              child: Text(formatMoney(salary),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall),
            ),
            IconButton(
              tooltip: 'Raise the salary',
              onPressed:
                  salary < most ? () => onSalary(salary + salaryStep) : null,
              icon: const Icon(Icons.add),
            ),
          ]),
          if (most > minSalary)
            Slider(
              value: salary.toDouble(),
              min: minSalary.toDouble(),
              max: most.toDouble(),
              onChanged: (v) =>
                  onSalary((v / salaryStep).round() * salaryStep),
            ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            children: [
              for (var n = 1; n <= maxContractYears; n++)
                ChoiceChip(
                  label: Text('$n yr'),
                  selected: n == years,
                  onSelected: (_) => onYears(n),
                ),
            ],
          ),
        ],
      );
}

/// Places or changes a bid for a free agent.
class BidDialog extends StatefulWidget {
  const BidDialog({super.key, required this.playerId});
  final String playerId;

  @override
  State<BidDialog> createState() => _BidDialogState();
}

class _BidDialogState extends State<BidDialog> {
  int? salary;
  int? years;
  bool sending = false;
  String? problem;

  Future<void> _send(ContractTerms terms) async {
    final game = GameScope.read(context);
    final navigator = Navigator.of(context);
    setState(() {
      sending = true;
      problem = null;
    });
    final refused = await game.placeBid(widget.playerId, terms);
    if (!mounted) return;
    if (refused == null) {
      navigator.pop();
      return;
    }
    setState(() {
      sending = false;
      problem = refused;
    });
  }

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league;
    final player = league?.freeAgents
        .where((p) => p.id == widget.playerId)
        .firstOrNull;
    if (league == null || player == null) {
      return AlertDialog(
        content: const Text('Bidding for that player has closed.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      );
    }
    final team = league.userTeam;
    final cap = league.config.salaryCap;
    final asking = player.asking!;
    final placed = league.bids[player.id];
    final highest =
        maxBid(team, league.freeAgents, league.bids, player, cap);
    final most = highest ?? minSalary;
    // Start from the bid already placed, or from what they ask.
    final amount =
        (salary ?? placed?.salary ?? asking.salary).clamp(minSalary, most);
    final length = years ?? placed?.years ?? asking.years;
    final terms = ContractTerms(amount, length);
    final blocked = validateBid(
        team, league.freeAgents, league.bids, player, terms, cap);
    // Who goes depends on how many others in the group win too; with this
    // bid alone, it is the first in line.
    final out = replaceable(team, player.position).firstOrNull;
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text('Bid for ${player.name}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${player.overall} OVR  •  age ${player.age}  •  '
                  '${player.role.label}'),
              Text('Asking ${describeTerms(asking)}.'),
              const SizedBox(height: 12),
              _TermsPicker(
                salary: amount,
                most: most,
                years: length,
                onSalary: (v) => setState(() {
                  salary = v.clamp(minSalary, most);
                  problem = null;
                }),
                onYears: (v) => setState(() {
                  years = v;
                  problem = null;
                }),
              ),
              const SizedBox(height: 10),
              if (out != null)
                Text(
                  'Makes way: ${out.name} (${out.overall} OVR, '
                  '${formatMoney(out.contract.salary)}), or the next in line '
                  'if you sign others too.',
                  style: theme.textTheme.bodySmall,
                ),
              Text(
                'Players may accept a little under their asking price. A '
                'better offer from another club wins.',
                style: theme.textTheme.bodySmall,
              ),
              if (blocked != null || problem != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(problem ?? blocked!,
                      style: TextStyle(color: theme.colorScheme.error)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
        FilledButton(
          onPressed: sending || blocked != null ? null : () => _send(terms),
          child: Text(sending
              ? 'Sending...'
              : placed == null
                  ? 'Place bid'
                  : 'Update bid'),
        ),
      ],
    );
  }
}

/// Negotiates a new deal. The player's answer appears here.
class OfferDialog extends StatefulWidget {
  const OfferDialog({super.key, required this.playerId});
  final String playerId;

  @override
  State<OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends State<OfferDialog> {
  int? salary;
  int? years;
  bool sending = false;
  String? answer;

  Future<void> _send(ContractTerms terms) async {
    final game = GameScope.read(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      sending = true;
      answer = null;
    });
    final (reply, problem) = await game.offerContract(widget.playerId, terms);
    if (!mounted) return;
    if (reply != null && reply.accepted) {
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(reply.message)));
      return;
    }
    setState(() {
      sending = false;
      answer = problem ?? reply?.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league;
    final team = league?.userTeam;
    final player = team?.maybePlayer(widget.playerId);
    final asking = player?.asking;
    if (league == null || team == null || player == null || asking == null) {
      return const AlertDialog(content: Text('That player is no longer here.'));
    }
    final cap = league.config.salaryCap;
    final most = math.max(minSalary, maxOffer(team, player, cap));
    // Start from what they ask, or the most there is room for.
    final amount = (salary ?? asking.salary).clamp(minSalary, most);
    final length = years ?? asking.years;
    final terms = ContractTerms(amount, length);
    final blocked = validateOffer(team, player, terms, cap);
    final offersLeft = maxRejections - player.contract.rejections;
    final theme = Theme.of(context);

    // A reply was about the old terms, so changing them clears it.
    void set(int value) => setState(() {
          salary = value.clamp(minSalary, most);
          answer = null;
        });

    return AlertDialog(
      title: Text('Offer to ${player.name}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${player.overall} OVR  •  age ${player.age}  •  now '
                  '${formatMoney(player.contract.salary)}'),
              Text('Asking ${describeTerms(asking)}.'),
              const SizedBox(height: 12),
              _TermsPicker(
                salary: amount,
                most: most,
                years: length,
                onSalary: set,
                onYears: (v) => setState(() {
                  years = v;
                  answer = null;
                }),
              ),
              const SizedBox(height: 10),
              Text(
                'Cap room left next season after this deal: '
                '${formatMoney(cap - (nextSeasonMinimum(team) - minSalary) - amount)}',
                style: theme.textTheme.bodySmall,
              ),
              Text(
                '$offersLeft offer${offersLeft == 1 ? '' : 's'} left before '
                'talks end. Players may accept a little under their asking '
                'price.',
                style: theme.textTheme.bodySmall,
              ),
              if (blocked != null || answer != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(answer ?? blocked!,
                      style: TextStyle(color: theme.colorScheme.error)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
        FilledButton(
          onPressed: sending || blocked != null ? null : () => _send(terms),
          child: Text(sending ? 'Waiting...' : 'Send offer'),
        ),
      ],
    );
  }
}
