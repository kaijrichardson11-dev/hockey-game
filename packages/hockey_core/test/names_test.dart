import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/names.dart';
import 'package:test/test.dart';

void main() {
  group('the name pool', () {
    test('has over a thousand of each, every one different', () {
      for (final list in [firstNames, lastNames]) {
        expect(list.length, greaterThan(1000));
        expect({for (final n in list) n.toLowerCase()}, hasLength(list.length));
      }
    });

    test('names are short enough for the screens, and look like names', () {
      final shape = RegExp(r"^[A-Z][A-Za-z]*([-'][A-Z][A-Za-z]*)*$");
      for (final n in firstNames) {
        expect(n.length, lessThanOrEqualTo(10), reason: n);
        expect(shape.hasMatch(n), isTrue, reason: n);
      }
      for (final n in lastNames) {
        expect(n.length, lessThanOrEqualTo(11), reason: n);
        expect(shape.hasMatch(n), isTrue, reason: n);
      }
    });

    test('leaves out famous players', () {
      for (final n in ['Gretzky', 'Crosby', 'Ovechkin', 'McDavid', 'Orr']) {
        expect(lastNames, isNot(contains(n)));
      }
    });

    test('a new league draws on much of the pool', () {
      final league = League.create(secret: 'names');
      final players = [for (final t in league.teams) ...t.roster];
      final first = {for (final p in players) p.firstName};
      final last = {for (final p in players) p.lastName};
      // 16 clubs of 24: a few hundred players, nearly all with different names.
      expect({for (final p in players) p.name}.length, players.length);
      expect(first.length, greaterThan(200));
      expect(last.length, greaterThan(250));
    });
  });
}
