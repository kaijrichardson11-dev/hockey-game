/// What came in each game update. The first time the server runs an update, every
/// manager's inbox gets its title and changes once.
///
/// To announce an update: add an entry with the next id to the end of
/// [gameUpdates], and keep each change to one short line.
library;

class GameUpdate {
  const GameUpdate(this.id, this.title, this.changes);

  /// Counts up with each update. The server stores the last one it announced.
  final int id;
  final String title;

  /// One short line per change, shown as bullets in the inbox.
  final List<String> changes;
}

const gameUpdates = [
  GameUpdate(18, 'Update 18: scouting and roles', [
    'Scout now gives two looks at a player in the next game. Priority puts '
        'a player first in line.',
    'The Bruiser is now the Enforcer Defenseman, and it is better. The '
        'Two-Way Defenseman is back.',
    'Goalies have a role badge like the skaters.',
  ]),
  GameUpdate(19, 'Update 19: skills, fitness and stats', [
    'A few players have a second skill. They are rare, and their lines can '
        'reach 11/10.',
    'Each game a few skaters tire much faster or slower, so the bench matters '
        'sooner.',
    'The leaders page is redone, with more stats and team stats.',
    'Tap a club for its roster and your scouts\' view of it. Tap a heading to '
        'sort any table.',
  ]),
  GameUpdate(20, 'Update 20: trade money, settings and live score', [
    'Trades can include money, from either side. Your budget pays for what '
        'you send.',
    'The trades screen is laid out more clearly.',
    'The live score sits in the top bar, beside the inbox.',
    'New settings: text size, live score on or off, and confirming trades '
        'before they go out.',
  ]),
  GameUpdate(21, 'Update 21: lines, needs and retirement', [
    'Set lines for just the next game from the game plan. The usual lines '
        'come back afterwards.',
    'A scout watches one player for each star, so a five-star scout looks at '
        'five a game.',
    'Pick up to four roles your team needs. Scouts look at those players '
        'first.',
    'Trade targets are unhappy players and bargains, in the roles you need.',
    'Players can retire when their contract runs out, mostly from their '
        'mid-thirties.',
    'Happy players ask for less money. Very unhappy players ask to be traded.',
  ]),
  GameUpdate(22, 'Update 22: goalie scouting and easier trades', [
    'Goalie is one of the roles you can pick as a need. Scouts then look at '
        'goalies first, and goalies are trade targets.',
    'Every club fits on the trade screen at once, with no scrolling.',
    'The live scoreboard sits in the middle of the screen.',
    'Tap a club\'s name anywhere to open its roster.',
  ]),
  GameUpdate(23, 'Update 23: the Team Builder and smarter trades', [
    'Build your team instead of choosing one: pick a city and a mascot. Each '
        'name, code, colour and emblem belongs to one club, first come first '
        'served.',
    'Every mascot has its own emblem, and its colours come from the emblem.',
    'Computer clubs value money and draft picks more. A first round pick is '
        'worth about a 70 to 90 rated player.',
    'Computer clubs judge trades by their own scouts. Players they have not '
        'watched are judged by their contracts.',
  ]),
];

/// Worlds saved before notices existed have not been told about any update
/// after this one, so they are told about the rest.
const unnoticedUpdates = 17;

/// The newest update id.
int get latestGameUpdate => gameUpdates.last.id;
