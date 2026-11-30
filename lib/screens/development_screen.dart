// Development and its tabs. Their widgets are in development_draft.dart and
// development_players.dart (parts of this file) and in scouting_tab.dart.
import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../widgets/club_widgets.dart';
import '../widgets/common.dart';
import '../widgets/start_button.dart';
import '../widgets/links.dart';
import '../theme/club_look.dart';
import '../widgets/role_icon.dart';
import '../widgets/team_name.dart';
import 'scouting_tab.dart';

part 'development_draft.dart';
part 'development_players.dart';

class DevelopmentScreen extends StatelessWidget {
  const DevelopmentScreen({super.key, this.initialTab});

  /// The tab a shortcut asked for.
  final int? initialTab;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league!;
    return DefaultTabController(
      length: 5,
      // On draft day the draft room comes first.
      initialIndex:
          initialTab ?? (league.phase == SeasonPhase.draft ? 1 : 0),
      child: const Column(children: [
        TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          tabs: [
            Tab(text: 'Minor leagues'),
            Tab(text: 'Draft'),
            Tab(text: 'My prospects'),
            Tab(text: 'Progress'),
            Tab(text: 'Scouting'),
          ],
        ),
        Expanded(
          child: TabBarView(children: [
            _LeaguesTab(),
            DraftTab(),
            _ProspectsTab(),
            _ProgressTab(),
            LeagueScoutingTab(),
          ]),
        ),
      ]),
    );
  }
}

/// A prospect's season in one line.
String _juniorLine(Position position, StatLine s) {
  if (s.gp == 0) return 'No games yet';
  return position == Position.g
      ? '${s.gp} GP  •  ${s.wins}-${s.losses}  •  '
          '${s.savePct.toStringAsFixed(3)} SV%  •  '
          '${s.goalsAgainstAverage.toStringAsFixed(2)} GAA'
      : '${s.gp} GP  •  ${s.goals} G  ${s.assists} A  ${s.points} P  •  '
          '${s.plusMinus >= 0 ? '+' : ''}${s.plusMinus}';
}

/// Orders the best looking prospects first: by report where there is one,
/// then by statistics.
List<Prospect> _ranked(LeagueView league, Iterable<Prospect> prospects) {
  double scouted(Prospect p) {
    final r = league.reports[p.id];
    return r == null
        ? -1
        : (r.low + r.high) * .45 + (r.futureLow + r.futureHigh) * .55;
  }

  double stats(Prospect p) {
    final s = p.player.season;
    if (s.gp == 0) return 0;
    return p.player.position == Position.g
        ? (s.savePct - .85) * 10
        : s.points / s.gp;
  }

  return [...prospects]..sort((a, b) {
      final byReport = scouted(b).compareTo(scouted(a));
      if (byReport != 0) return byReport;
      final byStats = stats(b).compareTo(stats(a));
      return byStats != 0 ? byStats : a.id.compareTo(b.id);
    });
}
