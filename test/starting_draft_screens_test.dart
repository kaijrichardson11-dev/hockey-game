// A new league's starting draft on the screens: nothing there should break.
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/engine.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' as app;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (label, size) in [
    ('desktop', const Size(1300, 900)),
    ('phone', const Size(390, 780)),
  ]) {
    testWidgets('a new league starts with its draft, and every screen holds '
        'on $label', (tester) async {
      final server = app.TestServer(startingDraft: true);
      final game = await app.boot(tester, server, size);
      await app.join(tester, 'alice');
      expect(server.league.phase, SeasonPhase.draft);
      expect(server.league.draft!.starting, isTrue);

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

      // The dashboard shows the starting draft, not a title that nobody won.
      expect(find.text('Starting draft'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Games: there is no schedule until the draft is over.
      await visit('Games');
      expect(find.text('No games yet'), findsOneWidget);

      // Development: the draft room, under its real name.
      await visit('Development');
      await app.scrollAndTap(tester, find.widgetWithText(Tab, 'Draft'));
      await app.settle(tester);
      expect(find.text('Starting draft'), findsWidgets);
      expect(tester.takeException(), isNull);

      // The rest of the screens open too.
      for (final section in ['Team', 'Management', 'League', 'World']) {
        await visit(section);
      }
      await app.shutDown(tester, game);
    });
  }
}
