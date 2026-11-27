import 'dart:math' as math;

import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/fit_rating.dart';
import 'player_screen.dart';
import 'role_guide_screen.dart';

/// The groups of slots in a game plan.
enum SlotGroup {
  forwards,
  defense,
  goalies,
  powerPlay,
  penaltyKill;

  List<List<String>> of(GamePlan plan) => switch (this) {
        forwards => plan.forwardLines,
        defense => plan.defensePairs,
        goalies => [plan.goalies],
        powerPlay => plan.powerPlay,
        penaltyKill => plan.penaltyKill,
      };

  bool accepts(Player p) => switch (this) {
        forwards => p.position.isForward,
        defense => p.position == Position.d,
        goalies => p.position == Position.g,
        powerPlay || penaltyKill => p.position != Position.g,
      };

  /// A player may serve on several special teams units, but only once in the
  /// even strength lineup.
  bool get isSpecialTeams => this == powerPlay || this == penaltyKill;
}

/// One place on a line.
class Slot {
  const Slot(this.group, this.row, this.col);
  final SlotGroup group;
  final int row;
  final int col;

  String playerIn(GamePlan plan) => group.of(plan)[row][col];

  @override
  bool operator ==(Object other) =>
      other is Slot &&
      other.group == group &&
      other.row == row &&
      other.col == col;

  @override
  int get hashCode => Object.hash(group, row, col);
}

/// A player being dragged, and the slot they came from (null from the bench).
class Dragged {
  const Dragged(this.playerId, [this.from]);
  final String playerId;
  final Slot? from;
}

/// Whether [drag] may be dropped on [target].
bool canDrop(Team team, GamePlan plan, Dragged drag, Slot target) {
  if (!target.group.accepts(team.player(drag.playerId))) return false;
  if (drag.from == target) return false;
  if (!target.group.isSpecialTeams) return true;

  final unit = target.group.of(plan)[target.row];
  final from = drag.from;
  final sameUnit = from != null &&
      from.group == target.group &&
      from.row == target.row;
  // Reordering within a unit is always fine.
  if (sameUnit) return true;
  if (from != null && from.group.isSpecialTeams) {
    // Moving between units swaps the two; neither may end up with a double.
    final displaced = target.playerIn(plan);
    final source = from.group.of(plan)[from.row];
    return !unit.contains(drag.playerId) &&
        (displaced.isEmpty || !source.contains(displaced));
  }
  return true;
}

/// Puts the dragged player in [target]. Whoever was there takes the dragged
/// player's old place, or goes to the bench.
void applyDrop(GamePlan plan, Dragged drag, Slot target) {
  final group = target.group.of(plan);
  if (!target.group.isSpecialTeams) {
    GamePlan.assign(group, target.row, target.col, drag.playerId);
    return;
  }
  final unit = group[target.row];
  final from = drag.from;
  final displaced = unit[target.col];
  final already = unit.indexOf(drag.playerId);
  if (already >= 0) {
    unit[already] = displaced;
  } else if (from != null && from.group.isSpecialTeams) {
    from.group.of(plan)[from.row][from.col] = displaced;
  }
  unit[target.col] = drag.playerId;
}

/// The squad screen: drag players between the lines and the bench. Each tab
/// fits the window, so nothing ever scrolls out of reach.
class LinesEditor extends StatelessWidget {
  const LinesEditor({super.key});

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    if (game.league == null) return const SizedBox();
    final empty = game.emptySlots;

    return DefaultTabController(
      length: 3,
      child: Column(children: [
        Row(children: [
          const Expanded(
            child: TabBar(tabs: [
              Tab(text: 'Forwards'),
              Tab(text: 'Defense'),
              Tab(text: 'Special'),
            ]),
          ),
          IconButton(
            tooltip: "Use the coach's lines",
            // The coaches' opinion of each player stays on the server.
            onPressed: () => reportOrder(context, game.useCoachLines()),
            icon: const Icon(Icons.auto_fix_high),
          ),
          IconButton(
            tooltip: 'Role guide',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const RoleGuideScreen())),
            icon: const Icon(Icons.menu_book),
          ),
        ]),
        if (empty > 0)
          Material(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(children: [
                Expanded(
                  child: Text(
                    '$empty empty ${empty == 1 ? 'spot' : 'spots'}. Not saved '
                    'until filled; your last full lineup still plays.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TextButton(
                    onPressed: game.discardLineDraft,
                    child: const Text('Undo')),
              ]),
            ),
          ),
        const Expanded(
          child: TabBarView(
            // Sideways swipes belong to dragging players, not changing tabs.
            physics: NeverScrollableScrollPhysics(),
            children: [
              _Board(
                rows: [
                  _RowSpec('Line 1', SlotGroup.forwards, 0),
                  _RowSpec('Line 2', SlotGroup.forwards, 1),
                  _RowSpec('Line 3', SlotGroup.forwards, 2),
                  _RowSpec('Line 4', SlotGroup.forwards, 3),
                ],
                columns: ['LW', 'C', 'RW'],
                benchGroups: [SlotGroup.forwards],
              ),
              _Board(
                rows: [
                  _RowSpec('Pair 1', SlotGroup.defense, 0),
                  _RowSpec('Pair 2', SlotGroup.defense, 1),
                  _RowSpec('Pair 3', SlotGroup.defense, 2),
                  _RowSpec('Goalies', SlotGroup.goalies, 0, rated: false),
                ],
                columns: ['Left / Starter', 'Right / Backup'],
                benchGroups: [SlotGroup.defense, SlotGroup.goalies],
              ),
              _Board(
                rows: [
                  _RowSpec('PP 1', SlotGroup.powerPlay, 0),
                  _RowSpec('PP 2', SlotGroup.powerPlay, 1),
                  _RowSpec('PK 1', SlotGroup.penaltyKill, 0),
                  _RowSpec('PK 2', SlotGroup.penaltyKill, 1),
                ],
                columns: [],
                benchGroups: [SlotGroup.powerPlay],
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _RowSpec {
  const _RowSpec(this.label, this.group, this.row, {this.rated = true});
  final String label;
  final SlotGroup group;
  final int row;
  final bool rated;
}

class _Board extends StatelessWidget {
  const _Board({
    required this.rows,
    required this.columns,
    required this.benchGroups,
  });

  final List<_RowSpec> rows;
  final List<String> columns;
  final List<SlotGroup> benchGroups;

  static const _labelWidth = 58.0;

  /// Players who can be dragged on from the bench. For even strength that is
  /// everyone not in the lineup. Special teams draw from the dressed skaters.
  List<Player> _bench(Team team, GamePlan plan) {
    final List<Player> list;
    if (benchGroups.first.isSpecialTeams) {
      final dressed = {
        ...plan.forwardLines.expand((l) => l),
        ...plan.defensePairs.expand((l) => l),
      };
      list = [
        for (final p in team.roster)
          if (dressed.contains(p.id)) p
      ];
    } else {
      list = [
        for (final group in benchGroups)
          for (final p in team.roster)
            if (group.accepts(p) &&
                !group.of(plan).any((row) => row.contains(p.id)))
              p
      ];
    }
    return list
      ..sort((a, b) => a.position.index != b.position.index
          ? a.position.index.compareTo(b.position.index)
          : a.lastName.compareTo(b.lastName));
  }

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final team = game.league!.userTeam;
    final plan = game.linePlan;
    final bench = _bench(team, plan);
    final special = benchGroups.first.isSpecialTeams;
    final theme = Theme.of(context);

    return LayoutBuilder(builder: (context, box) {
      // Special teams offer the whole dressed squad, so need a deeper bench.
      final benchHeight = box.maxHeight * (special ? .34 : .22);
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(children: [
          if (columns.isNotEmpty)
            Row(children: [
              const SizedBox(width: _labelWidth),
              for (final c in columns)
                Expanded(
                  child: Text(c,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall),
                ),
            ]),
          for (final spec in rows)
            Expanded(child: _line(context, team, plan, spec)),
          const SizedBox(height: 4),
          SizedBox(
            height: benchHeight,
            child: _Bench(players: bench),
          ),
        ]),
      );
    });
  }

  Widget _line(
      BuildContext context, Team team, GamePlan plan, _RowSpec spec) {
    final ids = spec.group.of(plan)[spec.row];
    final filled = [
      for (final id in ids)
        if (id.isNotEmpty) team.player(id)
    ];
    // The score alone: working out why is up to the manager.
    final rating = spec.rated && filled.length == ids.length
        ? fitFor(filled).rating
        : null;
    return Row(children: [
      SizedBox(
        width: _labelWidth,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(spec.label,
                  style: Theme.of(context).textTheme.labelLarge),
              if (spec.rated)
                Text(
                  rating == null ? '-/10' : '$rating/10',
                  key: ValueKey('rating-${spec.group.name}-${spec.row}'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: rating == null ? Colors.grey : ratingColor(rating),
                  ),
                ),
            ],
          ),
        ),
      ),
      for (var col = 0; col < ids.length; col++)
        Expanded(child: _SlotTarget(Slot(spec.group, spec.row, col))),
    ]);
  }
}

/// A place on a line: shows its player, and accepts another.
class _SlotTarget extends StatelessWidget {
  const _SlotTarget(this.slot);
  final Slot slot;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final team = game.league!.userTeam;
    final plan = game.linePlan;
    final id = slot.playerIn(plan);

    return DragTarget<Dragged>(
      key: ValueKey('slot-${slot.group.name}-${slot.row}-${slot.col}'),
      onWillAcceptWithDetails: (d) => canDrop(team, plan, d.data, slot),
      onAcceptWithDetails: (d) => reportOrder(
          context, game.editLines((p) => applyDrop(p, d.data, slot))),
      builder: (context, hovering, rejected) => Padding(
        padding: const EdgeInsets.all(3),
        child: _Frame(
          highlighted: hovering.isNotEmpty,
          refused: rejected.isNotEmpty,
          child: id.isEmpty
              ? Center(
                  child: Text('Drop here',
                      style: Theme.of(context).textTheme.bodySmall))
              : _DraggablePlayer(team.player(id), slot),
        ),
      ),
    );
  }
}

class _Bench extends StatelessWidget {
  const _Bench({required this.players});
  final List<Player> players;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final team = game.league!.userTeam;
    final plan = game.linePlan;
    final theme = Theme.of(context);

    return DragTarget<Dragged>(
      key: const ValueKey('bench'),
      // Dropping a player from a line here leaves that spot empty.
      onWillAcceptWithDetails: (d) => d.data.from != null,
      onAcceptWithDetails: (d) {
        final from = d.data.from!;
        reportOrder(
            context,
            game.editLines(
                (p) => from.group.of(p)[from.row][from.col] = ''));
      },
      builder: (context, hovering, rejected) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: hovering.isNotEmpty
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bench', style: theme.textTheme.labelMedium),
            Expanded(
              child: players.isEmpty
                  ? Center(
                      child: Text('Nobody on the bench',
                          style: theme.textTheme.bodySmall))
                  : _FitGrid(children: [
                      for (final p in players)
                        // Dropping a lineup player on a substitute swaps them.
                        DragTarget<Dragged>(
                          onWillAcceptWithDetails: (d) {
                            final from = d.data.from;
                            return from != null &&
                                canDrop(team, plan, Dragged(p.id), from);
                          },
                          onAcceptWithDetails: (d) => reportOrder(
                              context,
                              game.editLines((draft) => applyDrop(
                                  draft, Dragged(p.id), d.data.from!))),
                          builder: (context, over, _) => Padding(
                            padding: const EdgeInsets.all(2),
                            child: _Frame(
                              highlighted: over.isNotEmpty,
                              child: _DraggablePlayer(p, null),
                            ),
                          ),
                        ),
                    ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lays every child out at once, choosing the column count that gives the
/// largest cards, so the bench never needs to scroll.
class _FitGrid extends StatelessWidget {
  const _FitGrid({required this.children});
  final List<Widget> children;

  static const _cardShape = 2.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        var columns = 1;
        var best = 0.0;
        for (var c = 1; c <= children.length; c++) {
          final rows = (children.length / c).ceil();
          final width = math.min(
              box.maxWidth / c, box.maxHeight / rows * _cardShape);
          if (width > best) {
            best = width;
            columns = c;
          }
        }
        final rows = (children.length / columns).ceil();
        final width = math.min(box.maxWidth / columns, 190.0);
        return Column(children: [
          for (var r = 0; r < rows; r++)
            Expanded(
              child: Row(children: [
                for (var c = 0; c < columns; c++)
                  if (r * columns + c < children.length)
                    SizedBox(width: width, child: children[r * columns + c]),
              ]),
            ),
        ]);
      });
}

class _Frame extends StatelessWidget {
  const _Frame({
    required this.child,
    this.highlighted = false,
    this.refused = false,
  });

  final Widget child;
  final bool highlighted;
  final bool refused;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(
        color: highlighted ? colors.primaryContainer : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: refused
              ? colors.error
              : highlighted
                  ? colors.primary
                  : colors.outlineVariant,
          width: highlighted || refused ? 2 : 1,
        ),
      ),
      child: SizedBox.expand(child: child),
    );
  }
}

class _DraggablePlayer extends StatelessWidget {
  const _DraggablePlayer(this.player, this.from);
  final Player player;
  final Slot? from;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final round = league.currentRound?.index ?? 0;
    final card = PlayerCard(player,
        gamesOut: math.max(0, player.returnRound - round));
    return Draggable<Dragged>(
      data: Dragged(player.id, from),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: FractionalTranslation(
        translation: const Offset(-.5, -.5),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(width: 140, height: 62, child: card),
        ),
      ),
      childWhenDragging: Opacity(opacity: .3, child: card),
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // A tap shows the player's statistics.
          onTap: () => openPlayer(context, player.id, league.userTeamId),
          child: card,
        ),
      ),
    );
  }
}

/// A player at a glance: overall, name, position, role and status. It shrinks
/// to fit whatever space it is given.
class PlayerCard extends StatelessWidget {
  const PlayerCard(this.player, {super.key, this.gamesOut = 0});
  final Player player;

  /// Games still to be missed through injury.
  final int gamesOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Semantics(
              label: 'Overall ${player.overall}',
              child: Text('${player.overall}',
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 7),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(player.lastName,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold)),
                Text('${player.position.code}  ${player.role.code}',
                    style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant)),
                PlayerStatus(player, gamesOut: gamesOut),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

/// Injured, or how fresh the player is, in words and colour.
class PlayerStatus extends StatelessWidget {
  const PlayerStatus(this.player, {super.key, this.gamesOut = 0});
  final Player player;
  final int gamesOut;

  @override
  Widget build(BuildContext context) {
    final injured = gamesOut > 0;
    final color = injured
        ? Theme.of(context).colorScheme.error
        : player.condition >= 75
            ? const Color(0xFF66BB6A)
            : player.condition >= 60
                ? const Color(0xFFFFA726)
                : const Color(0xFFEF5350);
    return Text(
      injured ? 'Injured ($gamesOut)' : player.conditionLabel,
      style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
    );
  }
}
