// Tools for finding problems. The clock controls change the league for everyone.
import 'package:flutter/services.dart';
import 'package:hockey_core/hockey_core.dart' show engineVersion;
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../debug_log.dart';
import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/password_form.dart';
import 'dashboard_screen.dart';
import 'development_screen.dart';
import 'games_screen.dart';
import 'league_screen.dart';
import 'management_screen.dart';
import 'roadmap_screen.dart';
import 'team_screen.dart';

const _speeds = {
  0: 'Paused',
  1: 'Real time',
  60: '60x',
  600: '600x',
  3600: '3600x',
};

/// Every screen, for a quick look at each one at full size.
const _tour = <(String, Widget)>[
  ('Dashboard', DashboardScreen()),
  ('Team', TeamScreen()),
  ('Games', GamesScreen()),
  ('Management', ManagementScreen()),
  ('Development', DevelopmentScreen()),
  ('League', LeagueScreen()),
  ('World', RoadmapScreen.world()),
];

/// Tools for every signed-in player to find problems: bugs, and also things
/// that are hard to use. Anything here that moves the clock or finishes a
/// round changes it for every manager.
class DebugScreen extends StatefulWidget {
  const DebugScreen({super.key});

  @override
  State<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends State<DebugScreen> {
  final _problem = TextEditingController();

  late GameController _game;
  bool _started = false;

  bool _checking = true;
  Map<String, dynamic>? _server;
  String? _serverError;
  int? _roundTripMs;

  bool _problemsOnly = false;

  @override
  void initState() {
    super.initState();
    appLog.addListener(_logChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _game = GameScope.of(context);
    if (!_started) {
      _started = true;
      _checkServer();
    }
  }

  @override
  void dispose() {
    appLog.removeListener(_logChanged);
    for (final c in [_problem]) {
      c.dispose();
    }
    super.dispose();
  }

  void _logChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _checkServer() async {
    final clock = Stopwatch()..start();
    try {
      final info = await _game.serverInfo();
      if (!mounted) return;
      setState(() {
        _server = info;
        _serverError = null;
        _roundTripMs = clock.elapsedMilliseconds;
        _checking = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = e.message;
        _checking = false;
      });
    }
  }

  void _recheck() {
    setState(() => _checking = true);
    _checkServer();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Debug tools')),
      body: PageList(children: [
        Text(
          'Open to every player. Anything here that moves the clock or '
          'finishes a round changes it for every manager.',
          style: theme.textTheme.bodySmall,
        ),
        _clockPanel(),
        _draftPanel(),
        _accountPanel(),
        _serverPanel(),
        _tourPanel(),
        _logPanel(),
        _reportPanel(),
      ]),
    );
  }

  Widget _clockPanel() {
    final theme = Theme.of(context);
    final league = _game.league;
    final speed = _game.speed.round();
    return Panel(
      title: 'Clock',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(league == null
            ? 'No league loaded.'
            : '${formatWorldTime(league.worldMs)} · '
                '${_speeds[speed] ?? '$speed'}'),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in _speeds.entries)
            ChoiceChip(
              label: Text(e.value),
              selected: speed == e.key,
              onSelected: (_) => reportOrder(context, _game.setSpeed(e.key)),
            ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            onPressed: () => reportOrder(context, _game.jumpToFaceoff()),
            icon: const Icon(Icons.sports_hockey),
            label: const Text('Jump to faceoff'),
          ),
          FilledButton.icon(
            onPressed: () => reportOrder(context, _game.finishRound()),
            icon: const Icon(Icons.fast_forward),
            label: const Text('Finish this round'),
          ),
        ]),
        const SizedBox(height: 6),
        Text('These change the shared clock and games for every manager.',
            style: theme.textTheme.bodySmall),
      ]),
    );
  }

  Widget _draftPanel() => Panel(
        title: 'Draft',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(
              'A mock draft works like the end-of-season draft, with every club '
              'picking once a round, whatever has been traded. It uses a new '
              'class, most of it already scouted, and replaces this season\'s '
              'class. Use it after the playoffs.'),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => reportOrder(context, _game.mockDraft()),
            icon: const Icon(Icons.groups),
            label: const Text('Start a mock draft'),
          ),
        ]),
      );

  Widget _accountPanel() => Panel(
        title: 'Account',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Signed in as ${_game.username ?? 'nobody'}.'),
            const SizedBox(height: 10),
            const PasswordForm(),
          ],
        ),
      );

  Widget _serverPanel() {
    final theme = Theme.of(context);
    final info = _server;
    final versionsDiffer =
        info != null && info['engineVersion'] != engineVersion;
    return Panel(
      title: 'Server',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_checking) const LinearProgressIndicator(),
        if (_serverError != null)
          Text('Could not reach the server: $_serverError',
              style: TextStyle(color: theme.colorScheme.error)),
        if (info != null) ...[
          Text('Rules version: app $engineVersion, server '
              '${info['engineVersion']}'),
          if (versionsDiffer)
            Text(
              'These differ. Reload the page, or the server needs updating.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          Text('Round trip $_roundTripMs ms · revision ${info['revision']} · '
              'test controls ${info['devMode'] == true ? 'on' : 'off'}'),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _checking ? null : _recheck,
          icon: const Icon(Icons.refresh),
          label: const Text('Check again'),
        ),
      ]),
    );
  }

  Widget _tourPanel() {
    final theme = Theme.of(context);
    return Panel(
      title: 'Screen tour',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          'Open each screen at full size to look for layout and wording '
          'problems.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (label, screen) in _tour)
            OutlinedButton(
              onPressed: () => _openScreen(label, screen),
              child: Text(label),
            ),
        ]),
      ]),
    );
  }

  void _openScreen(String label, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(label)),
        body: screen,
      ),
    ));
  }

  Widget _logPanel() {
    final theme = Theme.of(context);
    // Newest first.
    final all = appLog.entries.reversed.toList();
    final shown = _problemsOnly ? all.where((e) => e.isProblem).toList() : all;
    return Panel(
      title: 'Activity and problems',
      trailing: TextButton(onPressed: appLog.clear, child: const Text('Clear')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          'Layout problems are only reported in debug builds (run with '
          'flutter run), not in the release web app.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        FilterChip(
          label: const Text('Problems only'),
          selected: _problemsOnly,
          onSelected: (v) => setState(() => _problemsOnly = v),
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          const Text('Nothing logged yet. Use the app and it will appear here.'),
        for (final e in shown.take(60)) _logRow(e, theme),
        if (shown.length > 60)
          Text('Showing the newest 60 of ${shown.length}.',
              style: theme.textTheme.bodySmall),
      ]),
    );
  }

  Widget _logRow(LogEntry e, ThemeData theme) {
    final bad = e.isProblem;
    final color =
        bad ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant;
    final icon = switch (e.kind) {
      LogKind.request =>
        bad ? Icons.error_outline : Icons.check_circle_outline,
      LogKind.layout => Icons.aspect_ratio,
      LogKind.error => Icons.bug_report_outlined,
    };
    final details = [
      if (e.status != null) '${e.status}',
      if (e.ms != null) '${e.ms} ms',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(DebugLog.clockTime(e.at),
            style: theme.textTheme.labelSmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(width: 8),
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(e.summary,
              style: theme.textTheme.bodySmall?.copyWith(color: color)),
        ),
        const SizedBox(width: 8),
        Text(details, style: theme.textTheme.labelSmall),
      ]),
    );
  }

  Widget _reportPanel() {
    final theme = Theme.of(context);
    return Panel(
      title: 'Report a problem',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Say what you did and what went wrong, then copy the report and '
          'send it on. It includes recent activity, server details and your '
          'screen size. It never includes a password or sign-in token.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _problem,
          minLines: 2,
          maxLines: 6,
          decoration: const InputDecoration(labelText: 'What went wrong?'),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _copyReport,
          icon: const Icon(Icons.copy),
          label: const Text('Copy report'),
        ),
      ]),
    );
  }

  Future<void> _copyReport() async {
    final size = MediaQuery.sizeOf(context);
    final info = _server;
    final league = _game.league;
    final what = _problem.text.trim();
    final text = [
      'Hockey Dynasty problem report',
      'What happened: ${what.isEmpty ? '(not described)' : what}',
      'Screen: ${size.width.round()} x ${size.height.round()}',
      'Signed in as: ${_game.username ?? 'nobody'}',
      'Rules version: app $engineVersion, '
          'server ${info?['engineVersion'] ?? 'not checked'}',
      if (league != null) 'World time: ${formatWorldTime(league.worldMs)}',
      '',
      'Recent activity, oldest first:',
      appLog.report(),
    ].join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Report copied.')),
    );
  }
}
