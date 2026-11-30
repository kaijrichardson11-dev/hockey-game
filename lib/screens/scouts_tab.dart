// Hiring scouts and giving them their jobs. Shown by club_tab.dart.
import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/club_widgets.dart';
import '../widgets/common.dart';

IconData taskIcon(ScoutTask task) => switch (task) {
      ScoutTask.prospects => Icons.school,
      ScoutTask.ownTeam => Icons.groups,
      ScoutTask.league => Icons.travel_explore,
    };

class ScoutsSection extends StatelessWidget {
  const ScoutsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league!;
    final ops = league.userTeam.operations;
    final theme = Theme.of(context);
    final hired = {for (final s in ops.scouts) s.id};
    final full = ops.scouts.length >= maxScouts;

    Future<void> hire(Scout s) async {
      final yes = await confirmAction(
        context,
        title: 'Hire ${s.name}?',
        message: '${formatMoney(s.wage)} comes out of this year\'s budget.',
        action: 'Hire',
      );
      if (yes && context.mounted) {
        await reportOrder(context, game.hireScout(s.id));
      }
    }

    Future<void> release(Scout s) async {
      final yes = await confirmAction(
        context,
        title: 'Let ${s.name} go?',
        message: 'What you paid them this year is not returned. What they '
            'learned stays with you.',
        action: 'Let go',
      );
      if (yes && context.mounted) {
        await reportOrder(context, game.releaseScout(s.id));
      }
    }

    String pace(Scout s) =>
        'watches ${scoutPace(s.stars)} player${scoutPace(s.stars) == 1 ? '' : 's'} a game';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        title: 'Your scouts (${ops.scouts.length} of $maxScouts)',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // What each job is for.
            for (final task in ScoutTask.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(children: [
                  Icon(taskIcon(task), size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                        '${task.label} '
                        '(${ops.scouts.where((s) => s.task == task).length}): '
                        '${task.description}',
                        style: theme.textTheme.bodySmall),
                  ),
                ]),
              ),
            Text(
              'Every look narrows what you know. Scouts with more stars cost '
              'more, watch more players and judge them more closely.',
              style: theme.textTheme.bodySmall,
            ),
            if (ops.scouts.isEmpty)
              const ActionRow(children: [Text('You have no scouts.')]),
            for (final s in ops.scouts)
              Padding(
                key: ValueKey('scout-${s.id}'),
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Divider(height: 1),
                    ActionRow(
                      action: ops.expiring.contains(s.id)
                          ? RenewButtons(
                              name: s.name,
                              wage: s.wage,
                              left: ops.left,
                              onResign: () async {
                                if (context.mounted) {
                                  await reportOrder(
                                      context, game.resignStaff(s.id));
                                }
                              },
                              onRelease: () => release(s),
                            )
                          : TextButton(
                              onPressed: () => release(s),
                              child: const Text('Let go')),
                      children: [
                        Text(
                            ops.expiring.contains(s.id)
                                ? '${s.name}  •  contract up'
                                : s.name,
                            style: theme.textTheme.titleSmall),
                        StarRating(s.stars),
                        Text('${formatMoney(s.wage)} a year  •  ${pace(s)}',
                            style: theme.textTheme.bodySmall),
                      ],
                    ),
                    SegmentedButton<ScoutTask>(
                      key: ValueKey('task-${s.id}'),
                      showSelectedIcon: false,
                      segments: [
                        for (final task in ScoutTask.values)
                          ButtonSegment(
                            value: task,
                            tooltip: task.description,
                            icon: Icon(taskIcon(task)),
                            // Three labels crowd a phone: the icons carry it.
                            label: MediaQuery.sizeOf(context).width < 500
                                ? null
                                : Text(task.label),
                          ),
                      ],
                      selected: {s.task},
                      onSelectionChanged: (chosen) => reportOrder(
                          context, game.assignScout(s.id, chosen.first)),
                    ),
                    if (MediaQuery.sizeOf(context).width < 500)
                      Text('On: ${s.task.label}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
          ],
        ),
      ),
      Panel(
        title: 'Scouts for hire',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final s in league.scoutCandidates)
              if (!hired.contains(s.id))
                ActionRow(
                  key: ValueKey('candidate-${s.id}'),
                  action: FilledButton.tonal(
                    onPressed:
                        !full && s.wage <= ops.left ? () => hire(s) : null,
                    child: Text(full
                        ? 'All $maxScouts places filled'
                        : s.wage <= ops.left
                            ? 'Hire'
                            : 'Cannot afford'),
                  ),
                  children: [
                    Text(s.name),
                    StarRating(s.stars),
                    Text('${formatMoney(s.wage)} a year  •  ${pace(s)}',
                        style: theme.textTheme.bodySmall),
                  ],
                ),
          ],
        ),
      ),
    ]);
  }
}
