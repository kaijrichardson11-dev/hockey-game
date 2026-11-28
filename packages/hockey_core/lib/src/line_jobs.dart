/// What each forward line and defense pair is for. A group is judged on how
/// its roles pair up and also on how well it does this job, so the same three
/// players can be a good first line and a poor fourth. These preferences shape
/// both the line fit score and how the group plays.
library;

import 'models/player.dart';

/// One forward line (0 to 2) or defense pair (0 to 2).
class LineSlot {
  const LineSlot.forwards(this.index) : defense = false;
  const LineSlot.pair(this.index) : defense = true;

  final bool defense;
  final int index;

  LineJob get job => defense ? pairJobs[index] : forwardJobs[index];

  @override
  bool operator ==(Object other) =>
      other is LineSlot && other.defense == defense && other.index == index;

  @override
  int get hashCode => Object.hash(defense, index);
}

class LineJob {
  const LineJob(this.strength, this.likes, this.needs);

  /// How much the job matters: 1 for the first and last lines, less for the one
  /// in between.
  final double strength;

  /// How well each role suits the job, from -1 to 1.
  final Map<Role, double> likes;

  /// Kinds of player the group wants. It gains for each it has and loses for
  /// each it lacks.
  final List<Set<Role>> needs;
}

const _creators = {Role.playmaker, Role.speedster};
const _finishers = {Role.sharpshooter, Role.powerForward, Role.netFront};
const _workers = {Role.grinder, Role.defensiveForward, Role.twoWay};
const _muscle = {Role.grinder, Role.enforcer, Role.powerForward};

const forwardJobs = [
  // First line: score. Someone to create, someone to finish.
  LineJob(1, {
    Role.playmaker: 1,
    Role.powerForward: .9,
    Role.sharpshooter: .8,
    Role.netFront: .35,
    Role.speedster: .3,
    Role.twoWay: 0,
    Role.defensiveForward: -.5,
    Role.grinder: -.7,
    Role.enforcer: -1,
  }, [_creators, _finishers]),
  // Second line: both ways. Some pace, some checking, someone to set up.
  LineJob(.55, {
    Role.twoWay: 1,
    Role.speedster: .8,
    Role.defensiveForward: .6,
    Role.netFront: .6,
    Role.powerForward: .6,
    Role.playmaker: .4,
    Role.sharpshooter: .3,
    Role.grinder: .2,
    Role.enforcer: -.8,
  }, [_creators, _workers]),
  // Third line: energy and muscle.
  LineJob(1, {
    Role.grinder: 1,
    Role.defensiveForward: .9,
    Role.enforcer: .8,
    Role.twoWay: .35,
    Role.powerForward: .2,
    Role.speedster: 0,
    Role.netFront: -.4,
    Role.playmaker: -.8,
    Role.sharpshooter: -1,
  }, [_muscle, _workers]),
];

const pairJobs = [
  // Top pair: drive the play, with someone minding the back.
  LineJob(1, {
    Role.offensiveD: .8,
    Role.puckMover: 1,
    Role.defensiveD: .5,
    Role.twoWayD: .4,
    Role.bruiserD: -.3,
    Role.ironManD: .6,
  }, [
    {Role.offensiveD, Role.puckMover},
    {Role.puckMover, Role.defensiveD, Role.ironManD},
  ]),
  // Second pair: steady, with a little of everything.
  LineJob(.55, {
    Role.offensiveD: .3,
    Role.puckMover: .7,
    Role.defensiveD: .8,
    Role.twoWayD: .8,
    Role.bruiserD: .4,
    Role.ironManD: .9,
  }, [
    {Role.puckMover, Role.defensiveD, Role.ironManD, Role.twoWayD},
  ]),
  // Third pair: keep it simple and make it hurt.
  LineJob(1, {
    Role.bruiserD: 1,
    Role.twoWayD: .3,
    Role.ironManD: .4,
    Role.defensiveD: .9,
    Role.puckMover: -.2,
    Role.offensiveD: -.8,
  }, [
    {Role.defensiveD, Role.bruiserD},
  ]),
];

const _perPlayer = .034;
const _perNeed = .024;

/// What [roles], the players in [slot], gain or lose from its job. Only the
/// roles that belong in the slot are counted.
double lineJobScore(LineSlot slot, Iterable<Role> roles) {
  final group = [
    for (final r in roles)
      if ((slot.defense ? Role.defense : Role.forwards).contains(r)) r
  ];
  if (group.isEmpty) return 0;
  final job = slot.job;
  var score = 0.0;
  for (final r in group) {
    score += (job.likes[r] ?? 0) * _perPlayer;
  }
  // Two needs cannot be met by one player.
  final spare = [...group];
  for (final need in job.needs) {
    final at = spare.indexWhere(need.contains);
    if (at < 0) {
      score -= _perNeed;
    } else {
      score += _perNeed;
      spare.removeAt(at);
    }
  }
  return score * job.strength;
}
