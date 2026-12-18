# Roadmap

What's next and what's been talked about. Move items to `CHANGELOG.md` when they ship.
Design rules that stay fixed are at the bottom.

## Next up
1. **Injuries**: from hits, blocked shots and fights; short and long term; injury-prone players.
   Out-of-lineup handling in leagues, squads and lines.
2. **Testing pass on the phone**: v14/v15 features (lines, division games, rivalries, chemistry)
   haven't run in Godot yet. Also speed with 201 nations (first load, January, July market).
3. **National team head coach**: hire a coach with a style and ratings; affects tournament
   play and camp quality; contracts, firing, poaching.

## Planned
- **Federation finances**: attendance, TV, sponsors (follow medals), government grants against
  camps, rinks and staff. Money as the main limit for small nations.
- **Board and fan expectations**: yearly goals by difficulty tier; budget cuts or firing if missed.
- **Box scores and play-by-play for any game**, with three stars.
- **Aging curves by position** (goalies peak late); veterans step down to lower leagues before retiring.
- **News feed and inbox**: headlines from world events.
- **Nation stats pages**: results over time, all-time leaders, ranking graph.
- **Achievements** per difficulty tier.
- **Women's hockey**: a separate pyramid and talent pool.
- **Character creator**: manager avatar, editing any player, custom players (pixel face generator).
- **Player development rework**: league-based growth together with the camp rework.
- **Team colours** driving UI colours.
- **Host spot and pre-qualifying** for the Olympics.

## Known limits
- Lower-division sizes are cut into 6s, so a few nations start a tier off their real division.
- Seasons recorded before v14 lack games played; chemistry estimates 30 games for them.
- Populations and GDP in `countries.json` are rounded estimates.

## Fixed design rules
- Mobile, portrait. Tiles show just enough info; tap for details (no "tap for more" hints).
- No hidden potential: skill comes from camps, leagues, age and personality.
- Tournament games are watch-only: no in-game coaching actions.
- Real leagues never expand; founded leagues can.
- Static, real-world starting ranking and divisions so the nation sets the difficulty.
