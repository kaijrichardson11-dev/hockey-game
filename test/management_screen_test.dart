// Trades, staff, facilities and finances against the real server.
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/engine.dart';
import 'package:hockey_dynasty/screens/match_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' as app;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (label, size) in [
    ('desktop', const Size(1300, 900)),
    ('phone', const Size(390, 780)),
  ]) {
    testWidgets('trading, hiring, building and finances on $label',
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

      Future<void> tab(String name) async {
        final finder = find.widgetWithText(Tab, name);
        await app.scrollAndTap(tester, finder);
        await app.settle(tester);
        expect(tester.takeException(), isNull, reason: name);
      }

      Future<void> show(Finder finder) async {
        final list = find.byType(ListView).last;
        await tester.drag(list, const Offset(0, 20000));
        await tester.pump(const Duration(milliseconds: 100));
        for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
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

      expect(find.textContaining('Open jobs on your staff'), findsOneWidget);
      await visit('Management');

      // ---- staff and facilities
      await tab('Staff & facilities');
      final ops = team.operations;
      final coach = league
          .candidatesFor('t0')
          .firstWhere((m) => m.role == StaffRole.coach);
      final candidate = find.byKey(ValueKey('candidate-${coach.id}'));
      await press(find.descendant(of: candidate, matching: find.text('Hire')));
      expect(find.text('Hire ${coach.name}?'), findsOneWidget);
      await app.tap(tester, find.widgetWithText(FilledButton, 'Hire').last);
      expect(ops.staff[StaffRole.coach]?.id, coach.id);
      await show(find.text('Working for you: ${coach.name}'));
      expect(tester.takeException(), isNull);

      await press(find.text('Facilities'));
      final medical = find.byKey(const ValueKey('facility-medical'));
      await press(find.descendant(
          of: medical,
          matching: find.text('Upgrade for ${formatMoney(upgradeCost(1))}')));
      await app.tap(tester, find.widgetWithText(FilledButton, 'Upgrade'));
      expect(ops.level(Facility.medical), 2);
      expect(tester.takeException(), isNull);

      // ---- finances
      await tab('Finances');
      expect(find.text('This year\'s budget'), findsOneWidget);
      expect(find.text(formatMoney(ops.left)), findsOneWidget);
      await show(find.text('If the season ended now'));
      expect(tester.takeException(), isNull);

      // ---- a trade the computer club will take
      await tab('Trades');
      // Trade partners are listed by name; find the first one.
      final others = [
        for (final t in league.teams)
          if (t.id != 't0') t
      ]..sort((a, b) => a.name.compareTo(b.name));
      final other = others.first;
      /// A swap of defensemen that the rules allow, picked to gain us the
      /// most overall, or to lose us the most.
      (Player, Player) swap({required bool greedy}) {
        List<Player> defense(Team t) =>
            [for (final p in t.roster) if (p.position == Position.d) p];
        final legal = [
          for (final a in defense(team))
            for (final b in defense(other))
              if (validateTrade(team, other, [a.id], [b.id],
                      league.config.salaryCap, league.phase, league.pickBook) ==
                  null)
                (a, b)
        ]..sort((x, y) => (y.$2.overall - y.$1.overall)
            .compareTo(x.$2.overall - x.$1.overall));
        return greedy ? legal.first : legal.last;
      }

      // A tap on the row ticks the player into the trade.
      Future<void> pick(String side, Player p) async {
        await press(find.byKey(ValueKey('$side-${p.id}')));
      }

      await press(find.widgetWithText(ChoiceChip, 'Defense'));
      // Asking for much better than we give is turned down.
      final (poor, prize) = swap(greedy: true);
      await pick('give', poor);
      await pick('get', prize);
      final propose = find.widgetWithText(FilledButton, 'Propose trade');
      await press(propose);
      await show(find.textContaining('turn it down'));
      expect(team.maybePlayer(prize.id), isNull);
      expect(tester.takeException(), isNull);
      await pick('give', poor);
      await pick('get', prize);

      // Giving much better than we ask is accepted.
      final (out, back) = swap(greedy: false);
      await pick('give', out);
      await pick('get', back);
      await press(propose);
      expect(team.maybePlayer(back.id), isNotNull);
      expect(other.maybePlayer(out.id), isNotNull);
      expect(find.textContaining('accept the trade'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);

      // ---- an offer from another manager
      final rival = league.team('t1');
      league.claim('t1');
      final mine = team.roster.firstWhere((p) => rival.roster.any((q) =>
          validateTrade(rival, team, [q.id], [p.id], league.config.salaryCap,
              league.phase, league.pickBook) ==
          null));
      final theirs = rival.roster.firstWhere((q) =>
          validateTrade(rival, team, [q.id], [mine.id],
              league.config.salaryCap, league.phase, league.pickBook) ==
          null);
      league.proposeTrade('t1', 't0', [theirs.id], [mine.id]);
      await app.settle(tester, 8);
      expect(find.text('Trades (1)'), findsOneWidget);
      await show(find.text('Open offers'));
      await press(find.widgetWithText(FilledButton, 'Accept'));
      expect(team.maybePlayer(theirs.id), isNotNull);
      expect(league.tradeOffers, isEmpty);
      expect(tester.takeException(), isNull);

      // The lines and the other screens cope with the new faces.
      for (final section in ['Team', 'Dashboard', 'Games', 'League']) {
        await visit(section);
      }

      // A game played before a trade still lists who played in it.
      final key = league.roundKey;
      server.world.play('t0', key);
      if (league.playingManagers().contains('t1') &&
          !league.currentRound!.opened) {
        server.world.play('t1', key);
      }
      server.world.finishRound();
      final played = league.rounds.first.games
          .firstWhere((f) => f.involves('t0'))
          .result!;
      // Someone who played for us, and a one-for-one deal that moves them.
      final (gone, forWhom) = [
        for (final e in played.players.entries)
          if (e.value.teamId == 't0')
            for (final q in rival.roster)
              if (team.maybePlayer(e.key) != null &&
                  validateTrade(team, rival, [e.key], [q.id],
                          league.config.salaryCap, league.phase, league.pickBook) ==
                      null)
                (e.key, q.id)
      ].first;
      server.world.proposeTrade('t0', 't1', [gone], [forWhom]);
      server.world.answerTrade('t1', league.tradeOffers.single.id, true);
      expect(team.maybePlayer(gone), isNull);
      await app.settle(tester, 8);
      await visit('Dashboard');
      final result = find.textContaining('Round 1  •');
      await press(result);
      expect(find.byType(MatchScreen), findsOneWidget);
      await app.tap(tester, find.widgetWithText(Tab, 'Stats'));
      await app.settle(tester, 6);
      final then = find.text(played.players[gone]!.name);
      // Lazy lists have no first match until it has been scrolled to.
      final list = find.byType(ListView).last;
      for (var i = 0; i < 80 && then.evaluate().isEmpty; i++) {
        await tester.drag(list, const Offset(0, -250));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(then, findsWidgets);
      expect(tester.takeException(), isNull);
      await app.shutDown(tester, game);
    });
  }
}
