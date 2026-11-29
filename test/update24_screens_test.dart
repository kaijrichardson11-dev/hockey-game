// Cutting a player asks which prospect takes the spot, on the real screens.
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/engine.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' as app;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('cutting a player asks which prospect takes the spot',
      (tester) async {
    final server = app.TestServer();
    final game = await app.boot(tester, server, const Size(1300, 900));
    await app.join(tester, 'alice');
    final team = server.league.team('t0');

    // A prospect in the same position group as one of the roster players.
    final prospect = team.prospects.first;
    final out = team.roster
        .firstWhere((p) => sameGroup(p.position, prospect.position));

    await app.tap(
        tester,
        find.descendant(
            of: find.byType(NavigationRail), matching: find.text('Management')));
    // The contracts table is further down the page: scroll the page to it.
    final page = find.byType(ListView).last;
    for (var i = 0;
        i < 80 && find.byKey(ValueKey('cut-${out.id}')).evaluate().isEmpty;
        i++) {
      await tester.drag(page, const Offset(0, -250));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await app.scrollAndTap(tester, find.byKey(ValueKey('cut-${out.id}')));
    expect(find.textContaining('Pick the prospect who takes the spot'),
        findsOneWidget);
    await app.tap(tester, find.byKey(ValueKey('take-${prospect.id}')));
    await app.settle(tester);

    expect(team.maybePlayer(out.id), isNull);
    expect(team.maybePlayer(prospect.id), isNotNull);
    expect(tester.takeException(), isNull);
    await app.shutDown(tester, game);
  });
}
