import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';

/// Captain, assistants and the two special jobs. The coaches pick the power
/// play and penalty kill themselves, around these.
class TeamRolesTab extends StatelessWidget {
  const TeamRolesTab({super.key});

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
        'Each job works while its holder is on the ice. Power plays and penalty '
        'kills are picked for you from the players in your lineup.',
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      for (final role in TeamRole.values)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 15,
                  child: Text(role.badge,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 10),
                Expanded(
                    child:
                        Text(role.label, style: theme.textTheme.titleMedium)),
              ]),
              const SizedBox(height: 4),
              Text(role.description, style: theme.textTheme.bodySmall),
              const SizedBox(height: 6),
              PlayerChoice(
                key: ValueKey('role-${role.name}'),
                skaters.where((p) => p.id == plan.roles[role]).firstOrNull,
                onTap: () async {
                  final id = await pickPlayer(context,
                      title: role.label,
                      players: skaters,
                      inLineup: dressed,
                      current: plan.roles[role]);
                  if (id == null || !context.mounted) return;
                  await reportOrder(context,
                      game.editLines((draft) => draft.giveRole(role, id)));
                },
              ),
            ],
          ),
        ),
    ]);
  }
}
