/// What each role means. [inGame] must match the engine's actual rules, and the
/// skill lists must match how the generator tends to build each role.
library;

import 'models/player.dart';
import 'role_pairs.dart';

class RoleInfo {
  const RoleInfo({
    required this.inGame,
    required this.strengths,
    required this.weaknesses,
    required this.useThem,
  });

  /// What choosing this role changes during a game.
  final String inGame;

  /// Skills players in this role tend to be better or worse at.
  final String strengths;
  final String weaknesses;

  /// Lineup advice.
  final String useThem;
}

const _guide = <Role, RoleInfo>{
  Role.sharpshooter: RoleInfo(
    inGame: 'Takes more of the shots than any other role.',
    strengths: 'Shot accuracy and shot power',
    weaknesses: 'Defensive positioning',
    useThem: 'Pair with someone who can get them the puck. Two on one line '
        'compete for the same shots.',
  ),
  Role.playmaker: RoleInfo(
    inGame: 'Handles the puck more than anyone, so much of the line\'s '
        'passing runs through them.',
    strengths: 'Passing and vision',
    weaknesses: 'Shot power and strength',
    useThem: 'The best partner in the game: build a scoring line around one.',
  ),
  Role.powerForward: RoleInfo(
    inGame: 'Shoots often.',
    strengths: 'Strength, balance and shot power',
    weaknesses: 'Speed and agility',
    useThem: 'Good beside a Sharpshooter.',
  ),
  Role.enforcer: RoleInfo(
    inGame: 'Lands more hits, and teammates lose the puck to hits less often '
        'while an Enforcer is on the ice. Can take 5-minute fighting penalties.',
    strengths: 'Strength',
    weaknesses: 'Discipline, shooting and passing',
    useThem: 'Usually a fourth-line job. Watch the penalties.',
  ),
  Role.speedster: RoleInfo(
    inGame: 'Carries the puck often and creates more odd-man rushes when '
        'entering the zone.',
    strengths: 'Speed, acceleration and agility',
    weaknesses: 'Strength and defensive positioning',
    useThem: 'Best with a Playmaker, especially with the Rush system.',
  ),
  Role.twoWay: RoleInfo(
    inGame: 'Handles the puck a little more than most.',
    strengths: 'Defense and stamina',
    weaknesses: 'No major weakness, and no standout attacking skill',
    useThem: 'A reliable third man who covers for attackers.',
  ),
  Role.defensiveForward: RoleInfo(
    inGame: 'More often the player who challenges the opposing puck carrier.',
    strengths: 'Positioning, interceptions, shot blocking and faceoffs',
    weaknesses: 'Shooting and vision',
    useThem: 'Build a line to send out against the opponent\'s best.',
  ),
  Role.netFront: RoleInfo(
    inGame: 'While on the ice, teammates\' shots are about 9% more dangerous. '
        'Also shoots often.',
    strengths: 'Balance, strength and finishing',
    weaknesses: 'Speed',
    useThem: 'Valuable on the power play.',
  ),
  Role.grinder: RoleInfo(
    inGame: 'Hits more than most and more often challenges the opposing puck '
        'carrier.',
    strengths: 'Stamina and strength',
    weaknesses: 'Vision and finishing',
    useThem: 'Pair with someone who can finish what the Grinder digs out.',
  ),
  Role.puckMover: RoleInfo(
    inGame: 'Handles the puck more than other defensemen, especially when '
        'breaking out of your own end.',
    strengths: 'Passing and skating',
    weaknesses: 'Strength and shot blocking',
    useThem: 'Great behind a Speedster. Avoid pairing with others who need '
        'the puck.',
  ),
  Role.ironManD: RoleInfo(
    inGame: 'Tires much more slowly than anyone, both during a game and from '
        'one game to the next. Makes no difference to which goalie you start.',
    strengths: 'Stamina and balance',
    weaknesses: 'Speed and shot power',
    useThem: 'Put him on the top pair, or use ice time that leans on your '
        'stars: he can take it.',
  ),
  Role.twoWayD: RoleInfo(
    inGame: 'Stays sound in its own zone and joins the rush when the puck is '
        'won. Rarely out of position.',
    strengths: 'Positioning, interceptions and stamina',
    weaknesses: 'No big weakness, and no standout shot',
    useThem: 'A steady partner for any defender, and a dependable third pair.',
  ),
  Role.bruiserD: RoleInfo(
    inGame: 'Lands far more hits than most. Takes more penalties than a steady '
        'defender.',
    strengths: 'Strength, balance, shot blocking and positioning',
    weaknesses: 'Discipline, passing and vision',
    useThem: 'Pair with a defender who can move the puck, or put him on the '
        'third pair and let the other team pay for the minutes.',
  ),
  Role.offensiveD: RoleInfo(
    inGame: 'Moves the puck and shoots far more than a Defensive Defenseman.',
    strengths: 'Passing, vision, shot power and skating',
    weaknesses: 'Defensive positioning and shot blocking',
    useThem: 'Pair with a Defensive Defenseman.',
  ),
  Role.defensiveD: RoleInfo(
    inGame: 'Rarely shoots.',
    strengths: 'Positioning, shot blocking, interceptions and strength',
    weaknesses: 'Shooting and vision',
    useThem: 'Pair with an Offensive Defenseman. Useful killing penalties.',
  ),
  Role.goalie: RoleInfo(
    inGame: 'Stops shots.',
    strengths: 'Reflexes and positioning',
    weaknesses: 'None in particular',
    useThem: 'Give the backup games: goalies tire quickly.',
  ),
};

RoleInfo roleInfo(Role role) => _guide[role]!;

/// Every pairing [role] takes part in, most helpful first. Goalies have none.
List<RoleCombo> combosFor(Role role) =>
    [for (final c in roleCombos) if (c.a == role || c.b == role) c]
      ..sort((a, b) => b.value.compareTo(a.value));

