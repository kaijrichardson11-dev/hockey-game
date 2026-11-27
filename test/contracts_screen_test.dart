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
      await app.join(tester, 'alice', 'Aurora Bay Wardens');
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
      final expiring = team.roster.where((p) => p.contract.unsigned).toList()
        ..sort((a, b) => b.overall.compareTo(a.overall));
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

      // Offer exactly what they ask.
      await show(inRow(player, 'Make an offer'));
      await app.tap(tester, inRow(player, 'Make an offer'));
      expect(find.byType(OfferDialog), findsOneWidget);
      expect(find.text('Asking ${describeTerms(player.asking!)}.'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
      await app.tap(tester, find.text('Send offer'));
      expect(find.byType(OfferDialog), findsNothing);
      expect(player.contract.extension, player.asking);
      expect(find.textContaining('accepts the offer'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await show(row(player));
      expect(
          inRow(player, 'Re-signed: ${describeTerms(player.asking!)}'),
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
        expect(other.contract.rejections, 1);
        expect(find.textContaining('2 offers left'), findsWidgets);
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
