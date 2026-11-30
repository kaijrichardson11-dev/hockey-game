import 'dart:math' as math;

import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/role_icon.dart';
import '../widgets/fit_rating.dart';
import 'player_screen.dart';
import 'role_guide_screen.dart';
import 'shootout_tab.dart';
import 'team_roles_tab.dart';

/// The groups of slots in a game plan.
enum SlotGroup {
  forwards,
  defense,
  goalies;

  List<List<String>> of(GamePlan plan) => switch (this) {
        forwards => plan.forwardLines,
        defense => plan.defensePairs,
        goalies => [plan.goalies],
      };

  bool accepts(Player p) => switch (this) {
        forwards => p.position.isForward,
        defense => p.position == Position.d,
        goalies => p.position == Position.g,
      };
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
bool canDrop(Team team, GamePlan plan, Dragged drag, Slot target) =>
    target.group.accepts(team.player(drag.playerId)) && drag.from != target;

/// Puts the dragged player in [target]. Whoever was there takes the dragged
/// player's old place, or goes to the bench.
void applyDrop(GamePlan plan, Dragged drag, Slot target) {
  GamePlan.assign(
      target.group.of(plan), target.row, target.col, drag.playerId);
}

/// The squad screen: drag players between the lines and the bench. Each tab
/// fits the window, so nothing ever scrolls out of reach.
class LinesEditor extends StatelessWidget {
  const LinesEditor({super.key, this.tonight = false});

  /// Changes only the lines for the next game. Roles, the shootout order and
  /// the coaches' lines stay with the usual plan.
  final bool tonight;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    if (game.league == null) return const SizedBox();
    final empty = game.emptySlotsFor(tonight: tonight);

    return DefaultTabController(
      length: tonight ? 2 : 4,
      child: Column(children: [
        if (tonight)
          Material(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                'Only these lines change, for the next game. The usual lines '
                'come back after it.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        Row(children: [
          Expanded(
            child: TabBar(
                // Four tabs share a phone's width.
                labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                tabs: [
              const Tab(text: 'Forwards'),
              const Tab(text: 'Defense'),
              if (!tonight) ...const [
                Tab(text: 'Team roles'),
                Tab(text: 'Shootout'),
              ],
            ]),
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
                    !tonight && !game.league!.userTeam.linesChosen
                        ? 'Your lines are yours to build: drag players onto '
                            'them. $empty ${empty == 1 ? 'spot' : 'spots'} left. '
                            'Until then, your assistant coach picks for any '
                            'game, going by your scouts.'
                        : '$empty empty ${empty == 1 ? 'spot' : 'spots'}. Not '
                            'saved until filled; your last full lineup still '
                            'plays.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if ((tonight ? game.tonightDraft : game.lineDraft) != null)
                  TextButton(
                      onPressed: () =>
                          game.discardLineDraft(tonight: tonight),
                      child: const Text('Undo')),
              ]),
            ),
          ),
        Expanded(
          child: TabBarView(
            // Sideways swipes belong to dragging players, not changing tabs.
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _Board(
                rows: const [
                  _RowSpec('Line 1', SlotGroup.forwards, 0),
                  _RowSpec('Line 2', SlotGroup.forwards, 1),
                  _RowSpec('Line 3', SlotGroup.forwards, 2),
                ],
                columns: const ['LW', 'C', 'RW'],
                benchGroups: const [SlotGroup.forwards],
                tonight: tonight,
              ),
              _Board(
                rows: const [
                  _RowSpec('Pair 1', SlotGroup.defense, 0),
                  _RowSpec('Pair 2', SlotGroup.defense, 1),
                  _RowSpec('Pair 3', SlotGroup.defense, 2),
                  _RowSpec('Goalies', SlotGroup.goalies, 0),
                ],
                columns: const ['Left / Starter', 'Right / Backup'],
                benchGroups: const [SlotGroup.defense, SlotGroup.goalies],
                tonight: tonight,
              ),
              if (!tonight) ...[
                TeamRolesTab(),
                ShootoutTab(),
              ],
            ],
          ),
        ),
      ]),
    );
  }
}

class _RowSpec {
  const _RowSpec(this.label, this.group, this.row);
  final String label;
  final SlotGroup group;
  final int row;
}

class _Board extends StatelessWidget {
  const _Board({
    required this.rows,
    required this.columns,
    required this.benchGroups,
    this.tonight = false,
  });

  final List<_RowSpec> rows;
  final List<String> columns;
  final List<SlotGroup> benchGroups;

  /// Edits the lines for the next game rather than the usual lines.
  final bool tonight;

  static const _labelWidth = 58.0;

  /// Everyone not in the lineup, to be dragged on.
  List<Player> _bench(Team team, GamePlan plan) => [
        for (final group in benchGroups)
          for (final p in team.roster)
            if (group.accepts(p) &&
                !group.of(plan).any((row) => row.contains(p.id)))
              p
      ]..sort((a, b) => a.position.index != b.position.index
          ? a.position.index.compareTo(b.position.index)
          : a.lastName.compareTo(b.lastName));

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final team = game.league!.userTeam;
    final plan = game.linePlanFor(tonight: tonight);
    final bench = _bench(team, plan);
    final theme = Theme.of(context);

    return LayoutBuilder(builder: (context, box) {
      final benchHeight = box.maxHeight * .22;
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(children: [
          // Column headings.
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
            child: _Bench(players: bench, tonight: tonight),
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
    // The score alone: working out why is up to the manager. Goalies have no
    // roles to fit together, so their row has none.
    final scored = spec.group != SlotGroup.goalies;
    final int? rating;
    if (scored && filled.length == ids.length) {
      rating = fitFor(
          filled,
          switch (spec.group) {
            SlotGroup.forwards => LineSlot.forwards(spec.row),
            SlotGroup.defense => LineSlot.pair(spec.row),
            _ => null,
          }).rating;
    } else {
      rating = null;
    }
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
              if (scored)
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
        Expanded(
            child: _SlotTarget(Slot(spec.group, spec.row, col),
                tonight: tonight)),
    ]);
  }
}

/// A place on a line: shows its player, and accepts another.
class _SlotTarget extends StatelessWidget {
  const _SlotTarget(this.slot, {this.tonight = false});
  final Slot slot;
  final bool tonight;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final team = game.league!.userTeam;
    final plan = game.linePlanFor(tonight: tonight);
    final id = slot.playerIn(plan);

    return DragTarget<Dragged>(
      key: ValueKey('slot-${slot.group.name}-${slot.row}-${slot.col}'),
      onWillAcceptWithDetails: (d) => canDrop(team, plan, d.data, slot),
      onAcceptWithDetails: (d) => reportOrder(
          context,
          game.editLines((p) => applyDrop(p, d.data, slot),
              tonight: tonight)),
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
  const _Bench({required this.players, this.tonight = false});
  final List<Player> players;
  final bool tonight;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final team = game.league!.userTeam;
    final plan = game.linePlanFor(tonight: tonight);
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
                (p) => from.group.of(p)[from.row][from.col] = '',
                tonight: tonight));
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
                              game.editLines(
                                  (draft) => applyDrop(
                                      draft, Dragged(p.id), d.data.from!),
                                  tonight: tonight)),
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
    final slot = from;
    final card = PlayerCard(player,
        spot: slot?.group == SlotGroup.forwards ? lineSpots[slot!.col] : null,
        gamesOut: league.gamesOut(player));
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
  const PlayerCard(this.player, {super.key, this.gamesOut = 0, this.spot});
  final Player player;

  /// The place on a forward line the player is in, if they are on one.
  final Position? spot;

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
              label: 'Overall ${overallText(player)}',
              child: Text(overallText(player),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 7),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(player.lastName,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold)),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  if (spot != null && spot != player.position)
                    // Out of position: the one thing worth pointing out.
                    Tooltip(
                      message: 'Out of position: ${player.position.label} '
                          'playing ${spot!.label}',
                      child: Text('${player.position.code} ⚠',
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFFFA726))),
                    )
                  else
                    Text(player.position.code,
                        style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant)),
                  const SizedBox(width: 4),
                  RoleIcons(player, size: 18),
                ]),
                PlayerStatus(player, gamesOut: gamesOut),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

/// Injured, or a bar showing how fresh the player is.
class PlayerStatus extends StatelessWidget {
  const PlayerStatus(this.player, {super.key, this.gamesOut = 0});
  final Player player;
  final int gamesOut;

  @override
  Widget build(BuildContext context) {
    if (gamesOut > 0) {
      return Text(
        'Injured ($gamesOut)',
        style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.error,
            fontWeight: FontWeight.w600),
      );
    }
    return ConditionBar(player.condition, width: 46, height: 7);
  }
}
