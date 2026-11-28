// The offseason and free agency against the real server.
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
    testWidgets('leaving warning, bidding and a new season on $label',
        (tester) async {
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
        final list = find.byType(ListView).first;
        await tester.drag(list, const Offset(0, 20000));
        await tester.pump(const Duration(milliseconds: 100));
        for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
          await tester.drag(list, const Offset(0, -250));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.ensureVisible(finder);
        await tester.pump(const Duration(milliseconds: 300));
      }

      // One player is told to go, then the season is played out.
      final leaving = team.roster.firstWhere((p) => p.contract.unsigned);
      server.world.setLetGo('t0', leaving.id, true);
      while (league.phase != SeasonPhase.offseason) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      await app.settle(tester, 6);

      await show(find.text('Open free agency'));
      expect(
          // Others, too unhappy to stay, may be named alongside.
          find.textContaining(RegExp(
              '${RegExp.escape(leaving.shortName)}.*'
              'will leave when free agency opens')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
      await app.scrollAndTap(tester, find.text('Open free agency'));
      await app.settle(tester, 6);
      expect(league.phase, SeasonPhase.freeAgency);
      await show(find.text('Free agency'));
      expect(tester.takeException(), isNull);

      await visit('Management');
      expect(find.text('Expiring after this season'), findsNothing);

      // Someone this club has room for.
      final cap = league.config.salaryCap;
      final player = league.freeAgents.firstWhere(
          (p) => maxBid(team, league.freeAgents, const {}, p, cap) != null);
      // The window starts at what they earned before, within what fits.
      final offer = ContractTerms(
          player.previousSalary.clamp(minSalary,
              maxBid(team, league.freeAgents, const {}, player, cap)!),
          3);
      final row = find.byKey(ValueKey('free-${player.id}'));
      Finder inRow(String text) =>
          find.descendant(of: row, matching: find.text(text));

      await show(inRow('Bid'));
      await app.scrollAndTap(tester, inRow('Bid'));
      expect(find.byType(BidDialog), findsOneWidget);
      expect(find.textContaining('is not known'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
      await app.tap(tester, find.text('Place bid'));
      expect(find.byType(BidDialog), findsNothing);
      expect(league.bids['t0'], {player.id: offer});
      await show(inRow('Your bid: ${describeTerms(offer)}'));

      await app.scrollAndTap(tester, inRow('Withdraw'));
      expect(league.bids['t0'], isEmpty);
      await show(inRow('No bid from you'));

      await app.scrollAndTap(tester, inRow('Bid'));
      await app.tap(tester, find.text('Place bid'));
      expect(league.bids['t0'], hasLength(1));

      // A free agent has a page of their own.
      final name =
          find.descendant(of: row, matching: find.textContaining(player.name));
      await show(name);
      await app.scrollAndTap(tester, name);
      expect(find.text('Career statistics'), findsOneWidget);
      expect(find.textContaining('Free agent. Earned'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await app.tap(tester, find.byType(BackButton));

      final start = find.text('Close bidding and start season 2');
      await show(start);
      await app.scrollAndTap(tester, start);
      await app.settle(tester, 6);
      if (league.phase == SeasonPhase.finalCuts) {
        // Over the cap: the deadline cuts for us.
        league.advanceTo(league.nextSeasonStartMs);
      }
      await app.settle(tester, 6);
      expect((league.season, league.phase), (2, SeasonPhase.regular));
      expect(find.text('Expiring after this season'), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final section in ['Dashboard', 'Team', 'Games', 'League']) {
        await visit(section);
      }
      await app.shutDown(tester, game);
    });
  }
}
