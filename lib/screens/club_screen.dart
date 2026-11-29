import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/common.dart';
import '../widgets/mascot_logo.dart';

/// The Team Builder: a manager names their club from a city and a mascot. Each
/// city, mascot, code and colour belongs to one club, so the first manager to
/// take one keeps it, and the rest are shown as taken.
class ClubScreen extends StatefulWidget {
  const ClubScreen({super.key});

  @override
  State<ClubScreen> createState() => _ClubScreenState();
}

class _ClubScreenState extends State<ClubScreen> {
  String? city;
  String? mascot;
  bool busy = false;

  Future<void> _take(BuildContext context) async {
    final game = GameScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = '$city ${mascot!}';
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Build the $name?'),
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
    setState(() => busy = true);
    final problem = await game.claimBuilt(city!, mascot!);
    if (!mounted) return;
    setState(() => busy = false);
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = GameScope.of(context);
    final theme = Theme.of(context);
    final builder = game.builder;
    final cityRows = [
      for (final c in (builder?['cities'] as List? ?? const [])) c as Map,
    ];
    final mascotRows = [
      for (final m in (builder?['mascots'] as List? ?? const [])) m as Map,
    ];
    final chosen = mascot == null ? null : mascotNamed(mascot!);
    final ready = city != null && chosen != null && !busy;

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
            builder == null
                ? 'Loading the team builder...'
                : 'Welcome, ${game.username}. Build your team.',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Pick a city and a mascot. Each name, code, colour and emblem '
            'belongs to one club, so the first manager to take one keeps it.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
        Panel(
          title: 'Your club',
          child: Column(children: [
            if (city != null && chosen != null) ...[
              MascotLogo(chosen, size: 120),
              const SizedBox(height: 8),
              Text('$city ${chosen.name}',
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center),
              Text(clubCode(city!, chosen), style: theme.textTheme.bodySmall),
              const SizedBox(height: 6),
              // The palette comes from the emblem's main colour.
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final c in paletteOf(chosen))
                  Container(
                    width: 22,
                    height: 22,
                    margin: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24),
                    ),
                  ),
              ]),
            ] else
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Choose a city and a mascot below.'),
              ),
          ]),
        ),
        Panel(
          title: 'City',
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in cityRows)
              ChoiceChip(
                key: ValueKey('city-${c['name']}'),
                label: Text(c['name'] as String),
                selected: city == c['name'],
                tooltip: c['takenBy'] == null
                    ? null
                    : 'Taken by ${c['takenBy']}',
                onSelected: c['takenBy'] != null || busy
                    ? null
                    : (_) => setState(() => city = c['name'] as String),
              ),
          ]),
        ),
        Panel(
          title: 'Mascot',
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            for (final m in mascotRows)
              _MascotTile(
                name: m['name'] as String,
                takenBy: m['takenBy'] as String?,
                noLogo: m['noLogo'] == true,
                selected: mascot == m['name'],
                onTap: m['takenBy'] != null || m['noLogo'] == true || busy
                    ? null
                    : () => setState(() => mascot = m['name'] as String),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: FilledButton.icon(
            onPressed: ready ? () => _take(context) : null,
            icon: const Icon(Icons.flag),
            label: const Text('Take the job'),
          ),
        ),
      ]),
    );
  }
}

/// One mascot to choose: its emblem and name. A mascot someone else holds is
/// greyed out and says who has it.
class _MascotTile extends StatelessWidget {
  const _MascotTile({
    required this.name,
    required this.takenBy,
    required this.noLogo,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final String? takenBy;
  final bool noLogo;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mascot = mascotNamed(name)!;
    return InkWell(
      key: ValueKey('mascot-$name'),
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 120,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(children: [
          Opacity(
            opacity: takenBy == null && !noLogo ? 1 : .35,
            child: MascotLogo(mascot, size: 64),
          ),
          const SizedBox(height: 4),
          Text(name, style: theme.textTheme.titleSmall),
          if (noLogo)
            Text('No mascot yet',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall),
          if (takenBy != null)
            Text('Taken by $takenBy',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall),
        ]),
      ),
    );
  }
}
