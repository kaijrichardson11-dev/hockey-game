// Management > Staff & facilities: the yearly budget and what it pays for. The
// scouts part is in scouts_tab.dart.
import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/club_widgets.dart';
import '../widgets/common.dart';
import 'scouts_tab.dart';

String _percent(double share) => '${(share * 100).toStringAsFixed(1)}%';

/// The three things the yearly budget pays for.
enum ClubSection {
  staff('Staff', Icons.badge_outlined),
  scouts('Scouts', Icons.search),
  facilities('Facilities', Icons.stadium_outlined);

  const ClubSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

class ClubTab extends StatefulWidget {
  const ClubTab({super.key, this.initial = ClubSection.staff});
  final ClubSection initial;

  @override
  State<ClubTab> createState() => _ClubTabState();
}

class _ClubTabState extends State<ClubTab> {
  late ClubSection section = widget.initial;

  @override
  Widget build(BuildContext context) {
    final ops = GameScope.of(context).league!.userTeam.operations;
    return PageList(children: [
      _BudgetPanel(ops),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SegmentedButton<ClubSection>(
          showSelectedIcon: false,
          segments: [
            for (final s in ClubSection.values)
              ButtonSegment(
                value: s,
                label: Text(s.label),
                // Icons crowd the buttons on a phone.
                icon: MediaQuery.sizeOf(context).width < 500
                    ? null
                    : Icon(s.icon),
              ),
          ],
          selected: {section},
          onSelectionChanged: (chosen) =>
              setState(() => section = chosen.first),
        ),
      ),
      ...switch (section) {
        ClubSection.staff => [
            for (final role in StaffRole.values) _RolePanel(role)
          ],
        ClubSection.scouts => const [ScoutsSection()],
        ClubSection.facilities => [
            Panel(
              title: 'Facilities',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final f in Facility.values) _FacilityLine(f)],
              ),
            ),
          ],
      },
    ]);
  }
}

/// What is left to spend, and what the money already spent is doing.
class _BudgetPanel extends StatelessWidget {
  const _BudgetPanel(this.ops);
  final Operations ops;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget effect(String value, String label) => SizedBox(
          width: 150,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: theme.textTheme.titleMedium),
              Text(label, style: theme.textTheme.bodySmall),
            ],
          ),
        );
    return Panel(
      title: 'Budget left: ${formatMoney(ops.left)} of '
          '${formatMoney(ops.allowance)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(
            value: ops.allowance == 0
                ? 0
                : (1 - ops.left / ops.allowance).clamp(0.0, 1.0),
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 4),
          Text('Pays for staff, scouts and facilities.',
              style: theme.textTheme.bodySmall),
          if (ops.expiring.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${ops.expiring.length == 1 ? 'One contract is' : '${ops.expiring.length} contracts are'} '
                'up. Re-sign anyone you want to keep before the season '
                'starts, or they leave.',
                style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w700),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(spacing: 12, runSpacing: 8, children: [
            effect('+${ops.recoveryBonus.toStringAsFixed(1)}',
                'condition between games'),
            effect(_percent(1 - ops.injuryRisk), 'fewer injuries'),
            effect(_percent(ops.quickHealing), 'chance to heal a game early'),
            effect('+${_percent(ops.coachBoost)}', 'coach\'s boost in games'),
          ]),
        ],
      ),
    );
  }
}

class _RolePanel extends StatelessWidget {
  const _RolePanel(this.role);
  final StaffRole role;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final league = game.league!;
    final ops = league.userTeam.operations;
    final holder = ops.staff[role];
    final theme = Theme.of(context);

    Future<void> hire(StaffMember m) async {
      final yes = await confirmAction(
        context,
        title: 'Hire ${m.name}?',
        message: '${formatMoney(m.wage)} comes out of this year\'s budget.'
            '${holder == null ? '' : ' ${holder.name} leaves, and what you paid them is not returned.'}',
        action: 'Hire',
      );
      if (yes && context.mounted) {
        await reportOrder(context, game.hire(m.id));
      }
    }

    Future<void> dismiss(StaffMember m) async {
      final yes = await confirmAction(
        context,
        title: 'Let ${m.name} go?',
        message: 'What you paid them this year is not returned.',
        action: 'Let go',
      );
      if (yes && context.mounted) {
        await reportOrder(context, game.dismiss(role));
      }
    }

    return Panel(
      key: ValueKey('role-${role.name}'),
      title: role.label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(role.description, style: theme.textTheme.bodySmall),
          if (holder == null)
            const ActionRow(children: [Text('Nobody has the job.')])
          else
            ActionRow(
              action: ops.expiring.contains(holder.id)
                  ? RenewButtons(
                      name: holder.name,
                      wage: holder.wage,
                      left: ops.left,
                      onResign: () async {
                        if (context.mounted) {
                          await reportOrder(
                              context, game.resignStaff(holder.id));
                        }
                      },
                      onRelease: () => dismiss(holder),
                    )
                  : TextButton(
                      onPressed: () => dismiss(holder),
                      child: const Text('Let go')),
              children: [
                Text(
                    ops.expiring.contains(holder.id)
                        ? 'Contract up: ${holder.name}'
                        : 'Working for you: ${holder.name}',
                    style: theme.textTheme.titleSmall),
                StarRating(holder.stars),
                Text('${formatMoney(holder.wage)} a year',
                    style: theme.textTheme.bodySmall),
              ],
            ),
          const Divider(),
          for (final m in league.candidates)
            if (m.role == role && m.id != holder?.id)
              ActionRow(
                key: ValueKey('candidate-${m.id}'),
                action: FilledButton.tonal(
                  onPressed: m.wage <= ops.left ? () => hire(m) : null,
                  child: Text(m.wage <= ops.left ? 'Hire' : 'Cannot afford'),
                ),
                children: [
                  Text(m.name),
                  StarRating(m.stars),
                  Text('${formatMoney(m.wage)} a year',
                      style: theme.textTheme.bodySmall),
                ],
              ),
        ],
      ),
    );
  }
}

class _FacilityLine extends StatelessWidget {
  const _FacilityLine(this.facility);
  final Facility facility;

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final ops = game.league!.userTeam.operations;
    final level = ops.level(facility);
    final full = level >= maxFacilityLevel;
    final cost = full ? 0 : upgradeCost(level);
    // Only the arena adds to the budget, and no facility has upkeep.
    final bonus = facility == Facility.arena
        ? ' Each new level adds ${formatMoney(arenaBonusPerLevel)} to next '
            'year\'s budget and those after it.'
        : '';
    final theme = Theme.of(context);

    Future<void> upgrade() async {
      final yes = await confirmAction(
        context,
        title: 'Upgrade the ${facility.label.toLowerCase()}?',
        message: '${formatMoney(cost)} comes out of this year\'s budget.'
            '$bonus',
        action: 'Upgrade',
      );
      if (yes && context.mounted) {
        await reportOrder(context, game.upgrade(facility));
      }
    }

    return ActionRow(
      key: ValueKey('facility-${facility.name}'),
      action: full
          ? const Text('Fully upgraded')
          : FilledButton.tonal(
              onPressed: cost <= ops.left ? upgrade : null,
              child: Text('Upgrade for ${formatMoney(cost)}'),
            ),
      children: [
        Text('${facility.label}: level $level of $maxFacilityLevel',
            style: theme.textTheme.titleSmall),
        Text(facility.description, style: theme.textTheme.bodySmall),
        if (!full && bonus.isNotEmpty)
          Text(bonus.trim(), style: theme.textTheme.bodySmall),
      ],
    );
  }
}
