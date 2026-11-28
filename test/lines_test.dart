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
  const last = Slot(SlotGroup.forwards, 2, 2);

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
    plan.forwardLines[2][2] = '';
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

  test('team roles go to skaters, one letter each', () {
    final plan = fresh();
    expect(plan.roles.keys, containsAll(TeamRole.values));
    final captain = plan.roles[TeamRole.captain]!;
    final assistant = plan.roles[TeamRole.assistant1]!;
    // Giving the captain an assistant's letter swaps the two.
    plan.giveRole(TeamRole.assistant1, captain);
    expect(plan.roles[TeamRole.assistant1], captain);
    expect(plan.roles[TeamRole.captain], assistant);
    expect(validatePlan(team, plan), isNull);
    // The other two jobs may go to someone with a letter.
    plan.giveRole(TeamRole.quarterback, captain);
    expect(validatePlan(team, plan), isNull);
    plan.roles[TeamRole.anchor] =
        team.roster.firstWhere((p) => p.position == Position.g).id;
    expect(validatePlan(team, plan), isNotNull);
  });
}
