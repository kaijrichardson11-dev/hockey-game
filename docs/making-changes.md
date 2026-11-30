# Making changes

Recipes for the usual kinds of update. The file map is in
[code-guide.md](code-guide.md).

## Every change

1. Make the change.
2. If players can see it, [add an update notice](#announce-an-update).
3. If the league rules, simulation or generator changed,
   [bump the rules version](#the-rules-version).
4. Run the tests: `tool\test.ps1`.
5. [Deploy](running-the-game.md#deploy-an-update) when you are ready.

## Change a number or a rule

Find it in the "Where to change common things" table in the code guide.

- Settings in `LeagueConfig` are copied into each saved world. A new default
  only affects new leagues. To change the running one too, convert it in
  `_restoreLeague` (`league_saving.dart`).
- Many rules are checked twice: in the app, to show the problem early, and in
  the League, which decides. Both call the same `validate...` function in
  `rules*.dart`, so change it there.
- Some words repeat numbers: the app's descriptions, error messages and inbox
  messages. Search `lib/` and `packages/hockey_core/lib/` for the old number.
- For tuning, run the matching tool in `packages/hockey_core/tool/` before and
  after.

## Add something a manager can do

An order travels through five places. "Team needs" (`setNeeds`) is a small
example to copy; search for that name.

1. **League** (the `league_*.dart` file for the subject). Check the request and
   throw `ArgumentError` with a message a player can read, **before** changing
   anything. Then return an order:

   ```dart
   Map<String, dynamic> setNeeds(String teamId, List<Role> roles) {
     final unique = roles.toSet().toList();
     if (unique.length > maxTeamNeeds) {
       throw ArgumentError('Pick up to $maxTeamNeeds roles.');
     }
     return _order({
       'type': 'needs',
       'team': teamId,
       'roles': [for (final r in unique) r.name],
     });
   }
   ```

2. **`league_commands.dart`**: add `case 'needs':` to `applyCommand`, which
   makes the change. Put everything the change needs in the order: this runs
   again, without the checks, when orders are replayed after a restart.
3. **`server/lib/src/world_service.dart`**: a one-line wrapper,
   `_order(() => league.setNeeds(teamId, roles))`.
4. **`server/lib/src/api.dart`**: a `case 'POST api/...':`. Read the body with
   `_field`, `_choice` or `_choices`, which refuse bad input. Take `teamId` from
   the session, never from the request.
5. **`lib/game_controller.dart`**: a method that calls
   `_order(() => api.post('...', {...}))`. In a screen, use
   `reportOrder(context, game.setNeeds(next))` so a refusal is shown.

Then add a test, and add the order to `tool/fingerprint.dart` so that later
tidy-ups are checked against it too.

**Do not rename or remove an order type, or change what its fields mean.**
Orders already stored are replayed with the new code. Keep handling the old
form.

## Remember something new

For example a new setting on a club.

1. Add the field. A new field on `League` goes in `league.dart` (extensions
   cannot hold data).
2. Write it in `toState`, and read it in `_restoreLeague` **with a default**, so
   worlds saved earlier still load. Players and teams are turned into JSON in
   `codec.dart`; several models have their own `toJson` and `fromJson`.
3. Clear it when it should end (often `_startNextSeason`).
4. Test loading an older save: remove your key from `toState()`, then load it
   with `League.fromState`. `test/updates_test.dart` shows how.

A new database column also needs a schema version step in
`server/lib/src/database.dart`.

## Show something new in the app

1. `league/public_view.dart`: add it to `publicLeague`. **Only send what this
   manager may know.** Hidden ratings, other clubs' plans, bids and reviews must
   never be sent.
2. `client/league_view.dart`: read it in `LeagueView`.
3. Use it in a screen. `GameScope.of(context).league` is the view.

## Send an inbox message

Call `_post(timeMs, text, teamId, link)` in the League. Without `teamId` it goes
to everyone, so send it once, not once for each club. `link` gives the message a
button; the names it can take are listed in `lib/widgets/links.dart`.

## Announce an update

Add an entry to the end of `gameUpdates` in
`packages/hockey_core/lib/src/updates.dart`, with the next number:

```dart
GameUpdate(36, 'Update 36: a short title', [
  'One short line for each change players will notice.',
]),
```

When the new server first starts, every manager gets it in their inbox once.

## The rules version

`engineVersion` is at the top of `league.dart`. Raise it by one when the
generator, the simulation or the league rules change. Finished games are kept as
they were; only a round that was in progress would play out differently.

## Mascots, cities and logos

- Cities, mascots, club codes and colours are in `models/identity.dart`.
- Each logo is a drawing, `logo-redraws/<mascot>.svg`. After changing one, run
  this from Git Bash (it needs Microsoft Edge):

  ```bash
  bash logo-redraws/build-logos.sh
  ```

  It writes `assets/logos/<mascot>.webp`, which the app loads.
- Only mascots listed in `logoMascots` can be chosen in a new league. Leave a
  new mascot out until its logo is built.

## Tidy up code without changing the game

The league is deterministic, so you can prove a tidy-up changed nothing. From
`packages/hockey_core`:

```powershell
& "$env:USERPROFILE\flutter\bin\dart.bat" run tool/fingerprint.dart > before.txt
```

Make the change, then:

```powershell
& "$env:USERPROFILE\flutter\bin\dart.bat" run tool/fingerprint.dart > after.txt
```

```powershell
Compare-Object (Get-Content before.txt) (Get-Content after.txt)
```

No output means identical. It also saves, reloads and replays along the way, and
must report `replaysDiffering=0`. It covers the League, not the app or the
server.

## Traps

- **Names in League extensions.** Inside `extension ... on League`, a plain name
  such as `foo()` finds a top-level function called `foo` (in any imported
  file) *before* a League method called `foo` from another file. Never give a
  League method the same name as a top-level function; that is why there is
  `_develop`, which calls `develop`. The compiler may not warn you.
- **`show` imports.** League methods live in named extensions. If a file imports
  `engine.dart` with `show`, it must also name each part it uses, for example
  `show League, LeagueScouting`.
- **Checkpoints.** `toState` only works between rounds.
- **Randomness.** Use `Rng.keyed(secret, 'unique name')`, never `Random()`, for
  anything in the league.
- **Test timing.** A round is 24 hours, so tests that move the clock must move
  it far enough.
- **App tests** run one file at a time on this PC; `tool\test.ps1` does that.
