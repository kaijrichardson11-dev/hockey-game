import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';
import '../widgets/links.dart';

/// A short look back at one of your games.
class ReviewView extends StatelessWidget {
  const ReviewView(this.review, {super.key});
  final GameReview review;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Widget points(String title, List<String> lines, IconData icon,
            Color color) =>
        Panel(
          title: title,
          child: Column(children: [
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 18, color: color),
                      const SizedBox(width: 8),
                      Expanded(child: Text(line)),
                    ]),
              ),
          ]),
        );

    return PageList(children: [
      Panel(
        title: review.title,
        child: Text(review.headline, style: theme.textTheme.titleLarge),
      ),
      if (review.decisive.isNotEmpty)
        Panel(
          title: 'What decided it',
          child: Text(review.decisive),
        ),
      if (review.stories.isNotEmpty)
        points('Storylines', review.stories, Icons.auto_awesome,
            const Color(0xFFFFCA28)),
      if (review.good.isNotEmpty)
        points('Went well', review.good, Icons.thumb_up_alt_outlined,
            const Color(0xFF66BB6A)),
      if (review.improve.isNotEmpty)
        Panel(
          title: 'To work on',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in review.improve)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('•  $line'),
                ),
              TextButton(
                onPressed: () => openLink(context, 'lines'),
                child: Text(linkLabel('lines')),
              ),
            ],
          ),
        ),
      if (review.best.isNotEmpty)
        points('Your best players', review.best, Icons.star_outline,
            const Color(0xFF90CAF9)),
      if (review.lineNotes.isNotEmpty)
        Panel(
          title: 'Lines and pairs',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in review.lineNotes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(line),
                ),
              const SizedBox(height: 4),
              Text('Every number for both teams is on the Stats tab.',
                  style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      if (review.sitting.isNotEmpty)
        Panel(
          title: 'Sat out',
          child: Column(children: [
            for (final line in review.sitting) Prompt(line, link: 'lines'),
          ]),
        ),
      Panel(
        title: 'On the bench: how they improved',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              review.rested.isEmpty
                  ? 'Nobody healthy sat this one out.'
                  : 'These players sat out and lost nothing. The pale part of a '
                      'bar is what they get back before the next game.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            for (final r in review.rested)
              Padding(
                key: ValueKey('rested-${r.playerId}'),
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    SizedBox(width: 120, child: Text(r.name)),
                    ConditionBar(r.byNextGame.toDouble(),
                        before: r.condition.toDouble(), width: 130),
                    Text(
                        r.byNextGame > r.condition
                            ? '${r.condition}% to ${r.byNextGame}%  '
                                '(+${r.byNextGame - r.condition})'
                            : 'stayed fully fresh',
                        style: const TextStyle(
                            color: Color(0xFF66BB6A),
                            fontWeight: FontWeight.w600)),
                    if (r.saved > 0)
                      Text('about ${r.saved}% less tired than if they played',
                          style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
          ],
        ),
      ),
      Panel(
        title: 'Tiredness after the game',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'The red part of a bar is what this game took out of a player. '
              'They get some of it back before the next one.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            for (final f in review.fatigue)
              Padding(
                key: ValueKey('fatigue-${f.playerId}'),
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    SizedBox(width: 120, child: Text(f.name)),
                    ConditionBar(f.after.toDouble(),
                        before: f.before.toDouble(), width: 130),
                    Text(
                        f.before == f.after
                            ? 'no change'
                            : signed(f.after - f.before),
                        style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => openLink(context, 'lines'),
              child: const Text('Rest someone: edit lines'),
            ),
          ],
        ),
      ),
    ]);
  }
}
