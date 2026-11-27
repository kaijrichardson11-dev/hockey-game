import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';

/// Honest placeholder for sections that later phases will build.
class RoadmapScreen extends StatelessWidget {
  const RoadmapScreen({super.key, required this.title, required this.items});

  const RoadmapScreen.development({super.key})
      : title = 'Development',
        items = const [
          'Six minor leagues with their own statistics',
          'One assignable scout per minor league and private reports',
          'The draft',
          'Training, player development, ageing and morale',
          'Playbooks, play mastery and the play editor',
        ];

  const RoadmapScreen.world({super.key})
      : title = 'World',
        items = const [
          'Multiple leagues and global rankings',
          'International competitions, news and a Hall of Fame',
        ];

  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) => PageList(children: [
        Panel(
          title: '$title: not built yet',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Planned for a later phase:'),
              const SizedBox(height: 8),
              for (final item in items) Text('•  $item'),
            ],
          ),
        ),
      ]);
}
