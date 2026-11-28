import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';

/// Who takes the club's shootout attempts, first to last.
class ShootoutTab extends StatelessWidget {
  const ShootoutTab({super.key});

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final team = game.league!.userTeam;
    final plan = game.linePlan;
    final theme = Theme.of(context);
    final dressed = {
      ...plan.forwardLines.expand((l) => l),
      ...plan.defensePairs.expand((l) => l),
    };
    final skaters = [
      for (final p in team.roster)
        if (p.position != Position.g) p
    ]..sort((a, b) => b.overall != a.overall
        ? b.overall - a.overall
        : a.lastName.compareTo(b.lastName));

    return PageList(children: [
      Text(
        'A shootout is the best of $shootoutRounds, then sudden death. Your '
        'players shoot in this order, followed by everyone else in the lineup. '
        'Anyone hurt or sitting out is skipped.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      Panel(
        child: Column(children: [
          for (var i = 0; i < shootoutPicks; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                CircleAvatar(
                  radius: 14,
                  child: Text('${i + 1}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PlayerChoice(
                    key: ValueKey('shooter-$i'),
                    i < plan.shootout.length
                        ? skaters
                            .where((p) => p.id == plan.shootout[i])
                            .firstOrNull
                        : null,
                    onTap: () async {
                      final id = await pickPlayer(context,
                          title: 'Shooter ${i + 1}',
                          players: skaters,
                          inLineup: dressed,
                          current: i < plan.shootout.length
                              ? plan.shootout[i]
                              : null);
                      if (id == null || !context.mounted) return;
                      await reportOrder(context,
                          game.editLines((draft) => draft.giveShot(i, id)));
                    },
                  ),
                ),
              ]),
            ),
        ]),
      ),
    ]);
  }
}
