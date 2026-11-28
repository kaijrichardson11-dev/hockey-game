import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/links.dart';

/// The mail button beside the day and the account menu.
class InboxButton extends StatelessWidget {
  const InboxButton({super.key});

  @override
  Widget build(BuildContext context) {
    final unread = GameScope.of(context).unreadNews;
    return IconButton(
      tooltip: 'Inbox',
      onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const InboxScreen())),
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text('$unread'),
        child: const Icon(Icons.mail_outline),
      ),
    );
  }
}

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  /// How many were new on opening, so they stay marked while being read.
  late final int fresh = GameScope.read(context).unreadNews;

  @override
  void initState() {
    super.initState();
    final unread = fresh;
    if (unread > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) GameScope.read(context).markNewsRead();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final news = GameScope.of(context).league?.news ?? const <NewsItem>[];
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Inbox')),
      body: PageList(children: [
        if (news.isEmpty) const Panel(child: Text('Nothing new.')),
        for (final (i, item) in news.indexed)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            color: i < fresh ? theme.colorScheme.secondaryContainer : null,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      '${formatWorldTime(item.timeMs)}'
                      '${item.teamId == null ? '  •  League' : ''}',
                      style: theme.textTheme.labelSmall),
                  Text(item.text,
                      style: item.lines.isEmpty
                          ? null
                          : theme.textTheme.titleMedium),
                  for (final line in item.lines)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('•  $line'),
                    ),
                  if (item.link case final link?)
                    TextButton(
                      onPressed: () => openLink(context, link),
                      child: Text(linkLabel(link)),
                    ),
                ],
              ),
            ),
          ),
      ]),
    );
  }
}
