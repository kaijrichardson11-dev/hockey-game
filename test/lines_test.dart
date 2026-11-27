// The drag-and-drop rules, without any screen.
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/engine.dart';
import 'package:hockey_dynasty/screens/lines_editor.dart';

void main() {
  final league = League.create(secret: 'lines');
  final team = league.team('t0');
  GamePlan fresh() => team.plan.copy();

  Dragged from(GamePlan plan, Slot slot) => Dragged(slot.playerIn(plan), slot);

  String benched(GamePlan plan, bool Function(Player) fits) => team.roster
      .firstWhere((p) =>
          fits(p) &&
          !plan.forwardLines.any((l) => l.contains(p.id)) &&
          !plan.defensePairs.any((l) => l.contains(p.id)) &&
          !plan.goalies.contains(p.id))
      .id;

  const first = Slot(SlotGroup.forwards, 0, 0);
  const last = Slot(SlotGroup.forwards, 3, 2);

  test('dragging between lines swaps the two players', () {
    final plan = fresh();
    final a = first.playerIn(plan), b = last.playerIn(plan);
    applyDrop(plan, from(plan, first), last);
    expect((first.playerIn(plan), last.playerIn(plan)), (b, a));
    expect(validatePlan(team, plan), isNull);
  });

  test('a substitute takes the place of the player they are dropped on', () {
    final plan = fresh();
    final out = first.playerIn(plan);
    final sub = benched(plan, (p) => p.position.isForward);
    applyDrop(plan, Dragged(sub), first);
    expect(first.playerIn(plan), sub);
    expect(plan.forwardLines.any((l) => l.contains(out)), isFalse);
    expect(validatePlan(team, plan), isNull);
  });

  test('a player can move into a spot left empty', () {
    final plan = fresh();
    final a = first.playerIn(plan);
    plan.forwardLines[3][2] = '';
    applyDrop(plan, from(plan, first), last);
    expect((first.playerIn(plan), last.playerIn(plan)), ('', a));
  });

  test('players only go where their position can play', () {
    final plan = fresh();
    const pair = Slot(SlotGroup.defense, 0, 0);
    const net = Slot(SlotGroup.goalies, 0, 0);
    expect(canDrop(team, plan, from(plan, first), pair), isFalse);
    expect(canDrop(team, plan, from(plan, first), net), isFalse);
    expect(canDrop(team, plan, from(plan, pair), first), isFalse);
    expect(canDrop(team, plan, from(plan, net), pair), isFalse);
    expect(canDrop(team, plan, from(plan, first), first), isFalse);
    expect(canDrop(team, plan, from(plan, first), last), isTrue);
  });

  test('special teams never list a player twice in one unit', () {
    final slots = [
      for (final group in [SlotGroup.powerPlay, SlotGroup.penaltyKill])
        for (var row = 0; row < 2; row++)
          for (var col = 0; col < group.of(fresh())[row].length; col++)
            Slot(group, row, col)
    ];
    final skaters =
        team.roster.where((p) => p.position != Position.g).toList();
    // Every drag the screen allows, from another unit or from the bench.
    for (final target in slots) {
      for (final drag in [
        for (final s in slots) from(fresh(), s),
        for (final p in skaters) Dragged(p.id),
      ]) {
        final plan = fresh();
        if (!canDrop(team, plan, drag, target)) continue;
        applyDrop(plan, drag, target);
        expect(target.playerIn(plan), drag.playerId);
        expect(validatePlan(team, plan), isNull,
            reason: '${drag.from?.group} to ${target.group}');
      }
    }
  });
}
