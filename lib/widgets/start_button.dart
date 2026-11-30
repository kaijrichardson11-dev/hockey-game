import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';

/// The names of managers who have yet to ask for the next round to start.
String waitingFor(LeagueView league) => [
      for (final id in league.playingManagers)
        if (id != league.userTeamId && !league.ready.contains(id))
          league.managers[id]!
    ].join(' and ');

/// What a new league shows until it starts: who has joined, who has pressed
/// Start league, and the button.
class LeagueLobby extends StatelessWidget {
  const LeagueLobby({super.key});

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final pressed = [
      for (final e in league.managers.entries)
        if (league.ready.contains(e.key)) e.value
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('The league starts once every manager who has joined '
            'presses Start league. The computer clubs then pick their cities '
            'and mascots, and the starting draft is next.'),
        const SizedBox(height: 8),
        Text('Joined: ${league.managers.values.join(', ')}.'),
        Text(pressed.isEmpty
            ? 'Nobody has pressed Start league yet.'
            : 'Pressed Start league: ${pressed.join(', ')}.'),
        const SizedBox(height: 4),
        const Text('Check that everyone has picked a club before you press it.'),
        const SizedBox(height: 10),
        const StartButton(label: 'Start league'),
      ],
    );
  }
}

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
    // Before a game, a new club's lines have to be put together.
    final noLines =
        league.currentRound != null && !league.userTeam.linesChosen;
    final button = FilledButton.icon(
      onPressed: busy || noLines ? null : _start,
      icon: const Icon(Icons.play_arrow),
      label: Text(busy ? 'Starting...' : widget.label),
    );
    return noLines
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              button,
              const SizedBox(height: 4),
              const Text('Set your lines first, in Team > Lines.'),
            ],
          )
        : button;
  }
}
