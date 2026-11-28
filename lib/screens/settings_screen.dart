import 'package:hockey_core/hockey_core.dart' show engineVersion;
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/password_form.dart';

/// Settings for this device, and for the account.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: PageList(children: [
        Panel(
          title: 'Appearance',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Text size', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in textScales.entries)
                  ChoiceChip(
                    key: ValueKey('text-size-${e.key}'),
                    label: Text(e.key),
                    selected: game.textScale == e.value,
                    onSelected: (_) => game.setTextScale(e.value),
                  ),
              ]),
            ],
          ),
        ),
        Panel(
          title: 'Game',
          child: Column(children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Live score in the top bar'),
              subtitle: const Text('Shows the game being played, while one is on.'),
              value: game.showLiveScore,
              onChanged: game.setShowLiveScore,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Confirm before sending a trade'),
              subtitle: const Text('Asks once more before a trade or an offer goes out.'),
              value: game.confirmTrades,
              onChanged: game.setConfirmTrades,
            ),
          ]),
        ),
        Panel(
          title: 'Account',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Signed in as ${game.username ?? 'nobody'}.'),
              const SizedBox(height: 10),
              const PasswordForm(),
              const Divider(height: 28),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    game.signOut();
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out'),
                ),
              ),
            ],
          ),
        ),
        Panel(
          title: 'About',
          child: Text('Rules version $engineVersion. Your settings are kept on '
              'this device only.', style: theme.textTheme.bodySmall),
        ),
      ]),
    );
  }
}
