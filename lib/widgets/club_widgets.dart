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
