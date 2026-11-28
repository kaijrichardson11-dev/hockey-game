/// Shortcuts: from being told about something to the place to deal with it.
library;

import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../screens/lines_editor.dart';
import '../screens/match_screen.dart';
import '../screens/plan_screen.dart';

/// Where in the main navigation a screen lives.
const teamSection = 1;
const managementSection = 3;
const developmentSection = 4;

/// What each link opens inside a section, as (section, tab).
const _places = {
  'roster': (teamSection, 0),
  'contracts': (managementSection, 0),
  'freeAgency': (managementSection, 0),
  'trades': (managementSection, 1),
  'staff': (managementSection, 2),
  'scouts': (managementSection, 10),
  'finances': (managementSection, 3),
  'draft': (developmentSection, 1),
  'prospects': (developmentSection, 2),
};

/// The words for a button that follows [link].
String linkLabel(String link) => switch (link.split(':').first) {
      'lines' => 'Edit lines',
      'game' => 'Read the review',
      'plan' => 'Plan the game',
      'trades' => 'Go to trades',
      'staff' => 'Go to staff',
      'scouts' => 'Go to scouts',
      'draft' => 'Go to the draft',
      'prospects' => 'See prospects',
      'freeAgency' => 'Go to free agency',
      'contracts' => 'Go to contracts',
      _ => 'Open',
    };

/// Goes to whatever [link] names, from any screen.
void openLink(BuildContext context, String link) {
  final game = GameScope.read(context);
  final league = game.league;
  if (league == null) return;
  final navigator = Navigator.of(context);
  navigator.popUntil((route) => route.isFirst);
  if (link == 'lines') {
    navigator.push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Lines')),
            body: const LinesEditor())));
  } else if (link.startsWith('game:')) {
    openMatch(navigator.context, link.substring('game:'.length));
  } else if (link == 'plan') {
    final next = league.nextFixtureFor(league.userTeamId);
    if (next != null) openPlan(navigator.context, next.$2.id);
  } else {
    final place = _places[link];
    if (place != null) game.show(place.$1, place.$2);
  }
}

/// One thing that wants doing, with the way there.
class Prompt extends StatelessWidget {
  const Prompt(this.text, {super.key, required this.link, this.urgent = false});
  final String text;
  final String link;
  final bool urgent;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: urgent
                    ? TextStyle(color: Theme.of(context).colorScheme.error)
                    : null),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => openLink(context, link),
            child: Text(linkLabel(link)),
          ),
        ]),
      );
}

/// A news item's identity, for remembering what has been read.
String newsKey(NewsItem item) => '${item.timeMs}|${item.text}';
