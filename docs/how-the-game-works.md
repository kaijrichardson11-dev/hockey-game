# How the game works

What the game does, with the main numbers. Where a number is a setting, the
[code guide](code-guide.md#where-to-change-common-things) says where to change
it. Leagues keep some settings from when they were created, so an older league
can differ.

## Starting a league

- A new league has 16 clubs, all unnamed. All 16 can have a manager; computers
  run the rest.
- Each new manager builds a club with the **Team Builder**: a city and a mascot.
  Each name, code, colour and logo belongs to one club, first come first served.
  The three letter code is the first letter of the city and two from the
  mascot's code.
- The league waits until **every manager presses Start league**. Computer clubs
  then take cities and mascots at random, and the countdown to the starting
  draft begins.
- **The starting draft** is a snake of six rounds: one pick a round each, in a
  random order that reverses every round. Its class is twice the usual size.
  Beforehand every club's scouts have taken two looks at each prospect, and how
  good those looks are depends on the minor league.

(Leagues made before the Team Builder offered each new manager three clubs to
choose from. That still works for them.)

## The season

- **22 games.** The 16 clubs are split into East and West divisions, drawn again
  every season. Each club plays its own division twice and the other once.
- **Playoffs:** the top three in each division and the two best of the rest,
  best-of-three series.
- **24 hours between games.** A round starts by itself at its deadline, so the
  world moves on while people are away. It starts sooner when every manager
  with a game in it presses Start game. Between seasons each step also waits 24
  hours, or until every manager presses Start.
- Games with a manager are played live one after another. Computer-only results
  arrive when they finish.
- The World tab has **power rankings**, based on who a club beat, goals, roster
  strength and recent form. The standings show who has clinched or been
  eliminated.
- Each season ends with **awards**. Players who have won one, or scored 200
  points in a career, join the **hall of fame** when they retire. Every club has
  a franchise history.
- A **newsletter** every 5 rounds reports stories from around the league. An
  **inbox** collects news and game updates, and many messages have a button to
  the screen that deals with them.

## Matches

- **About a minute:** three 20-second periods, plus any overtime. Underneath,
  the engine plays full 20-minute periods, so statistics look like hockey.
- **Plan, then watch.** One planning page: lines, tactics, resting rules and the
  opponent. The plan locks at faceoff; changes made during a game apply to the
  next one. If you never open it, your saved plan is used.
- **Lines for one game** can be set from the planning screen. The usual lines
  come back after that game.
- **Shootouts** are best of 3, then sudden death, one attempt at a time. You
  name the first five shooters.
- A live scoreboard shows in the top bar. Afterwards your club gets a private
  **game review** (what went well, what to change, who sat out and how everyone's
  condition changed), and every game has a **Stats** tab.

## Players and lines

- **Squads** are 24: 13 forwards, 9 defensemen, 2 goalies.
- A manager **starts with everyone on the bench** and builds the lines
  themselves; Start game waits until they have. If a game starts by itself
  first, the assistant coach picks, going by the club's own scouts.
- **Computer clubs** pick lines, sign and cut players going by their own
  scouts too. They pay for scouts from their budgets, so some judge players
  better than others.
- **Overall ratings** run from 1 to 99. Managers never see anyone's exact
  overall, only their scouts' estimates.
- **Roles** are shown as icons that explain themselves when clicked; the role
  guide lists them. A few players have a second role. Forwards pair only with
  forwards, and defensemen with defensemen.
- **Line fit** is a score out of 10 (two-role players can take a line to 11).
  The lines screen deliberately does not say why. It counts how the roles pair
  up and how well the group does its line's job: line 1 scores, line 2 plays both
  ways, line 3 brings energy; pair 1 drives play, pair 2 is steady, pair 3 is
  physical and simple. **It matters a lot:** in testing, arranging the same
  players for high line scores won 70% of games and for low ones 37%, against
  51% for just putting the best players first. That swing is worth about as much
  as every player being 4 points better.
- **Out of position:** each forward not in their own spot (LW, C or RW) takes 3
  points off the line's score. In games it costs only a little.
- **Team roles:** a captain, two assistants, a power-play quarterback and a
  penalty-kill anchor. Power plays and penalty kills are otherwise picked
  automatically.
- **Tiredness matters.** A skater at 75% condition plays 3% worse, at 50% 6%
  worse and at 30% nearly 12% worse. In testing, a whole team at 75% won 43% of
  games, at 50% 37% and at 30% 25%. Players below 50% are rested automatically,
  and you can rest them sooner. A skater loses about 0.78 for each minute
  played (some faster or slower on a given night) and gets 13.5 back between
  games, plus staff and facility bonuses. **Iron Man** defensemen tire more
  slowly.
- **Goalies** have no styles. A full game costs 28 condition. They play better
  above 85 and worse below it (about 12% worse at 50). A tired starter gives way
  to a fresher backup.

## Contracts and the salary cap

- The cap is **$104M** a season. Salaries are public. Contracts run 1 to 5
  seasons, from at least $750K up to a fifth of the cap.
- Between seasons you may commit up to **25% over the cap**, but you must be
  under it before the new season. If a manager is still over after bidding,
  there is a **final cuts** step, and then players are cut for them.
- **Cutting** a player leaves half of what they were owed on the cap until the
  contract would have ended. You choose one of your prospects in the same
  position to take the spot; with none, a poor free player does.
- Players cut or released during a season join **free agency when it ends** (at
  once, if that summer's bidding is still to close).
- **What a player wants is never shown.** Offer and read the reply. Each has a
  hidden patience of 3 to 5 offers; an offer below 75% of their price insults
  them, uses two and raises their price 4%.
- Players of 31 or under who held their level expect at least 10% more, unless
  they are happy at the club.
- **Re-sign automatically** overpays by about 15%. "Let go" leaves someone out.
- Each season **one or two players at every club decide to move on** when their
  contract ends, however well the club is doing; unhappy ones are likeliest.
  You are told as the season starts, so you can trade them. They will not
  re-sign, and will not take a free agent offer from the club they left.

## Free agency

- After the draft come the **offseason** (re-signing) and then **free agency**.
- Bids are **secret** and can be changed until bidding closes. All of a club's
  bids must fit at once.
- A signed free agent replaces the lowest-rated player in the same group
  (forwards, defense or goalies) earning **$1.0M or less**.
- Each free agent, best first, takes the most appealing offer that is good
  enough: salary, less 5% for each season away from the length they want.
  Anyone without one leaves the league.

## Trades

- Trade at almost any time, as long as neither club is in a game, except
  after the **trade deadline**. Trading closes after game 17 of 22 (three
  quarters of the season, `tradeDeadline`) and opens again once the playoffs
  are over. Every club is told the game before, and offers still waiting at the
  deadline are called off.
- Each side can send up to **5 players or picks**, plus up to **$20M** of its
  yearly budget. Picks in rounds 1 to 3 of the next 3 drafts can be traded.
- Rosters stay at 24, by releasing cheap depth players or bringing up fill-ins,
  and must keep 11 to 15 forwards, 8 to 11 defensemen and 2 to 3 goalies.
- **Computer clubs** answer at once. They judge players by their own scouts and
  want to come out ahead. Each also **proposes** one to three trades a season, to
  other computer clubs or to managers, all before the deadline game.
- A manager has to accept an offer. Only the two clubs see it. A club can have 5
  offers waiting, and all end when free agency opens.

## Budget, staff and facilities

- Each club has a **yearly budget** for staff, scouts and facilities, separate
  from the salary cap. Unspent money lapses.
- It is $6.0M, plus up to $1.2M for the regular season finish, $300K for each
  playoff series won, $500K for the title and $300K for each arena level above
  the first.
- **Staff** (head coach, trainer, doctor) have 1 to 5 stars. Hiring costs a full
  year's pay: coaches $500K, $1.1M, $2.1M, $5.4M and $8.0M; trainers and
  doctors $350K, $750K, $1.5M, $5.2M and $7.5M. A first budget pays for three
  3-star staff, but a 4-star in any job leaves too little for the other two.
- **Contracts last one year.** When free agency opens, re-sign the staff and
  scouts you want to keep, at a year's pay; the rest leave when the season
  starts. Each season 10% to 40% of staff leave anyway.
- **Facility upgrades** cost $2.0M, $3.0M, $4.5M and $6.0M.
- **Facilities** (arena, training centre, medical centre) go from level 1 to 5.
  There is no upkeep.
- At most, a five-star coach adds 1% to players in games; trainer and training
  centre add 5.4 condition between games; doctor and medical centre cut injury
  risk by 27%, and a five-star doctor has a 30% chance of healing an injury a
  game sooner.

## Scouting

- Six minor leagues. Each season brings **96 prospects**, aged 17 to 19. Their
  statistics are public; their ratings are not. Each club also gains three
  prospects of its own as a season begins.
- Up to **5 scouts** ($250K to $2.8M for 1 to 5 stars, 8 on offer each year),
  each watching one of: **prospects**, **our players** or **other teams**.
- After each round a scout watches one player for each star. **Scout now** and
  **priority** move a player up.
- Pick up to four **team needs**; scouts look at those roles first.
- Estimates are ranges that narrow with each look, more with better scouts, and
  form pushes them up or down. Looks also reveal a ceiling, a trend, strengths
  and a weakness.
- **Trade targets** are watched rivals who are unhappy, short of ice time or
  paid well under their worth, and would improve you. Once you have picked
  needs, only those roles are shown.
- Your automatic lines, and who makes way for a signing, go by your scouts'
  estimates. Computer clubs draft by their scouts' reports too.

## The draft

- Held after the final, **live, pick by pick**, three rounds. Clubs that missed
  the playoffs pick first, worst first; the champion picks last.
- Computer clubs pick at once. A manager has **2 minutes**; after that the pick
  is made from their scouts' reports, or else public statistics.
- Drafted players join a **prospect list** outside the 24. A **call-up** signs
  for $750K for 3 seasons and replaces a cheap player in the same group.
  Prospects still on the list at 23 leave.

## Development and morale

- **Training is automatic.** Each player has a hidden ceiling and timetable.
  Most stop improving between 23 and 31, and playing more helps. About 60% of a
  year's change happens during the regular season and the rest in the summer.
- Decline usually starts around 31, but can be years earlier or later.
- Players **retire** only when a contract runs out, from 33 and more likely each
  year after; everyone is done by 38.
- **Morale affects contracts only,** and only the player's club sees it. It
  follows winning, ice time, pay and refused offers. Unhappy players ask for
  more, happy ones for less. Below 25 a player will not re-sign; below 15 they
  ask for a trade, until morale is back to 35.

## Known limits

- Computer clubs keep their coaching style and pick lines without regard to line
  jobs.
- Line jobs are not described in the app; the lines screen shows only the score.
- A manager cannot leave or switch clubs.
- The app asks the server for news twice a second during games. A much larger
  service would push updates instead.
- A Windows desktop build has not been tried.
