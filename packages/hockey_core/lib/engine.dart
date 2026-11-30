/// Server-only surface: the authoritative simulation. The app must never import
/// this library. Hidden ratings and the generator are not exported even here.
library;

export 'hockey_core.dart';
export 'src/league/league.dart';
export 'src/league/public_view.dart';
export 'src/lineup.dart' show autoPlan, fillRoles;
export 'src/sim/match.dart'
    show MatchSim, MatchSide, PenaltyState, periodSeconds;
export 'src/updates.dart' show latestGameUpdate;
