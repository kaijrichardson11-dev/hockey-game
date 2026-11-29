/// Client-safe surface: everything the app may use. It holds no simulation, no
/// world secret and no hidden ratings. The server imports `engine.dart`.
library;

export 'src/client/league_view.dart';
export 'src/client/team_profile.dart';
// Only the version number: the app shows it next to the server's.
export 'src/league/league.dart' show engineVersion;
export 'src/match_data.dart';
export 'src/models/contract.dart';
export 'src/models/history.dart';
export 'src/models/identity.dart';
export 'src/models/operations.dart';
export 'src/models/player.dart';
export 'src/models/review.dart';

export 'src/models/scouting.dart';
export 'src/models/team.dart';
export 'src/models/trade.dart';
export 'src/role_guide.dart';
export 'src/rules.dart';
export 'src/sim/events.dart';
export 'src/synergy.dart';
