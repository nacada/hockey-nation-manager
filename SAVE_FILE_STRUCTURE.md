# Save File Structure

Purpose: keep `data/countries.json` static and move all mutable game state into a save payload.

## Top-Level Sections

- `metadata`
  - save version
  - save name
  - created/updated timestamps
- `world`
  - current year and month
  - months elapsed
  - latest world report
  - finalized roster selections
- `countries`
  - one entry per nation
  - mutable country state only
  - rankings, tournament assignments, junior programs, emergent leagues, development state, program finances
- `players`
  - `count`
  - `by_id`
  - full player identity, ratings, badges, chemistry, contract, assignment, and season history
- `leagues`
  - one entry per playable league
  - season status, standings, schedule, results
- `teams`
  - one entry per team
  - roster player ids, finances, season record, history
- `tournaments`
  - per-tournament country assignments and result history
- `history`
  - monthly world reports and other longitudinal save data

## Static vs Mutable

Static baseline stays in [data/countries.json](/abs/c:/Users/alex/Desktop/hockeynationmanager/data/countries.json).

That file should only contain starting definitions such as:

- country identity
- baseline ranking inputs
- baseline hockey strength and interest
- population and GDP inputs
- league links
- starting junior-program templates
- starting development context

Mutable runtime state belongs in the save file:

- current rankings and scores
- tournament assignments
- dynamic country growth
- federation/program money
- player pools and contracts
- team rosters
- season results
- world calendar progression

## Current Implementation

- Static country definitions are loaded by [scripts/world/country_database.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/world/country_database.gd).
- Save payloads are assembled by [scripts/world/save_game_manager.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/world/save_game_manager.gd).
- The debug world flow writes a save to `user://saves/debug_world_save.json`.
