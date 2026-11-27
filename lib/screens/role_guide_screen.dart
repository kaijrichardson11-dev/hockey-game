import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';

/// A quick look at one role, over whatever screen asked for it.
void showRole(BuildContext context, Role role) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(role.label),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(child: RoleDetails(role)),
      ),
      actions: [
        TextButton(
          onPressed: () {
            final navigator = Navigator.of(context)..pop();
            navigator.push(MaterialPageRoute<void>(
                builder: (_) => const RoleGuideScreen()));
          },
          child: const Text('All roles'),
        ),
        FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    ),
  );
}

class RoleDetails extends StatelessWidget {
  const RoleDetails(this.role, {super.key});
  final Role role;

  @override
  Widget build(BuildContext context) {
    final info = roleInfo(role);
    final combos = combosFor(role);
    final goalieLinks = goalieFitsFor(role);
    final theme = Theme.of(context);
    Widget fact(String label, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text.rich(TextSpan(children: [
            TextSpan(
                text: '$label: ',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            TextSpan(text: text),
          ])),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(role.description, style: theme.textTheme.titleSmall),
        ),
        fact('In games', info.inGame),
        fact('Usually strong at', info.strengths),
        fact('Usually weak at', info.weaknesses),
        fact('How to use', info.useThem),
        for (final (title, helping) in const [
          ('Works well with', true),
          ('Clashes with', false),
        ])
          if (combos.any((c) => c.helps == helping)) ...[
            const SizedBox(height: 8),
            Text(title, style: theme.textTheme.labelLarge),
            // Biggest effects first in both lists.
            for (final c in (helping ? combos : combos.reversed)
                .where((c) => c.helps == helping))
              _line(helping, c.partnerOf(role).label, c.strength, c.why),
          ],
        if (goalieLinks.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
              Role.goalies.contains(role)
                  ? 'Behind each kind of defenseman'
                  : 'With each goalie style',
              style: theme.textTheme.labelLarge),
          for (final f in goalieLinks)
            _line(
                f.value > 0,
                (f.goalie == role ? f.defense : f.goalie).label,
                f.strength,
                f.why),
        ],
      ],
    );
  }

  Widget _line(bool helps, String partner, String strength, String why) =>
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('${helps ? '+' : '–'}  $partner '
            '(${strength.toLowerCase()}). $why'),
      );
}

class RoleGuideScreen extends StatelessWidget {
  const RoleGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(text, style: theme.textTheme.titleLarge),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Roles and line fit')),
      body: PageList(children: [
        const Panel(
          title: 'How line ratings work',
          child: Text(
            'Every line, pair and special-teams unit is rated from 1 to 10 on '
            'how well its roles fit together.\n\n'
            '• Every skater role affects every other one, for better or '
            'worse. Goalie styles also affect each kind of defenseman.\n'
            '• More pairings hurt than help, and the worst clashes are bigger '
            'than the best bonuses.\n'
            '• The score ranks a group against every possible mix of roles. '
            '4 or 5 is typical.\n'
            '• 7 or better is hard to reach: only about one random group in '
            'seven manages it.\n'
            '• A good fit adds to how often passes connect, zone entries '
            'succeed and shots become good chances. A bad one takes away.\n'
            '• 10 is the best that the same number of forwards and defensemen '
            'can do.\n\n'
            'Fit is only part of the story. A line of stars rated 6 can beat a '
            'weaker line rated 10, so check statistics too.\n\n'
            'Forwards and defensemen also affect each other whenever they '
            'share the ice. That does not show in a line or pair score. The '
            'lines screen gives only the score: working out what is behind it '
            'is up to you.',
          ),
        ),
        heading('Forwards'),
        for (final role in Role.forwards) _card(role),
        heading('Defense'),
        for (final role in Role.defense) _card(role),
        heading('Goalies'),
        for (final role in Role.goalies) _card(role),
      ]),
    );
  }

  Widget _card(Role role) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          title: Text('${role.label}  (${role.code})'),
          subtitle: Text(role.description),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [RoleDetails(role)],
        ),
      );
}
