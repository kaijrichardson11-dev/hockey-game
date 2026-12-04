# Code guide

How the game is put together, and where to look when you want to change
something. For step-by-step recipes see [making-changes.md](making-changes.md);
for the live game see [running-the-game.md](running-the-game.md); for how the
game plays see [how-the-game-works.md](how-the-game-works.md).

## The three parts

| Part | Folder | What it does |
| --- | --- | --- |
| Game rules | `packages/hockey_core/` | The whole game: the league, the match simulation, the rules. No screens, no network, no database. |
| Server | `server/` | Accounts, the SQLite database, the clock and the web API. It runs one league. |
| App | `lib/` | The Flutter web app. It shows what the server sends and sends orders back. |

```
 App (lib/)                 Server (server/)                    Game (hockey_core)
 screen
  -> GameController --POST /api/...--> Api --> WorldService --> League method
                                                    |               returns an order
                                                    |--> database: the order is stored
  <- LeagueView <----GET /api/sync---- publicLeague(League, club) <-- League
```

The server owns the world. The app never works out results itself.

## Two doors into hockey_core

- `hockey_core.dart` is for the **app**. It has only what a manager may see:
  public data, rules, line fit and the role guide.
- `engine.dart` is for the **server and tests**. It adds the `League`, the
  match simulation and what each manager is allowed to see.

The app must never import `engine.dart`: hidden ratings would reach the
browser. Tests check what the server sends.

## The League

`League` (in `src/league/`) is the authoritative world. The class itself, its
data and its simplest questions are in `league.dart`. Everything it *does* is
split by subject into files that are all part of the same library, each holding
one `extension ... on League`. They share the class's private data, so moving a
method between them changes nothing.

| File | Subject | Start reading at |
| --- | --- | --- |
| `league.dart` | The data, creating a league, `Fixture`, `Round`, `engineVersion` | `League.create` |
| `league_clock.dart` | Time passing and games being played | `advanceTo` |
| `league_season.dart` | Rounds, schedules, playoffs, a new season | `_closeRound` |
| `league_offseason.dart` | Retirement, awards, contracts running out, free agency | `_openFreeAgency`, `_closeFreeAgency` |
| `league_draft.dart` | The draft and the new-league starting draft | `_runDraft` |
| `league_prospects.dart` | Draft classes, junior games, call-ups | `_followProspects` |
| `league_clubs.dart` | Joining, Team Builder, naming bot clubs, Start buttons, a manager leaving | `claimBuilt`, `play`, `leave` |
| `league_commands.dart` | Carries out every order, live or replayed | `applyCommand` |
| `league_orders.dart` | Plans, one-game lines, contract offers, bids | `submitPlan` |
| `league_trading.dart` | Trades, including the ones computer clubs propose | `proposeTrade`, `_swap` |
| `league_roster.dart` | Cutting, releasing, call-up fillers, fitting lines to a roster | `cut`, `_release` |
| `league_staff.dart` | Staff, facilities, budgets, computer clubs' spending | `hire`, `_renewBudgets` |
| `league_scouting.dart` | Scouts and what each club knows | `reportOn` |
| `league_careers.dart` | Development, morale, trade requests, season projections | `_advanceCareers` |
| `league_news.dart` | Inbox messages, newsletter, update notices | `_post` |
| `league_saving.dart` | Saving, loading and upgrading older saves | `toState`, `_restoreLeague` |

The other files in `src/league/` are helpers that do not touch the `League`
directly. They hold most of the judgement and its tuning numbers:

| File | What is in it |
| --- | --- |
| `careers.dart` | How players improve, decline, retire and feel |
| `contracts.dart` | What players ask for and accept, computer clubs' bids |
| `trades.dart` | How computer clubs value and judge trades |
| `scouting.dart` | Junior results, scout reports, automatic draft picks |
| `reports.dart` | Game reviews and the newsletter |
| `power.dart` | Power rankings |
| `schedule.dart` | Who plays whom |
| `public_view.dart` | **The only route from the League to a player's browser** |

## A season, step by step

`League.advanceTo` moves time forward and does whatever has come due. The
server calls it every second. `League.phase` says where the season is.

1. **Lobby** (new leagues only, `launched == false`): managers join and build
   clubs. Nothing counts down until all of them press Start league (`_launch`).
2. **Starting draft** (new leagues only): six rounds in snake order.
3. **Regular season** (`SeasonPhase.regular`): 22 rounds. A round opens at its
   deadline, or when its managers press Start. Managed clubs' games are played
   live one after another; computer games finish with them. Then `_closeRound`:
   juniors play, scouts watch, players develop, computer clubs trade, and every
   fifth round has a newsletter. Trading closes after round 17, the trade
   deadline (`_tradeDeadlineNews`), until the playoffs are over.
4. **Playoffs**: the top three of each division and the two best of the rest,
   best-of-three. `_closeRound` also builds each next playoff round.
5. **Draft**: computer clubs pick at once, managers have two minutes.
6. **Offseason**: the last chance to re-sign.
7. **Free agency**: sealed bids. It begins with `_openFreeAgency` (summer
   development, retirements, contracts, new budgets).
8. **Final cuts**: only if a manager is over the cap after bidding.
9. **New season**: `_startNextSeason`.

Between seasons each step waits until `_nextSeasonStart`, or until every
manager presses Start.

## Saving, replaying and randomness

These three rules explain much of the code. Breaking one can stop a saved game
from loading.

- **Checkpoint plus orders.** The database keeps a snapshot (`toState`), written
  only between rounds, plus every order since, and each finished game. After a
  restart the server loads the snapshot and replays those orders with
  `applyCommand`, **using the new code**.
- **Orders are checked once.** A League method such as `placeBid` checks the
  request, then builds a small map (the order) and applies it through
  `applyCommand`. Replaying skips the checks.
- **No unrepeatable randomness.** Anything random comes from
  `Rng.keyed(secret, 'a name for this decision')`. The same world gives the same
  answers every time.

Older saves are upgraded in `_restoreLeague` (`league_saving.dart`).

## The rest of hockey_core (`lib/src/`)

| File | What is in it |
| --- | --- |
| `rules.dart` | League settings (`LeagueConfig`), phases, standings, playoff race, lineup checks |
| `rules_salary_cap.dart`, `rules_trades.dart`, `rules_free_agency.dart` | Cap and cutting, trades and call-ups, bidding and roster sizes. All part of `rules.dart` |
| `sim/match.dart`, `sim/events.dart` | The match simulation and what it records |
| `generator.dart` | Creates players, clubs and draft classes, and holds the hidden ratings |
| `names.dart` | The first and last names new players, staff and scouts are given (server only) |
| `lineup.dart` | Automatic lines and replacing whoever cannot play |
| `synergy.dart`, `line_jobs.dart`, `role_pairs.dart` | Line fit: role pairings and what each line is for |
| `role_guide.dart` | The words in the app's role guide |
| `wear.dart`, `scale.dart` | Night-to-night tiredness; the rating scale |
| `updates.dart` | **The update notices players get in their inbox** |
| `match_data.dart`, `codec.dart` | A game's record; turning players and teams into JSON |
| `models/` | The data types: players, teams, contracts, trades, staff, scouting, history, names and mascots |
| `client/league_view.dart` | The app's read-only copy of the league |
| `client/team_profile.dart` | Matchup numbers and storylines on the planning screen |

## The server (`server/`)

| File | What is in it |
| --- | --- |
| `bin/server.dart` | Starts everything. Its options are listed at the top |
| `bin/status.dart` | Read-only: where the game is, and whether it is safe to restart |
| `bin/reset_password.dart` | Gives an account a temporary password |
| `bin/reset_league.dart` | Starts the league over, keeping accounts (used by `tool/deploy.ps1 -ResetLeague`) |
| `bin/remove_account.dart` | Removes accounts; the computer runs their clubs (used by `tool/deploy.ps1 -RemoveAccounts`) |
| `lib/src/api.dart` | Every web address, sign-in, rate limits, input checks |
| `lib/src/world_service.dart` | The clock; stores each order before acting on it |
| `lib/src/database.dart` | The tables |
| `lib/src/passwords.dart` | Password hashing |
| `data/` | The live database and logs. **Never commit it**: it holds every secret |

## The app (`lib/`)

`main.dart` holds the main sections and the top bar. `game_controller.dart` is
the only link to the server: it keeps `league` (a `LeagueView`) fresh and has
one method for each order. `api_client.dart` does the web requests.

| Section | Screen files |
| --- | --- |
| Sign in, Team Builder | `auth_screen`, `club_screen` |
| Dashboard | `dashboard_screen` |
| Team (roster, lines) | `team_screen`, `lines_editor`, `team_roles_tab`, `shootout_tab`, `role_guide_screen` |
| Games | `games_screen`, `plan_screen`, `match_screen`, `review_view` |
| Management | `management_screen` (tabs only), `management_contracts`, `management_free_agency`, `management_dialogs`, `trades_tab`, `club_tab` and `scouts_tab` (staff, facilities, scouts), `finances_tab` |
| Development | `development_screen` (tabs only), `development_draft`, `development_players` (minor leagues, progress, prospects), `scouting_tab` |
| League | `league_screen`, `history_panels`, `team_page` |
| World | `world_screen` |
| Elsewhere | `player_screen`, `inbox_screen`, `settings_screen`, `debug_screen`, `roadmap_screen` |

Shared pieces are in `lib/widgets/` (`common.dart` has the panels, tables and
badges; `estimate.dart` shows scouts' ranges).

Colours are in `lib/theme/`. `club_look.dart` turns a club into its palette: a
built club uses its mascot's four colours (`paletteOf` in
`models/identity.dart`). `hockey_theme.dart` says where each one shows. In
screens, use the theme's colours, not fixed ones: `primary` is the club's main
colour, `tertiary` its third and `secondary` its fourth, all light enough to
read as text. Do not use `outline` for text or icons; it is for thin borders
and too faint. `test/theme_test.dart` checks that every club's text can be
read.

## Where to change common things

| To change | Look in |
| --- | --- |
| Season length, playoffs, time between games, game length, draft pick clock, salary cap | `LeagueConfig` in `rules.dart`. **Read the note below** |
| Division names, playoff places per division | `divisionNames`, `divisionPlayoffSpots` in `rules.dart` |
| Roster size, replaceable salary, positions per roster | `rules_free_agency.dart`; `rosterLimits` in `rules_trades.dart` |
| Cap overspend, dead money | `capCeiling` in `rules_salary_cap.dart`; `deadShare` in `models/contract.dart` |
| Contract lengths, minimum salary | `models/contract.dart` |
| What players ask for and accept | `league/contracts.dart` |
| Trade sizes and money; open offers | `maxTradePlayers`, `maxOpenOffers` in `rules_trades.dart`; `maxTradeCash` in `models/trade.dart` |
| The trade deadline | `tradeDeadline`, `tradingClosed` in `rules_trades.dart` |
| How often computer clubs trade, and how they judge | `minBotTrades`, `computerRefusal`, `tradeValue` in `league/trades.dart` |
| Budgets, staff wages and effects, scouts, upgrade prices | `models/operations.dart` |
| Draft rounds, prospect age limit, minor leagues | `models/scouting.dart` |
| How scouts see players | `league/scouting.dart` |
| Development, ageing, retirement, morale | `league/careers.dart`; thresholds in `models/player.dart` |
| Tiredness and recovery | How much it hurts: `skaterTiring`, `exhaustedTiring`, `goalieTiring` in `models/team.dart`. How fast: `recoveryPerGame`, `goalieWear` in `league/league.dart` and `_applyResult` in `league_clock.dart` |
| How matches play out | `sim/match.dart` (check with `tool/balance.dart` and `tool/tactics.dart`) |
| Line fit | `synergy.dart`, `line_jobs.dart`, `role_pairs.dart` (check with `tool/ratings.dart`). How much it counts in games: `_fitWeight` in `sim/match.dart` (check with `tool/impact.dart`) |
| Players choosing to leave | `_chooseWhoMovesOn` in `league_careers.dart` |
| Cities, mascots, club colours | `models/identity.dart` |
| Logos | `logo-redraws/*.svg`, then `bash logo-redraws/build-logos.sh` |
| Inbox messages | `_post` calls in the `league_*.dart` files |
| Update notices | `updates.dart` |

**Note on `LeagueConfig`:** each saved world keeps its own copy of these
settings. Changing a default only affects leagues created afterwards. To change
a league that is already running, also convert it in `_restoreLeague`; the move
from 18 to 24 hours between games is an example (`oldPace`, `_slowToDaily`).

## Tools for tuning and checking

Run these from `packages/hockey_core`. Each file says at the top what it does.

| Tool | Answers |
| --- | --- |
| `tool/fingerprint.dart` | Did a tidy-up change how the game behaves? |
| `tool/balance.dart` | Do seasons still produce hockey-like numbers? |
| `tool/careers.dart` | Do ability, ageing and morale stay in balance over years? |
| `tool/contracts.dart` | Do payrolls and offseasons work out? |
| `tool/tactics.dart` | Do the tactics still counter each other? |
| `tool/impact.dart` | How much do skill, line fit and tiredness change who wins? |
| `tool/ratings.dart` | How rare is each line fit score? |

`docs/strategy-sims/` holds the experiments behind
[strategy-guide.md](strategy-guide.md). They are a record of one study and are
not kept up to date.
