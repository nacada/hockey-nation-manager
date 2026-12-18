# Roadmap

What's next and what's been talked about. Move items to `CHANGELOG.md` when they ship.
Design rules that stay fixed are at the bottom.

## Next up
1. **Injuries**: from hits, blocked shots and fights; short and long term; injury-prone players.
   Out-of-lineup handling in leagues, squads and lines.
2. **Testing pass on the phone**: v14/v15 features (lines, division games, rivalries, chemistry)
   haven't run in Godot yet. Also speed with 201 nations (first load, January, July market).
3. **Balance pass on money**: watch federation balances over 5-10 seasons (small and big nations),
   coach salaries vs budgets, prize money.

## Planned
- **Names that follow looks**: a player from a minority background could draw his name from that culture (now names and looks are picked separately).
- **History mode eras**: 2010, 1998, 1980, 1972 starts with era nations, rankings and divisions.
- **Team logos**: player-made logos from logo packs on league teams.
- **Assistant staff**: goalie coach, scouts, physio (once injuries exist).
- **Hosting tournaments**: bid to host; ticket money, home crowd.
- **Aging curves by position** (goalies peak late); veterans step down to lower leagues before retiring.
- **News feed and inbox**: headlines from world events.
- **Nation stats pages**: results over time, all-time leaders, ranking graph.
- **Achievements** per difficulty tier.
- **Women's hockey**: a separate pyramid and talent pool.
- **Creator extras**: edit coaches' faces; choose height and weight for created players.
- **Player development rework**: league-based growth together with the camp rework.
- **Team colours** driving UI colours.
- **Host spot and pre-qualifying** for the Olympics.

## Dropped
- Box scores and play-by-play for every game in the world (too much data to keep).
- Getting fired (the board changes your money, never your job).

## Known limits
- Town camps run for every nation every month: check the month-advance speed on the phone.
- Lower-division sizes are cut into 6s, so a few nations start a tier off their real division.
- Seasons recorded before v14 lack games played; chemistry estimates 30 games for them.
- Populations and GDP in `countries.json` are rounded estimates.

## Fixed design rules
- Mobile, portrait. Tiles show just enough info; tap for details (no "tap for more" hints).
- No hidden potential: skill comes from camps, leagues, age and personality.
- Tournament games are watch-only: no in-game coaching actions.
- No firing: board confidence only moves money.
- Homeland first: a nation always gets its own-national coach when it asks, and never loses him.
- Real leagues never expand; founded leagues can.
- Static, real-world starting ranking and divisions so the nation sets the difficulty.
