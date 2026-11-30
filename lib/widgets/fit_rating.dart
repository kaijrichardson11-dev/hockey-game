// Line fit for a group of your own players, and its colour.
import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

Color ratingColor(int rating) => rating >= 7
    ? const Color(0xFF66BB6A)
    : rating >= 5
        ? const Color(0xFFB0BEC5)
        : rating >= 3
            ? const Color(0xFFFFA726)
            : const Color(0xFFEF5350);

/// The fit of a group of your own players, whose traits you know. [slot] is
/// the forward line or defense pair they make up, if they make one.
/// A forward line is listed from left wing to right wing, and loses points for
/// anyone out of position.
Synergy fitFor(List<Player> unit, [LineSlot? slot]) =>
    synergyFor(unit.map((p) => p.role),
        slot: slot,
        duals: [
          for (final p in unit)
            if (p.secondRole != null) (p.role, p.secondRole!)
        ],
        outOfPosition: slot != null && !slot.defense
            ? playersOutOfPosition([for (final p in unit) p.position])
            : 0,
        teamPlayers:
            unit.where((p) => p.traits.contains(Trait.teamPlayer)).length);
