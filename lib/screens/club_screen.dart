import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/team_logo.dart';

const _taglines = {
  't0': 'Guardians of the northern harbor. Stand watch.',
  't1': 'From the deep water, with a long reach.',
  't2': 'Cut them down to size.',
  't3': 'Sharp eyes, sharper talons.',
  't4': 'Weather every storm.',
  't5': 'Cold, huge and hard to beat.',
  't6': 'Head down and straight through.',
  't7': 'Calm on the surface.',
  't8': 'Hammered into shape.',
  't9': 'Quick wits win games.',
  't10': 'Play for the crown.',
  't11': 'The long way is the only way.',
  't12': 'Nothing gets past the gate.',
  't13': 'Here fast, gone faster.',
  't14': 'Hunt as a pack.',
  't15': 'When we start rolling, nothing stops us.',
};

class ClubScreen extends StatelessWidget {
  const ClubScreen({super.key});

  Future<void> _choose(BuildContext context, ClubOption club) async {
    final game = GameScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Manage the ${club.name}?'),
        content: const Text('The club is yours for good: you cannot switch '
            'later.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Take the job')),
        ],
      ),
    );
    if (!(yes ?? false)) return;
    final problem = await game.claim(club.id);
    if (problem != null && messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hockey Dynasty'),
        actions: [
          TextButton(onPressed: game.signOut, child: const Text('Sign out')),
        ],
      ),
      body: PageList(children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            game.clubs.isEmpty
                ? 'Every club already has a manager.'
                : 'Welcome, ${game.username}. Choose your franchise.',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        ),
        if (game.clubs.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'These were picked at random for you. If someone else takes one '
              'first, another replaces it.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final club in game.clubs)
              SizedBox(
                width: 280,
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _choose(context, club),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(children: [
                        TeamLogo(club.id, size: 150),
                        const SizedBox(height: 14),
                        Text(club.name,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(
                          _taglines[club.id] ?? '',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ]),
    );
  }
}
