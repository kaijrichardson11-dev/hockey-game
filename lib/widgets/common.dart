// Small pieces used all over the app: time in words, condition bars, club badges,
// panels, page layout, sortable tables and reportOrder.
import 'package:material_ui/material_ui.dart';
import '../theme/club_look.dart';
import 'team_logo.dart';
import 'mascot_logo.dart';
import 'package:hockey_core/hockey_core.dart';

export 'estimate.dart';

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

String signed(int n) => n > 0 ? '+$n' : '$n';


/// How fresh a player is, from full (green) down to worn out (red).
Color conditionColor(double condition) => condition >= 70
    ? const Color(0xFF66BB6A)
    : condition >= tiredBelow
        ? const Color(0xFFFFA726)
        : const Color(0xFFEF5350);

/// Condition as a bar. [before], if given, shows where it started, so that
/// what a game took out of someone can be seen.
class ConditionBar extends StatelessWidget {
  const ConditionBar(this.condition,
      {super.key, this.before, this.width = 90, this.height = 8});

  final double condition;
  final double? before;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final from = before;
    final percent = '${condition.round()}%';
    Widget fill(double value, Color color) => FractionallySizedBox(
          widthFactor: (value / 100).clamp(0.0, 1.0),
          heightFactor: 1,
          child: ColoredBox(color: color),
        );
    return Semantics(
      label: 'Condition $percent',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: SizedBox(
            width: width,
            height: height,
            child: ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Stack(alignment: Alignment.centerLeft, children: [
                if (from != null && from > condition)
                  fill(from, const Color(0x66EF5350)),
                // Rest shows as a pale stretch past where they were.
                if (from != null && from < condition) ...[
                  fill(condition, const Color(0xFFC8E6C9)),
                  fill(from, conditionColor(from)),
                ] else
                  fill(condition, conditionColor(condition)),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(percent,
            style: TextStyle(
                fontSize: height + 3,
                fontWeight: FontWeight.w600,
                color: conditionColor(condition))),
      ]),
    );
  }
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
        child: team.mascot != null && mascotNamed(team.mascot!) != null
            ? Center(
                child: MascotLogo(mascotNamed(team.mascot!)!, size: size))
            : TeamLogo.has(team.id)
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

class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.trailing, required this.child});
  final String? title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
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
                  // A mark in the club's fourth colour; the title in its third.
                  Container(
                    width: 5,
                    height: 18,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondary,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  Expanded(
                    child: Text(title!,
                        style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.tertiary,
                            fontWeight: FontWeight.w800)),
                  ),
                  // At most half the row, so that a long name beside the
                  // title is cut short and does not squeeze the title out.
                  if (trailing != null)
                    Flexible(
                      child: Align(
                          alignment: Alignment.centerRight, child: trailing),
                    ),
                ]),
              ),
            child,
          ],
        ),
      ),
    );
  }
}

/// Three bands in a club's colours, like the stripes on a jersey: its main,
/// third and fourth colours. It sits under the top bar.
class JerseyStripe extends StatelessWidget implements PreferredSizeWidget {
  const JerseyStripe(this.look, {super.key});
  final ClubLook look;

  @override
  Size get preferredSize => const Size.fromHeight(9);

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 9,
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 4, child: ColoredBox(color: look.standard)),
            Expanded(flex: 2, child: ColoredBox(color: look.trim)),
            Expanded(flex: 3, child: ColoredBox(color: look.spark)),
          ],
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

/// A compact table that scrolls sideways on narrow screens. Tap a heading to
/// sort by it. A cell that is a widget (an icon, say) sorts by its [keys]
/// entry instead, when one is given; null keys sort last.
class StatTable extends StatefulWidget {
  const StatTable({
    super.key,
    required this.columns,
    required this.rows,
    this.keys,
    this.leftColumns = 1,
    this.highlight,
    this.onTap,
    this.initialSort,
    this.initialAscending = false,
  });

  final List<String> columns;

  /// What each cell is, in the order shown.
  final List<List<Object>> rows;

  /// How each cell sorts, parallel to [rows].
  final List<List<Comparable<dynamic>?>>? keys;

  /// How many leading columns are text and align left.
  final int leftColumns;

  /// Each callback gets a row's place in [rows], whatever the order shown.
  final bool Function(int row)? highlight;
  final void Function(int row)? onTap;

  /// The column the table starts sorted by, if any.
  final int? initialSort;
  final bool initialAscending;

  @override
  State<StatTable> createState() => _StatTableState();
}

class _StatTableState extends State<StatTable> {
  int? _column;
  bool _ascending = false;

  @override
  void initState() {
    super.initState();
    _column = widget.initialSort;
    _ascending = widget.initialAscending;
  }

  Comparable<dynamic>? _key(int row, int col) {
    final keys = widget.keys;
    if (keys != null) return keys[row][col];
    final value = widget.rows[row][col];
    if (value is num) return value;
    if (value is String) return value;
    return null;
  }

  bool _sortable(int col) {
    final keys = widget.keys;
    if (keys != null) return keys.any((r) => r[col] != null);
    return widget.rows.any((r) => r[col] is num || r[col] is String);
  }

  List<int> _order() {
    final order = [for (var r = 0; r < widget.rows.length; r++) r];
    final col = _column;
    if (col == null) return order;
    order.sort((a, b) {
      final ka = _key(a, col);
      final kb = _key(b, col);
      if (ka == null || kb == null) {
        if (ka == null && kb == null) return a.compareTo(b);
        return ka == null ? 1 : -1;
      }
      final c = ka is String && kb is String
          ? ka.toLowerCase().compareTo(kb.toLowerCase())
          : ka.compareTo(kb);
      if (c != 0) return _ascending ? c : -c;
      return a.compareTo(b);
    });
    return order;
  }

  void _sortBy(int col) => setState(() {
        if (_column == col) {
          _ascending = !_ascending;
        } else {
          _column = col;
          // Names start A to Z; numbers start with the highest.
          _ascending = col < widget.leftColumns;
        }
      });

  @override
  Widget build(BuildContext context) {
    // The club's own row, in its fourth colour.
    final accent =
        Theme.of(context).colorScheme.secondary.withValues(alpha: .2);
    final order = _order();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        showCheckboxColumn: false,
        columnSpacing: 16,
        horizontalMargin: 4,
        headingRowHeight: 34,
        dataRowMinHeight: 32,
        dataRowMaxHeight: 36,
        sortColumnIndex: _column,
        sortAscending: _ascending,
        columns: [
          for (var i = 0; i < widget.columns.length; i++)
            DataColumn(
              label: Text(widget.columns[i]),
              numeric: i >= widget.leftColumns,
              onSort: _sortable(i) ? (_, _) => _sortBy(i) : null,
            ),
        ],
        rows: [
          for (final r in order)
            DataRow(
              color: widget.highlight?.call(r) ?? false
                  ? WidgetStatePropertyAll(accent)
                  : null,
              onSelectChanged:
                  widget.onTap == null ? null : (_) => widget.onTap!(r),
              cells: [
                for (final value in widget.rows[r])
                  DataCell(value is Widget ? value : Text('$value'))
              ],
            ),
        ],
      ),
    );
  }
}
