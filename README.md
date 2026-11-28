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

## Test it on Render

The `Dockerfile` builds the app and server for a Render web service that uses
the Docker runtime. Render provides HTTPS and the port.

**Use a free service for testing only.** It sleeps when idle and cannot keep
files, so accounts and league progress are lost when it sleeps, restarts or
redeploys.

The server reads each visitor's address from `True-Client-IP` so that players
do not share sign-in limits. Do not reuse that setting on another host unless
its proxy always overwrites the header.

## How it plays

- **Choosing a franchise:** each new manager is offered three random clubs that
  nobody has taken. The offer is saved, so signing out cannot re-roll it, and a
  club someone else takes is replaced. All 16 clubs can have a manager; the
  rest are computer-run.
- **Overall ratings:** every player's overall (1 to 99) is visible. The
  attributes behind it stay hidden. "Use the coach's lines" picks by overall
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
- **Lines screen.** Drag players between lines and the bench. Tabs show all
  forward lines, all defense pairs with goalies, or all special teams, without
  scrolling. A spot left empty is not saved, and the last full lineup keeps
  playing. Tap a player for their statistics.
- **Line fit** is a score from 1 to 10. The lines screen deliberately does not
  say why. It ranks a group against every possible role mix, so 4 or 5 is
  typical and about one random group in seven reaches 7.
  `tool/ratings.dart` prints the spread. More role pairings hurt than help.
- **Roles:** 9 forward roles, 5 defense roles and 3 goalie styles. Every skater
  role affects every other one (91 pairings in `role_pairs.dart`), and each
  goalie style affects each defense role. The role guide (book icon) lists them.
  Rosters are fixed when a world is created, so a world made before a role was
  added has nobody in it.
- **Every team has its own logo.**

### Contracts and the salary cap

- Each club may pay up to **$60M** a season (`salaryCap` in `rules.dart`).
  Every player has a salary and 1 to 5 seasons left. Salaries are public.
- Players in their last season can be re-signed from the Management screen, at
  any time up to the start of the next season. A new deal starts then. An offer
  must leave room to fill every other spot at the $750K minimum.
- Each player shows an asking price and length. Most will take a little less;
  how much less is hidden. The wrong length counts against an offer. Three
  refusals end talks for that season.
- **Re-sign automatically** (on by default) keeps your players at season's end,
  best first, at their asking price while room remains. "Let go" excludes one.
  Computer clubs do the same.
- Anyone left unsigned becomes a free agent, and an 18 to 21 year old call-up
  on a two-season minimum contract holds the spot, so rosters stay complete.
- `tool/contracts.dart` reports payrolls over several seasons.

### Free agency

- After the playoffs there are two steps, each waiting up to 18 hours: the
  **offseason**, for re-signing, then **free agency**. Between seasons, every
  manager has to press Start before either step ends early.
- When free agency opens, contracts run down, players age and unsigned players
  go on the market. Re-signing waits until the new season starts.
- Managers make **secret bids** and can change or withdraw them until bidding
  closes. Asking prices are public; how much less a player will take is hidden.
- Rosters stay at 25. A signed free agent replaces the lowest-rated player in
  the same group (forwards, defense or goalies) earning **$1.0M or less**
  (`depthSalary` in `rules.dart`), usually a call-up.
- All of a club's bids must fit at once: enough players to replace, and under
  the cap even if the dearest ones win.
- At the close, each free agent, best first, takes the most appealing offer that
  is good enough: salary, less 5% for each season off the length wanted. Equal
  offers are settled by the player. Computer clubs bid near the asking price,
  only for a clear upgrade. They never see managers' bids, but they decide as
  each player comes up, so one that misses out can spend on the next.
- Anyone without a good offer leaves the league, as does anyone replaced.

### The season

- 16 teams, 30 rounds, best-of-3 playoffs for the top 8. Left entirely alone, a
  season takes about a month; played back to back, much less.
- The world runs while you are away. If the server is off, it catches up when
  it starts again.

Management has contracts and free agency; trades, staff, facilities and
finances are still to come. Development and World are placeholders.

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

- Computer teams keep their coaching style and saved lines. They do not adapt.
- Between seasons players age and contracts run down. There is no development,
  retirement or trading, so overalls never change.
- Free agents can only be signed between seasons.
- Some traits (Workhorse, Superstar) do nothing yet, and hidden potential is
  stored but unused.
- A manager cannot leave or switch clubs, and there is no password reset.
- The app asks the server for updates twice a second during games. A much
  larger service would push updates instead.
- A Windows desktop build needs Developer Mode and Visual Studio's C++ tools.
  It has not been tried.

## Roadmap

1. **Hockey simulation and league** (done).
2. **Online foundation:** server, accounts, database, scheduler (done, for use
   on your own PC or trusted network).
3. **Scouting and drafting:** six minor leagues, scouts, private reports.
4. **Careers:** training, development, ageing, personalities, morale.
5. **Playbooks:** collectible plays, mastery, play editor.
6. **Management:** contracts, salary cap and free agency (done); trades, staff,
   facilities, finances.
7. **World:** multiple leagues, global rankings, international play, Hall of
   Fame. Public hosting with HTTPS belongs here or earlier.
