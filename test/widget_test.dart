// The app run against the real server code, in one process and without sockets.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// LeagueScouting is the part of League with the scouting methods. With `show`,
// each part whose methods are used has to be named.
import 'package:hockey_core/engine.dart'
    show League, LeagueScouting, Team, TeamRole;
import 'package:hockey_dynasty/screens/lines_editor.dart';
import 'package:hockey_dynasty/api_client.dart';
import 'package:hockey_dynasty/game_controller.dart';
import 'package:hockey_dynasty/main.dart';
import 'package:hockey_dynasty/screens/match_screen.dart' show Scoreboard;
import 'package:hockey_dynasty/screens/player_screen.dart' show openPlayer;
import 'package:hockey_dynasty/widgets/role_icon.dart';
import 'package:hockey_dynasty/widgets/team_logo.dart';
import 'package:hockey_server/hockey_server.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shelf/shelf.dart' as shelf;

class TestServer {
  /// The screens are tested on a season in progress, unless a test asks for a
  /// new league and its starting draft.
  TestServer({bool startingDraft = false}) {
    world = WorldService.open(Database.memory(),
        secret: 'widget-test', startingDraft: startingDraft);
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

/// Creates an account through the UI and builds a club from [city] and
/// [mascot]. The club is the first free one: t0 in a fresh world.
Future<void> join(WidgetTester tester, String name,
    {String city = 'Aurora Bay', String mascot = 'Avalanche'}) async {
  await tap(tester, find.text('New here? Create an account'));
  await tester.enterText(find.byType(TextField).first, name);
  await tester.enterText(find.byType(TextField).last, 'a long password');
  await tap(tester, find.text('Create account'));
  await settle(tester, 10);
  await reachAndTap(tester, find.text(city));
  await reachAndTap(tester, find.byKey(ValueKey('mascot-$mascot')));
  await reachAndTap(
      tester, find.widgetWithText(FilledButton, 'Take the job'));
  await tap(tester, find.widgetWithText(FilledButton, 'Take the job').last);
}

/// A new club's lines start empty, and Start game waits for them. This saves
/// the assistant coach's lines as the manager's own, as filling them would.
Future<void> readyLines(WidgetTester tester, TestServer server,
    [String teamId = 't0']) async {
  server.world.submitPlan(
      teamId, server.league.team(teamId).plan.copy(),
      lines: true);
  await settle(tester);
}

/// Scrolls the page until [finder] is built, then taps it. The page builds only
/// what is near the screen, so a control far down may not exist yet.
Future<void> reachAndTap(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await scrollAndTap(tester, finder);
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
      await join(tester, 'alice');
      expect(game.stage, Stage.playing);
      expect(server.league.managed, {'t0'});
      await readyLines(tester, server);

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
        await tabs(['Lines', 'Defense', 'Team roles', 'Forwards', 'Roster']);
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
      await tester.scrollUntilVisible(find.text('Career statistics'), 250,
          scrollable: find.byType(Scrollable).first);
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
      for (var i = 0; i < 30 && find.byType(RoleIcon).evaluate().isEmpty; i++) {
        await tester.drag(page, const Offset(0, -300));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await scrollAndTap(tester, find.byType(RoleIcon).first);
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
      await tabs(['Stats', 'Play-by-play']);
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
      await join(tester, 'alice');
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
      await readyLines(tester, server);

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
        for (var r = 0; r < 3; r++)
          for (var c = 0; c < 3; c++) slot('forwards', r, c),
        bench,
      ]);
      expect(benchCards(), findsNWidgets(13 - 9));
      expect(find.byType(DropdownButton<String>), findsNothing);
      // Every card shows the player's overall and status.
      for (var col = 0; col < 3; col++) {
        final player = team().player(team().plan.forwardLines[0][col]);
        for (final text in ['${player.report!.low}-${player.report!.high}', '100%']) {
          expect(
              find.descendant(
                  of: slot('forwards', 0, col), matching: find.text(text)),
              findsOneWidget,
              reason: '$text on ${player.name}');
        }
      }
      // Scores only: nothing says why.
      expect(find.textContaining(RegExp(r'^\d+/10$')), findsNWidgets(3));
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
      final dropped = team().plan.forwardLines[2][0];
      await drag(slot('forwards', 2, 0),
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
      await drag(card, slot('forwards', 2, 0));
      expect(game.emptySlots, 0);
      expect(find.textContaining('empty spot'), findsNothing);
      expect(team().plan.forwardLines[2][0], dropped);

      // Defense and goalies share a tab.
      await tap(tester, find.widgetWithText(Tab, 'Defense'));
      allOnScreen([
        for (var r = 0; r < 3; r++)
          for (var c = 0; c < 2; c++) slot('defense', r, c),
        slot('goalies', 0, 0),
        slot('goalies', 0, 1),
        bench,
      ]);
      expect(benchCards(), findsNWidgets(9 - 6 + 2 - 2));
      final backup = team().plan.goalies[1];
      await drag(slot('goalies', 0, 1), slot('goalies', 0, 0));
      expect(team().plan.goalies[0], backup);

      await tap(tester, find.widgetWithText(Tab, 'Team roles'));
      expect(find.text('Captain'), findsOneWidget);
      final next = team().plan.roles[TeamRole.assistant1]!;
      await scrollAndTap(tester, find.byKey(const ValueKey('role-captain')));
      // A screenful of player cards, not a long list.
      await scrollAndTap(tester, find.byKey(ValueKey('pick-$next')));
      await settle(tester, 4);
      expect(team().plan.roles[TeamRole.captain], next);
      expect(tester.takeException(), isNull);
      await shutDown(tester, game);
    });
  }

  testWidgets('a new club starts on the bench, and has to set lines to start',
      (tester) async {
    final server = TestServer();
    final game = await boot(tester, server, const Size(1300, 900));
    await join(tester, 'alice');
    expect(server.league.team('t0').linesChosen, isFalse);

    await tap(tester, find.text('Plan this game'));
    expect(find.textContaining('Everyone is on the bench'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Start game'))
            .onPressed,
        isNull);
    await scrollAndTap(tester, find.text('Edit lines'));
    final bench = find.byKey(const ValueKey('bench'));
    // All thirteen forwards wait on the bench.
    expect(find.descendant(of: bench, matching: find.byType(PlayerCard)),
        findsNWidgets(13));
    expect(find.textContaining('yours to build'), findsOneWidget);
    expect(game.emptySlots, 17);

    await readyLines(tester, server);
    expect(find.descendant(of: bench, matching: find.byType(PlayerCard)),
        findsNWidgets(13 - 9));
    await tap(tester, find.byType(BackButton));
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Start game'))
            .onPressed,
        isNotNull);
    expect(tester.takeException(), isNull);
    await shutDown(tester, game);
  });

  testWidgets('with two managers, a game waits until both are ready',
      (tester) async {
    final server = TestServer();
    server.world.db.createAccount('rival', 'salt', 'hash', 1);
    server.world.claim(server.world.db.accountByName('rival')!.id, 't1');
    final game = await boot(tester, server, const Size(1300, 900));
    await join(tester, 'alice');
    await readyLines(tester, server);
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
    // The Team Builder offers every city and mascot, and marks the ones taken.
    expect(find.text('Aurora Bay'), findsOneWidget);
    expect(server.league.managed, {'t1'});

    // Someone else builds the first free club while alice is looking. The list
    // notices within a few seconds, and that city can no longer be chosen.
    server.world.db.createAccount('carol', 'salt', 'hash', 1);
    server.world.claimBuilt(
        server.world.db.accountByName('carol')!.id, 'Harbor Mist', 'Knights');
    await settle(tester, 12);
    final taken = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Harbor Mist'));
    expect(taken.onSelected, isNull);

    // Alice builds the next free club.
    await reachAndTap(tester, find.text('Aurora Bay'));
    await reachAndTap(tester, find.byKey(const ValueKey('mascot-Avalanche')));
    await reachAndTap(
        tester, find.widgetWithText(FilledButton, 'Take the job'));
    await tap(tester, find.widgetWithText(FilledButton, 'Take the job').last);
    expect(game.league!.managers, {'t0': 'carol', 't1': 'rival', 't2': 'alice'});

    // A name already taken is refused for the next manager too.
    server.world.db.createAccount('dave', 'salt', 'hash', 1);
    expect(
        () => server.world.claimBuilt(
            server.world.db.accountByName('dave')!.id, 'Harbor Mist', 'Hawks'),
        throwsArgumentError);
    expect(server.league.team('t0').mascot, 'Knights');
    await shutDown(tester, game);
  });

  testWidgets('a lost connection is shown and no change is faked',
      (tester) async {
    final server = TestServer();
    final game = await boot(tester, server, const Size(1300, 900));
    await join(tester, 'alice');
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
    await join(tester, 'alice');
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
    await join(tester, 'alice');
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

  for (final (label, size) in [
    ('desktop', const Size(1300, 900)),
    ('phone', const Size(390, 780)),
  ]) {
    testWidgets('debug tools serve every player on $label', (tester) async {
      final server = TestServer();
      final game = await boot(tester, server, size);
      await join(tester, 'alice');

      Finder field(String label) => find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == label);

      // The debug page is the top route, so its list is the last one. The list
      // builds only what is near the screen, so go back to the top before using
      // the clock or the password form, and scroll down to reach the rest.
      Future<void> toTop() async {
        await tester.drag(find.byType(ListView).last, const Offset(0, 4000));
        await tester.pump(const Duration(milliseconds: 300));
      }

      Future<void> reach(Finder f) async {
        for (var i = 0; i < 40 && f.evaluate().isEmpty; i++) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -200));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(f, findsWidgets);
      }

      Future<void> enter(String label, String text) async {
        await toTop();
        await reach(field(label));
        await tester.enterText(field(label), text);
        await tester.pump();
      }

      await tap(tester, find.byTooltip('Account'));
      await tap(tester, find.text('Debug tools'));
      expect(find.text('Clock'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Any player can change the shared clock.
      await scrollAndTap(tester, find.text('60x'));
      expect(server.world.speed, 60);
      await scrollAndTap(tester, find.text('Real time'));
      expect(server.world.speed, 1);

      // Real network calls need real time, not the test's fake clock.
      Future<T> real<T>(Future<T> Function() call) async {
        final result = await tester.runAsync(call);
        return result as T;
      }

      // A wrong current password is refused and nothing changes.
      await enter('Current password', 'not my password');
      await enter('New password (8 to 128 characters)', 'brand new one');
      await enter('New password, again', 'brand new one');
      await scrollAndTap(tester, find.text('Change password'));
      expect(find.text('That is not your current password.'), findsOneWidget);
      expect((await real(() => game.api.get('me')))['username'], 'alice');

      // The right one changes it, signs out the other sessions, and keeps
      // this one signed in.
      await enter('Current password', 'a long password');
      await scrollAndTap(tester, find.text('Change password'));
      expect(find.text('Password changed. Other sessions were signed out.'),
          findsOneWidget);
      expect(game.stage, Stage.playing);
      expect((await real(() => game.api.get('me')))['username'], 'alice');
      final oldLogin = await real(() => game.api
          .post('login', {'username': 'alice', 'password': 'a long password'})
          .then<Object?>((_) => null, onError: (Object e) => e));
      expect(oldLogin, isA<ApiException>());
      final newLogin = await real(() => game.api
          .post('login', {'username': 'alice', 'password': 'brand new one'}));
      expect(newLogin['username'], 'alice');

      // Passwords never reach the activity log.
      await reach(find.textContaining('POST account/password'));
      expect(find.textContaining('POST account/password'), findsWidgets);
      expect(find.textContaining('brand new one'), findsNothing);
      expect(find.textContaining('a long password'), findsNothing);

      // Finishing a round works from here too.
      // A round has to be in play before it can be finished.
      await toTop();
      await tap(tester, find.text('Jump to faceoff'));
      final before = server.league.worldMs;
      await tap(tester, find.text('Finish this round'));
      expect(find.byType(SnackBar), findsNothing, reason: 'the server refused');
      expect(server.league.worldMs, greaterThan(before));

      // The server check passes: same rules version on both sides.
      await reach(find.textContaining('Rules version: app'));
      expect(find.textContaining('Rules version: app'), findsOneWidget);
      expect(find.textContaining('These differ'), findsNothing);

      // Every screen opens from the tour without a problem.
      await reach(find.widgetWithText(OutlinedButton, 'Team'));
      await scrollAndTap(tester, find.widgetWithText(OutlinedButton, 'Team'));
      expect(find.widgetWithText(Tab, 'Lines'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, find.byType(BackButton));
      expect(tester.takeException(), isNull);
      await shutDown(tester, game);
    });
  }

  testWidgets('a rival can be scouted from their page once a scout is hired',
      (tester) async {
    final server = TestServer();
    final game = await boot(tester, server, const Size(1300, 900));
    await join(tester, 'alice');
    final rival = server.league.team('t1').roster.first;
    openPlayer(tester.element(find.byType(Scaffold).first), rival.id, 't1');
    await settle(tester);

    // Nobody to send yet: the buttons are there but cannot be used.
    expect(find.text('Hire a scout to watch this player.'), findsOneWidget);
    final scoutButton =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Scout now'));
    expect(scoutButton.onPressed, isNull);

    server.world.hireScout('t0', server.league.scoutsFor('t0').first.id);
    await settle(tester);
    await tap(tester, find.text('Scout now'));
    expect(find.textContaining('Next game: 2 looks from'), findsOneWidget);
    // Already asked for: the button stays, but cannot be pressed again.
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Scout now'))
            .onPressed,
        isNull);
    expect(tester.takeException(), isNull);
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
