// Update 22 on the real screens against the real server code: trade partners
// that all fit, the centred scoreboard, and club names that open the roster.
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_dynasty/screens/match_screen.dart';
import 'package:hockey_dynasty/screens/team_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' as app;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (label, size) in [
    ('desktop', const Size(1300, 900)),
    ('phone', const Size(390, 780)),
  ]) {
    testWidgets('every trade partner fits on the screen on $label',
        (tester) async {
      final server = app.TestServer();
      final game = await app.boot(tester, server, size);
      await app.join(tester, 'alice');

      if (size.width < 760) {
        await app.tap(tester, find.byTooltip('Open navigation menu'));
        await app.tap(
            tester,
            find.descendant(
                of: find.byType(NavigationDrawer),
                matching: find.text('Management')));
      } else {
        await app.tap(
            tester,
            find.descendant(
                of: find.byType(NavigationRail),
                matching: find.text('Management')));
      }
      await app.tap(tester, find.widgetWithText(Tab, 'Trades'));

      final chips = find.byWidgetPredicate((w) =>
          w.key is ValueKey &&
          (w.key as ValueKey).value.toString().startsWith('partner-'));
      expect(chips, findsNWidgets(server.league.teams.length - 1));
      for (final chip in chips.evaluate()) {
        final rect = tester.getRect(find.byWidget(chip.widget));
        expect(rect.left >= 0 && rect.right <= size.width, isTrue,
            reason: '$rect on $label');
      }
      expect(tester.takeException(), isNull);
      await app.shutDown(tester, game);
    });
  }

  testWidgets('the live scoreboard sits in the middle of the screen',
      (tester) async {
    final server = app.TestServer();
    final game = await app.boot(tester, server, const Size(1300, 900));
    await app.join(tester, 'alice');
    await app.readyLines(tester, server);
    game.setSpeed(0);
    await app.settle(tester);
    await app.tap(tester, find.text('Plan this game'));
    await app.tap(tester, find.text('Start game'));
    await app.settle(tester);

    final board = tester.getRect(find.byType(Scoreboard));
    final score = tester.getCenter(find.textContaining('  -  '));
    expect(score.dx, closeTo(board.center.dx, 1));
    expect(score.dx, closeTo(1300 / 2, 1));
    await app.shutDown(tester, game);
  });

  testWidgets('a club name opens its roster from the standings',
      (tester) async {
    final server = app.TestServer();
    final game = await app.boot(tester, server, const Size(1300, 900));
    await app.join(tester, 'alice');

    await app.tap(
        tester,
        find.descendant(
            of: find.byType(NavigationRail), matching: find.text('League')));
    final rival = server.league.team('t1');
    await app.scrollAndTap(tester, find.text(rival.name).first);
    expect(find.byType(TeamPage), findsOneWidget);
    expect(find.text('Roster and our scouts'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.shutDown(tester, game);
  });
}
