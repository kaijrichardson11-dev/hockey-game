/// Staff, facilities and the yearly budget that pays for them. Salaries are
/// covered separately, under the salary cap. Money is in thousands.
library;

import 'player.dart';

const maxStars = 5;

/// How many roles a club can say it needs at once.
const maxTeamNeeds = 4;
const maxFacilityLevel = 5;

/// What every club gets each year, before anything it has earned.
const baseAllowance = 6000;

/// The most a top regular season finish adds to next year's budget, what each
/// playoff series won adds, and what the title adds.
const finishBonus = 1200;
const seriesBonus = 300;
const titleBonus = 500;

/// What each arena level above the first adds to next year's budget.
const arenaBonusPerLevel = 300;

/// A new league's budget pays for three staff of up to three stars, but a four
/// star in any job leaves too little to fill the other two.
enum StaffRole {
  coach('Head coach', 'A very small boost to every player in a game.',
      [500, 1100, 2100, 5400, 8000]),
  trainer('Trainer', 'Players recover more between games.',
      [350, 750, 1500, 5200, 7500]),
  doctor('Team doctor', 'Fewer injuries, and some heal a game sooner.',
      [350, 750, 1500, 5200, 7500]);

  const StaffRole(this.label, this.description, this._wages);
  final String label;
  final String description;
  final List<int> _wages;

  /// A year's pay for someone rated [stars].
  int wage(int stars) => _wages[stars - 1];
}

enum Facility {
  arena('Arena', 'Adds to next year\'s budget.'),
  training('Training centre',
      'Players recover more between games and improve a little faster.'),
  medical('Medical centre', 'Fewer injuries.');

  const Facility(this.label, this.description);
  final String label;
  final String description;
}

/// The price of going from [level] to the next one.
int upgradeCost(int level) => const [2000, 3000, 4500, 6000][level - 1];

class StaffMember {
  const StaffMember(this.id, this.name, this.role, this.stars);
  final String id;
  final String name;
  final StaffRole role;

  /// 1 to [maxStars].
  final int stars;

  int get wage => role.wage(stars);

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'role': role.name, 'stars': stars};

  static StaffMember fromJson(Map<String, dynamic> j) => StaffMember(
      j['id'] as String,
      j['name'] as String,
      StaffRole.values.byName(j['role'] as String),
      j['stars'] as int);
}

/// How many scouts a club can hire from in a year.
const scoutsOffered = 8;

/// Looks a club asks for on one player with "scout now".
const scoutNowLooks = 2;

/// The most scouts a club may employ at once.
const maxScouts = 5;

/// A year's pay for a scout rated [stars].
int scoutWage(int stars) => const [250, 450, 800, 1600, 2800][stars - 1];

/// What a scout has been told to do.
enum ScoutTask {
  prospects('Prospects', 'Watches the minor leagues for the draft.'),
  ownTeam('Our players', 'Pins down your own players and who is improving.'),
  league('Other teams',
      'Watches rival players, the roles you need first, and finds trade targets.');

  const ScoutTask(this.label, this.description);
  final String label;
  final String description;
}

/// Looks a club asked for on one player, owed by one scout. They are taken in
/// the next game, as far as that scout has room for them.
class FocusLook {
  FocusLook(this.playerId, this.scoutId, this.looks);
  final String playerId;
  final String scoutId;
  int looks;

  List<Object> toJson() => [playerId, scoutId, looks];

  static FocusLook fromJson(Object? json) {
    final v = json as List;
    return FocusLook(v[0] as String, v[1] as String, v[2] as int);
  }
}

class Scout {
  Scout(this.id, this.name, this.stars, [this.task = ScoutTask.prospects]);
  final String id;
  final String name;

  /// 1 to [maxStars]. Better scouts watch more players and judge them more
  /// closely.
  final int stars;

  ScoutTask task;

  int get wage => scoutWage(stars);

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'stars': stars, 'task': task.name};

  static Scout fromJson(Map<String, dynamic> j) => Scout(
      j['id'] as String,
      j['name'] as String,
      j['stars'] as int,
      // Scouts used to be sent to one minor league.
      ScoutTask.values.asNameMap()[j['task']] ?? ScoutTask.prospects);
}

/// One club's staff, buildings and budget. Private to the club.
class Operations {
  /// This year's budget.
  int allowance = baseAllowance;

  final Map<Facility, int> levels = {for (final f in Facility.values) f: 1};
  final Map<StaffRole, StaffMember> staff = {};
  final List<Scout> scouts = [];

  /// The ids of staff and scouts whose year is up. Each has to be re-signed
  /// before the season starts, or they leave.
  final Set<String> expiring = {};

  /// Looks asked for on particular players, for the next game.
  final List<FocusLook> focus = [];

  /// Players to look at first in the next game, by any scout.
  final Set<String> priorities = {};

  /// Roles the club wants to add. Scouts look at players in these roles first,
  /// and trade targets are players who fill them.
  final Set<Role> needs = {};

  // What has been spent from this year's budget.
  int wagesSpent = 0;
  int upgradeSpent = 0;

  /// Money traded in (positive) or out (negative) this year, in trades.
  int cashNet = 0;

  int get spent => wagesSpent + upgradeSpent;

  /// What is still unspent. It does not carry over.
  int get left => allowance + cashNet - spent;

  int level(Facility f) => levels[f]!;
  int stars(StaffRole r) => staff[r]?.stars ?? 0;

  // -------------------------------------------------------- what it all does

  /// Extra condition each player recovers between games.
  double get recoveryBonus =>
      stars(StaffRole.trainer) * .6 + (level(Facility.training) - 1) * .6;

  /// Multiplies the chance of an injury.
  double get injuryRisk =>
      1 -
      stars(StaffRole.doctor) * .03 -
      (level(Facility.medical) - 1) * .03;

  /// Chance that an injury costs one game fewer.
  double get quickHealing => stars(StaffRole.doctor) * .06;

  /// Added to every player's ability during a game, as a share of it.
  double get coachBoost => stars(StaffRole.coach) * .002;

  Map<String, dynamic> toJson() => {
        'allowance': allowance,
        'levels': {for (final e in levels.entries) e.key.name: e.value},
        'staff': [for (final s in staff.values) s.toJson()],
        'scouts': [for (final s in scouts) s.toJson()],
        if (expiring.isNotEmpty) 'expiring': expiring.toList(),
        'focus': [for (final f in focus) f.toJson()],
        'priorities': priorities.toList(),
        'needs': [for (final r in needs) r.name],
        'spent': [wagesSpent, upgradeSpent],
        'cash': cashNet,
      };

  static Operations fromJson(Map<String, dynamic> j) {
    final spent = (j['spent'] as List).cast<int>();
    final ops = Operations()
      ..allowance = j['allowance'] as int
      ..wagesSpent = spent[0]
      // Older saves also list facility upkeep, before the upgrades, which are
      // always last.
      ..upgradeSpent = spent.last
      ..cashNet = j['cash'] as int? ?? 0;
    for (final e in (j['levels'] as Map).entries) {
      ops.levels[Facility.values.byName(e.key as String)] = e.value as int;
    }
    for (final raw in j['staff'] as List) {
      final member = StaffMember.fromJson((raw as Map).cast());
      ops.staff[member.role] = member;
    }
    for (final raw in (j['scouts'] as List?) ?? const []) {
      ops.scouts.add(Scout.fromJson((raw as Map).cast()));
    }
    for (final raw in (j['expiring'] as List?) ?? const []) {
      ops.expiring.add(raw as String);
    }
    for (final raw in (j['focus'] as List?) ?? const []) {
      ops.focus.add(FocusLook.fromJson(raw));
    }
    for (final raw in (j['priorities'] as List?) ?? const []) {
      ops.priorities.add(raw as String);
    }
    for (final raw in (j['needs'] as List?) ?? const []) {
      ops.needs.add(Role.values.byName(raw as String));
    }
    return ops;
  }
}

/// Next year's budget for a club that finished [rank]th (1 is best) of
/// [teamCount] in the regular season and then won [seriesWon] playoff series.
int nextAllowance({
  required int rank,
  required int teamCount,
  required int seriesWon,
  required bool champion,
  required int arenaLevel,
}) {
  final finish =
      (finishBonus * (teamCount - rank) / (teamCount - 1) / 25).round() * 25;
  return baseAllowance +
      finish +
      seriesWon * seriesBonus +
      (champion ? titleBonus : 0) +
      (arenaLevel - 1) * arenaBonusPerLevel;
}
