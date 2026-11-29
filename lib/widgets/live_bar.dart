import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../screens/match_screen.dart';
import '../theme/club_look.dart';
import 'common.dart';

/// The score of the game being played right now, across the top of every
/// section. Nothing is shown when no game is on.
class LiveBar extends StatelessWidget {
  const LiveBar({super.key, this.compact = false});

  /// Fits inside the top bar, with no border of its own.
  final bool compact;

  /// The natural width of the whole bar. It shrinks as one piece when there is
  /// less room, so the score stays in the middle.
  static const _naturalWidth = 460.0;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league!;
    // The manager's own game arrives more often than the rest of the league.
    final mine = game.myGame;
    final String id, awayId, homeId, clock;
    final int away, home;
    if (mine != null && !mine.finished) {
      id = mine.id;
      awayId = mine.away.teamId;
      homeId = mine.home.teamId;
      away = mine.away.goals;
      home = mine.home.goals;
      clock = mine.clockLabel;
    } else {
      final live = [
        for (final round in league.rounds)
          for (final f in round.games)
            if (f.status == GameStatus.live) f
      ].firstOrNull;
      if (live == null) return const SizedBox.shrink();
      id = live.id;
      awayId = live.awayId;
      homeId = live.homeId;
      away = live.awayGoals ?? 0;
      home = live.homeGoals ?? 0;
      clock = live.clockLabel ?? '';
    }
    final theme = Theme.of(context);

    const digits = [FontFeature.tabularFigures()];

    // Each side is a block in its club's standard colour, edged in its
    // highlight: the scoreboard of a broadcast, in the club's own colours.
    Widget side(String teamId) {
      final team = league.team(teamId);
      final look = clubLook(team);
      final ink = look.on(look.standard);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: look.standard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: look.highlight, width: 2),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          TeamBadge(team, size: 22),
          const SizedBox(width: 6),
          Text(team.abbreviation,
              style: TextStyle(
                  color: ink, fontWeight: FontWeight.w900, letterSpacing: .6)),
        ]),
      );
    }

    return Material(
      color: compact ? Colors.transparent : theme.colorScheme.surface,
      child: InkWell(
        key: const ValueKey('live-bar'),
        onTap: () => openMatch(context, id),
        child: Container(
          width: double.infinity,
          alignment: Alignment.center,
          padding: compact
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: compact
              ? null
              : BoxDecoration(
                  border: Border(
                      bottom: BorderSide(color: theme.colorScheme.outline)),
                ),
          // Shrinks as one piece rather than overflow on the narrowest phones.
          // The two sides take the same width, so the score sits in the middle.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: _naturalWidth,
              child: Row(children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      // LIVE pill in the secondary colour, the gold of the clock.
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child:
                            Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.onSecondary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('LIVE',
                              style: TextStyle(
                                  color: theme.colorScheme.onSecondary,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: .8)),
                        ]),
                      ),
                      const SizedBox(width: 10),
                      side(awayId),
                    ]),
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.colorScheme.outline),
                  ),
                  child: Text('$away  $home',
                      style: TextStyle(
                          color: theme.colorScheme.onSurface,
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          fontFeatures: digits)),
                ),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      side(homeId),
                      const SizedBox(width: 10),
                      // The clock in the club's highlight.
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(clock,
                            style: TextStyle(
                                color: theme.colorScheme.onPrimary,
                                fontWeight: FontWeight.w800,
                                fontFeatures: digits)),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.chevron_right,
                          size: 18, color: theme.colorScheme.onSurfaceVariant),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
