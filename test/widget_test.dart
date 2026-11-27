// The app run against the real server code, in one process and without sockets.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/engine.dart' show League, Team;
import 'package:hockey_dynasty/screens/lines_editor.dart';
import 'package:hockey_dynasty/api_client.dart';
import 'package:hockey_dynasty/game_controller.dart';
import 'package:hockey_dynasty/main.dart';
import 'package:hockey_dynasty/screens/match_screen.dart' show Scoreboard;
import 'package:hockey_dynasty/widgets/common.dart';
import 'package:hockey_dynasty/widgets/team_logo.dart';
import 'package:hockey_server/hockey_server.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shelf/shelf.dart' as shelf;

class TestServer {
  TestServer() {
    world = WorldService.open(Database.memory(), secret: 'widget-test');
    // Offer t0, t1 and t14 first, so tests know what they can pick.
    world.shuffleClubs = (ids) {
      const first = ['t0', 't1', 't14'];
      int rank(String id) => first.contains(id)
          ? first.indexOf(id)
          : 3 + int.parse(id.substring(1));
      ids.sort((a, b) => rank(a).compareTo(rank(b)));
    };
    api = Api(world,
        config: const ApiConfig(devMode: true, passwordIterations: 1));
  }

  late final WorldService world;
  late final Api api;

  /// Cuts the network.
  bool down = false;

  League get league => world.league;

  late final http.Client client = MockClient((request) async {
    if (down) throw http.ClientException('offline');
    final response = await api.handle(shelf.Request(request.method, request.url,
        headers: request.headers, body: request.bodyBytes));
    return http.Response.bytes(
        await response.read().expand((chunk) => chunk).toList(),
        response.statusCode,
        headers: response.headers);
  });
}

/// Lets requests finish. Password hashing runs on a real isolate, so some real
/// time has to pass as well.
Future<void> settle(WidgetTester tester, [int rounds = 3]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pump();
  await settle(tester);
}

Future<void> scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 300));
  await tap(tester, finder);
}

Future<GameController> boot(
    WidgetTester tester, TestServer server, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = GameController(
      api: ApiClient('http://test', client: server.client));
  await tester.pumpWidget(HockeyDynastyApp(controller: controller));
  controller.start();
  await settle(tester);
  return controller;
}

Future<void> shutDown(WidgetTester tester, GameController game) async {
  await tester.pumpWidget(const SizedBox());
  game.dispose();
  // Let any request timers run out.
  await tester.pump(const Duration(seconds: 30));
}

/// Creates an account through the UI and takes over a club.
Future<void> join(WidgetTester tester, String name, String club) async {
  await tap(tester, find.text('New here? Create an account'));
  await tester.enterText(find.byType(TextField).first, name);
  await tester.enterText(find.byType(TextField).last, 'a long password');
  await tap(tester, find.text('Create account'));
  await settle(tester, 10);
  await tap(tester, find.text(club));
  await tap(tester, find.text('Take the job'));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (label, size) in [
    ('desktop', const Size(1300, 900)),
    ('phone', const Size(390, 780)),
  ]) {
    testWidgets('sign up, plan a game and watch it on $label',
        (tester) async {
      final server = TestServer();
      final game = await boot(tester, server, size);
      await join(tester, 'alice', 'Aurora Bay Wardens');
      expect(game.stage, Stage.playing);
      expect(server.league.managed, {'t0'});

      Future<void> visit(String section) async {
        if (size.width < 760) {
          await tap(tester, find.byTooltip('Open navigation menu'));
          await tap(
              tester,
              find.descendant(
                  of: find.byType(NavigationDrawer),
                  matching: find.text(section)));
        } else {
          await tap(
              tester,
              find.descendant(
                  of: find.byType(NavigationRail),
                  matching: find.text(section)));
        }
        expect(tester.takeException(), isNull, reason: section);
      }

      Future<void> tabs(List<String> names) async {
        for (final name in names) {
          await tap(tester, find.widgetWithText(Tab, name));
          expect(tester.takeException(), isNull, reason: name);
        }
      }

      Future<void> everySection() async {
        await visit('Dashboard');
        await visit('Team');
        await tabs(['Lines', 'Defense', 'Special', 'Forwards', 'Roster']);
        await visit('Games');
        await tabs(['My schedule', 'Around the league']);
        await visit('League');
        await tabs(['Leaders', 'Playoffs & history', 'Standings']);
        for (final section in ['Management', 'Development', 'World']) {
          await visit(section);
        }
      }

      await everySection();

      await visit('Team');
      final player = server.league
          .team('t0')
          .roster
          .firstWhere((p) => p.position.isForward);
      await scrollAndTap(tester, find.text(player.name).first);
      expect(find.text('Career statistics'), findsOneWidget);
      await tap(tester, find.byType(BackButton));

      // Plan the first game: lines are a button away, tactics are right there.
      await visit('Dashboard');
      await scrollAndTap(tester, find.text('Plan this game'));
      expect(find.text('Your lines'), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
      await scrollAndTap(tester, find.text('Edit lines'));
      expect(find.byType(LinesEditor), findsOneWidget);
      await tap(tester, find.byType(BackButton));
      await scrollAndTap(tester, find.text('All out'));
      expect(server.league.team('t0').plan.tactics.pressure, 5);
      // Lists build lazily: scroll until the opponent's table exists.
      final page = find.byType(Scrollable).first;
      for (var i = 0; i < 30 && find.byType(RoleChip).evaluate().isEmpty; i++) {
        await tester.drag(page, const Offset(0, -300));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await scrollAndTap(tester, find.byType(RoleChip).first);
      expect(find.text('All roles'), findsOneWidget);
      await tap(tester, find.text('All roles'));
      expect(find.text('How line ratings work'), findsOneWidget);
      await tap(tester, find.byType(BackButton));
      // Pause the test clock so the one-minute game stays live while checked.
      game.setSpeed(0);
      await settle(tester);
      expect(server.league.currentRound!.opened, isFalse);
      // It starts at once, 18 hours ahead of its deadline, and the app goes
      // straight to it.
      await tap(tester, find.text('Start game'));
      await settle(tester);
      expect(server.league.worldMs, lessThan(60000));
      expect(
          server.league.currentRound!.games.where((f) => f.isLive).length, 1);
      expect(find.byType(Scoreboard), findsOneWidget);
      await tabs(['Box score', 'Play-by-play']);
      // Watching only: there is nothing to coach with.
      expect(find.widgetWithText(Tab, 'Bench'), findsNothing);
      expect(find.textContaining('plan is locked'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^P1 0:\d\d$')), findsWidgets);

      // A change made now waits for the next game.
      game.editPlan((p) => p.tactics.pressure = 1);
      await settle(tester);
      expect(server.league.team('t0').plan.tactics.pressure, 1);
      expect(server.league.liveFixtureFor('t0')!.sim!.side('t0').tactics.pressure,
          5);

      await tap(tester, find.byType(BackButton));
      await everySection();

      // The screen stays correct as the game ends.
      await visit('Dashboard');
      await tap(tester, find.text('Watch'));
      game.finishRound();
      await settle(tester, 6);
      expect(find.textContaining('plan is locked'), findsNothing);
      expect(find.textContaining('Final'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tap(tester, find.byType(BackButton));
      expect(game.league!.userTeam.record.gp, 1);

      await tap(tester, find.byTooltip('Account'));
      await tap(tester, find.text('Sign out'));
      expect(find.text('Sign in to your club.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await shutDown(tester, game);
    });
  }

  for (final (label, size) in [
    ('desktop', const Size(1300, 900)),
    ('phone', const Size(390, 780)),
    ('a short window', const Size(800, 450)),
  ]) {
    testWidgets('the lines screen fits and drags work on $label',
        (tester) async {
      final server = TestServer();
      final game = await boot(tester, server, size);
      await join(tester, 'alice', 'Aurora Bay Wardens');
      if (size.width < 760) {
        await tap(tester, find.byTooltip('Open navigation menu'));
        await tap(
            tester,
            find.descendant(
                of: find.byType(NavigationDrawer),
                matching: find.text('Team')));
      } else {
        await tap(
            tester,
            find.descendant(
                of: find.byType(NavigationRail), matching: find.text('Team')));
      }
      await tap(tester, find.widgetWithText(Tab, 'Lines'));

      Team team() => server.league.team('t0');
      Finder slot(String group, int row, int col) =>
          find.byKey(ValueKey('slot-$group-$row-$col'));
      final bench = find.byKey(const ValueKey('bench'));

      void allOnScreen(Iterable<Finder> finders) {
        for (final finder in finders) {
          final box = tester.getRect(finder);
          expect(box.top >= 0 && box.bottom <= size.height, isTrue,
              reason: '$finder at $box');
          expect(box.left >= 0 && box.right <= size.width, isTrue,
              reason: '$finder at $box');
          expect(box.height, greaterThan(18), reason: '$finder at $box');
        }
      }

      Finder benchCards() =>
          find.descendant(of: bench, matching: find.byType(PlayerCard));

      // All lines of a kind, and the whole bench, without scrolling.
      allOnScreen([
        for (var r = 0; r < 4; r++)
          for (var c = 0; c < 3; c++) slot('forwards', r, c),
        bench,
      ]);
      expect(benchCards(), findsNWidgets(14 - 12));
      expect(find.byType(DropdownButton<String>), findsNothing);
      // Every card shows the player's overall and status.
      for (var col = 0; col < 3; col++) {
        final player = team().player(team().plan.forwardLines[0][col]);
        for (final text in ['${player.overall}', 'Fresh']) {
          expect(
              find.descendant(
                  of: slot('forwards', 0, col), matching: find.text(text)),
              findsOneWidget,
              reason: '$text on ${player.name}');
        }
      }
      // Scores only: nothing says why.
      expect(find.textContaining(RegExp(r'^\d+/10$')), findsNWidgets(4));
      for (final hint in ['What works', "What doesn't", 'Could improve it']) {
        expect(find.text(hint), findsNothing);
      }

      Future<void> drag(Finder from, Finder to) async {
        final gesture = await tester.startGesture(tester.getCenter(from));
        await tester.pump(const Duration(milliseconds: 100));
        await gesture.moveBy(const Offset(20, 20));
        await tester.pump();
        await gesture.moveTo(tester.getCenter(to));
        await tester.pump(const Duration(milliseconds: 100));
        await gesture.up();
        await tester.pump();
        await settle(tester);
        expect(tester.takeException(), isNull);
      }

      // Between lines.
      var lines = team().plan.forwardLines;
      final a = lines[0][0], b = lines[2][1];
      await drag(slot('forwards', 0, 0), slot('forwards', 2, 1));
      lines = team().plan.forwardLines;
      expect((lines[0][0], lines[2][1]), (b, a));

      // From the bench on to a line.
      final sub = tester.widget<PlayerCard>(benchCards().first).player.id;
      await drag(benchCards().first, slot('forwards', 1, 2));
      expect(team().plan.forwardLines[1][2], sub);

      // From a line to the bench leaves a gap, which is not saved.
      final before = team().plan.toJson().toString();
      final dropped = team().plan.forwardLines[3][0];
      await drag(slot('forwards', 3, 0),
          find.descendant(of: bench, matching: find.text('Bench')));
      expect(game.emptySlots, greaterThanOrEqualTo(1));
      expect(find.textContaining('empty spot'), findsOneWidget);
      expect(find.text('-/10'), findsOneWidget);
      expect(team().plan.toJson().toString(), before);

      // Filling it saves.
      final card = find.descendant(
          of: bench,
          matching: find.byWidgetPredicate(
              (w) => w is PlayerCard && w.player.id == dropped));
      await drag(card, slot('forwards', 3, 0));
      expect(game.emptySlots, 0);
      expect(find.textContaining('empty spot'), findsNothing);
      expect(team().plan.forwardLines[3][0], dropped);

      // Defense and goalies share a tab.
      await tap(tester, find.widgetWithText(Tab, 'Defense'));
      allOnScreen([
        for (var r = 0; r < 3; r++)
          for (var c = 0; c < 2; c++) slot('defense', r, c),
        slot('goalies', 0, 0),
        slot('goalies', 0, 1),
        bench,
      ]);
      expect(benchCards(), findsNWidgets(8 - 6 + 3 - 2));
      final backup = team().plan.goalies[1];
      await drag(slot('goalies', 0, 1), slot('goalies', 0, 0));
      expect(team().plan.goalies[0], backup);

      await tap(tester, find.widgetWithText(Tab, 'Special'));
      allOnScreen([
        for (var r = 0; r < 2; r++) ...[
          for (var c = 0; c < 5; c++) slot('powerPlay', r, c),
          for (var c = 0; c < 4; c++) slot('penaltyKill', r, c),
        ],
        bench,
      ]);
      expect(benchCards(), findsNWidgets(18));
      for (var i = 0; i < 18; i++) {
        allOnScreen([benchCards().at(i)]);
      }
      expect(tester.takeException(), isNull);
      await shutDown(tester, game);
    });
  }

  testWidgets('with two managers, a game waits until both are ready',
      (tester) async {
    final server = TestServer();
    server.world.db.createAccount('rival', 'salt', 'hash', 1);
    server.world.claim(server.world.db.accountByName('rival')!.id, 't1');
    final game = await boot(tester, server, const Size(1300, 900));
    await join(tester, 'alice', 'Aurora Bay Wardens');
    int live() =>
        server.league.currentRound!.games.where((f) => f.isLive).length;

    await tap(tester, find.text('Plan this game'));
    await tap(tester, find.text('Start game'));
    expect(find.text('You are ready. Waiting for rival.'), findsOneWidget);
    expect(live(), 0);

    server.world.setSpeed(0);
    server.world.play('t1', server.league.roundKey);
    await settle(tester);
    expect(live(), 1);
    expect(tester.takeException(), isNull);
    expect(game.league!.currentRound!.opened, isTrue);
    await shutDown(tester, game);
  });

  testWidgets('managers share one world', (tester) async {
    final server = TestServer();
    server.world.db.createAccount('rival', 'salt', 'hash', 1);
    server.world.claim(server.world.db.accountByName('rival')!.id, 't1');
    final game = await boot(tester, server, const Size(1300, 900));
    await tap(tester, find.text('New here? Create an account'));
    await tester.enterText(find.byType(TextField).first, 'alice');
    await tester.enterText(find.byType(TextField).last, 'a long password');
    await tap(tester, find.text('Create account'));
    await settle(tester, 10);
    expect(find.byType(TeamLogo), findsNWidgets(3));
    // The rival's club is not among the three on offer.
    expect(find.text('Black Harbor Krakens'), findsNothing);
    expect(find.text('Cedar Falls Lumberjacks'), findsOneWidget);
    await tap(tester, find.text('Aurora Bay Wardens'));
    await tap(tester, find.text('Take the job'));
    expect(game.league!.managers, {'t0': 'alice', 't1': 'rival'});

    // A change by someone else arrives by itself.
    server.world.db.createAccount('carol', 'salt', 'hash', 1);
    server.world.claim(server.world.db.accountByName('carol')!.id, 't14');
    await settle(tester);
    expect(game.league!.managers['t14'], 'carol');
    await shutDown(tester, game);
  });

  testWidgets('a lost connection is shown and no change is faked',
      (tester) async {
    final server = TestServer();
    final game = await boot(tester, server, const Size(1300, 900));
    await join(tester, 'alice', 'Aurora Bay Wardens');
    final before = server.league.team('t0').plan.tactics.pressure;
    final wanted = before == 5 ? 4 : 5;

    server.down = true;
    String? problem;
    game
        .editPlan((p) => p.tactics.pressure = wanted)
        .then((result) => problem = result);
    await settle(tester, 6);
    expect(problem, 'Cannot reach the server.');
    expect(find.textContaining('Retrying'), findsOneWidget);

    server.down = false;
    await settle(tester, 6);
    expect(find.textContaining('Retrying'), findsNothing);
    expect(game.league!.userTeam.plan.tactics.pressure, before);
    expect(server.league.team('t0').plan.tactics.pressure, before);
    await shutDown(tester, game);
  });

  testWidgets('quick successive orders all arrive in order', (tester) async {
    final server = TestServer();
    final game = await boot(tester, server, const Size(1300, 900));
    await join(tester, 'alice', 'Aurora Bay Wardens');
    for (final pressure in [1, 2, 4]) {
      game.editPlan((p) => p.tactics.pressure = pressure);
      // Each edit builds on the one before, without waiting for the server.
      expect(game.league!.userTeam.plan.tactics.pressure, pressure);
    }
    game.editPlan((p) => p.tactics.physicality = 3);
    await settle(tester, 8);
    final saved = server.league.team('t0').plan.tactics;
    expect((saved.pressure, saved.physicality), (4, 3));
    await shutDown(tester, game);
  });

  testWidgets('a saved session signs straight back in', (tester) async {
    final server = TestServer();
    var game = await boot(tester, server, const Size(1300, 900));
    await join(tester, 'alice', 'Aurora Bay Wardens');
    await shutDown(tester, game);

    game = await boot(tester, server, const Size(1300, 900));
    expect(game.stage, Stage.playing);
    expect(game.username, 'alice');

    // An expired or revoked session goes back to the sign-in screen.
    game.api.token = 'revoked';
    await settle(tester);
    expect(game.stage, Stage.signedOut);
    await shutDown(tester, game);
  });

  test('every club in the league has a logo', () {
    for (var i = 0; i < 16; i++) {
      expect(TeamLogo.has('t$i'), isTrue, reason: 't$i');
    }
  });

  test('the app cannot reach the engine or hidden ratings', () {
    final banned = [
      'hockey_core/engine.dart',
      'hockey_core/src/',
      'package:hockey_server',
    ];
    final leaks = [
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>())
        for (final import in banned)
          if (file.readAsStringSync().contains(import))
            '${file.path}: $import'
    ];
    expect(leaks, isEmpty);
  });
}
