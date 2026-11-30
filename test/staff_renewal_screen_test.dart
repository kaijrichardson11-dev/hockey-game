// Signing staff and scouts again, on the real screens against the real server
// code.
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
    testWidgets('staff and scouts are signed again on $label', (tester) async {
      final server = app.TestServer();
      final game = await app.boot(tester, server, size);
      await app.join(tester, 'alice');
      final ops = server.league.team('t0').operations;
      final coach = server.league.candidatesFor('t0').firstWhere(
          (m) => m.role == StaffRole.coach && m.stars <= 3);
      server.world.hire('t0', coach.id);
      final scout = ([...server.league.scoutsFor('t0')]
            ..sort((a, b) => a.wage.compareTo(b.wage)))
          .first;
      server.world.hireScout('t0', scout.id);
      // As when free agency opens: a new budget, and both contracts up.
      ops
        ..wagesSpent = 0
        ..expiring.addAll([coach.id, scout.id]);
      server.league.revision++;
      await app.settle(tester);

      // The dashboard says so, with a way there.
      await app.reachAndTap(tester, find.text('Go to staff').first);
      await app.settle(tester);
      expect(find.textContaining('2 contracts are up'), findsOneWidget);
      expect(find.text('Contract up: ${coach.name}'), findsOneWidget);

      Future<void> resign() async {
        await app.reachAndTap(
            tester, find.widgetWithText(FilledButton, 'Re-sign'));
        // It asks first.
        await app.tap(tester,
            find.widgetWithText(FilledButton, 'Re-sign').last);
        await app.settle(tester);
      }

      await resign();
      expect(ops.expiring, {scout.id});
      expect(ops.wagesSpent, coach.wage);
      expect(find.text('Working for you: ${coach.name}'), findsOneWidget);

      // The buttons that choose staff or scouts are at the top of the page.
      await tester.drag(find.byType(ListView).first, const Offset(0, 4000));
      await app.settle(tester);
      await app.tap(tester, find.text('Scouts'));
      expect(find.text('${scout.name}  •  contract up'), findsOneWidget);
      await resign();
      expect(ops.expiring, isEmpty);
      expect(ops.wagesSpent, coach.wage + scout.wage);
      expect(find.textContaining('contract is up'), findsNothing);
      expect(tester.takeException(), isNull);
      await app.shutDown(tester, game);
    });
  }
}
