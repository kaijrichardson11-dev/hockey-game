// Showing what scouts think of a player: rating ranges, trend, ceiling and
// findings. Also choosing a player.
import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import 'role_icon.dart';

const _good = Color(0xFF66BB6A);
const _bad = Color(0xFFEF5350);
const _gold = Color(0xFFFFCA28);

/// A player's overall as scouts see it: "72-84", or "?" for someone nobody
/// has watched.
String overallText(Player p) {
  final r = p.report;
  return r == null ? '?' : '${r.low}-${r.high}';
}

/// The same as a tag, coloured by the middle of the range.
class RatingTag extends StatelessWidget {
  const RatingTag(this.player, {super.key, this.size = 13});
  final Player player;
  final double size;

  @override
  Widget build(BuildContext context) {
    final r = player.report;
    final color = r == null
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : r.mid >= 80
            ? _gold
            : r.mid >= 70
                ? _good
                : r.mid >= 60
                    ? const Color(0xFFB0BEC5)
                    : const Color(0xFFFFA726);
    return Tooltip(
      message: r == null
          ? 'No scout has watched this player yet'
          : 'Scouts put their overall between ${r.low} and ${r.high}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(overallText(player),
            style: TextStyle(
                fontSize: size, fontWeight: FontWeight.w800, color: color)),
      ),
    );
  }
}

/// Which way a player is heading, as an arrow.
class TrendIcon extends StatelessWidget {
  const TrendIcon(this.player, {super.key, this.size = 18});
  final Player player;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trend = player.report?.trend ?? Trend.unknown;
    final (icon, color, label) = switch (trend) {
      Trend.rising => (Icons.trending_up, _good, 'Improving'),
      Trend.falling => (Icons.trending_down, _bad, 'Slipping'),
      Trend.steady => (
          Icons.trending_flat,
          Theme.of(context).colorScheme.onSurfaceVariant,
          'Holding steady'
        ),
      Trend.unknown => (
          Icons.more_horiz,
          Theme.of(context).colorScheme.onSurfaceVariant,
          'Not enough looks to say which way'
        ),
    };
    return Tooltip(
      message: label,
      child: Icon(icon, size: size, color: color, semanticLabel: label),
    );
  }
}

/// How good they might become, with the star that marks it.
class CeilingTag extends StatelessWidget {
  const CeilingTag(this.player, {super.key});
  final Player player;

  @override
  Widget build(BuildContext context) {
    final r = player.report;
    final known = r != null && r.knowsFuture;
    return Tooltip(
      message: known
          ? 'Could reach ${r.futureLow} to ${r.futureHigh}'
          : 'Scouts have not judged how good they could become',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.star,
            size: 15,
            color: known
                ? _gold
                : Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 2),
        Text(known ? '${r.futureLow}-${r.futureHigh}' : '?',
            style: const TextStyle(fontSize: 12)),
      ]),
    );
  }
}

/// A short fact with an icon.
class Fact extends StatelessWidget {
  const Fact(this.icon, this.text, {super.key, this.color});
  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: tint),
      const SizedBox(width: 3),
      Flexible(
          child: Text(text, style: TextStyle(fontSize: 12, color: tint))),
    ]);
  }
}

/// Everything the scouts have found out, laid out in a row that wraps.
class ScoutFindings extends StatelessWidget {
  const ScoutFindings(this.player, {super.key, this.extra = const []});
  final Player player;
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    final r = player.report;
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        RatingTag(player),
        TrendIcon(player),
        CeilingTag(player),
        if (r != null) ...[
          for (final skill in r.strengths)
            Fact(Icons.add_circle, skill, color: _good),
          if (r.weakness case final weak?)
            Fact(Icons.remove_circle, weak, color: _bad),
          if (r.shortOfIceTime)
            const Fact(Icons.hourglass_bottom, 'Short of ice time',
                color: _gold),
          if (r.mightMove)
            const Fact(Icons.swap_horiz, 'Could be had', color: _gold),
          Fact(Icons.visibility,
              r.visits == 0 ? 'Not watched yet' : 'Watched ${r.visits}x'),
        ] else
          const Fact(Icons.visibility_off, 'Not scouted'),
        ...extra,
      ],
    );
  }
}

/// Picks one player from a screenful of cards. Nothing to scroll a long list
/// for: everyone is laid out side by side, best first.
Future<String?> pickPlayer(BuildContext context,
    {required String title,
    required List<Player> players,
    required Set<String> inLineup,
    String? current}) {
  final sorted = [...players]..sort((a, b) {
      final dressed = (inLineup.contains(b.id) ? 1 : 0) -
          (inLineup.contains(a.id) ? 1 : 0);
      if (dressed != 0) return dressed;
      return b.rank != a.rank
          ? b.rank - a.rank
          : a.lastName.compareTo(b.lastName);
    });
  return showDialog<String>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      return Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(
                    child: Text(title, style: theme.textTheme.titleMedium)),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ]),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final p in sorted)
                      SizedBox(
                        width: 112,
                        child: Material(
                          color: p.id == current
                              ? theme.colorScheme.primaryContainer
                              : theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            key: ValueKey('pick-${p.id}'),
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => Navigator.pop(context, p.id),
                            child: Opacity(
                              // Faded: not in the lineup.
                              opacity: inLineup.contains(p.id) ? 1 : .55,
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Column(children: [
                                  Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        RoleBadge(p.role, size: 18),
                                        const SizedBox(width: 4),
                                        Text(p.position.code,
                                            style:
                                                theme.textTheme.labelSmall),
                                      ]),
                                  const SizedBox(height: 3),
                                  Text(p.lastName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall),
                                  const SizedBox(height: 3),
                                  RatingTag(p, size: 12),
                                ]),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
              const SizedBox(height: 4),
              Text('Faded players are not in your lineup.',
                  style: theme.textTheme.bodySmall),
            ]),
          ),
        ),
      );
    },
  );
}

/// A choice that opens [pickPlayer] when tapped, showing who holds it now.
class PlayerChoice extends StatelessWidget {
  const PlayerChoice(this.player, {super.key, required this.onTap});
  final Player? player;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = player;
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(children: [
            if (p != null) ...[
              RoleBadge(p.role, size: 20),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                  p == null
                      ? 'Choose a player'
                      : '${p.name}  ${p.position.code}',
                  overflow: TextOverflow.ellipsis),
            ),
            if (p != null) RatingTag(p),
            const SizedBox(width: 6),
            const Icon(Icons.edit, size: 16),
          ]),
        ),
      ),
    );
  }
}
