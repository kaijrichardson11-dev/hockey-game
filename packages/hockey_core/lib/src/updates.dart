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
  GameUpdate(24, 'Update 24: the cap, prospects and staff', [
    'The salary cap is \$104M. Salaries grew with it: the smallest stay about '
        'where they were, and the biggest grew the most.',
    'Each club gains three prospects as a season begins. Most are far off, '
        'but some could become stars.',
    'Cutting a player: you pick one of your prospects in the same position to '
        'take the spot. With none left, a really poor free player does.',
    'Some of your staff leave each season, between one in ten and four in ten.',
    'Before each season, your inbox gets a projection: where your lineup '
        'rates against the league, and what changed in the offseason.',
  ]),
  GameUpdate(25, 'Update 25: two skills, scouting and reviews', [
    'Two-skill players show both of their roles everywhere, not just the '
        'first.',
    'Each look a scout takes narrows what the club is told about a player.',
    'Game reviews say what decided the game, and name who to change.',
    'Each season\'s new prospects are a little better.',
    'The live score is centred in the top bar.',
    'The coaches\' lines button is gone from the lines screen.',
  ]),
  GameUpdate(26, 'Update 26: the draft room, bigger trades and sharper reviews', [
    'The draft tab shows how many picks you have and the order of every pick. '
        'It no longer lists prospects.',
    'The live draft is redone: a clock card for the club on the clock, the '
        'latest picks, and a card for each prospect.',
    'Trades can move up to five players and picks each way.',
    'Draft classes start with a few players in the 70s and 80s. Most of the '
        'last round is in the 50s.',
    'Game reviews name who to change: a line or pair to swap, a goalie to '
        'start, or a centre who lost the faceoffs.',
    'Debug tools can start a mock draft, with every club picking each round.',
  ]),
  GameUpdate(27, 'Update 27: injuries, awards and club history', [
    'The dashboard has an injury report: who is hurt, and how many games each '
        'will miss.',
    'Each season ends with awards: scoring champion, most valuable player, best '
        'defenseman, rookie of the year and top goalie.',
    'A player who wins an award, or scores 200 points in a career, joins the '
        'hall of fame when they retires.',
    'Every club\'s page has its franchise history, and the League tab has the '
        'awards, the hall of fame and records.',
    'The Team Builder crests are redrawn.',
    'Asking another club for money in a trade is no longer refused by mistake.',
  ]),
  GameUpdate(28, 'Update 28: club codes', [
    'A club\'s three letter code now comes from its city and its mascot: the '
        'first letter of the city, then the first two letters of the mascot\'s '
        'code. Dusktown Maples would be DMP.',
    'A code that another club already uses is refused when you build your club.',
  ]),
  GameUpdate(29, 'Update 29: power rankings, the playoff race and club trades', [
    'The World tab ranks clubs by how they have played: who they beat, goals, '
        'roster strength and recent form. It is not just the table.',
    'The standings show when a club has clinched a playoff spot or been '
        'eliminated, and each club\'s last five games.',
    'Computer clubs trade players with each other, and now and then offer you '
        'a trade. Each club aims for one to three a season.',
    'The training and medical centres no longer cost upkeep. Upgrades still '
        'cost money.',
    'The pool of player names is bigger.',
  ]),
  GameUpdate(30, 'Update 30: starting draft, trade targets and the MVP', [
    'A new league begins with a draft before its first season: twice the usual '
        'prospects, and two picks a round for every club, in a random order.',
    'Before that draft, each club\'s scouts know two minor leagues well, two '
        'okay and two badly.',
    'Computer clubs draft by what their scouts have reported, not by the true '
        'ratings.',
    'Trade targets appear after one look at a player: an unhappy player, one '
        'short of ice time, or one paid well shows up.',
    'The most valuable player is the skater with the most assists.',
    'The leaders page shows the top ten in each category, three across.',
  ]),
  GameUpdate(31, 'Update 31: a steeper draft, new crests and new colours', [
    'Good prospects are rarer. Only a handful in each draft are strong, and the '
        'quality falls away quickly after the top picks.',
    'The Team Builder crests are redrawn to match the original clubs\' logos, '
        'with gold detail.',
    'Each Team Builder club has the colour of its emblem. A club built before '
        'this update takes its new colour too.',
  ]),
  GameUpdate(32, 'Update 32: two divisions and a division schedule', [
    'The clubs are split into an East and a West division of eight. The split '
        'is drawn again every season.',
    'The top three clubs in each division make the playoffs, and so do the two '
        'best records of the rest.',
    'A new league plays 22 games: each club plays the clubs in its own division '
        'twice, and the clubs in the other division once. Leagues already under '
        'way keep their schedule.',
  ]),
  GameUpdate(33, 'Update 33: open clubs and the mascot pool', [
    'In a new league, clubs start unnamed. Pick a city and a mascot before the '
        'first round, and the clubs nobody built take the mascots nobody picked.',
    'Only mascots with a logo can be chosen. The others show as "No mascot yet".',
    'The old league clubs are out for now, so their names are free.',
    'Changes apply to new leagues only. The current league keeps its clubs.',
  ]),
  GameUpdate(34, 'Update 34: new club logos', [
    'All 32 mascots have new logos. A club built with one shows it now.',
    'In a new league, every mascot can now be chosen.',
    'Clubs with the old league names keep their old logos.',
  ]),
  GameUpdate(35, 'Update 35: starting a league, and a fairer first draft', [
    'A new league waits until every manager presses Start league.',
    'Computer clubs then take cities and mascots at random.',
    'The starting draft is a snake: one pick a round, and each round reverses.',
    'Games and each step between seasons are now 24 hours apart.',
    'Players cut or released in a season join free agency when it ends.',
    'Each trade is now announced once.',
  ]),
  GameUpdate(36, 'Update 36: your club\'s colours', [
    'Your screens now use your mascot\'s own colours. Before, they showed the '
        'colours of one of the old clubs.',
    'Your third and fourth colours now show on headings, tabs, menus, links, '
        'tables and bars.',
    'Eliminated and Clinched are easy to read in the standings. Wins in the '
        'Form column are green.',
    'Fixed: in the offseason, healthy players who had been hurt during the '
        'season showed as injured for many games.',
    'Fixed: the salary cap and budget bars always looked full. The empty part '
        'is now the room you have left.',
  ]),
  GameUpdate(37, 'Update 37: coaching matters more', [
    'Line scores matter much more: good lines now beat just playing your best '
        'players.',
    'Tiredness matters much more. Rest your worn out players.',
    'A new manager starts with everyone on the bench and builds the lines.',
    'Computer clubs go by their own scouts, which they pay for, not by true '
        'ratings. Game reviews no longer give true ratings away.',
    'Staff and scouts cost much more, are signed a year at a time, and budgets '
        'grow more slowly.',
    'Each season one or two players at every club decide to move on. You are '
        'told as it starts, so you can trade them.',
  ]),
  GameUpdate(38, 'Update 38: a trade deadline, and many more names', [
    'Trading now closes after game 17 of 22, about three quarters of the way '
        'through the season, and opens again when the playoffs are over. The '
        'trades screen shows how many games are left.',
    'Offers still waiting at the deadline are called off. Computer clubs make '
        'their trades before it.',
    'New players, staff and scouts are named from over 1,200 first names and '
        'over 1,300 last names, so the same names come up far less often. '
        'Everyone already in the league keeps their name.',
  ]),
];

/// Worlds saved before notices existed have not been told about any update
/// after this one, so they are told about the rest.
const unnoticedUpdates = 17;

/// The newest update id.
int get latestGameUpdate => gameUpdates.last.id;
