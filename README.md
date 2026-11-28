# Hockey Dynasty

An online hockey management game, built with Flutter and Dart. A server on your
PC runs the league; players sign in through the app.

## Run it

Flutter is installed at `C:\Users\kai\flutter` and is not on PATH. From the
project folder, build the web app once (and again after changing the app):

```powershell
C:\Users\kai\flutter\bin\flutter.bat build web --release --no-web-resources-cdn
```

Then start the server from the `server` folder:

```powershell
C:\Users\kai\flutter\bin\dart.bat run bin/server.dart
```

Open http://127.0.0.1:8080, create an account and pick a franchise. Stop the
server with Ctrl+C.

| Option | Effect |
| --- | --- |
| `--dev` | Extra test controls: "Sim to end" and clock speed. **Any manager can use them, and they move the world for everyone.** Leave it off for a real league. |
| `--round-minutes 60` | How long a round waits before starting on its own (default 1080, which is 18 hours). Only applies when a new world is created. |
| `--port 8080` | Port. |
| `--data <folder>` | Where the database lives (default `server/data`). |
| `--host 0.0.0.0` | Let other computers on your network connect. |

**There is no encryption.** With `--host`, passwords cross your network in plain
text. Use it only on a network you trust, and never expose the server to the
internet. Hosting it publicly needs HTTPS in front of it first.

To start the world over, stop the server and delete `server/data`. That also
deletes all accounts.

## How it plays

- **Choosing a franchise:** each new manager is offered three random clubs that
  nobody has taken. The offer is saved, so signing out cannot re-roll it, and a
  club someone else takes is replaced. All 16 clubs can have a manager; the
  rest are computer-run.
- **Overall ratings** run from 1 to 99, and managers only ever see their
  scouts' estimates of them (see Scouts). Ratings are
  spread widely: about 15% of a new league is 80 or better and about a quarter
  is under 60. Salaries and scoring are worked out on a narrower scale
  (`scale.dart`). A world made before this is widened when it loads. The
  attributes behind them stay hidden. "Use the coach's lines" picks by estimate
  and ignores role fit.
- **A match takes about a minute:** three 20-second periods, plus any overtime.
  Underneath, the engine plays full 20-minute periods, so statistics look like
  hockey (ice time is shown in hockey minutes). Change `periodRealSeconds` in
  `rules.dart` to alter this; 1200 is real time.
- **Games start when you say.** "Start game" on the planning screen begins your
  match at once. If several managers have games in a round, it starts when all
  of them have pressed it. A round nobody starts begins on its own after 18
  hours, so the world keeps moving while people are away.
- **Only one game is live at a time.** Games with a manager play one after
  another. Computer-only games are not played live: their results arrive when
  the live games finish.
- **Plan, then watch.** The planning screen is one page: your lines at a glance
  with an "Edit lines" button, all tactics, rest and rotation rules, and the
  opponent. The plan locks at faceoff. Anything changed during a game applies to
  the next one. If you never open it, your saved plan is used.
- **Lines for one game.** "Change lines for this game" on the planning screen
  edits forwards and defense for the next game only, to suit the opponent or to
  rest tired players. Roles, the shootout order and tactics stay as usual. The
  usual lines come back by themselves once that game has been played, or sooner
  with "Use the usual lines".
- **Lines screen.** Drag players between lines and the bench. Tabs show all
  forward lines, all defense pairs with goalies, or the team roles, without
  scrolling. A spot left empty is not saved, and the last full lineup keeps
  playing. Tap a player for their statistics.
- **Line fit** is a score from 1 to 10. The lines screen deliberately does not
  say why. It counts how the roles pair up and how well the group does **its
  line's job**, and ranks it against every role mix **for that line**, so any
  line can reach 7 or higher while a random group usually does not.
  More role pairings hurt than help.
- **Line jobs** (`line_jobs.dart`): there are three forward lines. Line 1 scores
  (playmakers, power forwards, sharpshooters; wants a creator and a finisher),
  line 2 plays both ways (two-way forwards, speed, checking, and is less
  particular), and line 3 brings energy (grinders, checkers, enforcers). Pair 1
  drives play, pair 2 is steady, pair 3 is physical and simple. Jobs also affect
  play at even strength.
- **Out of position:** each forward not in their own position (LW, C or RW)
  takes 3 points off that line's score, down to 1. In games it costs only a
  little. The coaches' lines keep forwards in position unless someone else is 10
  or more points better.
- **Goalies** have no styles and do not interact with defensemen. A whole game
  costs a goalie 28 condition, well over what comes back before the next one,
  and every point matters: a goalie plays better above 85 and worse below it.
  Unless resting is switched off, a starter under 75 at faceoff gives way to a
  fresher, healthy backup. "Start the backup after" still applies too.
- **Team roles:** a captain, two assistants, a power-play quarterback and a
  penalty-kill anchor, each working while on the ice. There are no special teams
  to set: power plays and penalty kills are picked from the dressed skaters,
  with the quarterback and anchor on the first units.
- **Tiredness** shows as a bar. Down to about 50% it costs very little; below
  that it bites. Players are only called tired, and rested automatically by
  default, under 50% (`tiredBelow`). A skater loses 0.78 for each minute played
  and everyone gets 16 back between games, plus staff and facilities.
- **Squads:** clubs carry **24 players** (13 forwards, 9 defensemen, 2
  goalies), leaving four spare forwards and three spare defensemen. A world made
  before this moves one spare forward at each club to defense, keeping their
  overall. Bigger squads also release their weakest extras at no cost.
- **Shootouts** are played one attempt at a time: best of 3, then sudden death,
  ending as soon as it is settled. The first attempt comes 3 seconds in and the
  rest 3.6 seconds apart, so six take about 25 seconds. The match screen pops up
  a net showing where each attempt went, with a green or red circle per attempt.
  A finished game can be replayed. The **Shootout** tab beside Team roles names
  your first five; everyone else dressed follows.
- **Live scoreboard:** while a game is on, its score and clock sit across the
  top of every main section. Click it to watch.
- **Game reviews:** after each of your games, a Review tab gives what went
  well, three things to work on, storylines, your best players, results by line
  and pair, who sat out, and what the game took out of everyone's condition.
  A bench list shows what each player who sat out gets back before the next
  game, and how much less tired they are than if they had played. Only your club
  sees it. Every game also has a **Stats** tab with a team
  comparison, goals by period and every player's numbers.
- **Planning** shows both clubs' per-game numbers and league ranks, what each
  leans on and its storylines, all worked out from public information
  (`team_profile.dart`). Numbers show "-" until games are played.
- **Weekly newsletter:** every 5 regular rounds, 3 to 5 stories from around the
  league, such as rookies, veterans, goalie turnarounds and hot teams.
- **Inbox:** the mail button beside the day and your account, with an unread
  count. What is unread is remembered per device.
- **Shortcuts:** things that need attention, inbox items and reviews have
  buttons that go straight to the screen that deals with them.
- **Roles:** 9 forward roles and 5 defense roles, shown as
  icons that name themselves on hover and explain themselves on a click.
  Forwards affect only other forwards, and defensemen only other defensemen
  (46 pairings in `role_pairs.dart`). The role guide (book icon) lists them.
- **Iron Man Defenseman:** tires at 60% of the usual rate, in games and between
  them. A world from before the role
  turns one defenseman at each club into one, keeping their overall.
- **Every team has its own logo.**

### Contracts and the salary cap

- The cap is **$60M** a season (`salaryCap` in `rules.dart`). Salaries are
  public. Computer clubs start near the cap and stay under it, and most clubs
  cannot afford to keep all their expiring players.
- **Between seasons you may commit up to 25% over the cap**, but you must be
  back under it before the new season. An offer or bid is only allowed if you
  could still get under by cutting.
- **Cuts:** half of a cut player's remaining salary stays on the cap until the
  contract would have ended, and a call-up takes the spot. Someone cut before
  bidding closes joins free agency.
- **Final cuts:** if a manager is over the cap after bidding, there is one more
  step before the season. At its deadline, players are cut for them.
- **What a player wants is never shown.** Offer and read the reply to find
  their lowest price. Replies say how close you are, or that the length is
  wrong. Each player has hidden patience of 3 to 5 offers. An offer below 75%
  of their price insults them: it uses two and raises the price 4%.
- Players expect raises: those 31 or under who held their level want at least
  10% more.
- **Re-sign automatically** (on by default) overpays, about 15% above what a
  player hopes for. It signs your best first and never goes over the cap.
  "Let go" excludes someone.
- Anyone left unsigned becomes a free agent, and a call-up aged 19 to 27 on a
  two-season minimum contract holds the spot.
- `tool/contracts.dart` reports payrolls over several seasons.

### Free agency

- After the draft come the **offseason**, for re-signing, then **free agency**,
  each waiting up to 18 hours. Between seasons, every manager has to press
  Start before a step ends early.
- When free agency opens, contracts run down, players age and unsigned players
  go on the market. Re-signing waits until the new season starts.
- Managers make **secret bids** and can change or withdraw them until bidding
  closes. Only a free agent's old salary is shown, and there is one answer.
- A signed free agent replaces the lowest-rated player in the same group
  (forwards, defense or goalies) earning **$1.0M or less** (`depthSalary`).
- All of a club's bids must fit at once, even if the dearest ones win.
- At the close, each free agent, best first, takes the most appealing offer
  that is good enough: salary, less 5% for each season off the length wanted.
  Computer clubs never see managers' bids, but decide as each player comes up.
- Anyone without a good offer leaves the league, as does anyone replaced.

### Trades

- Trade at almost any time, including the playoffs and between seasons, as long
  as neither club is in a game.
- Each side sends **1 to 3 players or picks**. **Picks** in rounds 1 to 3 of the
  next 3 drafts can be traded. A draft's picks are fixed once it starts.
- Rosters stay at 24. A club taking more players than it sends releases depth
  players earning $1.0M or less; one taking fewer brings up call-ups. Each must
  keep 11 to 15 forwards, 8 to 11 defensemen and 2 to 3 goalies.
- Trades cannot push a club further over the limit that applies at the time.
- **Computer clubs** answer at once. They want to come out ahead, never go over
  the cap, and weaken their lineup only a little, and only for picks.
- **Managers** must accept an offer. Only the two clubs see it. A club can have
  5 offers waiting, and all end when free agency opens.
- A trade during free agency withdraws any bids that no longer fit.

### Staff, facilities and the budget

- Each club has a **yearly budget** for staff and facilities. Player salaries are
  separate. Unspent money lapses. A new year starts when free agency opens.
- It is $6.0M, plus up to $2.0M for the regular season finish, $500K for each
  playoff series won, $500K for the title and $450K for each arena level above
  the first.
- **Staff** (head coach, trainer, team doctor) are rated 1 to 5 stars. Each club
  gets its own three candidates per job each year. A hire costs a full year's
  pay, with no refund. Staff stay on each year while the budget can pay them.
- **Facilities** (arena, training centre, medical centre) go from level 1 to 5.
  Training and medical levels above 1 cost $150K a year each to run.
- At most, a five-star coach adds **1%** to players' ability in games. Trainer
  and training centre add up to 5.4 condition between games. Doctor and medical
  centre cut injury risk by up to 27%, and a five-star doctor gives a 30% chance
  that a longer injury heals a game sooner.
- Computer clubs hire afresh each year and build with what is left. A manager
  who takes over a club gets no staff and the money to hire them.

### Minor leagues and scouting

- Each season brings **96 prospects** aged 17 to 19, sixteen in each of six
  minor leagues. Their age, role and statistics are public. The juniors play
  alongside the regular season. Leagues differ in strength.
- **No exact overall is ever sent to a manager,** for anyone. Scouts estimate
  them, and the truth is always inside the range.

### Scouts

- Up to **5 scouts**, paid from the yearly budget: $100K to $800K for 1 to 5
  stars, from 8 on offer each year. They sit in Management with staff and
  facilities. Each has one of three jobs, set with three buttons:
    - **Prospects:** any prospect in any minor league. The Draft tab ranks the
      whole class as **Top prospects**.
    - **Our players:** your roster and prospect list.
    - **Other teams:** rival players and free agents.
- After every round each scout watches **one player for each star** (a
  five-star scout looks at five), going round everyone before going back.
  Among the unwatched, the most productive are seen first.
- **Team needs:** up to four roles, picked as chips under Development > Scouting.
  Scouts on other teams look at players in those roles first, and trade targets
  are limited to them. With none picked, any role counts.
- **Your own players** start with ranges 10 to 16 points wide. **Anyone else is
  "?"** until watched, though their statistics always show. Each look narrows
  the range, and better scouts narrow it further (to about 2 points either way
  at five stars, 6 at one star).
- **Form sways scouts:** strong production moves a range up and poor
  production moves it down.
- One look gives a **ceiling** (the star range). A few give a **trend**
  (improving, holding or slipping), sooner with better scouts, and two give
  **strengths and a weakness**. Rivals may also be marked **short of ice time**
  or **could be had** (unhappy, or expiring and not a regular).
- **Development > Scouting** lists **trade targets**: watched rivals who are
  unhappy, short of ice time or paid well under their worth, and who would beat
  your weakest regular in their position. A rival in a role you need comes
  first, with a button that opens the trade with them picked. **Progress**
  groups your own players by trend.
- Your coaches, automatic lines, and who makes way for a signing or call-up all
  go by your scouts' estimates. Computer clubs go by true ability.
- Team roles and shooters are picked from a screen of player cards, and trade
  partners from badge buttons, not drop-down lists.

### The draft

- Held right after the final, before the offseason. It starts when every manager
  presses Start, or after 18 hours.
- **Live, pick by pick**, 3 rounds. Clubs that missed the playoffs pick first,
  worst first, then playoff clubs in the order they went out; the champion is
  last. All three rounds use the same order.
- Computer clubs pick at once, on their own imperfect judgment. A manager has
  **2 minutes** (`draftPickSeconds` in `rules.dart`). Out of time, the pick is
  made from that club's scout reports, or else from public statistics.
- Drafted players go to a **prospect list** outside the 24-man roster. Only
  their club sees their overall. Everyone sees who was picked.
- **Call-ups:** a prospect joins for $750K for 3 seasons, replacing the
  lowest-rated player in the same group earning $1.0M or less, who leaves the
  league. Not while your club is playing. Computer clubs call up anyone clearly
  better than their depth as a season starts.
- A prospect still on the list at **23** leaves.
- Prospects improve toward the potential that scouts estimate.

### Development and ageing

- **Training is automatic.** There is nothing to set.
- Each player has a hidden ceiling and **their own hidden timetable**. While
  still growing, they close part of the gap to it each year, fastest as
  teenagers. Most stop between 23 and 31.
- Players who play more learn more. Each training centre level adds 5%, and a
  Workhorse learns 15% faster and declines 20% more slowly.
- Some years are much better than others. In a typical year a young player
  gains about 1 point, the best tenth 3 or more, and a few far more.
- Decline starts at a different age for each player: usually around 31, but as
  early as 27 or as late as 38, and some slide faster than others. Goalies tend
  to last a year longer.
- About 60% of a year's change comes after regular season rounds and the rest
  over the summer, as free agency opens. Playoffs change nothing.
- **Players retire** when their contract runs out, if they are old enough and
  declining. Nobody retires before 33. The chance grows each year after that,
  faster for players who are slipping or no longer good, and goalies last
  longer. Everyone is done by 38. A call-up takes the spot, and a good player's
  retirement is news for the whole league.
- Exact changes are never shown. Development has a
  **Progress** tab by trend. The summer report names who rose or slipped only
  where your scouts have worked it out.
- Undrafted call-ups have low ceilings. Computer clubs pick new lines each
  season.
- `tool/careers.dart` follows leagues through many seasons. In testing, the
  average overall rose only a few points over a dozen seasons, and the average
  age settled around 23 to 26.

### Personalities and morale

- Traits are personality. Only a player's own club sees them.
- **Morale affects contracts only,** never games or development. Only the
  player's club sees it: Happy, Content, Unhappy or Wants out.
- It drifts after each regular season round, following winning, ice time
  (players good enough for the best lineup expect to play), pay against the
  going rate, and rejected offers. Team players shrug setbacks off, hotheads
  take them harder, superstars mind sitting more and leaders stay happier.
- Unhappy players ask for more to stay, and happy ones (75 and up) ask for less.
  Content players keep a floor near their current pay; pleased ones lose it.
- Below 25 a player **will not re-sign**, by offer or automatically.
- Below 15 a player **asks to be traded**. Their club is told, and rivals' scouts
  flag them as likely to move. The request lapses once morale is back to 35.
- Old feelings fade between seasons, and joining a club is a fresh start.

### The season

- 16 teams, 15 games (each other club once), best-of-3 playoffs for the top 8.
  A longer season already under way ends once everyone has met, or after the
  round then due if that point has passed. Left entirely alone, a
  season takes under three weeks; played back to back, much less.
- The world runs while you are away. If the server is off, it catches up when
  it starts again.

Management is complete. Development has the minor leagues, scouting, the draft,
prospects and progress. World is a
placeholder.

## Layout

| Path | Contents |
| --- | --- |
| `packages/hockey_core/lib/hockey_core.dart` | Everything the app may use: public data, rules, line fit, role guide. |
| `packages/hockey_core/lib/engine.dart` | Server only: simulation and the authoritative league. |
| `server/` | Accounts, SQLite database, scheduler and web API. |
| `lib/` | The Flutter app. |

## Security model

- Hidden ratings and the world's secret never leave the server. The app cannot
  import the engine, and tests check what the server sends.
- Nor do salary demands, patience or ageing timetables. Game reviews go only to
  the club that played.
- Each world has a random 256-bit secret. Player IDs, roster order and shirt
  numbers carry no hint of talent.
- A manager's plan, tactics, player traits and condition are sent only to them.
  Orders apply to the club tied to the signed-in account.
- Passwords are stored as salted PBKDF2-SHA256 hashes, session tokens only as
  digests. Failed logins are rate limited.
- The database file holds every secret. Anyone who can read `server/data` can
  read all hidden ratings.

## Saving

The database stores a checkpoint of the world between rounds, every finished
game, and each order since the last checkpoint. Loading does not replay old
seasons. After an engine change, finished games stay as they were; only a round
in progress is played again. Bump `engineVersion` in `league.dart` when that
happens. Older databases gain new columns on startup, and worlds saved before
contracts get them on load. A changed checkpoint layout has no general
migration, and there is no backup tool: stop the server and copy
`server/data`.

## Checks

From the project folder:

```powershell
C:\Users\kai\flutter\bin\flutter.bat test
```

From `packages/hockey_core`, and again from `server`:

```powershell
C:\Users\kai\flutter\bin\dart.bat test
```

Tuning reports, from `packages/hockey_core`:

```powershell
C:\Users\kai\flutter\bin\dart.bat run tool/balance.dart 8
```

```powershell
C:\Users\kai\flutter\bin\dart.bat run tool/tactics.dart 700
```

## Known limits

- Computer teams keep their coaching style and pick lines without regard to line
  jobs. They pick again only between seasons and after their roster changes.
- Line jobs are not described anywhere in the app. The lines screen shows only
  the score.
- A world made when clubs had 25 players gains two call-up forwards per club,
  which can leave a club over the cap until the season ends.
- Computer clubs never offer trades of their own. They only answer them.
- A traded player's statistics for the season go with them, and the season is
  recorded under the club they finish it with.
- Free agents can only be signed between seasons.
- A manager cannot leave or switch clubs, and there is no password reset.
- The app asks the server for updates twice a second during games. A much
  larger service would push updates instead.
- A Windows desktop build needs Developer Mode and Visual Studio's C++ tools.
  It has not been tried.

## Roadmap

1. **Hockey simulation and league** (done).
2. **Online foundation:** server, accounts, database, scheduler (done, for use
   on your own PC or trusted network).
3. **Scouting and drafting:** six minor leagues, scouts, private reports, live
   draft (done).
4. **Careers:** automatic training, development, ageing, personalities, morale
   (done).
5. **Playbooks:** collectible plays, mastery, play editor.
6. **Management:** contracts, salary cap, free agency, trades, staff,
   facilities, finances (done).
7. **World:** multiple leagues, global rankings, international play, Hall of
   Fame. Public hosting with HTTPS belongs here or earlier.
