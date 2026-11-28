import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../game_controller.dart';
import '../screens/team_page.dart';

/// A club's name. Tapping it opens the club's roster page, the same one the
/// league screen opens.
class TeamName extends StatelessWidget {
  const TeamName(
    this.team, {
    super.key,
    this.style,
    this.textAlign,
    this.overflow,
    this.maxLines,
  });

  final Team team;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextOverflow? overflow;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: InkWell(
          onTap: () => openTeam(context, team.id),
          child: Text(
            team.name,
            style: style,
            textAlign: textAlign,
            overflow: overflow,
            maxLines: maxLines,
          ),
        ),
      );
}

/// A club named only by its name, as history keeps it. It opens the roster
/// when the club is in the league, and is plain text when it is not.
class ClubNameText extends StatelessWidget {
  const ClubNameText(this.name, {super.key, this.style});

  final String name;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final league = GameScope.of(context).league;
    final club = league?.teams.where((t) => t.name == name).firstOrNull;
    return club == null
        ? Text(name, style: style)
        : TeamName(club, style: style);
  }
}
