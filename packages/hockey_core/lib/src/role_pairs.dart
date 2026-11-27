/// How every role gets on with every other one. Each pair of skater roles has
/// an entry, and so does each goalie style with each kind of defenseman.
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
const _twd = Role.twoWayD;
const _brd = Role.bruiserD;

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
  RoleCombo(_snp, _ofd, _minor, 'Two threats',
      'A second shooting threat spreads the coverage.'),
  RoleCombo(_snp, _dfd, _friction, 'No help from the back',
      'A stay-home defenseman rarely gets the puck to the shooter.'),
  RoleCombo(_snp, _pmd, _good, 'Quick delivery',
      'Fast outlet passes reach the shooter before defenders do.'),
  RoleCombo(_snp, _twd, _friction, 'Safe passes only',
      'Nobody risks the pass that would open up a shot.'),
  RoleCombo(_snp, _brd, _friction, 'Rough passes',
      'Passes from the Bruiser rarely arrive ready to shoot.'),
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
  RoleCombo(_ply, _ofd, _good, 'Creative point',
      'Two passers keep the defense turning its head.'),
  RoleCombo(_ply, _dfd, _friction, 'No return pass',
      'The stay-home defenseman never joins the play.'),
  RoleCombo(_ply, _pmd, _friction, 'Two quarterbacks',
      'Both want to run the play, and there is only one puck.'),
  RoleCombo(_ply, _twd, _minor, 'Give and take',
      'Simple, well-timed exchanges keep the puck moving.'),
  RoleCombo(_ply, _brd, _friction, 'Slow outlet',
      'The puck reaches the Playmaker late, if at all.'),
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
  RoleCombo(_pwf, _ofd, _good, 'Opens the point',
      'Defenders collapse on the Power Forward, freeing the blue line.'),
  RoleCombo(_pwf, _dfd, _friction, 'Heavy feet',
      'Too slow together to keep up with quick opponents.'),
  RoleCombo(_pwf, _pmd, _minor, 'Chip and win',
      'The Power Forward turns loose outlet passes into possession.'),
  RoleCombo(_pwf, _twd, _minor, 'Balanced pressure',
      'Forechecking with dependable support.'),
  RoleCombo(_pwf, _brd, _friction, 'Penalty parade',
      'Two heavy hitters lose shape chasing contact.'),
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
  RoleCombo(_enf, _ofd, _good, 'Muscle for the point',
      'The attacking defenseman plays without fear.'),
  RoleCombo(_enf, _dfd, _friction, 'No way forward',
      'Neither can create anything.'),
  RoleCombo(_enf, _pmd, _good, 'Protected carrier',
      'The puck mover gets time to pick a pass.'),
  RoleCombo(_enf, _twd, _friction, 'Left to do it all',
      'The defenseman has to cover for the Enforcer at both ends.'),
  RoleCombo(_enf, _brd, _clash, 'Out of control',
      'Two players looking for trouble leave holes everywhere.'),
  // Speedster.
  RoleCombo(_spd, _twf, _good, 'Safe to fly',
      'The Two-Way Forward covers behind the rush.'),
  RoleCombo(_spd, _dfw, _friction, 'Alone on the rush',
      'The Defensive Forward hangs back and the Speedster attacks alone.'),
  RoleCombo(_spd, _net, _clash, 'Left behind',
      'The Net-Front Specialist never arrives in time for the rush.'),
  RoleCombo(_spd, _grd, _friction, 'Different games',
      'One wants open ice, the other wants the boards.'),
  RoleCombo(_spd, _ofd, _minor, 'Odd-man rushes',
      'An extra attacker joins the speed.'),
  RoleCombo(_spd, _dfd, _friction, 'Gap behind the rush',
      'The unit stretches out and loses its shape.'),
  RoleCombo(_spd, _pmd, .03, 'Stretch passes',
      'Long, early passes send the Speedster clear.'),
  RoleCombo(_spd, _twd, _friction, 'Held at the line',
      'A careful defenseman is slow to send the puck forward.'),
  RoleCombo(_spd, _brd, _friction, 'Trailing defense',
      'The Bruiser cannot follow the pace.'),
  // Two-Way Forward.
  RoleCombo(_twf, _dfw, _friction, 'Too passive',
      'Safe at the back and harmless up front.'),
  RoleCombo(_twf, _net, _friction, 'Short a creator',
      'Neither one can get quality pucks to the net.'),
  RoleCombo(_twf, _grd, _friction, 'No spark',
      'Honest effort with nothing unpredictable.'),
  RoleCombo(_twf, _ofd, _good, 'Safe to pinch',
      'The Two-Way Forward covers when the defenseman moves up.'),
  RoleCombo(_twf, _dfd, _friction, 'Too cautious',
      'So much care leaves nobody attacking.'),
  RoleCombo(_twf, _pmd, _minor, 'Clean exits',
      'A smart target for the first pass.'),
  RoleCombo(_twf, _twd, _minor, 'Sound all over',
      'Both read the game the same way.'),
  RoleCombo(_twf, _brd, _friction, 'Stretched to cover',
      'Covering every wandering hit leaves the forward out of position.'),
  // Defensive Forward.
  RoleCombo(_dfw, _net, _friction, 'Little creation',
      'Nobody gets the puck to the front of the net.'),
  RoleCombo(_dfw, _grd, _friction, 'All work, no goals',
      'They win pucks and then have no idea what to do with them.'),
  RoleCombo(_dfw, _ofd, _good, 'Cover behind the attack',
      'The Defensive Forward drops back as the defenseman goes.'),
  RoleCombo(_dfw, _dfd, .03, 'Shutdown unit',
      'Two stay-home players cover each other and win the puck back.'),
  RoleCombo(_dfw, _pmd, _friction, 'Skill unused',
      'The first pass has nobody dangerous to find.'),
  RoleCombo(_dfw, _twd, _good, 'Smart coverage',
      'They switch assignments without leaving gaps.'),
  RoleCombo(_dfw, _brd, _good, 'Punishing checkers',
      'One strips the puck while the other separates the man.'),
  // Net-Front Specialist.
  RoleCombo(_net, _grd, _good, 'Dirty goals',
      'The Grinder throws pucks at the net and rebounds get buried.'),
  RoleCombo(_net, _ofd, _great, 'Point shots with traffic',
      'The Net-Front Specialist screens the goalie for blue-line shots.'),
  RoleCombo(_net, _dfd, _friction, 'Nobody to shoot',
      'The screen is wasted without shots from behind.'),
  RoleCombo(_net, _pmd, _minor, 'Quick to the net',
      'Early pucks arrive before the crease is cleared.'),
  RoleCombo(_net, _twd, _friction, 'Few point shots',
      'The screen waits for shots that rarely come.'),
  RoleCombo(_net, _brd, _minor, 'Big bodies',
      'Heavy shots through a crowded crease.'),
  // Grinder.
  RoleCombo(_grd, _ofd, _good, 'Keeps the point alive',
      'The Grinder retrieves misses so the attack continues.'),
  RoleCombo(_grd, _dfd, _friction, 'Stuck on the boards',
      'The puck never leaves the corners.'),
  RoleCombo(_grd, _pmd, _friction, 'Wasted skill',
      'The Grinder dumps the puck in instead of using the passing.'),
  RoleCombo(_grd, _twd, _minor, 'Steady pressure',
      'The defense holds the line behind the forecheck.'),
  RoleCombo(_grd, _brd, _friction, 'Penalty prone',
      'A rough style that keeps ending in the penalty box.'),
  // Defense with defense.
  RoleCombo(_ofd, _dfd, _great, 'Balanced pair',
      'One joins the attack while the other stays back.'),
  RoleCombo(_ofd, _pmd, _friction, 'Both want the puck',
      'Neither is minding the back door.'),
  RoleCombo(_ofd, _twd, _good, 'Green light',
      'The Two-Way partner reads when to cover.'),
  RoleCombo(_ofd, _brd, _good, 'Attack with a bodyguard',
      'The Bruiser clears the way and guards the crease.'),
  RoleCombo(_dfd, _pmd, .03, 'Stop it, start it',
      'One breaks up attacks, the other launches the reply.'),
  RoleCombo(_dfd, _twd, _friction, 'Nobody attacks',
      'Neither pushes the puck up, so the unit stays on its heels.'),
  RoleCombo(_dfd, _brd, _friction, 'Stuck in their end',
      'Neither can carry or pass the puck out.'),
  RoleCombo(_pmd, _twd, _good, 'Smooth breakouts',
      'Two players who can make the first pass.'),
  RoleCombo(_pmd, _brd, _friction, 'Exposed outlet',
      'The Bruiser leaves the puck mover to handle pressure alone.'),
  RoleCombo(_twd, _brd, _friction, 'Slow to turn',
      'Quick forwards get around them.'),
];

/// A goalie style behind a kind of defenseman. This changes the chance that
/// shots go in while that defenseman is on the ice.
class GoalieFit {
  const GoalieFit(this.goalie, this.defense, this.value, this.why);
  final Role goalie;
  final Role defense;
  final double value;
  final String why;

  String get strength => effectStrength(value);
}

const _rfx = Role.reflexG;
const _pos = Role.positioningG;
const _hyb = Role.hybridG;

const goalieFits = [
  GoalieFit(_rfx, _ofd, _minor,
      'Quick reactions bail out the odd-man rushes this defenseman allows.'),
  GoalieFit(_rfx, _dfd, _good,
      'The defenseman clears the rebounds a reflex goalie gives up.'),
  GoalieFit(_rfx, _pmd, _minor, 'Loose rebounds leave the zone quickly.'),
  GoalieFit(_rfx, _twd, _minor, 'Sound cover around a lively goalie.'),
  GoalieFit(_rfx, _brd, _friction,
      'Scrambles after big hits leave the goalie improvising too often.'),
  GoalieFit(_pos, _ofd, _clash,
      'Rushes the other way pull a positioning goalie out of shape.'),
  GoalieFit(_pos, _dfd, _good,
      'Predictable lanes let the goalie set up early.'),
  GoalieFit(_pos, _pmd, _friction,
      'Quick, risky passes can turn into sudden chances against.'),
  GoalieFit(_pos, _twd, _good, 'Both read the play the same way.'),
  GoalieFit(_pos, _brd, _minor, 'The crease stays clear for sightlines.'),
  GoalieFit(_hyb, _ofd, _friction, 'Extra rushes against test any style.'),
  GoalieFit(_hyb, _dfd, _minor, 'A dependable wall in front.'),
  GoalieFit(_hyb, _pmd, _good,
      'Controlled rebounds go straight to a defenseman who can move them.'),
  GoalieFit(_hyb, _twd, _minor, 'Calm, tidy defending.'),
  GoalieFit(_hyb, _brd, _minor, 'A protected crease helps rebound control.'),
];
