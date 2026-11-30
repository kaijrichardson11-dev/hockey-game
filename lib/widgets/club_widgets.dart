/// Pieces shared by the screens that spend a club's budget.
library;

import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

/// Asks before something that cannot be undone.
Future<bool> confirmAction(BuildContext context,
    {required String title,
    required String message,
    required String action}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action)),
      ],
    ),
  );
  return yes ?? false;
}

class StarRating extends StatelessWidget {
  const StarRating(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$count of $maxStars stars',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < maxStars; i++)
            Icon(i < count ? Icons.star : Icons.star_border,
                size: 16, color: const Color(0xFFFFCA28)),
        ]),
      );
}

/// The buttons for a member of staff or a scout whose year is up: sign them
/// for another, or let them go.
class RenewButtons extends StatelessWidget {
  const RenewButtons({
    super.key,
    required this.name,
    required this.wage,
    required this.left,
    required this.onResign,
    required this.onRelease,
  });

  final String name;
  final int wage;

  /// What is still unspent in the budget.
  final int left;
  final Future<void> Function() onResign;
  final VoidCallback onRelease;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton(onPressed: onRelease, child: const Text('Let go')),
          FilledButton(
            onPressed: wage > left
                ? null
                : () async {
                    final yes = await confirmAction(
                      context,
                      title: 'Re-sign $name?',
                      message: '${formatMoney(wage)} comes out of this '
                          'year\'s budget.',
                      action: 'Re-sign',
                    );
                    if (yes) await onResign();
                  },
            child: Text(wage > left ? 'Cannot afford' : 'Re-sign'),
          ),
        ],
      );
}

/// Details on the left, a control on the right, or below when there is no
/// room.
class ActionRow extends StatelessWidget {
  const ActionRow({super.key, required this.children, this.action});
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            SizedBox(
              width: 340,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children),
            ),
            ?action,
          ],
        ),
      );
}
