import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/role_guide_screen.dart';

/// Each role's picture and colour. The colour groups them: orange attacks,
/// green works both ends or defends, red is physical.
const _attack = Color(0xFFE65100);
const _steady = Color(0xFF2E7D32);
const _physical = Color(0xFFC62828);
const _crease = Color(0xFF6A1B9A);

(IconData, Color) roleLook(Role role) => switch (role) {
      Role.sharpshooter => (Icons.gps_fixed, _attack),
      Role.playmaker => (Icons.hub, _attack),
      Role.speedster => (Icons.bolt, _attack),
      Role.netFront => (Icons.grid_on, _attack),
      Role.powerForward => (Icons.fitness_center, _physical),
      Role.enforcer => (Icons.sports_mma, _physical),
      Role.grinder => (Icons.settings, _physical),
      Role.twoWay => (Icons.swap_horiz, _steady),
      Role.defensiveForward => (Icons.block, _steady),
      Role.offensiveD => (Icons.rocket_launch, _attack),
      Role.defensiveD => (Icons.shield, _steady),
      Role.puckMover => (Icons.double_arrow, _steady),
      Role.twoWayD => (Icons.compare_arrows, _steady),
      Role.bruiserD => (Icons.gavel, _physical),
      Role.ironManD => (Icons.battery_charging_full, _steady),
      Role.goalie => (Icons.sports_hockey, _crease),
    };

/// The picture alone, for places that already name the role.
class RoleBadge extends StatelessWidget {
  const RoleBadge(this.role, {super.key, this.size = 22});
  final Role role;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = roleLook(role);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Icon(icon, size: size * .65, color: Colors.white),
    );
  }
}

/// A role as an icon. Pointing at it names the role (on a touch screen, hold
/// it), and a click explains it.
class RoleIcon extends StatelessWidget {
  const RoleIcon(this.role, {super.key, this.size = 22});
  final Role role;
  final double size;

  /// Goalies get the same badge, in their own colour.
  @override
  Widget build(BuildContext context) => Tooltip(
        message: '${role.label}\nClick to learn more',
        textAlign: TextAlign.center,
        waitDuration: const Duration(milliseconds: 150),
        child: InkResponse(
          onTap: () => showRole(context, role),
          radius: size * .75,
          mouseCursor: SystemMouseCursors.click,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: RoleBadge(role, size: size),
          ),
        ),
      );
}

/// A player's role, and beside it the second skill of a rare two-skill player,
/// so that both show wherever the player is listed.
class RoleIcons extends StatelessWidget {
  const RoleIcons(this.player, {super.key, this.size = 22});
  final Player player;
  final double size;

  @override
  Widget build(BuildContext context) {
    final second = player.secondRole;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      RoleIcon(player.role, size: size),
      if (second != null) ...[
        SizedBox(width: size * .1),
        RoleIcon(second, size: size),
      ],
    ]);
  }
}
