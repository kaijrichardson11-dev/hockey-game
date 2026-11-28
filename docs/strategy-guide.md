# Hockey Dynasty: manager strategy guide (partial)

Status: **partial**. This guide covers only the simulations that finished. The
tactics, staff, free agency, trade, draft and season runs were stopped before
they printed anything, so those areas have no results here. Every number below
comes from a run listed in [results/](strategy-sims/results/) or from the
engine's own tuning tools.

Studied on 2026-11-28. Engine version 21 (`engineVersion`, `league.dart:31`).
The working tree has uncommitted in-progress changes, and the engine was still
changing while this was studied. See "Engine version" below.

## Bottom line (finished runs only)

1. **Start your best goalie.** Starting the backup in every game costs about
   0.89 goals per game and 11 points of win rate. That is the largest effect of
   any single choice measured here, apart from random lines, which is a
   comparison floor rather than a choice. Whether automatic rotation (a backup
   after four straight starts) costs more than it saves is **not known**: the
   season runs that would answer it did not finish.
2. **Lines matter more than anything else measured.** Random lines cost 1.43
   goals per game. Keeping your best nine forwards and six defensemen but
   arranging them for role fit gains 0.64 goals per game over the game's
   automatic lines. Arranging for fit while ignoring overall ratings loses
   0.16 per game, so talent still comes first.
3. **Positions matter a little.** Ignoring positions when filling lines costs
   0.13 goals per game.
4. **Tactics: only one result is clear.** Cycle offense is poor against
   man-to-man defense. Forecheck defense opens the game for both clubs. The
   other tactics settings were not measured here (see "Team tactics").
5. **Not measured at all:** free agency bidding, trades, the draft and
   scouting, finances and staff, and multi-season effects (fatigue, injuries,
   development, morale).

All advice is pre-game planning, which fits the design of no in-game coaching.
Lines can be changed for a single game with "Change lines for this game". Nothing
here suggests adding explanations or dropdowns to the screens.

## What was studied

- **Engine:** `packages/hockey_core`, engine version 21. The per-game runs do
  not import `league.dart` or `updates.dart`, which are the only engine files
  edited during the study. The other 34 files under `lib/` were byte-identical to
  the snapshot taken at about 16:58 local time (see the manifest in
  [results/](strategy-sims/results/engine-snapshot-manifest.sha256)).
- **Edits during the study:** `lib/src/league/league.dart` was edited at 16:46
  and `lib/src/updates.dart` at 17:12, both by someone other than these runs.
  The `tool/balance.dart` run finished at about 16:41, before the 16:46 edit, so
  it reflects the engine as it was before that edit. It does not match the
  snapshot.
- **Not committed:** this file and the scripts in `docs/strategy-sims/` are
  untracked. Nothing was committed, and nothing under `server/data` or the
  running game server was touched.

## Method

- **Clubs.** Four leagues from `generateLeague` with secrets `strat-1` to
  `strat-4`. Each has sixteen clubs, given coaching styles from the same random
  stream as `League.create` (`docs/strategy-sims/common.dart`, `Field.make`). No
  staff are hired.
- **Design.** Each club in turn is the subject, against the other fifteen clubs,
  eight games each, home and away alternating. The subject alone changes between
  the two arms, and each game uses the same random seed in both arms. Differences
  are therefore paired. Intervals are 1.96 times the standard error of the paired
  difference.
- **Baseline tactics.** Both arms use "standard" settings for the subject:
  balanced offense, zone defense, pressure 3, physicality 2, balanced line usage,
  no shadow line, goalie pulled 90 seconds from the end when trailing.
- **Metric.** Goal difference per game, and win rate (shootout wins count).
- **Scale.** Each lines run covers 7,680 games per arm: 4 leagues × 16 subjects
  × 15 opponents × 8 games.

## Team tactics

### Offense against defense: `tool/tactics.dart 1500`

Source: [results/tool_tactics_1500.txt](strategy-sims/results/tool_tactics_1500.txt).
Command, from `packages/hockey_core`: `dart run tool/tactics.dart 1500`. Each cell
is 1,500 games. The row club plays that offense with zone defense against a
club playing balanced offense with the column's defense. Cells show goals scored
/ goals allowed per game, for the row club.

| Offense \ defense | zone | forecheck | trap | man-to-man |
|---|---|---|---|---|
| balanced | 2.73 / 2.52 | 3.11 / 2.81 | 2.76 / 2.74 | 2.88 / 2.71 |
| cycle | 2.78 / 2.50 | 3.04 / 2.76 | 2.79 / 2.59 | 2.53 / 2.75 |
| rush | 2.78 / 2.64 | 3.27 / 2.72 | 2.70 / 2.83 | 2.99 / 2.78 |
| shoot on sight | 2.90 / 2.65 | 3.03 / 2.96 | 2.79 / 2.79 | 2.93 / 2.79 |

Reading the table:

- **Cycle against man-to-man** is the clearest result. Cycle scores 2.53 there,
  against 2.88 for balanced. Net goals (scored minus allowed) are about −0.22
  there, against +0.20 to +0.28 in the other three columns. This matches the
  game's description of cycle as "weak against man-to-man".
- **Forecheck raised goals for both sides in all four rows**, by 0.1 to 0.5
  goals each. For the balanced row, the row club scored 3.11 against 2.73 with
  zone, and the column club scored 2.81 against 2.52. Read this as "forecheck
  opens the game", not as a clean defensive effect.
- **Zone defense held the column club's scoring lowest in every row.** When the
  column club plays zone, it scores 2.50 to 2.65 per game, the lowest in its row.
  That lowers the row club's goals allowed. Zone makes the game tighter for both
  sides.
- **Rush against trap** scored 2.70, against 2.76 for balanced. That is a
  difference of 0.06, too small to read. The game says rush is weak against the
  trap, and this table does not contradict that, but it does not confirm it
  either.
- **Rush against forecheck** scored 3.27, against 3.11 for balanced. That is a
  difference of 0.16. The game says rush is strong against forecheckers. The
  result agrees, but the gap is within noise.

**Uncertainty (estimated, not measured).** The tool prints no intervals. From the
lines runs, the standard deviation of goal difference per game is about 3.0
(`lines_base.txt`, ±0.067 over 7,680 games). Goals for and against each have a
standard deviation of about 2.1, if they are roughly independent. A single cell
mean then has a standard error of about 0.05 goals, and the difference between
two cells about 0.08 goals. For net goals the difference between two cells is
about 0.11, so differences above about 0.2 are the ones worth reading. The cycle
result clears that bar clearly. The forecheck and zone patterns are consistent
across all four rows but were not tested directly.

### Tactics not measured

The per-game runs for pressure (1, 2, 4, 5), physicality (1, 3), line usage
(top-heavy, ride the stars), shadow line (0, 1, 2) and goalie pull timing (never,
150, 240 seconds) were started but stopped before printing. There are no results
for them, and this guide makes no claim about them. The scripts are in
`docs/strategy-sims/tactics_sims.dart`, and they run with
`dart run docs/strategy-sims/tactics_sims.dart <condition> 14`.

## Lines and goalies

All runs are paired per-game runs with standard tactics. The base arm is the
game's automatic lines (`autoPlan`, `lib/src/lineup.dart`) with the starting
goalie first. Results are from [results/](strategy-sims/results/) and use
`docs/strategy-sims/lines_sims.dart <condition> 8`.

| Condition | Goal difference change per game | Win rate change | Source file |
|---|---|---|---|
| Sanity check: no change | 0.000 | 0 | `lines_base.txt` |
| Backup goalie starts every game | **−0.887 ± 0.058** | **−11.3 points** | `goalie_backup_starts.txt` |
| Lines fit-optimized, top 9 F and 6 D by overall | **+0.639 ± 0.074** | **+8.8 points** | `lines_fit_top.txt` |
| Lines fit-optimized, any 13 F and 9 D, overall ignored | −0.161 ± 0.076 | −1.5 points | `lines_fit_only.txt` |
| Top 9 F and 6 D by overall, positions ignored | −0.129 ± 0.070 | −1.4 points | `lines_rank_ignore_position.txt` |
| Random lines, positions ignored | **−1.434 ± 0.075** | **−18.2 points** | `lines_random.txt` |
| Team roles removed | 0.000 in all 7,680 games | 0 | `no_team_roles.txt` |

**Notes on each result:**

- **Goalie.** The condition swaps the two goalies in the plan, so the backup
  starts every game. Goals against rise by 0.86 per game, and save rate falls
  from 90.8% to 88.1%. The cost of rotation itself is not measured.
- **Fit-optimized lines.** The optimizer (`lines_sims.dart`, `_shiftScore`)
  scores each line and pair with the engine's own synergy and line-job terms
  (`synergy.dart`, `match.dart:364-369`), leaving out the hidden team-player
  trait. It uses roles and positions only, never ratings. It is not the same as
  the displayed 1–10 line-fit score, though it is built on the same terms.
- **Overall versus fit.** The top-9 and top-6 arm, which keeps the best players
  and arranges them for fit, wins 0.64 goals per game. The fit-only arm, which
  ignores overall, loses 0.16. Fit is worth arranging only among good players.
- **Positions.** Ignoring positions costs 0.13 goals per game. That is small but
  measurable.
- **Team roles.** Removing captain, letters, quarterback and anchor changed
  nothing in any of 7,680 games. That is an exact zero, which is more likely a
  setup problem than evidence that roles do nothing. I did not check which. Do
  not cite this as a finding.

**Caveat on rank.** For the subject club in these runs, "overall" is the true
rating, because no scouting was involved. A real manager sees scouts' ranges for
their own players, 10 to 16 points wide (`README.md`, "Scouts"). The top-9
choice would then rest on estimates, and the +0.64 would probably shrink.
This was not tested.

## Free agency, trades, draft and scouting, finances

**No finished simulations.** The scripts exist in `docs/strategy-sims/`
(`fa_sims.dart` with `fa_summary.dart`, `trade_sims.dart`, `draft_sims.dart`,
`finance_sims.dart`), but none of them printed usable results. Nothing in this
section is a tested claim.

For whoever runs them next, the rules as written in the code are below.
These are reading notes only, not results.

- **Bids** must fit: every bid placed must fit under the cap at once. A club can
  bid only for as many players as it has depth players at that position earning
  $1.0M or less (`validateBid`, `rules.dart:756`). A club near the cap, or
  without cheap depth, may be unable to bid at all.
- **Asking price** is hidden. A player's "appeal" for an offer is its salary,
  less 5% for each year away from the length they want (`offerAppeal`,
  `contracts.dart:81`). The best appeal among acceptable offers wins
  (`_closeFreeAgency`, `league.dart`).
- **Computer trade answers** require the computer to gain value: at least the
  larger of 200 value points or 5% of what it gives up. Value is cubic in overall
  above 45, with age and salary surplus terms (`tradeValue`, `trades.dart:16`).
  A computer club weakens its lineup only when it receives picks, and then by at
  most 10 lineup points (`computerRefusal`).
- **Picks.** First-round value is set at 14,000 against about 5,500 for round two
  and 2,400 for round three, discounted by 15% per year ahead (`pickValue`,
  `trades.dart:56`).
- **Staff.** The README states that a five-star coach adds up to 1% to ability in
  games and a five-star doctor cuts injury risk by up to 27%. These figures come
  from the README, not from any run here.

## Caveats

- **Hidden ratings.** The simulation uses true ratings, which managers never
  see. Managers see scouts' estimates, and the README notes that only the
  individual attributes stay hidden. A strategy that works on true overall may
  work less well on estimates.
- **Computer clubs.** The field follows the game's computer behaviour, which is
  fixed. Clubs do not adapt to the subject's strategy. The field has no staff,
  and the subject has none either, so staff effects are unmeasured.
- **Horizon.** Every finished run is a single game or a single regular season at
  most. Fatigue carried across weeks, injuries, development, morale, contract
  pressure and playoffs are all outside what these runs can show.
- **Match length.** The runs use the engine's 20-minute periods, the same
  simulation the one-minute game setting runs on (`rules.dart:26`, `README.md`).
  I did not test whether the setting changes results.
- **Noise and sample.** The lines intervals are measured. The tactics-matrix
  uncertainty is estimated. Only one set of four leagues was used.

## Engine version

- Engine version 21 (`league.dart:31`).
- Snapshot: [results/engine-snapshot-manifest.sha256](strategy-sims/results/engine-snapshot-manifest.sha256),
  per-file hashes for the 35 files in `packages/hockey_core/lib`. Taken at about
  16:58 local time on 2026-11-28. The snapshot copy itself lives in the session
  scratchpad, outside the repo, so only the manifest is kept here.
- Relevant file edited after the snapshot: `src/updates.dart` (17:12). The
  per-game runs do not import it.
- Before the 16:46 edit to `league.dart`, `tool/balance.dart` was run. The
  results in `tool_balance_8.txt` are from that earlier state.

Balance tool output for reference, from
`dart run tool/balance.dart 8` (960 games, eight seasons; full text in
[results/tool_balance_8.txt](strategy-sims/results/tool_balance_8.txt)): goals
3.09 per team per game, shots 30.2, save rate 90.2%, power-play rate 16.5%,
overtime 16.7%, shootouts 8.4%, home wins 56.7%, injuries 0.15 per game.

## What would settle the open questions

- **Tactics:** run `tactics_sims.dart` for each condition with 14 games per
  opponent. Then compare each to standard with its paired interval.
- **Goalie rotation:** run `season_sims.dart base` and
  `season_sims.dart goalies_never_rotate` over the same seeds, then pair them
  with `season_compare.dart`. The seasons run through the League engine, so use a
  frozen snapshot.
- **Free agency, trades, draft and scouting, finances:** run the `fa_sims`,
  `trade_sims`, `draft_sims` and `finance_sims` scripts on a frozen snapshot.
  They were written but never completed.

## Reproducing the finished runs

From the project root, in PowerShell:

```powershell
C:\Users\kai\flutter\bin\cache\dart-sdk\bin\dart.exe run docs/strategy-sims/lines_sims.dart lines_base 8
C:\Users\kai\flutter\bin\cache\dart-sdk\bin\dart.exe run docs/strategy-sims/lines_sims.dart goalie_backup_starts 8
C:\Users\kai\flutter\bin\cache\dart-sdk\bin\dart.exe run docs/strategy-sims/lines_sims.dart no_team_roles 8
C:\Users\kai\flutter\bin\cache\dart-sdk\bin\dart.exe run docs/strategy-sims/lines_sims.dart lines_rank_ignore_position 8
C:\Users\kai\flutter\bin\cache\dart-sdk\bin\dart.exe run docs/strategy-sims/lines_sims.dart lines_random 8
C:\Users\kai\flutter\bin\cache\dart-sdk\bin\dart.exe run docs/strategy-sims/lines_sims.dart lines_fit_top 8
C:\Users\kai\flutter\bin\cache\dart-sdk\bin\dart.exe run docs/strategy-sims/lines_sims.dart lines_fit_only 8
```

From `packages/hockey_core`:

```powershell
C:\Users\kai\flutter\bin\cache\dart-sdk\bin\dart.exe run tool/tactics.dart 1500
C:\Users\kai\flutter\bin\cache\dart-sdk\bin\dart.exe run tool/balance.dart 8
```

Each lines run prints its three summary lines to stdout. The files in `results/`
were captured from the same commands.
