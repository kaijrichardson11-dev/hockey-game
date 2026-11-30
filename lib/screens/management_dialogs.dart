part of 'management_screen.dart';

// Choosing a salary and a length, to offer a new deal or bid for a free agent.
// Imports are in management_screen.dart.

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
    final placed = league.bids[player.id];
    final highest =
        maxBid(team, league.freeAgents, league.bids, player, cap);
    final most = highest ?? minSalary;
    // Start from the bid already placed, or from what they earned before.
    final amount = (salary ?? placed?.salary ?? player.previousSalary)
        .clamp(minSalary, most);
    final length = years ?? placed?.years ?? 3;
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
              Text('Overall ${overallText(player)}  •  age ${player.age}  •  '
                  '${player.role.label}'),
              Text('Earned ${formatMoney(player.previousSalary)} before. What '
                  'they will sign for now is not known.'),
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
                  'Makes way: ${out.name} (${overallText(out)}, '
                  '${formatMoney(out.contract.salary)}), or the next in line '
                  'if you sign others too.',
                  style: theme.textTheme.bodySmall,
                ),
              Text(
                'You get one answer, when bidding closes. A better offer from '
                'another club wins.',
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
    if (league == null || team == null || player == null) {
      return const AlertDialog(content: Text('That player is no longer here.'));
    }
    final cap = league.config.salaryCap;
    final most = math.max(minSalary, maxOffer(team, player, cap));
    final tried = player.contract.turnedDown;
    // Start from the last offer, or from what they earn now.
    final amount = (salary ??
            tried.lastOrNull?.salary ??
            player.contract.salary)
        .clamp(minSalary, most);
    final length = years ?? tried.lastOrNull?.years ?? 3;
    final terms = ContractTerms(amount, length);
    final blocked = validateOffer(team, player, terms, cap);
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
              Text('Overall ${overallText(player)}  •  age ${player.age}  •  now '
                  '${formatMoney(player.contract.salary)}'),
              if (tried.isNotEmpty)
                Text('Turned down: ${tried.map(describeTerms).join('; ')}.'),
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
                'What they want is not known. Their replies tell you how close '
                'you are. Each player has limited patience, and an insulting '
                'offer wastes it and raises their price.',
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
