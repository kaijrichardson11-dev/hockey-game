// Players with a second skill: rare, from their own group, and able to lift a
// line past 10.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/codec.dart';
import 'package:hockey_core/src/generator.dart';
import 'package:test/test.dart';

void main() {
  final league = generateLeague('two-skill', 16);
  final skaters = [
    for (final t in league.teams)
      for (final p in t.roster)
        if (p.position != Position.g) p
  ];

  test('about one skater in twenty-five has a second skill', () {
    final dual = skaters.where((p) => p.secondRole != null).length;
    final share = dual / skaters.length;
    expect(share, inInclusiveRange(0.01, 0.08), reason: '$dual dual skaters');
  });

  test('a second skill comes from the same group and is never the same role',
      () {
    for (final p in skaters) {
      final second = p.secondRole;
      if (second == null) continue;
      expect(second, isNot(p.role), reason: p.name);
      final group = p.position.isForward ? Role.forwards : Role.defense;
      expect(group, contains(second), reason: p.name);
    }
  });

  test('a two-skill player keeps the second skill through a save', () {
    final dual = skaters.firstWhere((p) => p.secondRole != null);
    final loaded = playerFromJson(
        jsonDecode(jsonEncode(playerToJson(dual, private: true)))
            as Map<String, dynamic>);
    expect(loaded.secondRole, dual.secondRole);
    final plain = skaters.firstWhere((p) => p.secondRole == null);
    expect(playerFromJson(playerToJson(plain, private: false)).secondRole,
        isNull);
  });

  test('a line with a two-skill player can reach 11, and single roles cannot',
      () {
    const slot = LineSlot.forwards(0);
    var singleMax = 0;
    var dualMax = 0;
    for (final a in Role.forwards) {
      for (final b in Role.forwards) {
        for (final c in Role.forwards) {
          final trio = [a, b, c];
          singleMax = [
            singleMax,
            synergyFor(trio, slot: slot).rating,
          ].reduce((x, y) => x > y ? x : y);
          // Any one of the three may also have a second skill.
          for (final second in Role.forwards) {
            for (final primary in trio) {
              if (second == primary) continue;
              final rating = synergyFor(trio,
                      slot: slot, duals: [(primary, second)])
                  .rating;
              expect(rating, lessThanOrEqualTo(11));
              dualMax = [dualMax, rating].reduce((x, y) => x > y ? x : y);
            }
          }
        }
      }
    }
    expect(singleMax, lessThanOrEqualTo(10));
    expect(dualMax, 11);
  });

  test('a two-skill line rates no lower than the same line without the skill',
      () {
    const slot = LineSlot.forwards(0);
    for (final a in Role.forwards) {
      for (final b in Role.forwards) {
        final trio = [a, b, Role.grinder];
        final plain = synergyFor(trio, slot: slot).score;
        final dual = synergyFor(trio, slot: slot, duals: [(a, Role.playmaker)])
            .score;
        expect(dual, greaterThanOrEqualTo(plain - 1e-9));
      }
    }
  });
}
