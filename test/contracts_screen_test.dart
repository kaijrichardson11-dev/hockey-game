// The Management screen against the real server.
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/engine.dart';
import 'package:hockey_dynasty/screens/management_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' as app;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (label, size) in [
    ('desktop', const Size(1300, 900)),
    ('phone', const Size(390, 780)),
  ]) {
    testWidgets('negotiating, letting go and auto re-signing on $label',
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
      expect(find.text('Salary cap'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final team = server.league.team('t0');
      final cap = server.league.config.salaryCap;
      // Anyone moving on has nothing to negotiate.
      final expiring = team.roster
          .where((p) => p.contract.unsigned && !p.contract.movingOn)
          .toList()
        ..sort((a, b) => b.overall.compareTo(a.overall));
      final leaver = team.roster.firstWhere((p) => p.contract.movingOn);
      final player = expiring.firstWhere(
          (p) => validateOffer(team, p, p.asking!, cap) == null);
      final other = expiring.firstWhere((p) => p.id != player.id);
      Finder row(Player p) => find.byKey(ValueKey('expiring-${p.id}'));
      Finder inRow(Player p, String text) =>
          find.descendant(of: row(p), matching: find.text(text));
      Future<void> show(Finder finder) async {
        final list = find.byType(ListView).first;
        await tester.drag(list, const Offset(0, 6000));
        await tester.pump(const Duration(milliseconds: 100));
        for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
          await tester.drag(list, const Offset(0, -250));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.ensureVisible(finder);
        await tester.pump(const Duration(milliseconds: 300));
      }

      await show(row(leaver));
      expect(inRow(leaver, 'Moving on after this season. Trade them or lose '
          'them.'), findsOneWidget);
      expect(inRow(leaver, 'Make an offer'), findsNothing);

      // Make an offer without knowing their price.
      await show(inRow(player, 'Make an offer'));
      await app.tap(tester, inRow(player, 'Make an offer'));
      expect(find.byType(OfferDialog), findsOneWidget);
      // What they want is not shown anywhere.
      expect(find.textContaining('Asking'), findsNothing);
      expect(find.textContaining('Wants'), findsNothing);
      expect(tester.takeException(), isNull);
      // The most there is room for, at the length they want, is enough.
      final top = tester.getRect(find.byType(Slider));
      await tester.tapAt(Offset(top.right - 2, top.center.dy));
      await tester.pump();
      await app.tap(tester,
          find.widgetWithText(ChoiceChip, '${player.asking!.years} yr'));
      await app.tap(tester, find.text('Send offer'));
      expect(find.byType(OfferDialog), findsNothing);
      final signed = player.contract.extension!;
      expect(signed.years, player.asking!.years);
      expect(find.textContaining('accepts the offer'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await show(row(player));
      expect(inRow(player, 'Re-signed: ${describeTerms(signed)}'),
          findsOneWidget);

      expect(inRow(player, 'Make an offer'), findsNothing);

      await show(inRow(other, 'Let go'));
      await app.tap(tester, inRow(other, 'Let go'));
      expect(other.contract.letGo, isTrue);
      await show(inRow(other, 'Keep after all'));
      expect(inRow(other, 'Leaving when the season ends'), findsOneWidget);

      // A refused offer keeps the window open and says why.
      await app.tap(tester, inRow(other, 'Make an offer'));
      final slider = tester.getRect(find.byType(Slider));
      await tester.tapAt(Offset(slider.left + 2, slider.center.dy));
      await tester.pump();
      expect(find.text(formatMoney(minSalary)), findsWidgets);
      await app.tap(
          tester, find.widgetWithText(ChoiceChip, '$maxContractYears yr'));
      if (other.asking!.salary > minSalary * 2) {
        await app.tap(tester, find.text('Send offer'));
        expect(find.byType(OfferDialog), findsOneWidget);
        // A lowball insults: it uses extra patience.
        expect(other.contract.rejections, 2);
        expect(find.textContaining('insulted'), findsOneWidget);
      }
      await app.tap(tester, find.text('Close'));

      await show(find.text('Re-sign my players automatically'));
      await app.tap(tester, find.text('Re-sign my players automatically'));
      expect(team.plan.automation.autoResign, isFalse);
      await show(find.text('All contracts'));
      expect(tester.takeException(), isNull);
      await app.shutDown(tester, game);
    });
  }
}
