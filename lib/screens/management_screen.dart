// Management and its tabs. The contract and free agency widgets are in the
// management_*.dart parts of this file. The other tabs are trades_tab.dart,
// club_tab.dart and finances_tab.dart.
import 'dart:math' as math;

import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/club_widgets.dart';
import '../widgets/common.dart';
import '../widgets/start_button.dart';
import 'club_tab.dart';
import 'finances_tab.dart';
import 'player_screen.dart';
import 'trades_tab.dart';

part 'management_contracts.dart';
part 'management_free_agency.dart';
part 'management_dialogs.dart';

String _seasons(int years) => '$years season${years == 1 ? '' : 's'}';

String describeTerms(ContractTerms t) =>
    '${formatMoney(t.salary)} for ${_seasons(t.years)}';

class ManagementScreen extends StatelessWidget {
  const ManagementScreen({super.key, this.initialTab});

  /// Asked for by a shortcut to open the scouts, inside the staff tab.
  static const scoutsShortcut = 10;

  /// The tab a shortcut asked for.
  final int? initialTab;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    final offers = league.tradeOffers
        .where((o) => o.toId == league.userTeamId)
        .length;
    return DefaultTabController(
      length: 4,
      initialIndex: initialTab == scoutsShortcut ? 2 : initialTab ?? 0,
      child: Column(children: [
        TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          tabs: [
            Tab(
                text: switch (league.phase) {
              SeasonPhase.freeAgency => 'Free agency',
              SeasonPhase.finalCuts => 'Final cuts',
              _ => 'Contracts',
            }),
            Tab(text: offers == 0 ? 'Trades' : 'Trades ($offers)'),
            const Tab(text: 'Staff & facilities'),
            const Tab(text: 'Finances'),
          ],
        ),
        Expanded(
          child: TabBarView(children: [
            const _ContractsTab(),
            const TradesTab(),
            ClubTab(
                initial: initialTab == scoutsShortcut
                    ? ClubSection.scouts
                    : ClubSection.staff),
            const FinancesTab(),
          ]),
        ),
      ]),
    );
  }
}
