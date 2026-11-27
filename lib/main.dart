import 'package:material_ui/material_ui.dart';

import 'game_controller.dart';
import 'screens/auth_screen.dart';
import 'screens/club_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/games_screen.dart';
import 'screens/league_screen.dart';
import 'screens/management_screen.dart';
import 'screens/roadmap_screen.dart';
import 'screens/team_screen.dart';
import 'widgets/common.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(HockeyDynastyApp(controller: GameController()..start()));
}

class HockeyDynastyApp extends StatelessWidget {
  const HockeyDynastyApp({super.key, required this.controller});
  final GameController controller;

  @override
  Widget build(BuildContext context) => GameScope(
        controller: controller,
        child: MaterialApp(
          title: 'Hockey Dynasty',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF4FC3F7),
              brightness: Brightness.dark,
            ),
          ),
          // Screens pushed on top must not outlive the session.
          builder: (context, child) => _ConnectionBanner(child: child!),
          home: const _Home(),
        ),
      );
}

class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final problem = GameScope.of(context).connectionError;
    final colors = Theme.of(context).colorScheme;
    return Column(children: [
      Expanded(child: child),
      if (problem != null)
        Material(
          color: colors.errorContainer,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                const Icon(Icons.cloud_off, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text('$problem Retrying...')),
              ]),
            ),
          ),
        ),
    ]);
  }
}

class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    const waiting = Scaffold(body: Center(child: CircularProgressIndicator()));
    return switch (game.stage) {
      Stage.connecting => waiting,
      Stage.signedOut => const AuthScreen(),
      Stage.choosingClub => const ClubScreen(),
      Stage.playing => game.league == null ? waiting : const _Shell(),
    };
  }
}

class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

const _sections = <(String, IconData, Widget)>[
  ('Dashboard', Icons.dashboard, DashboardScreen()),
  ('Team', Icons.groups, TeamScreen()),
  ('Games', Icons.sports_hockey, GamesScreen()),
  ('Management', Icons.business_center, ManagementScreen()),
  ('Development', Icons.trending_up, RoadmapScreen.development()),
  ('League', Icons.emoji_events, LeagueScreen()),
  ('World', Icons.public, RoadmapScreen.world()),
];

class _ShellState extends State<_Shell> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    // Signing out or losing the session can leave this mid-rebuild.
    if (GameScope.of(context).league == null) return const Scaffold();
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final (title, _, page) = _sections[index];

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: const [_ClockControls(), _AccountMenu()],
      ),
      drawer: wide
          ? null
          : NavigationDrawer(
              selectedIndex: index,
              onDestinationSelected: (i) {
                setState(() => index = i);
                Navigator.of(context).pop();
              },
              children: [
                const SizedBox(height: 16),
                for (final (label, icon, _) in _sections)
                  NavigationDrawerDestination(
                      icon: Icon(icon), label: Text(label)),
              ],
            ),
      body: Row(children: [
        if (wide)
          LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: IntrinsicHeight(
                  child: NavigationRail(
                    selectedIndex: index,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: (i) => setState(() => index = i),
                    destinations: [
                      for (final (label, icon, _) in _sections)
                        NavigationRailDestination(
                            icon: Icon(icon), label: Text(label)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Expanded(child: page),
      ]),
    );
  }
}

/// The world time. A development server also allows changing its speed.
class _ClockControls extends StatelessWidget {
  const _ClockControls();

  static const speeds = {
    0: 'Paused',
    1: 'Real time',
    60: '60x',
    600: '600x',
    3600: '3600x',
  };

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final roomy = MediaQuery.sizeOf(context).width >= 600;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (roomy) Text(formatWorldTime(game.league!.worldMs)),
      if (game.devMode)
        PopupMenuButton<int>(
          tooltip: 'Test clock speed (affects every manager)',
          initialValue: game.speed.round(),
          onSelected: (v) => reportOrder(context, game.setSpeed(v)),
          itemBuilder: (_) => [
            for (final e in speeds.entries)
              PopupMenuItem(value: e.key, child: Text(e.value)),
          ],
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Text('Test: ${speeds[game.speed.round()] ?? '?'}'),
          ),
        ),
    ]);
  }
}

class _AccountMenu extends StatelessWidget {
  const _AccountMenu();

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    return PopupMenuButton<String>(
      tooltip: 'Account',
      icon: const Icon(Icons.account_circle),
      onSelected: (_) => game.signOut(),
      itemBuilder: (_) => [
        PopupMenuItem(
            enabled: false, child: Text('Signed in as ${game.username}')),
        const PopupMenuItem(value: 'out', child: Text('Sign out')),
      ],
    );
  }
}
