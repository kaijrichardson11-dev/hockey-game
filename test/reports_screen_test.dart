// The inbox, game reviews and shortcuts against the real server.
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/engine.dart';
import 'package:hockey_dynasty/screens/inbox_screen.dart';
import 'package:hockey_dynasty/screens/lines_editor.dart';
import 'package:hockey_dynasty/screens/match_screen.dart';
import 'package:hockey_dynasty/screens/review_view.dart';
import 'package:hockey_dynasty/widgets/common.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' as app;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (label, size) in [
    ('desktop', const Size(1300, 900)),
    ('phone', const Size(390, 780)),
  ]) {
    testWidgets('inbox, review and shortcuts on $label', (tester) async {
      final server = app.TestServer();
      final game = await app.boot(tester, server, size);
      await app.join(tester, 'alice');
      final league = server.league;
      final team = league.team('t0');

      Future<void> show(Finder finder) async {
        final list = find.byType(ListView).last;
        await tester.drag(list, const Offset(0, 30000));
        await tester.pump(const Duration(milliseconds: 100));
        for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
          await tester.drag(list, const Offset(0, -250));
          await tester.pump(const Duration(milliseconds: 100));
        }
        if (finder.evaluate().isNotEmpty) {
          await tester.ensureVisible(finder.first);
        }
        await tester.pump(const Duration(milliseconds: 300));
      }

      // The inbox sits in the top bar, not on the dashboard.
      expect(find.byType(InboxButton), findsOneWidget);
      expect(find.text('Inbox'), findsNothing);

      // A shortcut from the dashboard lands on the right tab.
      final staff = find.widgetWithText(TextButton, 'Go to staff');
      await show(staff);
      await app.scrollAndTap(tester, staff);
      await app.settle(tester, 6);
      expect(find.byKey(const ValueKey('facility-medical')), findsNothing,
          reason: 'the staff section opens first');
      expect(find.text('Head coach'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Play five rounds, enough for a newsletter.
      while (league.currentRoundIndex < 5) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      await app.settle(tester, 10);
      expect(game.unreadNews, greaterThan(0));
      await app.tap(tester, find.byTooltip('Inbox'));
      await app.settle(tester, 6);
      expect(find.byType(InboxScreen), findsOneWidget);
      await show(find.text('Weekly newsletter: week 1'));
      expect(find.text('Weekly newsletter: week 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(game.unreadNews, 0);

      // From the inbox to a game review.
      final read = find.widgetWithText(TextButton, 'Read the review');
      await show(read);
      await app.scrollAndTap(tester, read.first);
      await app.settle(tester, 8);
      expect(find.byType(MatchScreen), findsOneWidget);
      expect(find.byType(ReviewView), findsOneWidget);
      expect(find.byType(InboxScreen), findsNothing);
      await show(find.text('Tiredness after the game'));
      expect(find.byType(ConditionBar), findsWidgets);
      expect(tester.takeException(), isNull);

      // And from the review to the lines.
      final rest = find.text('Rest someone: edit lines');
      await show(rest);
      await app.scrollAndTap(tester, rest);
      await app.settle(tester, 6);
      expect(find.byType(LinesEditor), findsOneWidget);
      expect(find.byType(ConditionBar), findsWidgets);
      expect(team.roster, hasLength(rosterSize));
      expect(tester.takeException(), isNull);
      await app.shutDown(tester, game);
    });
  }
}
