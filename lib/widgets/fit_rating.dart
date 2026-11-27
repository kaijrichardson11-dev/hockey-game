import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

Color ratingColor(int rating) => rating >= 7
    ? const Color(0xFF66BB6A)
    : rating >= 5
        ? const Color(0xFFB0BEC5)
        : rating >= 3
            ? const Color(0xFFFFA726)
            : const Color(0xFFEF5350);

/// The fit of a group of your own players, whose traits you know.
Synergy fitFor(List<Player> unit) => synergyFor(unit.map((p) => p.role),
    teamPlayers:
        unit.where((p) => p.traits.contains(Trait.teamPlayer)).length);
