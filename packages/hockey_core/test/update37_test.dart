// Update 37: pricier staff signed a year at a time, players who choose to move
// on, new clubs that start on the bench, and computer clubs that go by their
// scouts.
import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

/// Moves time on until [done], a step or a few minutes at a time.
void until(League league, bool Function() done) {
  for (var step = 0; !done(); step++) {
    if (step > 3000) fail('the league never got there');
    final next = league.nextStartMs;
    league.advanceTo(next == null || next < league.worldMs
        ? league.worldMs + 5 * minute
        : next + 5 * minute);
  }
}

void main() {
  test('a first budget stretches to three star staff, but no further', () {
    final coach = StaffRole.coach, trainer = StaffRole.trainer;
    final doctor = StaffRole.doctor;
    expect(coach.wage(3) + trainer.wage(3) + doctor.wage(3),
        lessThanOrEqualTo(baseAllowance));
    // A four star in any job leaves too little for the other two.
    for (final star in StaffRole.values) {
      final others = [
        for (final role in StaffRole.values)
          if (role != star) role.wage(1)
      ];
      expect(star.wage(4) + others.fold(0, (a, b) => a + b),
          greaterThan(baseAllowance),
          reason: star.label);
    }
  });

  test('staff and scouts have to be signed again, or they leave', () {
    final league = League.create(secret: 'resign')..claim('t0');
    final ops = league.team('t0').operations;
    final coach = league
        .candidatesFor('t0')
        .where((m) => m.role == StaffRole.coach && m.stars <= 3)
        .first;
    league.hire('t0', coach.id);
    final scouts = [...league.scoutsFor('t0')]
      ..sort((a, b) => a.wage.compareTo(b.wage));
    league.hireScout('t0', scouts.first.id);
    until(league, () => league.phase == SeasonPhase.freeAgency);
    // Some staff leave on their own each summer; whoever stays is out of
    // contract and unpaid until re-signed.
    expect(ops.expiring, contains(scouts.first.id));
    expect(ops.wagesSpent, 0);
    final stayed = ops.staff[StaffRole.coach]?.id == coach.id;
    if (stayed) {
      league.resignStaff('t0', coach.id);
      expect(ops.wagesSpent, coach.wage);
      expect(ops.expiring, isNot(contains(coach.id)));
    }
    until(league, () => league.phase == SeasonPhase.regular);
    // The scout was not re-signed.
    expect(ops.scouts, isEmpty);
    expect(ops.staff[StaffRole.coach]?.id == coach.id, stayed);
    expect(ops.expiring, isEmpty);
  });

  test('a player or two at every club choose to move on', () {
    final league = League.create(secret: 'moving')..claim('t0');
    for (final t in league.teams) {
      final unsigned = [
        for (final p in t.roster)
          if (p.contract.unsigned) p
      ];
      final moving = [
        for (final p in t.roster)
          if (p.contract.movingOn) p
      ];
      expect(moving.length, unsigned.isEmpty ? 0 : inInclusiveRange(1, 2),
          reason: t.name);
      expect(moving.every((p) => p.contract.unsigned), isTrue);
    }
    final mine = league.team('t0');
    final leaver = mine.roster.firstWhere((p) => p.contract.movingOn);
    expect(
        () => league.offerContract(
            't0', leaver.id, const ContractTerms(5000, 3)),
        throwsA(isA<ArgumentError>()));
    expect(league.newsFor('t0').any((n) => n.text.contains('will not re-sign')),
        isTrue);
    until(league, () => league.phase == SeasonPhase.freeAgency);
    expect(mine.maybePlayer(leaver.id), isNull);
    final free =
        league.freeAgents.where((p) => p.id == leaver.id).firstOrNull;
    // Unless they retired, they are on the market, and not for their old club.
    if (free != null) {
      expect(free.movedOnFrom, 't0');
      expect(
          () => league.placeBid('t0', free.id, const ContractTerms(5000, 3)),
          throwsA(isA<ArgumentError>()));
    }
  });

  test('a new manager starts with nobody on the lines', () {
    final league = League.create(secret: 'bench')..claim('t0');
    final club = league.team('t0');
    expect(club.linesChosen, isFalse);
    // Changing tactics does not count as putting the lines together.
    final tactics = club.plan.copy()..tactics.pressure = 4;
    league.submitPlan('t0', tactics);
    expect(club.linesChosen, isFalse);
    league.submitPlan('t0', club.plan.copy(), lines: true);
    expect(club.linesChosen, isTrue);
  });

  test('computer clubs judge their players by their own scouts', () {
    final league = League.create(secret: 'scouting-bots');
    var different = 0, all = 0;
    for (final t in league.teams) {
      final scouts = t.operations.scouts;
      expect(scouts.map((s) => s.task), contains(ScoutTask.ownTeam),
          reason: t.name);
      // They pay for them like anyone else.
      expect(t.operations.wagesSpent,
          greaterThanOrEqualTo(
              scouts.fold<int>(0, (sum, s) => sum + s.wage)));
      expect(t.operations.left, greaterThanOrEqualTo(0));
      for (final p in t.roster) {
        expect(p.report, isNotNull, reason: '${t.name}: ${p.name}');
        expect(p.rank, p.report!.mid);
        all++;
        if (p.rank != p.overall) different++;
      }
    }
    // Their view is often wrong.
    expect(different, greaterThan(all ~/ 4));
  });
}
