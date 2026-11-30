# Hockey Dynasty: notes for working on this code

An online hockey management game: a Flutter web app (`lib/`), a Dart server
(`server/`) and the game itself in a shared package (`packages/hockey_core/`).
People play a live copy hosted from this PC.

Read `docs/code-guide.md` first for the file map and where tuning numbers live,
`docs/making-changes.md` for recipes, and `docs/running-the-game.md` for the
live game.

## Commands

- Tests: `powershell -File tool\test.ps1` (`-Suite rules` is the quick check for
  a rules change). App tests must run one at a time; the script does that.
- Live game state, changing nothing: `powershell -File tool\deploy.ps1 -CheckOnly`
- Flutter is at `%USERPROFILE%\flutter`, not on PATH.

## Rules for the live game

- Every restart or deploy needs the owner's approval first. Say what it
  changes. Deploy with `tool\deploy.ps1`.
- Stop only the game server. Leave `cloudflared` running: restarting a tunnel
  changes the public address.
- Never reset the league unless asked in so many words.
- Every change players can see needs an entry in
  `packages/hockey_core/lib/src/updates.dart` before it is deployed.
- `server/data` holds every hidden rating and the password hashes. Print only
  counts from it, never account details, and never commit it.
- Port 8080 is the live game. Try things on another port with separate data and
  web folders.
- Commit or push only when asked.

## Rules for the code

- The app never imports `engine.dart`. What a manager may not know is never sent
  to the app (`league/public_view.dart`).
- Old saves must load and stored orders must replay: give new saved values a
  default; never rename an order type or change what its fields mean.
- League randomness always comes from `Rng.keyed(secret, ...)`.
- Raise `engineVersion` when the rules, simulation or generator change.
- `League` is split into `extension` files. Never give a `League` method the
  same name as a top-level function: inside an extension the function wins.
- For a tidy-up that should not change behaviour, compare
  `tool/fingerprint.dart` output before and after (run from
  `packages/hockey_core`).
- When a change alters a rule or number the guides describe, update them.
