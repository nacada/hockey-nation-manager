# Sim Engine Dev Log

Purpose: keep the match-sim and player-generation work aligned across sessions and avoid re-discovering the current state of the systems.

How to use this file after each session:
1. Update `Current Focus` if priorities changed.
2. Add one new entry under `Session Log`.
3. Refresh `Current State` if architecture or behavior changed.
4. Rewrite `Next Session Targets` so the next work starts cleanly.

## Current Focus

Stabilize the current match simulator as a beta-ready core, then shift attention to the world structure around it: league scope, schedule volume, and the data model needed to support a playable global hockey universe.

## Current State

Date: 2026-07-01

What is rules-driven now:
- `loose_puck` is defined in [scripts/sim/match_rules_v2.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/match_rules_v2.gd:32).
- `breakout` is defined in [scripts/sim/match_rules_v2.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/match_rules_v2.gd:43).
- `rush` is now defined as a first-class v2 state with a rush-class marker rather than separate duplicate rush states.
- `rush` now has a separate class-selection roll before outcome resolution, intended to be modified by on-ice badge totals.
- `cycle` is now defined as a first-class v2 state with role-based outcome tables.
- `chance` is now defined as a first-class v2 state with outcomes constrained to `goal`, `cycle`, or defensive `breakout`.
- `faceoff` is now defined as a first-class v2 state with zone-aware follow-up transitions.
- `turnover` is now defined as a first-class v2 state with outcome weights keyed by the state that caused the turnover.
- Loose-puck recovery uses the `loose_puck_recovery` profile from the rules file.
- Loose-puck wins can now transition into `rush`, `cycle`, `chance`, `breakout`, or another `loose_puck`.
- Failed possession events can now flow through breakout outcome weights instead of always using a hardcoded turnover result.
- The intended shared-team-rules direction is now documented as badge-total-driven, not raw stat-weight-driven.
- The live simulator now resolves `rush` transitions through rush-class selection and class-specific outcome weights.
- The live simulator now resolves `cycle` through rule tables plus action/badge bias rather than hardcoded action branches.
- The live simulator now resolves `chance` through its own rule tables instead of the older save/rebound branch.
- The live simulator now reads `state_context.zone` during faceoffs instead of hardcoding every draw to neutral ice.
- `state_context.reference_side` is now the marker that tells the engine which team is attacking on non-neutral faceoffs.
- The live simulator now routes explicit turnovers through a `turnover` state before choosing the counterattack outcome.
- `state_context.turnover_source_state` now marks which state the puck was turned over from.
- The live simulator no longer chooses per-event actions like `pass` or `shoot`; possession states now resolve directly from state outcome tables.
- The live simulator no longer stores player locations or puck locations in game state; it now advances purely through `current_state` and `state_context`.
- The live simulator no longer applies a separate momentum layer; state resolution is now driven only by rules, badges, state context, and highlighted-player bias.
- Player generation no longer assigns a single `chemistry_style`; players now store per-player chemistry links as `[other_player_id, chemistry_value]`.
- Player personality now comes from hidden 0-1 values, and the visible archetype label is derived from those values instead of chosen from a fixed preset.
- The badge library now models state-based sim influence directly, with offensive and defensive weight modifiers instead of action-based pass/shoot bonuses.
- Badge modifiers now scale state weights multiplicatively rather than adding flat deltas, so stacked on-ice badges preserve base table shape better.
- Players now generate separate `skill` and `tendency` badge slot counts rather than one shared badge-slot pool.
- The debug hub now includes a Match Lab mode for quality-based roster setup and multi-match aggregate reporting.
- A first-pass global league scope now exists so the project can move from isolated match testing toward full-world scheduling and season simulation planning.
- A first-pass world population generator scaffold now exists for country-based player pool generation and international roster assembly.
- A first real league registry data file now exists under `data/` so world-building can start from a stable machine-readable source.
- A country organization registry plus loader/save layer now exists for national hockey context, generation inputs, and future development tuning.
- The country registry can now be regenerated from live data sources, and the current build expands to a world-scale dataset using IIHF rankings plus World Bank GDP/population proxies.
- League rules now include seeding order, junior age restrictions, roster size, and domestic-player-share rules so players can be placed into leagues programmatically.
- A first IIHF tournament registry now exists, including official world-championship ladders and Olympic qualification structures plus synthetic lower tiers to absorb the full simulation country list.

What is still hardcoded:
- shot/finish logic is not a full v2 state yet.
- Pass receiver selection is still simulator-driven rather than using `new_puck_carrier` logic from `match_rules_v2.gd`.
- Badge/tag outcome modifiers defined in the rules file are not yet applied by the live engine.
- The main event resolver still lives in [scripts/sim/test_game_simulator.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/test_game_simulator.gd:1) rather than a dedicated state-machine class.
- The live simulator still has a temporary compatibility dependency on stat-weight profiles even though the target rules model is badge totals.
- `SituationEngine` still receives a synthetic location hint derived from state so its older action-weight formulas continue to run.
- Player generation still uses broad skater stat templates rather than strong position-specific templates.
- Chemistry links exist on the player model, but no live system creates or evolves them yet.
- `SituationEngine` still has compatibility shims for the old action-based badge API even though the live sim now uses state-based badge modifiers.

Key files:
- [scripts/sim/match_rules_v2.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/match_rules_v2.gd:1)
- [scripts/sim/test_game_simulator.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/test_game_simulator.gd:1)
- [scripts/sim/player.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/player.gd:1)
- [scripts/sim/player_generator.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/player_generator.gd:1)
- [scripts/sim/development_engine.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/development_engine.gd:1)
- [scripts/sim/situation_engine.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/situation_engine.gd:1)

## Open Decisions

- Decide whether `rush`, `cycle`, and `chance` become full first-class states or remain transition labels into possession sub-resolution.
- Decide whether `test_game_simulator.gd` should evolve into the real engine or be replaced by a cleaner `match_simulator_v2.gd`.
- Decide how much player badge logic should live in rule data versus engine code.
- Decide where chemistry links should be created and updated: team generation, line usage, camps/tournaments, or season play.
- Decide whether chemistry should stay as raw `[other_player_id, chemistry_value]` pairs or move to a more explicit structure later.
- Decide whether the long-term badge model should live entirely in `badge_library.gd`, or whether some state-specific weight logic should migrate into `match_rules_v2.gd`.

## Next Session Targets

- Decide the real Phase 1 world database: which leagues are fully simulated versus background-simmed.
- Design a `league` data structure and storage format.
- Decide whether all non-user-observed leagues should use the full event sim or a summarized sim path.
- Start defining scheduling rules by league.
- Start defining team and roster data ingestion for real-world clubs.
- Expand the country profile table and decide how many players should exist at game start versus be generated lazily.
- Add a loader for `data/leagues.json` once world setup code starts consuming league definitions.
- Expand `data/countries.json` from sample countries to the full playable world and decide which fields stay cached versus derived.
- Decide whether the country list should remain `World Bank countries/economies` or be trimmed to a strict sovereign-state list plus selected hockey entities like Taiwan.
- Add real team data under each league so seeding can move from synthetic `Team 01` placeholders to real clubs.
- Decide whether non-official lower global qualification tiers should exist for every IIHF family or only for men’s senior.
- Keep match-sim tuning incremental instead of reopening large architecture changes unless new balance issues appear.

## Session Log

### 2026-06-30

Summary:
- Confirmed that `match_rules_v2.gd` only had full rule definitions for `loose_puck` and `breakout`.
- Integrated `MatchRulesV2` into the live simulator so loose-puck recovery now uses rules data.
- Added rules-driven post-recovery and breakout transition handling in the simulator.
- Added `rush` as a first-class rules state with class markers like `2-1` and `3-2`, plus class-specific outcome weights.
- Added a separate rush-class selection layer so badges can affect what kind of rush is created before the rush resolves.
- Wired rush resolution into the live simulator so breakout and loose-puck transitions can now select rush class, apply badge bias, and resolve rush outcomes including direct rush goals.
- Removed stored puck/player location state from the simulator and replaced the old grid model with a state-overview debug view.
- Added `cycle` as a first-class rules state and replaced the old hardcoded cycle-success branch with rules-driven cycle resolution.
- Added `chance` as a first-class rules state and constrained it to `goal`, `cycle`, or defensive `breakout`.
- Added `faceoff` as a first-class rules state and made its transitions depend on `state_context.zone` plus `reference_side`.
- Added `turnover` as a first-class rules state and keyed its counterattack outcomes off the source state of the giveaway.
- Removed the simulator momentum system so event resolution no longer adds attack/transition/finish carryover bonuses between states.
- Replaced the old single chemistry-style player field with per-player chemistry link storage on the player model.
- Replaced fixed personality presets with hidden personality values and a derived archetype label.
- Rebuilt the badge library around state-based weight modifiers and split badge capacity into `skill` and `tendency` slots.
- Switched live badge application from additive weight changes to multiplicative weight scaling.
- Added a Match Lab workflow for running repeated custom-quality debug series and collecting aggregate goal/player output.
- Verified the project starts headlessly in Godot after the change.

Files changed:
- [scripts/sim/match_rules_v2.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/match_rules_v2.gd:1)
- [scripts/sim/test_game_simulator.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/sim/test_game_simulator.gd:1)

Notes:
- The rules file is now partially live, but most of the engine is still mixed between rule data and hardcoded simulator flow.
- The next major value is turning `rush` and `cycle` into actual states instead of labels.
- Shared team rules should be modeled as badge total increases, not speed/awareness/hand-eye blends.
- Chemistry links are intentionally stored now without a creation system yet; that direction should be designed before it affects lineup or sim logic.

### 2026-07-01

Summary:
- Treated the current event sim as beta-ready enough to stop expanding states for the moment.
- Benchmarked headless sim speed to estimate world-simulation cost.
- Defined a first-pass playable global league scope focused on major pro leagues, major second tiers, and major junior leagues.
- Estimated that a busy in-season month across the proposed Phase 1 world would take only a few minutes on the current machine.
- Added a scaffold for country-based world player generation so startup populations can scale by hockey strength, interest, and population-style depth.
- Added a machine-readable Phase 1 league registry file with league ids, regions, tiers, types, team counts, and schedule lengths.
- Added a read/write country organization file and a `CountryDatabase` loader so national generation/development data can move out of hardcoded script tables.
- Added a rebuild script for `data/countries.json` and expanded the registry to 219 country/economy entries using official IIHF rankings where available and GDP/population proxy ordering otherwise.
- Added a `LeagueDatabase` loader and a first-pass `WorldRosterSeeder` that seeds generated players into leagues by age, quality, position, and domestic-share rules.
- Added `data/tournaments.json` and a `TournamentDatabase` loader so official IIHF tournaments, qualifiers, and extended lower divisions are represented in data.

Files changed:
- [GLOBAL_LEAGUE_SCOPE.md](/abs/c:/Users/alex/Desktop/hockeynationmanager/GLOBAL_LEAGUE_SCOPE.md:1)
- [scripts/world/world_population_generator.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/world/world_population_generator.gd:1)
- [data/leagues.json](/abs/c:/Users/alex/Desktop/hockeynationmanager/data/leagues.json:1)
- [data/countries.json](/abs/c:/Users/alex/Desktop/hockeynationmanager/data/countries.json:1)
- [scripts/world/country_database.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/world/country_database.gd:1)
- [scripts/world/build_countries_json.py](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/world/build_countries_json.py:1)
- [scripts/world/league_database.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/world/league_database.gd:1)
- [scripts/world/world_roster_seeder.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/world/world_roster_seeder.gd:1)
- [data/tournaments.json](/abs/c:/Users/alex/Desktop/hockeynationmanager/data/tournaments.json:1)
- [scripts/world/tournament_database.gd](/abs/c:/Users/alex/Desktop/hockeynationmanager/scripts/world/tournament_database.gd:1)
- [SIM_ENGINE_DEVLOG.md](/abs/c:/Users/alex/Desktop/hockeynationmanager/SIM_ENGINE_DEVLOG.md:1)

Notes:
- `Every single league in the world` is intentionally not the first implementation target; Phase 1 should stay focused on leagues that materially affect management gameplay.
- The next system-level question is whether background leagues use the same full match sim or a cheaper summarized seasonal sim.

Template for next entry:

### YYYY-MM-DD

Summary:
- 

Files changed:
- 

Notes:
- 
