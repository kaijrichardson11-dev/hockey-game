// Management > Trades: putting a trade together, and answering offers.
import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/role_icon.dart';
import '../widgets/team_name.dart';
import 'player_screen.dart';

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

/// Money moves in steps of a quarter of a million dollars.
const _cashStep = 250;

class TradesTab extends StatefulWidget {
  const TradesTab({super.key});

  @override
  State<TradesTab> createState() => _TradesTabState();
}

class _TradesTabState extends State<TradesTab>
    with AutomaticKeepAliveClientMixin {
  String? partnerId;
  final Set<String> give = {};
  final Set<String> take = {};

  /// Money in thousands, from us and to us.
  int cashGive = 0;
  int cashGet = 0;
  _Group group = _Group.all;
  bool sending = false;

  /// What a computer club said when it last turned an offer down.
  String? refusal;

  /// A half-built trade survives a look at another tab.
  @override
  bool get wantKeepAlive => true;

  void _toggle(Set<String> chosen, String id) => setState(() {
        if (!chosen.remove(id)) chosen.add(id);
        refusal = null;
      });

  void _clear() => setState(() {
        give.clear();
        take.clear();
        cashGive = 0;
        cashGet = 0;
        refusal = null;
      });

  Future<void> _propose(String otherId) async {
    final game = GameScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    if (game.confirmTrades) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Send this trade?'),
          content: const Text('Once it goes out, the other club acts on it.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Send'),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    setState(() {
      sending = true;
      refusal = null;
    });
    final (reply, problem) = await game.proposeTrade(otherId, [...give],
        [...take], cashGive: cashGive, cashGet: cashGet);
    if (!mounted) return;
    setState(() {
      sending = false;
      if (reply?.outcome == TradeOutcome.refused) {
        refusal = reply!.message;
      } else if (reply != null) {
        give.clear();
        take.clear();
        cashGive = 0;
        cashGet = 0;
      }
    });
    final said = problem ??
        (reply?.outcome == TradeOutcome.refused ? null : reply?.message);
    if (said != null) {
      messenger.showSnackBar(SnackBar(content: Text(said)));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    // A scout's suggestion arrives with the club and player already chosen.
    final game = GameScope.of(context);
    if (game.wantedTrade case (final club, final player)) {
      game.wantedTrade = null;
      partnerId = club;
      take
        ..clear()
        ..add(player);
      group = _Group.all;
      refusal = null;
    }
    final league = game.league!;
    final team = league.userTeam;
    final theme = Theme.of(context);
    final others = [
      for (final t in league.teams)
        if (t.id != team.id) t
    ]..sort((a, b) => a.name.compareTo(b.name));
    final partner =
        others.where((t) => t.id == partnerId).firstOrNull ?? others.first;
    // Whatever has moved since it was ticked drops out.
    final book = league.pickBook;
    bool holds(Team t, String id) {
      final pick = PickRef.parse(id);
      return pick == null
          ? t.maybePlayer(id) != null
          : book.tradable(pick, draftRounds) && book.ownerOf(pick) == t.id;
    }

    give.removeWhere((id) => !holds(team, id));
    take.removeWhere((id) => !holds(partner, id));

    final playing = [
      for (final t in [team, partner])
        if (league.isPlaying(t.id)) t
    ];
    final ready = (give.isNotEmpty || cashGive > 0) &&
        (take.isNotEmpty || cashGet > 0);
    final games = league.config.regularGames;
    final closed =
        tradingClosed(league.phase, league.currentRoundIndex, games);
    final deadline = tradeDeadline(games);
    final toGo = deadline - league.currentRoundIndex;
    final deadlineNote = closed
        ? tradingClosedMessage
        : league.phase == SeasonPhase.regular
            ? 'Trading closes after game $deadline of $games, until the '
                'playoffs are over. '
                '${toGo == 1 ? 'That is the next game.' : '$toGo games to go.'}'
            : null;
    final problem = closed
        ? tradingClosedMessage
        : playing.isNotEmpty
        ? 'The ${playing.first.name} are playing. Trade after the game.'
        : ready
            ? validateTrade(team, partner, [...give], [...take],
                league.config.salaryCap, league.phase, league.pickBook,
                cashGive: cashGive,
                cashGet: cashGet,
                // A club's budget is private to it, so the server checks the
                // other club can pay.
                partnerBudget: false)
            : null;
    final manager = league.managers[partner.id];
    final budget = team.operations.left;
    final anything = give.isNotEmpty ||
        take.isNotEmpty ||
        cashGive > 0 ||
        cashGet > 0;

    int salaries(Team t, Set<String> ids) => ids.fold(0,
        (sum, id) => sum + (t.maybePlayer(id)?.contract.salary ?? 0));

    Widget list(String title, Team t, Set<String> chosen, String side) {
      final players = [...t.roster]
        ..sort((a, b) => b.overall.compareTo(a.overall));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(title, style: theme.textTheme.titleSmall),
          ),
          for (final pick in book.heldBy(t.id, draftRounds))
            _AssetTile(
              key: ValueKey('$side-${pick.id}'),
              chosen: chosen.contains(pick.id),
              onTap: () => _toggle(chosen, pick.id),
              icon: const Icon(Icons.confirmation_number_outlined, size: 18),
              title: pickName(pick, (id) => league.team(id).name, t.id),
              subtitle: 'Draft pick',
            ),
          for (final p in players)
            if (group.shows(p.position))
              _AssetTile(
                key: ValueKey('$side-${p.id}'),
                chosen: chosen.contains(p.id),
                onTap: () => _toggle(chosen, p.id),
                icon: RoleIcons(p, size: 18),
                title: '${p.name}  ${p.position.code}',
                subtitle: 'Age ${p.age}  •  '
                    '${formatMoney(p.contract.salary)}, '
                    '${p.contract.expiring ? 'last season' : '${p.contract.years} seasons'}'
                    '${league.gamesOut(p) > 0 ? '  •  injured' : ''}',
                trailing: RatingTag(p, size: 12),
                info: () => openPlayer(context, p.id, t.id),
              ),
        ],
      );
    }

    final sendSide = _TradeSide(
      title: 'You send',
      empty: 'Nothing yet',
      items: [
        for (final id in give)
          _ChosenRow(
            label: _assetLabel(league, team.id, id),
            onRemove: () => _toggle(give, id),
          ),
      ],
      money: _MoneyRow(
        amount: cashGive,
        max: budget ~/ _cashStep * _cashStep,
        onChanged: (v) => setState(() {
          cashGive = v;
          refusal = null;
        }),
      ),
    );
    final getSide = _TradeSide(
      title: 'You get',
      empty: 'Nothing yet',
      items: [
        for (final id in take)
          _ChosenRow(
            label: _assetLabel(league, partner.id, id),
            onRemove: () => _toggle(take, id),
          ),
      ],
      money: _MoneyRow(
        amount: cashGet,
        max: maxTradeCash,
        onChanged: (v) => setState(() {
          cashGet = v;
          refusal = null;
        }),
      ),
    );

    return PageList(children: [
      if (deadlineNote != null)
        Panel(
          key: const ValueKey('trade-deadline'),
          title: 'Trade deadline',
          child: Text(deadlineNote,
              style: closed
                  ? TextStyle(color: theme.colorScheme.error)
                  : theme.textTheme.bodyMedium),
        ),
      if (league.tradeOffers.isNotEmpty) const _OffersPanel(),
      Panel(
        title: 'Trade with',
        // Every club is in view at once: the buttons wrap onto more rows as
        // needed, rather than running off the side of the screen.
        child: Wrap(
          key: const ValueKey('trade-partner'),
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final t in others)
              ChoiceChip(
                key: ValueKey('partner-${t.id}'),
                showCheckmark: false,
                avatar: TeamBadge(t, size: 18),
                label: Text(t.abbreviation),
                tooltip: league.managers[t.id] == null
                    ? t.name
                    : '${t.name}  (${league.managers[t.id]})',
                selected: t.id == partner.id,
                onSelected: (_) => setState(() {
                  partnerId = t.id;
                  take.clear();
                  cashGet = 0;
                  refusal = null;
                }),
              ),
          ],
        ),
      ),
      Panel(
        title: 'Your trade with',
        trailing: TeamName(partner,
            style: theme.textTheme.titleMedium,
            overflow: TextOverflow.ellipsis),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              manager == null
                  ? 'Computer club: it answers at once.'
                  : 'Run by $manager: they have to accept.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, box) => box.maxWidth < 560
                  ? Column(children: [
                      sendSide,
                      const SizedBox(height: 10),
                      getSide,
                    ])
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: sendSide),
                        const SizedBox(width: 12),
                        Expanded(child: getSide),
                      ],
                    ),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 16, runSpacing: 4, children: [
              if (ready)
                Text(
                  'Salaries: ${formatMoney(salaries(team, give))} out, '
                  '${formatMoney(salaries(partner, take))} in.',
                  style: theme.textTheme.bodySmall,
                ),
              Text(
                cashGive == 0 && cashGet == 0
                    ? 'Budget left: ${formatMoney(budget)}'
                    : 'Budget left: ${formatMoney(budget)}, after the trade '
                        '${formatMoney(budget - cashGive + cashGet)}',
                style: theme.textTheme.bodySmall,
              ),
            ]),
            if (problem != null || refusal != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(problem ?? refusal!,
                    style: TextStyle(color: theme.colorScheme.error)),
              ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: anything && !sending ? _clear : null,
                  child: const Text('Clear'),
                ),
                FilledButton(
                  onPressed: sending || !ready || problem != null
                      ? null
                      : () => _propose(partner.id),
                  child: Text(sending
                      ? 'Sending...'
                      : manager == null
                          ? 'Propose trade'
                          : 'Send offer to $manager'),
                ),
              ],
            ),
          ],
        ),
      ),
      Panel(
        title: 'Choose players and picks',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final g in _Group.values)
                ChoiceChip(
                  label: Text(g.label),
                  selected: group == g,
                  onSelected: (_) => setState(() => group = g),
                ),
            ]),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, box) => box.maxWidth < 700
                  ? Column(children: [
                      list('From us', team, give, 'give'),
                      const SizedBox(height: 14),
                      list('From them', partner, take, 'get'),
                    ])
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: list('From us', team, give, 'give')),
                        const SizedBox(width: 16),
                        Expanded(
                            child: list('From them', partner, take, 'get')),
                      ],
                    ),
            ),
          ],
        ),
      ),
    ]);
  }
}

/// A player or pick in a few words, for the trade summary.
String _assetLabel(LeagueView league, String holder, String id) {
  final pick = PickRef.parse(id);
  if (pick != null) {
    return pickName(pick, (c) => league.team(c).name, holder);
  }
  final p = league.team(holder).maybePlayer(id);
  return p == null
      ? 'someone who has left'
      : '${p.name}  ${p.position.code}  •  '
          '${formatMoney(p.contract.salary)}';
}

/// One line of a trade side: a player or pick, with a way to take it back out.
class _ChosenRow extends StatelessWidget {
  const _ChosenRow({required this.label, required this.onRemove});
  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
        IconButton(
          tooltip: 'Take it out of the trade',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.close, size: 18),
          onPressed: onRemove,
        ),
      ]);
}

/// Money on one side of a trade, moved a step at a time.
class _MoneyRow extends StatelessWidget {
  const _MoneyRow({
    required this.amount,
    required this.max,
    required this.onChanged,
  });

  /// Thousands.
  final int amount;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(children: [
        const Icon(Icons.payments_outlined, size: 18),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
              amount == 0 ? 'No money' : 'Money  ${formatMoney(amount)}',
              overflow: TextOverflow.ellipsis),
        ),
        IconButton(
          tooltip: 'Less money',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.remove_circle_outline),
          onPressed:
              amount >= _cashStep ? () => onChanged(amount - _cashStep) : null,
        ),
        IconButton(
          tooltip: 'More money',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.add_circle_outline),
          onPressed: amount + _cashStep <= max
              ? () => onChanged(amount + _cashStep)
              : null,
        ),
      ]);
}

/// One side of the trade summary: what goes in it and the money.
class _TradeSide extends StatelessWidget {
  const _TradeSide({
    required this.title,
    required this.empty,
    required this.items,
    required this.money,
  });

  final String title;
  final String empty;
  final List<Widget> items;
  final Widget money;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            if (items.isEmpty)
              Text(empty, style: theme.textTheme.bodySmall)
            else
              ...items,
            const Divider(height: 16),
            money,
          ],
        ),
      ),
    );
  }
}

/// A player or pick that can be ticked into a trade. A tap toggles it; the info
/// button opens the player's page.
class _AssetTile extends StatelessWidget {
  const _AssetTile({
    super.key,
    required this.chosen,
    required this.onTap,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.info,
  });

  final bool chosen;
  final VoidCallback onTap;
  final Widget icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: chosen
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(children: [
              Icon(chosen ? Icons.check_box : Icons.check_box_outline_blank,
                  size: 20),
              const SizedBox(width: 8),
              icon,
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 6),
                trailing!,
              ],
              if (info != null)
                IconButton(
                  tooltip: 'About $title',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.info_outline, size: 18),
                  onPressed: info,
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Offers waiting for an answer, both ways.
class _OffersPanel extends StatelessWidget {
  const _OffersPanel();

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league!;
    final me = league.userTeamId;

    return Panel(
      title: 'Open offers',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final o in league.tradeOffers)
            Padding(
              key: ValueKey('offer-${o.id}'),
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      o.toId == me
                          ? 'From the ${league.team(o.fromId).name}'
                          : 'To the ${league.team(o.toId).name}, waiting for '
                              'an answer',
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 4),
                  _Assets('You get', o.toId == me ? o.fromId : o.toId,
                      o.toId == me ? o.give : o.get),
                  _Assets('You give', o.toId == me ? o.toId : o.fromId,
                      o.toId == me ? o.get : o.give),
                  if (o.cashGive > 0 || o.cashGet > 0)
                    Text(
                      'Money: '
                      '${formatMoney(o.toId == me ? o.cashGive : o.cashGet)} in, '
                      '${formatMoney(o.toId == me ? o.cashGet : o.cashGive)} out',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: 4),
                  Wrap(spacing: 8, children: [
                    if (o.toId == me) ...[
                      FilledButton(
                        onPressed: () => reportOrder(
                            context, game.answerTrade(o.id, true)),
                        child: const Text('Accept'),
                      ),
                      TextButton(
                        onPressed: () => reportOrder(
                            context, game.answerTrade(o.id, false)),
                        child: const Text('Decline'),
                      ),
                    ] else
                      TextButton(
                        onPressed: () =>
                            reportOrder(context, game.cancelTrade(o.id)),
                        child: const Text('Withdraw offer'),
                      ),
                  ]),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// What one side of an offer holds, each player with their role.
class _Assets extends StatelessWidget {
  const _Assets(this.lead, this.holder, this.ids);
  final String lead;
  final String holder;
  final Iterable<String> ids;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Wrap(
        spacing: 10,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(ids.isEmpty ? '$lead: nobody' : '$lead:'),
          for (final id in ids)
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (league.team(holder).maybePlayer(id) case final player?) ...[
                RoleIcons(player, size: 18),
                const SizedBox(width: 3),
              ],
              Flexible(child: Text(_assetLabel(league, holder, id))),
            ]),
        ],
      ),
    );
  }
}
