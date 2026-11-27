import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';

/// The names of managers who have yet to ask for the next round to start.
String waitingFor(LeagueView league) => [
      for (final id in league.playingManagers)
        if (id != league.userTeamId && !league.ready.contains(id))
          league.managers[id]!
    ].join(' and ');

/// Starts the next round, or says who it is waiting for.
class StartButton extends StatefulWidget {
  const StartButton({super.key, required this.label, this.onStarted});

  final String label;

  /// Called if this club's game began.
  final void Function(String fixtureId)? onStarted;

  @override
  State<StartButton> createState() => _StartButtonState();
}

class _StartButtonState extends State<StartButton> {
  bool busy = false;

  Future<void> _start() async {
    final game = GameScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => busy = true);
    final problem = await game.play();
    if (!mounted) return;
    setState(() => busy = false);
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    final mine = game.myGame;
    if (mine != null && !mine.finished) widget.onStarted?.call(mine.id);
  }

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final me = league.userTeamId;
    final playing = league.playingManagers;
    if (league.ready.contains(me)) {
      return Text('You are ready. Waiting for ${waitingFor(league)}.');
    }
    if (playing.isNotEmpty && !playing.contains(me)) {
      return Text('Waiting for ${waitingFor(league)} to start this round.');
    }
    return FilledButton.icon(
      onPressed: busy ? null : _start,
      icon: const Icon(Icons.play_arrow),
      label: Text(busy ? 'Starting...' : widget.label),
    );
  }
}
