# Hockey Nation Manager

A mobile (portrait) hockey management game in Godot 4. You run a nation's hockey
program: youth camps, development, leagues, rinks and national teams, in a world with
every country, the real IIHF ranking and division pyramids.

## Run it
Open `project.godot` in Godot 4 (desktop or the Android editor). The main menu shows
the build number (also in `project.godot` under `config/version`).

## Where things are
- `scripts/sim/`: players, match engine and quick sim, line chemistry, badges, traits
- `scripts/world/`: month-by-month world cycle, leagues, tournaments, IIHF divisions,
  rankings, rivalries, market, history book, save/load
- `scripts/ui/`: phone UI (home, players, program, nation, world, matches)
- `data/`: countries, cities, tournament seeds and other tables

## Builds
Each build bumps `config/version` (shown on the main menu). See `CHANGELOG.md` for patch notes
and `ROADMAP.md` for what's next.
