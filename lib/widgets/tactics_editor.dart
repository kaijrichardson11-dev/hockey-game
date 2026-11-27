import 'package:material_ui/material_ui.dart';
import 'package:hockey_core/hockey_core.dart';

import '../game_controller.dart';
import 'common.dart';

/// Tactical settings for upcoming games.
class TacticsEditor extends StatelessWidget {
  const TacticsEditor({super.key});

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final tactics = game.league!.userTeam.plan.tactics;
    void edit(void Function(Tactics t) change) =>
        reportOrder(context, game.editPlan((p) => change(p.tactics)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Choice<OffenseSystem>(
          label: 'Offensive system',
          value: tactics.offense,
          options: {for (final v in OffenseSystem.values) v: v.label},
          help: tactics.offense.description,
          onChanged: (v) => edit((t) => t.offense = v),
        ),
        Choice<DefenseSystem>(
          label: 'Defensive system',
          value: tactics.defense,
          options: {for (final v in DefenseSystem.values) v: v.label},
          help: tactics.defense.description,
          onChanged: (v) => edit((t) => t.defense = v),
        ),
        Choice<int>(
          label: 'Offensive pressure',
          value: tactics.pressure,
          options: const {
            1: 'Lock down',
            2: 'Careful',
            3: 'Even',
            4: 'Push',
            5: 'All out',
          },
          help: 'More pressure creates more chances at both ends and tires '
              'players faster.',
          onChanged: (v) => edit((t) => t.pressure = v),
        ),
        Choice<int>(
          label: 'Physicality',
          value: tactics.physicality,
          options: const {1: 'Clean', 2: 'Normal', 3: 'Punishing'},
          help: 'Hits win pucks, but cost energy and draw penalties.',
          onChanged: (v) => edit((t) => t.physicality = v),
        ),
        Choice<LineUsage>(
          label: 'Ice time',
          value: tactics.usage,
          options: {for (final v in LineUsage.values) v: v.label},
          help: 'Overworked lines lose effectiveness.',
          onChanged: (v) => edit((t) => t.usage = v),
        ),
        Choice<int>(
          label: 'Matchup against their top line',
          value: tactics.shadowLine ?? -1,
          options: const {
            -1: 'No matching',
            0: 'Our line 1',
            1: 'Our line 2',
            2: 'Our line 3',
            3: 'Our line 4',
          },
          help: 'Works every time at home, about half the time on the road.',
          onChanged: (v) => edit((t) => t.shadowLine = v < 0 ? null : v),
        ),
        Choice<int>(
          label: 'Pull the goalie when trailing by 1 or 2',
          value: tactics.pullGoalieAt,
          options: const {
            0: 'Never',
            60: 'Very late',
            90: 'Late',
            120: 'Earlier',
            180: 'Early',
          },
          help: 'How soon in the third period the extra attacker comes on.',
          onChanged: (v) => edit((t) => t.pullGoalieAt = v),
        ),
      ],
    );
  }
}

/// Rules applied before every game, including ones that start while away.
class AutomationEditor extends StatelessWidget {
  const AutomationEditor({super.key});

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final auto = game.league!.userTeam.plan.automation;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Choice<int>(
          label: 'Rest tired skaters',
          value: auto.restBelowCondition,
          options: const {
            0: 'Never',
            50: 'Below 50%',
            60: 'Below 60%',
            70: 'Below 70%',
            80: 'Below 80%',
          },
          onChanged: (v) => reportOrder(context,
              game.editPlan((p) => p.automation.restBelowCondition = v)),
        ),
        Choice<int>(
          label: 'Start the backup goalie',
          value: auto.rotateGoalieAfter,
          options: const {
            0: 'Never',
            2: 'After 2 starts',
            3: 'After 3 starts',
            4: 'After 4 starts',
            6: 'After 6 starts',
          },
          onChanged: (v) => reportOrder(context,
              game.editPlan((p) => p.automation.rotateGoalieAfter = v)),
        ),
        const Text('Injured players are always replaced automatically.'),
      ],
    );
  }
}

class Choice<T> extends StatelessWidget {
  const Choice({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.help,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final void Function(T) onChanged;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in options.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: entry.key == value,
                  onSelected: (_) {
                    if (entry.key != value) onChanged(entry.key);
                  },
                ),
            ],
          ),
          if (help != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(help!, style: theme.textTheme.bodySmall),
            ),
        ],
      ),
    );
  }
}
