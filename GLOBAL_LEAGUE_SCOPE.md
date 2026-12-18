# Global League Scope

Purpose: define a realistic first playable worldwide hockey structure and estimate how expensive it is to simulate a month of games with the current engine.

## Scope Decision

`Every single league in the world` is too broad for a first implementation. That would include:
- top pro leagues
- second tiers
- junior leagues
- college/university leagues
- women's leagues
- semi-pro and regional leagues

Phase 1 should instead target the major playable ecosystem:
- top pro leagues
- key second tiers
- major North American junior leagues
- a small number of extra feeder leagues where scouting/development value is high

Once that is stable, we can expand by region.

## Current Sim Speed

Local benchmark on this machine, using the current headless Godot exporter:
- about `100 games` simulated in `8.65 seconds`
- current working estimate: `0.0865 seconds per game`

Assumptions:
- regular sim only
- no UI rendering
- current event count of `180` per game
- no extra season-management overhead yet beyond basic match simulation

## Phase 1 League List

These are the leagues worth supporting first.

| League | Region | Tier | Teams | Games / Team | Season Games | Est. Games / Month |
|---|---|---:|---:|---:|---:|---:|
| NHL | North America | 1 | 32 | 82 | 1312 | 187 |
| AHL | North America | 2 | 32 | 72 | 1152 | 165 |
| ECHL | North America | 3 | 30 | 72 | 1080 | 154 |
| OHL | Canada / US | Junior | 20 | 68 | 680 | 97 |
| WHL | Canada / US | Junior | 23 | 68 | 782 | 112 |
| QMJHL | Canada | Junior | 18 | 64 | 576 | 82 |
| USHL | United States | Junior | 16 | 62 | 496 | 71 |
| KHL | Eurasia | 1 | 23 | 68 | 782 | 112 |
| SHL | Sweden | 1 | 14 | 52 | 364 | 52 |
| HockeyAllsvenskan | Sweden | 2 | 14 | 52 | 364 | 52 |
| Liiga | Finland | 1 | 16 | 60 | 480 | 69 |
| National League | Switzerland | 1 | 14 | 52 | 364 | 52 |
| Swiss League | Switzerland | 2 | 10 | 45 | 225 | 32 |
| DEL | Germany | 1 | 14 | 52 | 364 | 52 |
| DEL2 | Germany | 2 | 14 | 52 | 364 | 52 |
| Czech Extraliga | Czechia | 1 | 14 | 52 | 364 | 52 |
| Maxa Liga | Czechia | 2 | 14 | 52 | 364 | 52 |
| Slovak Extraliga | Slovakia | 1 | 12 | 54 | 324 | 46 |
| EliteHockey Ligaen | Norway | 1 | 10 | 45 | 225 | 32 |
| Metal Ligaen | Denmark | 1 | 9 | 48 | 216 | 31 |
| Ligue Magnus | France | 1 | 12 | 44 | 264 | 38 |
| EIHL | United Kingdom | 1 | 10 | 54 | 270 | 39 |
| ICEHL | Central Europe | 1 | 13 | 48 | 312 | 45 |
| Polska Hokej Liga | Poland | 1 | 9 | 40 | 180 | 26 |
| Asia League Ice Hockey | Asia | 1 | 5 | 32 | 80 | 11 |

Notes:
- `Season Games = teams * games_per_team / 2`
- `Est. Games / Month` is a planning estimate using a roughly `7-month` regular season cadence
- exact monthly totals will vary by real schedule density and international breaks

## Estimated Runtime

For the Phase 1 list above:
- total season games: `11,984`
- estimated in-season games per month: about `1,712`
- estimated sim time per in-season month: `1,712 * 0.0865 = 148.1 seconds`

Rounded estimate:
- about `2.5 minutes` to simulate one busy regular-season month

Practical buffer:
- with scheduling logic, standings updates, injuries, transactions, development, and save I/O, budget closer to `4-8 minutes` per in-season month until the full season layer exists

## What Phase 2 Would Add

After Phase 1:
- NCAA conferences
- SPHL / FPHL / LNAH
- Mestis
- AlpsHL
- Belarus
- Austria lower tiers
- Romania / Hungary shared competitions
- women's top leagues
- more junior and U20 systems by country

That is where the database grows sharply.

## Recommended Build Order

1. North America core
2. Top European first divisions
3. European second divisions with promotion/relegation hooks
4. Junior / feeder leagues
5. International competitions and tournaments

## Data Model We Will Need

Each league should eventually define:
- `league_id`
- `name`
- `region`
- `country`
- `tier`
- `league_type` (`pro`, `junior`, `college`, `women`, `international`)
- `team_count`
- `games_per_team`
- `season_start_month`
- `season_end_month`
- `playoff_team_count`
- `promotion_target`
- `relegation_target`
- `import_rules`
- `roster_rules`
- `age_rules`

## Open Questions

- Do we want true real-world structure, or a curated fictionalized version of the world with real leagues and teams?
- Do we include only leagues we can scout/play/manage directly, or also background leagues used only for development?
- Do we simulate every game in every playable league in full, or use summarized sim for low-priority leagues?
- Should junior and European second divisions use the exact same event-level sim, or a cheaper seasonal abstraction?
