import 'package:material_ui/material_ui.dart';

import '../screens/role_guide_screen.dart';
import 'team_logo.dart';
import 'package:hockey_core/hockey_core.dart';

String formatWait(int ms) {
  if (ms <= 0) return 'now';
  final d = Duration(milliseconds: ms);
  if (d.inDays > 0) return '${d.inDays}d ${d.inHours % 24}h';
  if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes % 60}m';
  if (d.inMinutes > 0) return '${d.inMinutes}m ${d.inSeconds % 60}s';
  return '${d.inSeconds}s';
}

String formatWorldTime(int ms) {
  final d = Duration(milliseconds: ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return 'Day ${d.inDays + 1}, ${two(d.inHours % 24)}:${two(d.inMinutes % 60)}';
}

String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// Shows why an order was refused, if it was.
Future<void> reportOrder(BuildContext context, Future<String?> order) async {
  final messenger = ScaffoldMessenger.of(context);
  final problem = await order;
  if (problem != null && messenger.mounted) {
    messenger.showSnackBar(SnackBar(content: Text(problem)));
  }
}

class TeamBadge extends StatelessWidget {
  const TeamBadge(this.team, {super.key, this.size = 28});
  final Team team;
  final double size;

  /// Every club in a 16 team league has a logo. Initials are a fallback for
  /// larger leagues.
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size * 1.5,
        height: size,
        child: TeamLogo.has(team.id)
            ? Center(child: TeamLogo(team.id, size: size))
            : Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Color(team.color),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.white24),
                ),
                child: Text(
                  team.abbreviation,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: size * .4,
                      fontWeight: FontWeight.bold),
                ),
              ),
      );
}

class RoleChip extends StatelessWidget {
  const RoleChip(this.role, {super.key});
  final Role role;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: '${role.label}: tap to learn more',
        child: InkWell(
          onTap: () => showRole(context, role),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(role.code,
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w600)),
          ),
        ),
      );
}

class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.trailing, required this.child});
  final String? title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Expanded(
                      child: Text(title!,
                          style: Theme.of(context).textTheme.titleMedium),
                    ),
                    ?trailing,
                  ]),
                ),
              child,
            ],
          ),
        ),
      );
}

/// A scrolling page with comfortable maximum width.
class PageList extends StatelessWidget {
  const PageList({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final child in children)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: SizedBox(width: double.infinity, child: child),
              ),
            ),
        ],
      );
}

/// A compact table that scrolls sideways on narrow screens.
class StatTable extends StatelessWidget {
  const StatTable({
    super.key,
    required this.columns,
    required this.rows,
    this.leftColumns = 1,
    this.highlight,
    this.onTap,
  });

  final List<String> columns;
  final List<List<Object>> rows;

  /// How many leading columns are text and align left.
  final int leftColumns;
  final bool Function(int row)? highlight;
  final void Function(int row)? onTap;

  @override
  Widget build(BuildContext context) {
    final accent =
        Theme.of(context).colorScheme.primary.withValues(alpha: .18);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        showCheckboxColumn: false,
        columnSpacing: 16,
        horizontalMargin: 4,
        headingRowHeight: 34,
        dataRowMinHeight: 32,
        dataRowMaxHeight: 36,
        columns: [
          for (var i = 0; i < columns.length; i++)
            DataColumn(label: Text(columns[i]), numeric: i >= leftColumns),
        ],
        rows: [
          for (var r = 0; r < rows.length; r++)
            DataRow(
              color: highlight?.call(r) ?? false
                  ? WidgetStatePropertyAll(accent)
                  : null,
              onSelectChanged: onTap == null ? null : (_) => onTap!(r),
              cells: [
                for (final value in rows[r])
                  DataCell(value is Widget ? value : Text('$value'))
              ],
            ),
        ],
      ),
    );
  }
}
