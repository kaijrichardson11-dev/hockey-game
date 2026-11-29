// Scouting, the draft room and call-ups against the real server.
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
    testWidgets('scouting, drafting and calling up on $label', (tester) async {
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

      Future<void> tab(String name) async {
        await app.scrollAndTap(tester, find.widgetWithText(Tab, name));
        await app.settle(tester);
        expect(tester.takeException(), isNull, reason: name);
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

      Future<void> press(Finder finder) async {
        await show(finder);
        await app.scrollAndTap(tester, finder);
      }

      await visit('Development');
      expect(find.text(minorLeagues.first.name), findsOneWidget);
      await show(find.text('Not scouted').first);

      // ---- hire a scout and send them somewhere
      await visit('Management');
      await tab('Staff & facilities');
      await press(find.text('Scouts').last);
      final scout = league.scoutsFor('t0').first;
      final row = find.byKey(ValueKey('candidate-${scout.id}'));
      await press(find.descendant(of: row, matching: find.text('Hire')));
      await app.tap(tester, find.widgetWithText(FilledButton, 'Hire').last);
      expect(team.operations.scouts.single.id, scout.id);
      // Three buttons set the job.
      final task = find.descendant(
          of: find.byKey(ValueKey('task-${scout.id}')),
          matching: find.byIcon(Icons.travel_explore));
      await press(task);
      await app.settle(tester);
      expect(team.operations.scouts.single.task, ScoutTask.league);
      await press(find.descendant(
          of: find.byKey(ValueKey('task-${scout.id}')),
          matching: find.byIcon(Icons.school)));
      await app.settle(tester);
      expect(team.operations.scouts.single.task, ScoutTask.prospects);
      expect(tester.takeException(), isNull);

      // ---- reports appear once rounds have been played
      league.advanceTo(40 * hour);
      await app.settle(tester, 8);
      await visit('Development');
      await tab('Draft');
      // The draft tab lists the picks, not the prospects.
      await show(find.text('The draft'));
      expect(find.text('Top prospects'), findsNothing);
      expect(league.reportsFor('t0'), isNotEmpty);
      expect(tester.takeException(), isNull);
      await tab('Scouting');
      await show(find.text('Who to try to trade for'));
      expect(tester.takeException(), isNull);

      // ---- draft day
      while (league.phase != SeasonPhase.draft) {
        league.advanceTo(league.worldMs + 18 * hour);
      }
      await app.settle(tester, 8);
      await visit('Dashboard');
      expect(find.text('Draft day'), findsOneWidget);
      await visit('Development');
      // The draft room opens first on draft day.
      // Before it starts, the order of picks is listed round by round.
      await show(find.text('Round 1'));
      await press(find.text('Start the draft'));
      await app.settle(tester, 8);
      expect(league.draft!.started, isTrue);
      expect(league.draft!.onClock, 't0');
      await show(find.textContaining('You are on the clock'));
      expect(tester.takeException(), isNull);

      final reports = league.reportsFor('t0');
      final wanted = league.available
          .where((p) => reports.containsKey(p.id))
          .reduce((a, b) =>
              reports[a.id]!.futureHigh >= reports[b.id]!.futureHigh ? a : b);
      await press(find.descendant(
          of: find.byKey(ValueKey('prospect-${wanted.id}')),
          matching: find.text('Draft')));
      expect(find.text('Draft ${wanted.player.name}?'), findsOneWidget);
      await app.tap(tester, find.widgetWithText(FilledButton, 'Draft').last);
      await app.settle(tester, 6);
      // The club's three from the start of the season are on the list too.
      expect(team.prospects.where((p) => p.id == wanted.id), hasLength(1));
      expect(tester.takeException(), isNull);

      // Out of time for the other two.
      while (league.phase == SeasonPhase.draft) {
        league.advanceTo(league.nextSeasonStartMs);
      }
      await app.settle(tester, 8);
      // Three drafted, and three gained at the start of the season.
      expect(team.prospects, hasLength(6));
      await show(find.text('Season 1 draft results'));
      expect(tester.takeException(), isNull);

      // ---- the prospect list
      await tab('My prospects');
      final released = team.prospects.last;
      await press(find.descendant(
          of: find.byKey(ValueKey('mine-${released.id}')),
          matching: find.text('Release')));
      await app.tap(
          tester, find.widgetWithText(FilledButton, 'Release').last);
      expect(team.prospects, hasLength(5));

      final ready = team.prospects.firstWhere((p) =>
          validateCallUp(team, p, league.config.salaryCap, league.phase) ==
          null);
      await press(find.descendant(
          of: find.byKey(ValueKey('mine-${ready.id}')),
          matching: find.text('Call up')));
      await app.tap(
          tester, find.widgetWithText(FilledButton, 'Call up').last);
      expect(team.maybePlayer(ready.id), isNotNull);
      expect(tester.takeException(), isNull);

      for (final section in ['Dashboard', 'Team', 'Management', 'Games']) {
        await visit(section);
      }
      await app.shutDown(tester, game);
    });
  }
}
