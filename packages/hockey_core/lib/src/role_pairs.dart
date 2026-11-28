/// How roles get on. Each pair of forward roles and of defense roles has
/// an entry within their own group.
library;

import 'models/player.dart';

/// Effect sizes, as the engine counts them.
const _great = .032;
const _good = .016;
const _minor = .006;
const _friction = -.018;
const _clash = -.036;

/// Two roles and what they do to each other.
class RoleCombo {
  const RoleCombo(this.a, this.b, this.value, this.title, this.why);
  final Role a;
  final Role b;

  /// Positive helps, negative hurts. Never zero.
  final double value;
  final String title;
  final String why;

  bool get helps => value > 0;
  String get strength => effectStrength(value);

  /// The other role in the pair.
  Role partnerOf(Role role) => a == role ? b : a;
}

String effectStrength(double value) {
  final size = value.abs();
  return size >= .035
      ? 'Big'
      : size >= .02
          ? 'Medium'
          : 'Small';
}

const _snp = Role.sharpshooter;
const _ply = Role.playmaker;
const _pwf = Role.powerForward;
const _enf = Role.enforcer;
const _spd = Role.speedster;
const _twf = Role.twoWay;
const _dfw = Role.defensiveForward;
const _net = Role.netFront;
const _grd = Role.grinder;
const _ofd = Role.offensiveD;
const _dfd = Role.defensiveD;
const _pmd = Role.puckMover;
const _brd = Role.bruiserD;
const _irn = Role.ironManD;
const _twd = Role.twoWayD;

const roleCombos = [
  // Sharpshooter.
  RoleCombo(_snp, _ply, .036, 'Setup and finish',
      'The Playmaker finds the Sharpshooter in shooting positions.'),
  RoleCombo(_snp, _pwf, .03, 'Room to shoot',
      'The Power Forward draws checkers, leaving the Sharpshooter open.'),
  RoleCombo(_snp, _enf, _minor, 'Left alone to shoot',
      'Nobody takes liberties with the shooter while the Enforcer watches.'),
  RoleCombo(_snp, _spd, _friction, 'Different tempo',
      'The Speedster attacks before the Sharpshooter is set.'),
  RoleCombo(_snp, _twf, _friction, 'Fewer touches',
      'The Two-Way Forward plays it safe and holds the puck back from the shooter.'),
  RoleCombo(_snp, _dfw, _friction, 'Chances go begging',
      'The Defensive Forward rarely sets the Sharpshooter up.'),
  RoleCombo(_snp, _net, _good, 'Screen and shoot',
      'The goalie cannot see the shot around the Net-Front Specialist.'),
  RoleCombo(_snp, _grd, _good, 'Dug out and buried',
      'The Grinder wins the puck and the Sharpshooter finishes.'),
  // Playmaker.
  RoleCombo(_ply, _pwf, _good, 'Space and vision',
      'The Power Forward wins space and the Playmaker uses it.'),
  RoleCombo(_ply, _enf, _minor, 'Bodyguard',
      'The Enforcer gives the Playmaker room to handle the puck.'),
  RoleCombo(_ply, _spd, .03, 'Fast break',
      'The Speedster gets behind defenders and the Playmaker finds them.'),
  RoleCombo(_ply, _twf, _friction, 'Playing it safe',
      'The Two-Way Forward passes up the risky plays the Playmaker sets up.'),
  RoleCombo(_ply, _dfw, _friction, 'Wasted passes',
      'The Defensive Forward seldom converts the chances created.'),
  RoleCombo(_ply, _net, _good, 'Passes to the crease',
      'The Playmaker feeds the Net-Front Specialist in tight.'),
  RoleCombo(_ply, _grd, _friction, 'Dumped away',
      'The Grinder throws in pucks that the Playmaker wants to keep.'),
  // Power Forward.
  RoleCombo(_pwf, _enf, _friction, 'Muscle without touch',
      'Too much weight and not enough puck skill on one unit.'),
  RoleCombo(_pwf, _spd, _good, 'Thunder and lightning',
      'One backs defenders off with speed, the other goes through them.'),
  RoleCombo(_pwf, _twf, _friction, 'Predictable pressure',
      'Straight-line play that defenses read early.'),
  RoleCombo(_pwf, _dfw, _friction, 'No finish',
      'Plenty of effort, very little that threatens the net.'),
  RoleCombo(_pwf, _net, _clash, 'Crowded crease',
      'Both want the same patch of ice in front of the net.'),
  RoleCombo(_pwf, _grd, _good, 'Cycle kings',
      'Together they own the corners and keep attacks alive.'),
  // Enforcer.
  RoleCombo(_enf, _spd, _friction, 'Different speeds',
      'The Enforcer cannot keep up with the Speedster.'),
  RoleCombo(_enf, _twf, _friction, 'Cleaning up',
      'The Two-Way Forward spends the shift covering for the Enforcer.'),
  RoleCombo(_enf, _dfw, _friction, 'Chasing hits',
      'Both go looking for contact and lose their positions.'),
  RoleCombo(_enf, _net, _minor, 'Crease security',
      'Defenders think twice about shoving the Net-Front Specialist.'),
  RoleCombo(_enf, _grd, _good, 'Energy unit',
      'Relentless pressure that wears opponents down.'),
  // Speedster.
  RoleCombo(_spd, _twf, _good, 'Safe to fly',
      'The Two-Way Forward covers behind the rush.'),
  RoleCombo(_spd, _dfw, _friction, 'Alone on the rush',
      'The Defensive Forward hangs back and the Speedster attacks alone.'),
  RoleCombo(_spd, _net, _clash, 'Left behind',
      'The Net-Front Specialist never arrives in time for the rush.'),
  RoleCombo(_spd, _grd, _friction, 'Different games',
      'One wants open ice, the other wants the boards.'),
  // Two-Way Forward.
  RoleCombo(_twf, _dfw, _minor, 'Nothing gets through',
      'Between them they never leave a gap for the other side to use.'),
  RoleCombo(_twf, _net, _friction, 'Short a creator',
      'Neither one can get quality pucks to the net.'),
  RoleCombo(_twf, _grd, _friction, 'No spark',
      'Honest effort with nothing unpredictable.'),
  // Defensive Forward.
  RoleCombo(_dfw, _net, _friction, 'Little creation',
      'Nobody gets the puck to the front of the net.'),
  RoleCombo(_dfw, _grd, _good, 'Relentless checkers',
      'They hunt the puck together and rarely lose a battle for it.'),
  // Net-Front Specialist.
  RoleCombo(_net, _grd, _good, 'Dirty goals',
      'The Grinder throws pucks at the net and rebounds get buried.'),
  // Grinder.
  // Defense with defense.
  RoleCombo(_ofd, _dfd, _great, 'Balanced pair',
      'One joins the attack while the other stays back.'),
  RoleCombo(_ofd, _pmd, _friction, 'Both want the puck',
      'Neither is minding the back door.'),
  RoleCombo(_ofd, _brd, _good, 'Attack with a bodyguard',
      'The Bruiser clears the way and guards the crease.'),
  RoleCombo(_dfd, _pmd, .03, 'Stop it, start it',
      'One breaks up attacks, the other launches the reply.'),
  RoleCombo(_dfd, _brd, _good, 'Shutdown pair',
      'Two defenders who stop the rush and keep the crease clear.'),
  RoleCombo(_pmd, _brd, _friction, 'Exposed outlet',
      'The Bruiser leaves the puck mover to handle pressure alone.'),
  RoleCombo(_ofd, _irn, _good, 'Always someone home',
      'The Iron Man stays fresh enough to cover every rush up the ice.'),
  RoleCombo(_pmd, _irn, _minor, 'Fresh legs to find',
      'The first pass always has a rested partner waiting.'),
  RoleCombo(_dfd, _irn, _friction, 'Content to hang back',
      'Two patient defenders sit deep and invite pressure.'),
  RoleCombo(_brd, _irn, _friction, 'Left holding the fort',
      'The Iron Man paces himself while the Bruiser wanders off to hit.'),
  // Two-Way Defenseman.
  RoleCombo(_ofd, _twd, _good, 'Attack with cover',
      'The Offensive Defenseman joins the rush while the Two-Way Defenseman '
          'stays home.'),
  RoleCombo(_dfd, _twd, _friction, 'Nobody starts the attack',
      'Both stay home, so nobody starts the attack.'),
  RoleCombo(_pmd, _twd, _friction, 'Both want to start the play',
      'Two players who both want the puck on the breakout.'),
  RoleCombo(_irn, _twd, _friction, 'Too patient',
      'Two defenders who sit back and invite pressure.'),
  RoleCombo(_brd, _twd, _good, 'Hit and cover',
      'The Two-Way Defenseman follows the Bruiser\'s hit into the rush and '
          'covers the gap.'),
];

