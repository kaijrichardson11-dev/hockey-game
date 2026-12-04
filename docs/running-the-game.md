# Running the game

Flutter is at `%USERPROFILE%\flutter` and is not on PATH. Run the commands
below from the project folder unless they say otherwise.

## Try it on your own PC

Do not do this on port 8080 while the live game is running there.

Build the web app (and again after changing the app):

```powershell
& "$env:USERPROFILE\flutter\bin\flutter.bat" build web --release --no-web-resources-cdn --output build\try-web
```

Start a spare server from the `server` folder:

```powershell
& "$env:USERPROFILE\flutter\bin\dart.bat" run bin/server.dart --port 8099 --data ..\build\try-data --web ..\build\try-web --dev
```

Open http://127.0.0.1:8099, make an account and build a club. Stop the server
with Ctrl+C. The folder `build\try-data` is a whole separate game; delete it to
start over.

| Server option | Effect |
| --- | --- |
| `--port 8080` | Port |
| `--data <folder>` | Where the database is (default `server/data`, the live game) |
| `--web <folder>` | The built web app to serve (default `build/web`, the live one) |
| `--dev` | Test controls in the app's menus: clock speed and finish round |
| `--round-minutes 1440` | How long a round waits before starting by itself. New worlds only |
| `--host 0.0.0.0` | Let other computers on your network connect |
| `--behind-cloudflare` | Used by the live game. Needs `--host 127.0.0.1` |

**The server has no encryption.** With `--host`, passwords cross your network in
plain text. Use it only on a network you trust. The live game is safe to reach
from outside only because it listens on this PC and a Cloudflare tunnel adds
HTTPS.

**The debug screen** lets every signed-in player move the clock and finish
rounds, with or without `--dev`. It changes the league for everyone.

## The scripts

| Script | What it does |
| --- | --- |
| `powershell -File tool\test.ps1` | All the tests. `-Suite rules`, `server` or `app` runs one set |
| `powershell -File tool\deploy.ps1 -CheckOnly` | Shows the live game's state. Changes nothing |
| `powershell -File tool\deploy.ps1 -Name update-36` | Deploys. Asks before restarting |
| `dart run bin/status.dart` (in `server`) | Where the game is, and whether it is safe to restart |
| `dart run bin/reset_password.dart <user name>` (in `server`) | Gives an account a new password. The server can keep running |
| `dart run bin/remove_account.dart --yes <user name>` (in `server`) | Removes an account; the computer runs its club. Stop the server first, or use the deploy switch below |

If Windows refuses to run a script, add `-ExecutionPolicy Bypass` before
`-File`.

## The live game

Two programs keep it online:

1. **The game server**, from the `server` folder:
   `dart run bin/server.dart --host 127.0.0.1 --port 8080 --behind-cloudflare`.
   Its data is in `server\data`, and its output in `startup.log` and
   `startup.err.log` there.
2. **A Cloudflare quick tunnel**, which gives players the public address:
   `cloudflared tunnel --url http://127.0.0.1:8080`.

**Do not stop the tunnel to update the game.** A quick tunnel gets a new address
each time it starts, and players would need the new link.

If the server was off, or the PC asleep, the world catches up when it carries on
(up to 90 days).

### Deploy an update

1. Add the [update notice](making-changes.md#announce-an-update).
2. Run `tool\test.ps1`.
3. Look first: `powershell -File tool\deploy.ps1 -CheckOnly`.
4. `powershell -File tool\deploy.ps1 -Name update-36`

The script checks that no game is being played and that there is a new notice,
builds the web app while the game keeps running, stops only the game server,
backs up `server\data` and checks the copy, swaps in the new app, restarts the
server and checks that it answers. If something fails after the server stops, it
starts the server again. Check the public address yourself afterwards.

| Switch | When |
| --- | --- |
| `-SkipBuild` | The app has not changed, or only to start the server again |
| `-ResetLeague` | **Erases the league** and keeps the accounts, after the backup |
| `-RemoveAccounts <name>,<name>` | Removes those accounts after the backup (see [Remove a player](#remove-a-player)) |
| `-RemoveAccountsContaining <text> -ExpectAccounts <n>` | The same for every account whose name contains the text, if there are exactly that many |
| `-SkipNoticeCheck` | Nothing players can see has changed |
| `-Force` | Restart although a game may be on. That game is played again |
| `-Yes` | Do not ask before restarting |

To start the server again after the PC restarts:

```powershell
powershell -File tool\deploy.ps1 -SkipBuild -SkipNoticeCheck
```

(The tunnel needs starting again too, which gives a new public address.)

**Trying the script safely:** give `-Port`, `-DataDir` and `-WebDir` together,
all different from the live ones. It then works on a spare copy of the game.

### Undo a deploy

The script keeps the previous web app in `build\web-previous` and the data from
just before the restart in `server\data-backup-before-<name>`.

1. Stop the game server (not the tunnel): end the `dart.exe` and `dartvm.exe`
   whose command line has `bin/server.dart` and `--port 8080`.
2. Check out the previous code.
3. Put the old web app back: rename `build\web-previous` to `build\web`.
4. Only if the old code cannot load the newer data, copy the backup over
   `server\data`. **This loses everything that happened since the deploy.**
5. Start the server: `powershell -File tool\deploy.ps1 -SkipBuild -SkipNoticeCheck`.

### Backups

A backup is a copy of the whole `server\data` folder. The database holds every
hidden rating and the password hashes, so keep backups private. Git ignores
`data` and `data-backup*` folders. To make one by hand, stop the server first.

### Start the league over, keeping accounts

**This erases the league for everyone.** Only do it when you mean to.

```powershell
powershell -File tool\deploy.ps1 -ResetLeague -SkipBuild -SkipNoticeCheck -Name before-reset
```

It stops the server, backs up `server\data`, erases the league but keeps the
accounts (`server/bin/reset_league.dart`), and starts the server, which makes a
new league. Everyone builds a club again. Add it to an ordinary deploy to put an
update live and start over at once.

Try it on a spare copy of the data first (see
[Trying the script safely](#deploy-an-update)). To remove the accounts as well,
stop the server and delete the whole `server\data` folder instead.

### Remove a player

```powershell
powershell -File tool\deploy.ps1 -RemoveAccounts <user name> -SkipBuild -SkipNoticeCheck -Name before-removing
```

It stops the server, backs up `server\data`, removes the account for good (which
signs it out) and starts the server again. A club the account ran is run by the
computer from then on: its empty staff jobs and scout places are filled the way
computer clubs fill them, its lines are picked again, and trade offers with it
lapse. Every manager sees a news line saying so. A new manager can later take
the club over and rebuild it. The person could still sign up again under a new
name.

The account names are in the database, which only counts may be printed from.
If you only know part of a name, use `-RemoveAccountsContaining <text>
-ExpectAccounts <how many you expect>`: it stops without changing anything if
the count is different.

## What is saved

The database holds a snapshot of the world, written between rounds; every
finished game; and each order since the snapshot. After a restart the server
loads the snapshot and replays the orders. Finished games stay as they were even
if the rules have changed since; only a round that was in progress is played
again. Older databases and saves are upgraded as they load.

## Security

- Hidden ratings and the world's secret never leave the server. The app cannot
  import the engine, and tests check what the server sends.
- Nor do salary demands, patience or ageing timetables. Game reviews, plans,
  bids and traits go only to the club they belong to.
- Each world has a random 256-bit secret. Player ids, roster order and shirt
  numbers carry no hint of talent.
- Orders apply to the club tied to the signed-in account.
- Passwords are stored as salted PBKDF2-SHA256 hashes, and session tokens only
  as digests. Failed sign-ins are rate limited.
- Anyone who can read `server\data` can read every hidden rating.
