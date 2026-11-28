// Progress and morale against the real server.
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
    testWidgets('progress and unhappy players on $label', (tester) async {
      final server = app.TestServer();
      final game = await app.boot(tester, server, size);
      await app.join(tester, 'alice');
      final league = server.league;
      final team = league.team('t0');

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
        expect(tester.takeException(), isNull, reason: section);
      }

      Future<void> show(Finder finder) async {
        final list = find.byType(ListView).last;
        await tester.drag(list, const Offset(0, 30000));
        await tester.pump(const Duration(milliseconds: 100));
        for (var i = 0; i < 120 && finder.evaluate().isEmpty; i++) {
          await tester.drag(list, const Offset(0, -250));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.ensureVisible(finder);
        await tester.pump(const Duration(milliseconds: 300));
      }

      // Most of a season, so that some overalls have moved.
      while (league.currentRoundIndex < 13) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      final unhappy = team.roster.firstWhere((p) => p.contract.unsigned);
      unhappy.morale = 10;
      league.revision++;
      await app.settle(tester, 8);

      await show(find.textContaining('(wants out)'));
      expect(find.textContaining('${unhappy.shortName} (wants out)'),
          findsOneWidget);
      expect(tester.takeException(), isNull);

      // ---- re-signing is closed to them
      await visit('Management');
      final row = find.byKey(ValueKey('expiring-${unhappy.id}'));
      final reason = find.descendant(
          of: row,
          matching: find.text('Too unhappy to talk about a new deal'));
      await show(reason);
      final button = tester.widget<FilledButton>(find.descendant(
          of: row, matching: find.byType(FilledButton)));
      expect(button.onPressed, isNull);

      // ---- the progress tab
      await visit('Development');
      await app.scrollAndTap(tester, find.widgetWithText(Tab, 'Progress'));
      await app.settle(tester, 6);
      await show(find.textContaining('Improving ('));
      await show(find.textContaining('Slipping ('));
      expect(tester.takeException(), isNull);

      // ---- a player's own page
      await visit('Team');
      await show(find.text(unhappy.name).first);
      await app.scrollAndTap(tester, find.text(unhappy.name).first);
      await app.settle(tester, 6);
      await show(find.text('Morale: Wants out'));
      expect(tester.takeException(), isNull);
      await app.shutDown(tester, game);
    });
  }
}
