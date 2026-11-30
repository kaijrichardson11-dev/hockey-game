// A new league on the screens, from before it starts to its starting draft:
// nothing there should break.
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/engine.dart';
import 'package:hockey_dynasty/widgets/common.dart' show PageList;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' as app;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (label, size) in [
    ('desktop', const Size(1300, 900)),
    ('phone', const Size(390, 780)),
  ]) {
    testWidgets('a new league is started and goes to its draft, and every '
        'screen holds on $label', (tester) async {
      final server = app.TestServer(startingDraft: true);
      final game = await app.boot(tester, server, size);
      await app.join(tester, 'alice');
      expect(server.league.phase, SeasonPhase.draft);
      expect(server.league.draft!.starting, isTrue);
      expect(server.league.launched, isFalse);

      Future<void> visit(String section) async {
        if (size.width < 760) {
          await app.tap(tester, find.byTooltip('Open navigation menu'));
          await app.tap(
              tester,
              find.descendant(
                  of: find.byType(NavigationDrawer),
                  matching: find.text(section)));
        } else {
          await app.tap(
              tester,
              find.descendant(
                  of: find.byType(NavigationRail),
                  matching: find.text(section)));
        }
        await app.settle(tester);
        expect(tester.takeException(), isNull, reason: section);
      }

      // The dashboard waits for the league to be started: no countdown yet.
      final startLeague = find.widgetWithText(FilledButton, 'Start league');
      expect(find.text('Before the league starts'), findsOneWidget);
      expect(find.text('Joined: alice.'), findsOneWidget);
      expect(startLeague, findsOneWidget);
      expect(find.text('Start the draft'), findsNothing);
      expect(find.textContaining('Left alone'), findsNothing);
      expect(tester.takeException(), isNull);

      // Games: there is no schedule until the draft is over.
      await visit('Games');
      expect(find.text('No games yet'), findsOneWidget);

      // The draft room shows the same button, and no order yet.
      await visit('Development');
      await app.scrollAndTap(tester, find.widgetWithText(Tab, 'Draft'));
      await app.settle(tester);
      expect(startLeague, findsOneWidget);
      expect(find.text('Round 1'), findsNothing);

      // The rest of the screens open too.
      for (final section in ['Team', 'Management', 'League', 'World']) {
        await visit(section);
      }

      // The only manager presses Start league, so the league starts.
      await visit('Dashboard');
      await app.reachAndTap(tester, startLeague);
      await app.settle(tester, 10);
      expect(server.league.launched, isTrue);
      expect(server.league.draft!.started, isFalse);
      expect(server.league.teams.where((t) => t.nickname == openClubName),
          isEmpty);
      // From here it is as before: a countdown and a button for the draft.
      expect(find.text('Starting draft'), findsWidgets);
      expect(find.text('Start the draft'), findsOneWidget);
      expect(startLeague, findsNothing);
      expect(tester.takeException(), isNull);

      await visit('Development');
      await app.scrollAndTap(tester, find.widgetWithText(Tab, 'Draft'));
      await app.settle(tester);
      expect(find.textContaining('The order is a snake'), findsOneWidget);

      // Every round of the starting draft is listed, not just the first three.
      for (var i = 0;
          i < 80 && find.text('Round 6').evaluate().isEmpty;
          i++) {
        await tester.drag(find.byType(PageList).last, const Offset(0, -500));
        await tester.pump();
      }
      expect(find.text('Round 6'), findsOneWidget);
      expect(find.text('Round 7'), findsNothing);
      expect(tester.takeException(), isNull);

      await app.shutDown(tester, game);
    });
  }
}
