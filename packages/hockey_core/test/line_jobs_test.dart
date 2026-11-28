// Each line and pair has a job of its own.
import 'package:hockey_core/hockey_core.dart';
import 'package:test/test.dart';

const forwardSlots = [
  LineSlot.forwards(0),
  LineSlot.forwards(1),
  LineSlot.forwards(2),
];
const pairSlots = [LineSlot.pair(0), LineSlot.pair(1), LineSlot.pair(2)];

Iterable<List<Role>> groups(List<Role> pool, int size) sync* {
  if (size == 0) {
    yield [];
    return;
  }
  for (final role in pool) {
    for (final rest in groups(pool, size - 1)) {
      yield [role, ...rest];
    }
  }
}

int rate(List<Role> roles, LineSlot slot) =>
    synergyFor(roles, slot: slot).rating;

void main() {
  test('every line can score highly, but not by chance', () {
    for (final slot in [...forwardSlots, ...pairSlots]) {
      final all = groups(slot.defense ? Role.defense : Role.forwards,
              slot.defense ? 2 : 3)
          .toList();
      final high = all.where((g) => rate(g, slot) >= 7).length / all.length;
      expect(high, inInclusiveRange(.05, .25),
          reason: 'defense ${slot.defense}, line ${slot.index + 1}');
      expect(all.any((g) => rate(g, slot) == 10), isTrue);
    }
  });

  test('any kind of forward can be part of a good group on some line', () {
    for (final role in Role.forwards) {
      var best = 0;
      for (final slot in forwardSlots) {
        for (final others in groups(Role.forwards, 2)) {
          final rating = rate([role, ...others], slot);
          if (rating > best) best = rating;
        }
      }
      expect(best, greaterThanOrEqualTo(8), reason: role.label);
    }
  });

  test('the same trio suits some lines better than others', () {
    const scorers = [Role.playmaker, Role.powerForward, Role.sharpshooter];
    const grinders = [Role.grinder, Role.enforcer, Role.defensiveForward];
    expect(rate(scorers, const LineSlot.forwards(0)),
        greaterThan(rate(scorers, const LineSlot.forwards(2)) + 2));
    expect(rate(grinders, const LineSlot.forwards(2)),
        greaterThan(rate(grinders, const LineSlot.forwards(0)) + 2));
    const rough = [Role.bruiserD, Role.defensiveD];
    expect(lineJobScore(const LineSlot.pair(2), rough),
        greaterThan(lineJobScore(const LineSlot.pair(0), rough)));
  });

  test('the middle line is less particular than the first and third', () {
    double spread(LineSlot slot) {
      final scores = [
        for (final g in groups(Role.forwards, 3)) lineJobScore(slot, g)
      ]..sort();
      return scores.last - scores.first;
    }

    for (final middle in [1]) {
      for (final end in [0, 2]) {
        expect(spread(forwardSlots[middle]),
            lessThan(spread(forwardSlots[end]) * .75));
      }
    }
  });

  test('a line wants a mix', () {
    // Someone to create and someone to finish beats finishers alone.
    expect(
        lineJobScore(const LineSlot.forwards(0),
            [Role.playmaker, Role.sharpshooter, Role.twoWay]),
        greaterThan(lineJobScore(const LineSlot.forwards(0),
            [Role.sharpshooter, Role.sharpshooter, Role.powerForward])));
  });
}
