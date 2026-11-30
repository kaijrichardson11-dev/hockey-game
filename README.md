# Hockey Dynasty

An online hockey management game, built with Flutter and Dart. A server on your
PC runs one league; players sign in through a web app.

## Guides

| Guide | Read it to |
| --- | --- |
| [Code guide](docs/code-guide.md) | Find your way around the code, and find where to change something |
| [Making changes](docs/making-changes.md) | Follow a recipe: a new action, new saved data, an update notice, logos |
| [Running the game](docs/running-the-game.md) | Run it, test it, deploy it, undo a deploy |
| [How the game works](docs/how-the-game-works.md) | Look up what the game does |
| [Strategy guide](docs/strategy-guide.md) | Play well (a study from one version of the game) |

## Quick start

Flutter is installed at `%USERPROFILE%\flutter` and is not on PATH. To try the
game, follow [Try it on your own PC](docs/running-the-game.md#try-it-on-your-own-pc).

Day to day, from the project folder:

```powershell
powershell -File tool\test.ps1
```

```powershell
powershell -File tool\deploy.ps1 -CheckOnly
```

## Layout

| Folder | Contents |
| --- | --- |
| `packages/hockey_core/` | The game: rules, match simulation and the league. `hockey_core.dart` is what the app may use; `engine.dart` is server only |
| `server/` | Accounts, SQLite database, clock and web API |
| `lib/` | The Flutter app |
| `test/` | App tests (the other two folders have their own) |
| `tool/` | Test and deploy scripts |
| `docs/` | Guides |
| `assets/`, `logo-redraws/` | Club logos, and the drawings they are built from |

## Keep in mind

- Hidden ratings never leave the server, and the app never imports the engine.
- `server/data` holds every secret and the password hashes. Never share or
  commit it.
- Saved leagues must keep loading, and stored orders must keep replaying. See
  [Saving, replaying and randomness](docs/code-guide.md#saving-replaying-and-randomness).

## Roadmap

1. **Hockey simulation and league** (done).
2. **Online foundation:** server, accounts, database, scheduler (done).
3. **Scouting and drafting** (done).
4. **Careers:** development, ageing, personalities, morale (done).
5. **Playbooks:** collectible plays, mastery, play editor.
6. **Management:** contracts, cap, free agency, trades, staff, finances (done).
7. **World:** multiple leagues, global rankings, international play. Done so
   far: the World tab, power rankings, awards and the hall of fame.
