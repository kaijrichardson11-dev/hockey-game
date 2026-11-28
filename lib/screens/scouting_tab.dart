import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/links.dart';
import '../widgets/role_icon.dart';
import 'player_screen.dart';

/// A rival's player, or a free agent, that a scout has had a look at.
class _Watched {
  _Watched(this.player, this.team);
  final Player player;

  /// Null for a free agent.
  final Team? team;
}

/// Why a watched player is worth going after, and how much.
class _Target {
  _Target(this.watched, this.score, this.reasons);
  final _Watched watched;
  final double score;
  final List<Widget> reasons;
}

const _targetsShown = 8;
const _gold = Color(0xFFFFCA28);
const _green = Color(0xFF66BB6A);

/// What a club's scouts have learned about everyone else, and who it might try
/// to trade for.
class LeagueScoutingTab extends StatefulWidget {
  const LeagueScoutingTab({super.key});

  @override
  State<LeagueScoutingTab> createState() => _LeagueScoutingTabState();
}

class _LeagueScoutingTabState extends State<LeagueScoutingTab> {
  bool targets = true;
  String group = 'All';

  static const _groups = ['All', 'Forwards', 'Defense', 'Goalies'];

  bool _shows(Position p) => switch (group) {
        'Forwards' => p.isForward,
        'Defense' => p == Position.d,
        'Goalies' => p == Position.g,
        _ => true,
      };

  /// Rates a rival's player as a trade target. Only players worth asking about
  /// are rated: those who are unhappy or short of ice time, or paid well under
  /// their worth. Once the club has said which roles it needs, only those roles
  /// count. A target has to be better than the weakest regular at their spot.
  _Target? _judge(Team mine, _Watched w) {
    final p = w.player;
    final report = p.report!;
    if (w.team == null) return null;
    final needs = mine.operations.needs;
    if (needs.isNotEmpty && !needs.contains(p.role)) return null;
    if (!report.mightMove && !report.shortOfIceTime && !report.goodValue) {
      return null;
    }
    final dressed = {
      ...mine.plan.forwardLines.expand((l) => l),
      ...mine.plan.defensePairs.expand((l) => l),
      mine.plan.goalies.first,
    };
    final regulars = [
      for (final x in mine.roster)
        if (dressed.contains(x.id) && sameGroup(x.position, p.position)) x.rank
    ]..sort();
    final weakest = regulars.isEmpty ? 0 : regulars.first;
    final gain = report.mid - weakest;
    // They would have to play for you.
    if (gain <= 0) return null;
    final upside = report.knowsFuture
        ? (report.futureLow + report.futureHigh) / 2 - report.mid
        : 0.0;
    final rising = report.trend == Trend.rising;
    final fills = needs.contains(p.role);
    final score = gain.clamp(0, 12) * .6 +
        (fills ? 6 : 0) +
        (report.mightMove ? 6 : 0) +
        (report.shortOfIceTime ? 4 : 0) +
        (report.goodValue ? 5 : 0) +
        (rising ? 2 : 0) +
        upside.clamp(0, 10) * .3;
    final what = groupName(p.position);
    return _Target(w, score, [
      if (report.mightMove)
        const Fact(Icons.mood_bad, 'Unhappy, or on the way out', color: _gold),
      if (report.shortOfIceTime)
        const Fact(Icons.event_seat, 'Short of ice time at their club'),
      if (report.goodValue)
        const Fact(Icons.savings, 'Paid well under their level', color: _green),
      if (fills)
        Fact(Icons.flag, 'Fills a role you need: ${p.role.label}'),
      Fact(Icons.upgrade, 'Better than your weakest $what by about $gain',
          color: _green),
      if (rising && upside >= 5)
        const Fact(Icons.rocket_launch, 'Plenty of room to grow',
            color: _gold),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league!;
    final mine = league.userTeam;
    final theme = Theme.of(context);
    final watched = [
      for (final t in league.teams)
        if (t.id != mine.id)
          for (final p in t.roster)
            if (p.report != null) _Watched(p, t),
      for (final p in league.freeAgents)
        if (p.report != null) _Watched(p, null),
    ];
    final watching =
        mine.operations.scouts.where((s) => s.task == ScoutTask.league).length;

    Widget card(_Watched w, {List<Widget> reasons = const [], int? number}) {
      final p = w.player;
      final team = w.team;
      return Container(
        key: ValueKey('watched-${p.id}'),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: Border(
              top: BorderSide(color: theme.colorScheme.outlineVariant)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              if (number != null) ...[
                CircleAvatar(radius: 11, child: Text('$number')),
                const SizedBox(width: 8),
              ],
              if (team != null) ...[
                TeamBadge(team, size: 22),
                const SizedBox(width: 6),
              ],
              RoleIcon(p.role, size: 18),
              const SizedBox(width: 4),
              Expanded(
                child: InkWell(
                  onTap: () => openPlayer(context, p.id, team?.id),
                  child: Text(
                      '${p.name}  ${p.position.code}  •  ${p.age}'
                      '${team == null ? '  •  free agent' : ''}',
                      style: theme.textTheme.titleSmall),
                ),
              ),
            ]),
            const SizedBox(height: 4),
            ScoutFindings(p),
            const SizedBox(height: 4),
            Wrap(spacing: 10, runSpacing: 4, children: [
              Fact(Icons.sports_hockey, seasonLine(p)),
              Fact(Icons.attach_money, formatMoney(p.contract.salary)),
              ...reasons,
            ]),
            if (number != null && team != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => game.lookToTrade(team.id, p.id),
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: Text('Offer a trade to ${team.abbreviation}'),
                ),
              ),
          ],
        ),
      );
    }

    final List<Widget> body;
    if (targets) {
      final list = [
        for (final w in watched)
          if (_shows(w.player.position))
            ?_judge(mine, w)
      ]..sort((a, b) {
          final d = b.score.compareTo(a.score);
          return d != 0
              ? d
              : a.watched.player.id.compareTo(b.watched.player.id);
        });
      body = [
        Text(
          'Players you could get: ones who are unhappy, short of ice time or '
          'paid well under their worth, and who would play for you.',
          style: theme.textTheme.bodySmall,
        ),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Nobody to suggest yet. The longer your scouts watch '
                'other teams, the more they find.'),
          ),
        for (final (i, t) in list.take(_targetsShown).indexed)
          card(t.watched, reasons: t.reasons, number: i + 1),
      ];
    } else {
      final list = [
        for (final w in watched)
          if (_shows(w.player.position)) w
      ]..sort((a, b) => b.player.rank != a.player.rank
          ? b.player.rank - a.player.rank
          : a.player.id.compareTo(b.player.id));
      body = [
        Text(
            'Everyone watched so far, best first. Anyone missing has not been '
            'seen yet.',
            style: theme.textTheme.bodySmall),
        for (final w in list) card(w),
      ];
    }

    return PageList(children: [
      if (watching == 0)
        const Panel(
          child: Prompt(
              'Nobody is watching other teams. Give a scout the "Other teams" '
              'job to find trade targets.',
              link: 'scouts'),
        ),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(
                value: true,
                icon: Icon(Icons.swap_horiz),
                label: Text('Trade targets')),
            ButtonSegment(
                value: false,
                icon: const Icon(Icons.visibility),
                label: Text('Watched (${watched.length})')),
          ],
          selected: {targets},
          onSelectionChanged: (v) => setState(() => targets = v.first),
        ),
      ),
      if (targets)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _NeedsPanel(game: game, mine: mine),
        ),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final g in _groups)
            ChoiceChip(
              label: Text(g),
              selected: group == g,
              onSelected: (_) => setState(() => group = g),
            ),
        ]),
      ),
      Panel(
        title: targets ? 'Who to try to trade for' : 'Watched players',
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
      ),
    ]);
  }
}

/// The roles the club needs. Scouts on other teams look at those players first,
/// and trade targets are limited to them. Chips, so they are quick to change.
class _NeedsPanel extends StatelessWidget {
  const _NeedsPanel({required this.game, required this.mine});
  final GameController game;
  final Team mine;

  @override
  Widget build(BuildContext context) {
    final needs = mine.operations.needs;
    final full = needs.length >= maxTeamNeeds;

    Widget chip(Role role) {
      final on = needs.contains(role);
      return FilterChip(
        avatar: RoleIcon(role, size: 16),
        label: Text(role.label),
        selected: on,
        // Once enough roles are picked, another has to be unpicked first.
        onSelected: !on && full
            ? null
            : (selected) {
                final next = {...needs};
                if (selected) {
                  next.add(role);
                } else {
                  next.remove(role);
                }
                reportOrder(context, game.setNeeds(next));
              },
      );
    }

    return Panel(
      title: 'Roles your team needs',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            needs.isEmpty
                ? 'Pick up to $maxTeamNeeds roles. Until you do, trade targets '
                    'can be in any role.'
                : '${needs.length} of $maxTeamNeeds picked. Scouts on other '
                    'teams look at these first, and trade targets are only in '
                    'these roles.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final r in Role.forwards) chip(r),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final r in Role.defense) chip(r),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final r in Role.goalies) chip(r),
          ]),
        ],
      ),
    );
  }
}

/// A player's season so far, or last season's before this one starts.
String seasonLine(Player p) {
  final now = p.season.gp > 0;
  final s = now
      ? p.season
      : p.history.isEmpty
          ? null
          : p.history.last.stats;
  if (s == null || s.gp == 0) return 'No games yet';
  final when = now ? '' : 'Last season: ';
  return p.position == Position.g
      ? '$when${s.gp} GP, ${s.savePct.toStringAsFixed(3)} SV%'
      : '$when${s.gp} GP, ${s.goals} G, ${s.points} P, '
          '${p.season.gp > 0 ? '${s.toiPerGame} a game' : '${s.assists} A'}';
}
