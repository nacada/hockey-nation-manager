class_name PlayerTuning
extends RefCounted
## Every knob for how players are born and how they grow, in one place. Everything is a
## bell curve (an average and a standard deviation), so tuning means moving averages and
## widening or narrowing spreads: there are no hard caps.
##
## Quality is 0-100; a player's stats start near 20 + 0.72 x quality, so quality 36 is
## about 46 ability (the bottom of the leagues) and quality 86 about 82 ability.

# ---------------------------------------------------------------------- birth
## Starting quality = bell curve around
##   BIRTH_MEAN_BASE + BIRTH_MEAN_PER_STRENGTH x hockey strength + BIRTH_MEAN_PER_INTEREST x interest
## with spread BIRTH_SD_BASE + BIRTH_SD_PER_STRENGTH x hockey strength.
## Canada (strength 1.0): average 60, spread 12 -> about 1 in 60 is elite (86+).
## A nation with no federation (0.01): average 24, spread 5 -> a league-level player (42+)
## is a 3.5-deviation roll, about 1 in 4,000: possible, but almost never.
const BIRTH_MEAN_BASE := 24.0
const BIRTH_MEAN_PER_STRENGTH := 33.0
const BIRTH_MEAN_PER_INTEREST := 3.0
const BIRTH_SD_BASE := 5.0
const BIRTH_SD_PER_STRENGTH := 7.0
## New 15-year-olds start lower than their roll: quality x INTAKE_SCALE + INTAKE_OFFSET,
## then their nation's bonuses (rinks, towns, talent...) go on top.
const INTAKE_SCALE := 0.62
const INTAKE_OFFSET := 4.0
## Starting badges: a bell curve around quality x badge slots (8 slots), this spread.
const START_BADGE_SD := 0.8

# ---------------------------------------------------------------------- rinks and leagues
## A nation's rinks and leagues move its curve, measured against where it started:
##   average + RINK_MEAN_PER_DOUBLING per doubling of rinks + LEAGUE_MEAN_EACH per league it has
##   teams in beyond the start; spread + RINK_SD_PER_DOUBLING and LEAGUE_SD_EACH the same way.
## Rinks: outdoor + indoor + 4 per complex, plus your store's Backyard Rinks and Indoor Arenas.
## (Fewer rinks or leagues than at the start move it the other way.)
const RINK_MEAN_PER_DOUBLING := 5.0
const RINK_SD_PER_DOUBLING := 1.0
const LEAGUE_MEAN_EACH := 3.0
const LEAGUE_SD_EACH := 0.5
## Rinks added to both sides of the ratio, so a nation with 0-2 rinks doesn't jump around.
const RINK_RATIO_PAD := 5.0

# ---------------------------------------------------------------------- growth
## Yearly ageing: each stat moves by its age curve (DevelopmentEngine.AGE_CURVES, scaled by
## work ethic, ice time, coaching) plus a bell-curved random amount with this spread.
const AGE_NOISE_SD := 0.45
## Monthly league growth (October-April): the average gain per stat for an ideal case,
## scaled by league, age, coaching, competition, work ethic and minutes.
const LEAGUE_MONTH_BASE_GAIN := 0.22
## Each month a player's form is a bell curve around 1 (x the average gain) with this
## spread; each stat then varies around that by MONTH_STAT_SD. High form is a breakout,
## negative form a slump (stats drop).
const MONTH_FORM_SD := 0.9
const MONTH_STAT_SD := 0.5
const BREAKOUT_FORM := 2.5
const SLUMP_FORM := -0.5

# ---------------------------------------------------------------------- badges
## New badges each year: a bell curve around BADGE_YEAR_MEAN / (1 + BADGE_YEAR_FALLOFF x
## badge levels he already has), spread BADGE_YEAR_SD, rounded, never below 0.
## So a player with none gains about 1.8 a year, with 4 levels about 0.6, with 8 about 0.3.
const BADGE_YEAR_MEAN := 1.8
const BADGE_YEAR_FALLOFF := 0.6
const BADGE_YEAR_SD := 0.8


static func birth_mean(strength: float, interest: float) -> float:
	return BIRTH_MEAN_BASE + BIRTH_MEAN_PER_STRENGTH * strength + BIRTH_MEAN_PER_INTEREST * interest


static func birth_sd(strength: float) -> float:
	return BIRTH_SD_BASE + BIRTH_SD_PER_STRENGTH * strength


## How far rinks and leagues move a nation's curve: {"mean", "sd", "doublings", "leagues"}.
static func footprint(rinks_now: int, rinks_start: int, leagues_now: int, leagues_start: int) -> Dictionary:
	var doublings := log((float(rinks_now) + RINK_RATIO_PAD) / (float(rinks_start) + RINK_RATIO_PAD)) / log(2.0)
	var extra := leagues_now - leagues_start
	return {"mean": RINK_MEAN_PER_DOUBLING * doublings + LEAGUE_MEAN_EACH * float(extra),
		"sd": RINK_SD_PER_DOUBLING * doublings + LEAGUE_SD_EACH * float(extra), "doublings": doublings, "leagues": extra}


## A starting quality roll for a nation.
static func roll_birth(strength: float, interest: float, rng: RandomNumberGenerator, mean_add: float = 0.0, sd_add: float = 0.0) -> int:
	var sd := maxf(1.0, birth_sd(strength) + sd_add)
	return clampi(int(round(rng.randfn(birth_mean(strength, interest) + mean_add, sd))), 0, 100)


## A 15-year-old's quality from his roll (before nation bonuses).
static func intake_quality(roll: float) -> float:
	return roll * INTAKE_SCALE + INTAKE_OFFSET


## How many badges a player picks up this year.
static func badges_this_year(badge_points: int, rng: RandomNumberGenerator) -> int:
	var mean := BADGE_YEAR_MEAN / (1.0 + BADGE_YEAR_FALLOFF * float(badge_points))
	return maxi(0, int(round(rng.randfn(mean, BADGE_YEAR_SD))))
