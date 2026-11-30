// Where the app starts, and its frame: signing in, the Team Builder, the main
// sections, the top bar and the account menu.
import 'package:material_ui/material_ui.dart';

import 'debug_log.dart';
import 'game_controller.dart';
import 'screens/auth_screen.dart';
import 'screens/club_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/debug_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/development_screen.dart';
import 'screens/games_screen.dart';
import 'screens/inbox_screen.dart';
import 'screens/league_screen.dart';
import 'screens/management_screen.dart';
import 'screens/team_screen.dart';
import 'screens/world_screen.dart';
import 'theme/club_look.dart';
import 'theme/hockey_theme.dart';
import 'widgets/common.dart';
import 'widgets/live_bar.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorLogging();
  runApp(HockeyDynastyApp(controller: GameController()..start()));
}

class HockeyDynastyApp extends StatelessWidget {
  const HockeyDynastyApp({super.key, required this.controller});
  final GameController controller;

  @override
  Widget build(BuildContext context) => GameScope(
        controller: controller,
        // The theme follows the managed club's colours, so it rebuilds when
        // the league arrives. Each club's theme is cached.
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => MaterialApp(
            title: 'Hockey Dynasty',
            debugShowCheckedModeBanner: false,
            theme: hockeyTheme(clubLook(controller.league?.userTeam)),
            // Screens pushed on top must not outlive the session. The text
            // size is a setting, applied to every screen.
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(controller.textScale)),
              child: _ConnectionBanner(child: child!),
            ),
            home: const _Home(),
          ),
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
  ('Development', Icons.trending_up, DevelopmentScreen()),
  ('League', Icons.emoji_events, LeagueScreen()),
  ('World', Icons.public, WorldScreen()),
];

class _ShellState extends State<_Shell> {
  int index = 0;

  /// How many shortcuts have been followed, and the tab the last one wanted
  /// until the manager moves on by hand.
  int followed = 0;
  int? tab;

  void _choose(int i) => setState(() {
        index = i;
        tab = null;
      });

  @override
  Widget build(BuildContext context) {
    // Signing out or losing the session can leave this mid-rebuild.
    if (GameScope.of(context).league == null) return const Scaffold();
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final game = GameScope.of(context);
    if (game.shortcuts != followed) {
      followed = game.shortcuts;
      final (section, wanted) = game.destination!;
      index = section;
      tab = wanted;
    }
    final title = _sections[index].$1;
    // A shortcut rebuilds the screen so that it opens on the right tab.
    final key = tab == null ? null : ValueKey('$index/$tab/$followed');
    final page = switch (index) {
      1 when tab != null => TeamScreen(key: key),
      3 => ManagementScreen(key: key, initialTab: tab),
      4 => DevelopmentScreen(key: key, initialTab: tab),
      _ => _sections[index].$3,
    };

    return Scaffold(
      appBar: AppBar(
        // The club's colours run under the bar as stripes.
        shape: const Border(),
        bottom: JerseyStripe(clubLook(game.league!.userTeam)),
        // The live score sits in the top bar, beside the section's name.
        title: Row(children: [
          Flexible(
            child: Text(title, overflow: TextOverflow.ellipsis),
          ),
          if (game.showLiveScore) ...[
            const SizedBox(width: 12),
            const Expanded(
              child: Align(
                child: LiveBar(compact: true),
              ),
            ),
          ],
        ]),
        actions: const [_ClockControls(), InboxButton(), _AccountMenu()],
      ),
      drawer: wide
          ? null
          : NavigationDrawer(
              selectedIndex: index,
              onDestinationSelected: (i) {
                _choose(i);
                Navigator.of(context).pop();
              },
              children: [
                const SizedBox(height: 16),
                for (final (label, icon, _) in _sections)
                  NavigationDrawerDestination(
                      icon: Icon(icon), label: Text(label)),
              ],
            ),
      body: _body(wide, page),
    );
  }

  Widget _body(bool wide, Widget page) => Row(children: [
        if (wide)
          LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: IntrinsicHeight(
                  child: NavigationRail(
                    selectedIndex: index,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: _choose,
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
      ]);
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
      onSelected: (choice) {
        switch (choice) {
          case 'settings':
            Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen()));
          case 'debug':
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const DebugScreen()));
          default:
            game.signOut();
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
            enabled: false, child: Text('Signed in as ${game.username}')),
        const PopupMenuItem(value: 'settings', child: Text('Settings')),
        const PopupMenuItem(value: 'debug', child: Text('Debug tools')),
        const PopupMenuItem(value: 'out', child: Text('Sign out')),
      ],
    );
  }
}
