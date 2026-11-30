// Lines for one game, and team needs, on the real screens against the real
// server code.
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/engine.dart';
import 'package:hockey_dynasty/screens/lines_editor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' as app;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('lines for one game are set and cleared from the game plan',
      (tester) async {
    final server = app.TestServer();
    final game = await app.boot(tester, server, const Size(1300, 900));
    await app.join(tester, 'alice');
    await app.readyLines(tester, server);
    final team = server.league.team('t0');

    await app.scrollAndTap(tester, find.text('Plan this game'));
    expect(find.text('Your lines'), findsOneWidget);
    await app.scrollAndTap(tester, find.text('Change lines for this game'));
    expect(find.byType(LinesEditor), findsOneWidget);
    expect(find.textContaining('Only these lines change'), findsOneWidget);
    // Roles and the shootout stay with the usual plan.
    expect(find.widgetWithText(Tab, 'Team roles'), findsNothing);
    expect(find.widgetWithText(Tab, 'Forwards'), findsOneWidget);
    await app.tap(tester, find.byType(BackButton));

    // Lines set for the next game show on the plan, with a way back.
    final plan = team.plan.copy();
    final top = plan.forwardLines[0][0];
    plan.forwardLines[0][0] = plan.forwardLines[2][1];
    plan.forwardLines[2][1] = top;
    server.world.submitTonight('t0', plan);
    await app.settle(tester);
    expect(team.tonight, isNotNull);
    expect(find.text('Lines for this game'), findsOneWidget);
    expect(find.text('Use the usual lines'), findsOneWidget);
    expect(team.plan.forwardLines[0][0], top);

    await app.scrollAndTap(tester, find.text('Use the usual lines'));
    expect(team.tonight, isNull);
    expect(find.text('Use the usual lines'), findsNothing);
    expect(find.text('Your lines'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.shutDown(tester, game);
  });

  testWidgets('team needs are picked on the scouting page', (tester) async {
    final server = app.TestServer();
    final game = await app.boot(tester, server, const Size(1300, 900));
    await app.join(tester, 'alice');

    await app.tap(
        tester,
        find.descendant(
            of: find.byType(NavigationRail), matching: find.text('Development')));
    await app.tap(tester, find.widgetWithText(Tab, 'Scouting'));
    expect(find.text('Roles your team needs'), findsOneWidget);

    await app.scrollAndTap(tester, find.widgetWithText(FilterChip, 'Sharpshooter'));
    expect(server.league.team('t0').operations.needs, {Role.sharpshooter});
    expect(find.textContaining('1 of 4 picked'), findsOneWidget);

    await app.scrollAndTap(tester, find.widgetWithText(FilterChip, 'Sharpshooter'));
    expect(server.league.team('t0').operations.needs, isEmpty);
    expect(tester.takeException(), isNull);
    await app.shutDown(tester, game);
  });
}
