class_name PuckEconomy
extends RefCounted
## Puck Clicker: the economy behind the big puck. Everything lives in one dictionary,
## world_state["clicker"], so it saves with the world.
##
## - Money and buildings stay. Talent is daily: buildings make talent every second and clicks
##   add more; at 7 p.m. the day's talent goes into the new class of 15-year-olds and resets.
##   The day's talent lifts the quality of that day's kids: +0.8 per x10, up to +8.
## - Prospects from your nation pop up while you play: tap one to unlock him (rarity
##   Common / Good / Top / Elite). That's how you get more kids; talent makes them better.
## - Store buildings make money every second, without limit (each one costs 15% more).
##   Your nation's income level also brings a bigger, slightly better class.
## - Upgrades double a building's output, power up clicks or talent; there's always a next one.
## - The clock is real: 2 real hours are a game month, a real day is a game year, and the
##   year turns at 7 p.m. local, when every tournament of the year is played at once.
## - Players pop up to be recruited while you watch; the best 20 you've collected make a
##   lineup whose strength multiplies your income.
## - The puck of the day (by local date) shapes the class born that day (the nation ideal).

const MONTH_SECONDS := 7200.0
## Testing clock: one game month a minute (a year in 12 minutes).
const FAST_MONTH_SECONDS := 60.0
const COST_GROWTH := 1.15
## The year turns (and all the tournaments play) at this local hour.
const TURN_HOUR := 19
## A new career (or leaving the testing clock) gets at least this long before its first turn.
const FIRST_TURN_GAP := 3.0 * 3600.0
## Lineup: 4 forward lines, 3 defence pairs, 2 goalies.
const SLOTS := ["LW", "C", "RW", "LW", "C", "RW", "LW", "C", "RW", "LW", "C", "RW", "LD", "RD", "LD", "RD", "LD", "RD", "G", "G"]
const SLOT_NAMES := ["L1 LW", "L1 C", "L1 RW", "L2 LW", "L2 C", "L2 RW", "L3 LW", "L3 C", "L3 RW", "L4 LW", "L4 C", "L4 RW",
	"D1 LD", "D1 RD", "D2 LD", "D2 RD", "D3 LD", "D3 RD", "Starter", "Backup"]
## Income bonus: +2% per point of lineup rating (a full 70-rated lineup is x2.4), plus up to 20% more for chemistry.
const SQUAD_PER_POINT := 0.02
const SQUAD_CHEM := 0.20
## Recruits: one pops up every so often while you're watching.
const RECRUIT_MIN_WAIT := 35.0
const RECRUIT_MAX_WAIT := 90.0
const RECRUIT_LIFE := 9.0

## id, name, base cost, money per second, talent per second, icon, blurb.
const BUILDINGS := [
	{"id": "backyard", "name": "Backyard Rink", "cost": 15.0, "cps": 0.1, "talent": 0.2, "icon": "backyard", "blurb": "Dad floods the yard every winter."},
	{"id": "tape", "name": "Stick & Tape Shop", "cost": 100.0, "cps": 1.0, "talent": 0.5, "icon": "tape", "blurb": "Black tape, white tape, and a lot of advice."},
	{"id": "minor", "name": "Minor Hockey Club", "cost": 1100.0, "cps": 8.0, "talent": 1.5, "icon": "minor", "blurb": "6 a.m. practices and parents with coffee."},
	{"id": "coach", "name": "Skating Coach", "cost": 12000.0, "cps": 47.0, "talent": 4.0, "icon": "coach", "blurb": "Edges. Edges. Edges."},
	{"id": "resurfacer", "name": "Ice Resurfacer", "cost": 130000.0, "cps": 260.0, "talent": 8.0, "icon": "resurfacer", "blurb": "Fresh sheet between every session."},
	{"id": "junior", "name": "Junior Team", "cost": 1.4e6, "cps": 1400.0, "talent": 20.0, "icon": "junior", "blurb": "Billets, bus trips and a packed barn."},
	{"id": "academy", "name": "Hockey Academy", "cost": 2.0e7, "cps": 7800.0, "talent": 50.0, "icon": "academy", "blurb": "School in the morning, ice all afternoon."},
	{"id": "arena", "name": "Indoor Arena", "cost": 3.3e8, "cps": 44000.0, "talent": 100.0, "icon": "arena", "blurb": "Ten thousand seats and a jumbotron."},
	{"id": "pro", "name": "Pro League", "cost": 5.1e9, "cps": 260000.0, "talent": 250.0, "icon": "pro", "blurb": "Your own top league, with a trophy to chase."},
	{"id": "centre", "name": "National Training Centre", "cost": 7.5e10, "cps": 1.6e6, "talent": 600.0, "icon": "centre", "blurb": "Every national team trains here."},
	{"id": "tv", "name": "TV Deal", "cost": 1.0e12, "cps": 1.0e7, "talent": 1200.0, "icon": "tv", "blurb": "Every game, every night, coast to coast."},
	{"id": "host", "name": "World Cup Host", "cost": 1.4e13, "cps": 6.5e7, "talent": 3000.0, "icon": "host", "blurb": "The whole world comes to play."},
]
const TIER_WORDS := ["Better", "Pro", "Elite", "World-Class", "Legendary", "Mythic", "Cosmic", "Eternal"]
const CLICK_NAMES := ["Taped Blade", "Graphite Stick", "Quick Release", "Toe Drag", "Saucer Pass", "The Michigan",
	"Between the Legs", "Spin-o-rama"]
const TALENT_NAMES := ["Skills Coach", "Video Room", "Power Skating", "Sports Science", "Analytics Department",
	"Mental Coach", "Sleep Lab", "Billet Families"]
## The puck of the day picks one of the nation ideals (NationalProgram.IDEALS).
const IDEAL_ORDER := ["Skating", "Shooting", "Playmaking", "Truculence", "Defense", "Goaltending"]
const IDEAL_BLURB := {
	"Skating": "today's class skates faster",
	"Shooting": "today's class shoots better",
	"Playmaking": "today's class sees the ice better",
	"Truculence": "today's class plays tougher",
	"Defense": "today's class defends better",
	"Goaltending": "today's young goalies are better",
}
## Quality bonus from the day's talent: +0.8 per x10 past 1,000, up to +8 (at 10 trillion).
const TALENT_BASE := 1000.0
const CLASS_BONUS_PER_TENFOLD := 0.8
## Each click also adds half a second of the store's talent.
const CLICK_TALENT_SECONDS := 0.5
const CLASS_BONUS_CAP := 8.0
## Prospects: rarity, base odds, how much each point of talent bonus raises the odds, and the
## base roll (mean, spread) before the usual teenager scaling and bonuses.
const PROSPECT_TIERS := ["Common", "Good", "Top", "Elite"]
const PROSPECT_WEIGHTS := [70.0, 22.0, 7.0, 1.0]
const PROSPECT_ODDS_BOOST := [0.0, 0.1, 0.2, 0.3]
const PROSPECT_ROLL := [[45.0, 8.0], [62.0, 6.0], [76.0, 5.0], [90.0, 4.0]]
## About 20 an hour to start (one every 3 minutes), up to 4x faster as the store grows.
const PROSPECT_WAIT := 180.0
const PROSPECT_LIFE := 9.0
## Golden puck: shows up every few minutes for a few seconds.
const GOLDEN_MIN_WAIT := 150.0
const GOLDEN_MAX_WAIT := 420.0
const GOLDEN_LIFE := 13.0
const FEED_SIZE := 150
const NUMBER_WORDS := ["million", "billion", "trillion", "quadrillion", "quintillion", "sextillion", "septillion",
	"octillion", "nonillion", "decillion"]


static func new_state(now: float) -> Dictionary:
	var state := {"months_done": 0, "fast": false, "money": 0.0, "earned": 0.0, "clicks": 0,
		"talent": 0.0, "buildings": {}, "upgrades": {}, "buffs": [], "last_tick": now, "feed": [], "classes": [],
		"collection": [], "lineup": [], "squad_mult": 1.0, "saved_at": now}
	reschedule(state, now)
	return state


# ======================================================================= the clock

static func month_seconds(state: Dictionary) -> float:
	return FAST_MONTH_SECONDS if bool(state.get("fast", false)) else MONTH_SECONDS


## The real-time schedule: from "seg_start" (when month "seg_index" began) the rest of that
## game year is spread evenly up to "seg_turn" (a 7 p.m.); after that every month is 2 hours,
## so every year ends at 7 p.m. local. The testing clock simply runs a month a minute.
static func reschedule(state: Dictionary, now: float) -> void:
	state["seg_start"] = now
	state["seg_index"] = int(state.get("months_done", 0))
	state["seg_turn"] = next_turn(now + FIRST_TURN_GAP)
	state.erase("anchor")


## The first 7 p.m. (local) at or after `after`.
static func next_turn(after: float) -> float:
	var bias := local_unix(after) - after
	var local := after + bias
	var turn: float = floorf(local / 86400.0) * 86400.0 + float(TURN_HOUR) * 3600.0 - bias
	while turn < after:
		turn += 86400.0
	return turn


static func _boundary(state: Dictionary) -> int:
	return (int(state.get("seg_index", 0)) / 12 + 1) * 12


## Game months that should have been played by now.
static func months_due(state: Dictionary, now: float) -> int:
	if bool(state.get("fast", false)):
		return maxi(0, int(floor((now - float(state.get("fast_anchor", now))) / FAST_MONTH_SECONDS)))
	if not state.has("seg_turn"):
		reschedule(state, now)
	var first := int(state.get("seg_index", 0))
	var boundary := _boundary(state)
	var start := float(state["seg_start"])
	var turn := float(state["seg_turn"])
	if now < turn:
		var step := (turn - start) / float(boundary - first)
		return first + clampi(int(floor((now - start) / step)), 0, boundary - first - 1)
	return boundary + int(floor((now - turn) / MONTH_SECONDS))


## Real time (unix) when game month number `index` (0 = the first) is played.
static func month_end_time(state: Dictionary, index: int) -> float:
	if bool(state.get("fast", false)):
		return float(state.get("fast_anchor", 0.0)) + float(index + 1) * FAST_MONTH_SECONDS
	if not state.has("seg_turn"):
		reschedule(state, Time.get_unix_time_from_system())
	var first := int(state.get("seg_index", 0))
	var boundary := _boundary(state)
	var start := float(state["seg_start"])
	var turn := float(state["seg_turn"])
	if index < boundary:
		return start + (turn - start) * float(index - first + 1) / float(boundary - first)
	var after := index - boundary
	return turn + float(after / 12) * 86400.0 + float(after % 12 + 1) * MONTH_SECONDS


## Switches the testing clock. Turning it off puts you back on the 7 p.m. schedule.
static func set_fast(state: Dictionary, fast: bool, now: float) -> void:
	state["fast"] = fast
	if fast:
		state["fast_anchor"] = now - float(int(state.get("months_done", 0))) * FAST_MONTH_SECONDS
	else:
		reschedule(state, now)


static func local_unix(unix: float) -> float:
	var tz: Dictionary = Time.get_time_zone_from_system()
	return unix + float(tz.get("bias", 0)) * 60.0


static func date_key(unix: float) -> String:
	var d: Dictionary = Time.get_date_dict_from_unix_time(int(local_unix(unix)))
	return "%04d-%02d-%02d" % [int(d["year"]), int(d["month"]), int(d["day"])]


## The puck of the day: the same for everyone on a given (local) date.
static func puck_of_day(unix: float) -> String:
	var key := "puck-" + date_key(unix)
	return String(IDEAL_ORDER[absi(key.hash()) % IDEAL_ORDER.size()])


static func clock_text(unix: float) -> String:
	var t: Dictionary = Time.get_datetime_dict_from_unix_time(int(local_unix(unix)))
	return "%d:%02d" % [int(t["hour"]), int(t["minute"])]


static func duration_text(seconds: float) -> String:
	var s := maxi(0, int(seconds))
	if s >= 86400:
		return "%dd %dh" % [s / 86400, (s % 86400) / 3600]
	if s >= 3600:
		return "%dh %02dm" % [s / 3600, (s % 3600) / 60]
	if s >= 60:
		return "%dm %02ds" % [s / 60, s % 60]
	return "%ds" % s


# ======================================================================= buildings

static func owned(state: Dictionary, index: int) -> int:
	return int((state.get("buildings", {}) as Dictionary).get(String(BUILDINGS[index]["id"]), 0))


## Price of the next `n` of building `index` (each one 15% dearer).
static func building_cost(state: Dictionary, index: int, n: int = 1) -> float:
	var base := float(BUILDINGS[index]["cost"]) * pow(COST_GROWTH, float(owned(state, index)))
	return base * (pow(COST_GROWTH, float(n)) - 1.0) / (COST_GROWTH - 1.0)


## How many you can afford right now (for "Max").
static func affordable(state: Dictionary, index: int) -> int:
	var money := float(state.get("money", 0.0))
	var base := float(BUILDINGS[index]["cost"]) * pow(COST_GROWTH, float(owned(state, index)))
	if money < base:
		return 0
	return int(floor(log(money * (COST_GROWTH - 1.0) / base + 1.0) / log(COST_GROWTH)))


static func buy_building(state: Dictionary, index: int, n: int) -> int:
	if n <= 0:
		return 0
	var cost := building_cost(state, index, n)
	if cost > float(state.get("money", 0.0)):
		return 0
	state["money"] = float(state["money"]) - cost
	var b: Dictionary = state.get("buildings", {})
	var id := String(BUILDINGS[index]["id"])
	b[id] = int(b.get(id, 0)) + n
	state["buildings"] = b
	return n


static func building_cps(state: Dictionary, index: int) -> float:
	return float(BUILDINGS[index]["cps"]) * float(owned(state, index)) * pow(2.0, float(tier(state, String(BUILDINGS[index]["id"]))))


## Money per second from the store alone.
static func store_cps(state: Dictionary) -> float:
	var total := 0.0
	for i in range(BUILDINGS.size()):
		total += building_cps(state, i)
	return total


## Store income times your lineup's bonus (no golden-puck boosts).
static func base_cps(state: Dictionary) -> float:
	return store_cps(state) * float(state.get("squad_mult", 1.0))


static func cps(state: Dictionary, now: float) -> float:
	return base_cps(state) * buff_mult(state, now, "cps")


# ======================================================================= clicks and talent

static func click_value(state: Dictionary, now: float) -> float:
	var t := tier(state, "click")
	var base := pow(2.0, float(mini(t, 3))) + cps(state, now) * 0.01 * float(maxi(0, t - 3))
	return base * buff_mult(state, now, "click")


## Talent a second from the store (each building's upgrades double it).
static func talent_rate(state: Dictionary) -> float:
	var total := 0.0
	for i in range(BUILDINGS.size()):
		total += float(BUILDINGS[i]["talent"]) * float(owned(state, i)) * pow(2.0, float(tier(state, String(BUILDINGS[i]["id"]))))
	return total


static func talent_per_click(state: Dictionary, now: float) -> float:
	return (pow(2.0, float(tier(state, "talent"))) + talent_rate(state) * CLICK_TALENT_SECONDS) * buff_mult(state, now, "talent")


## Returns {"money", "talent"} earned by one click.
static func click(state: Dictionary, now: float) -> Dictionary:
	var money := click_value(state, now)
	var talent := talent_per_click(state, now)
	earn(state, money)
	state["talent"] = float(state.get("talent", 0.0)) + talent
	state["clicks"] = int(state.get("clicks", 0)) + 1
	return {"money": money, "talent": talent}


static func earn(state: Dictionary, amount: float) -> void:
	state["money"] = float(state.get("money", 0.0)) + amount
	state["earned"] = float(state.get("earned", 0.0)) + amount


## Quality points added to this year's class of 15-year-olds.
static func class_bonus(talent: float) -> float:
	return minf(CLASS_BONUS_CAP, CLASS_BONUS_PER_TENFOLD * log(1.0 + talent / TALENT_BASE) / log(10.0))


## Your hockey nation's size, from store income: 1 per x10 money per second.
static func nation_level(state: Dictionary) -> float:
	return log(1.0 + store_cps(state)) / log(10.0)


static func intake_count_mult(state: Dictionary) -> float:
	return 1.0 + 0.1 * nation_level(state)


static func intake_quality(state: Dictionary) -> float:
	return 0.4 * nation_level(state) + class_bonus(float(state.get("talent", 0.0)))


# ======================================================================= upgrades

static func tier(state: Dictionary, key: String) -> int:
	return int((state.get("upgrades", {}) as Dictionary).get(key, 0))


## Buildings owned before tier k of its upgrade unlocks: 1, 5, 25, 50, then every 50.
static func tier_threshold(k: int) -> int:
	if k < 4:
		return [1, 5, 25, 50][k]
	return 50 * (k - 2)


static func tier_word(k: int) -> String:
	if k < TIER_WORDS.size():
		return String(TIER_WORDS[k])
	return "%s %d" % [String(TIER_WORDS[TIER_WORDS.size() - 1]), k - TIER_WORDS.size() + 2]


static func _numbered(names: Array, k: int) -> String:
	if k < names.size():
		return String(names[k])
	return "%s %d" % [String(names[names.size() - 1]), k - names.size() + 2]


## Adds the store's talent up to `until` (unix); talent made after tonight's 7 p.m. waits for that turn.
static func accrue_talent(state: Dictionary, until: float) -> void:
	var from := float(state.get("talent_until", until))
	if until > from:
		state["talent"] = float(state.get("talent", 0.0)) + talent_rate(state) * buff_mult(state, until, "talent") * (until - from)
	state["talent_until"] = maxf(from, until)


## Every upgrade you can buy now, cheapest first: each building's next tier (once you
## own enough), the next click upgrade and the next talent upgrade. There's always a next one.
static func available_upgrades(state: Dictionary) -> Array:
	var out: Array = []
	for i in range(BUILDINGS.size()):
		var b: Dictionary = BUILDINGS[i]
		var k := tier(state, String(b["id"]))
		if owned(state, i) < tier_threshold(k):
			continue
		var mult: float = [10.0, 50.0, 500.0, 50000.0][k] if k < 4 else 50000.0 * pow(100.0, float(k - 3))
		out.append({"key": String(b["id"]), "kind": "building", "icon": String(b["icon"]), "tier": k,
			"name": "%s %ss" % [tier_word(k), String(b["name"])], "cost": float(b["cost"]) * mult,
			"desc": "%ss make twice as much money and talent." % String(b["name"])})
	var c := tier(state, "click")
	out.append({"key": "click", "kind": "click", "icon": "tape", "tier": c, "name": _numbered(CLICK_NAMES, c),
		"cost": 100.0 * pow(15.0, float(c)),
		"desc": "Clicks make twice as much." if c < 3 else "Clicks also make 1% of your money per second."})
	var t := tier(state, "talent")
	out.append({"key": "talent", "kind": "talent", "icon": "star", "tier": t, "name": _numbered(TALENT_NAMES, t),
		"cost": 400.0 * pow(12.0, float(t)), "desc": "Clicks make twice as much talent for today's class."})
	out.sort_custom(func(a, b) -> bool: return float(a["cost"]) < float(b["cost"]))
	return out


static func buy_upgrade(state: Dictionary, up: Dictionary) -> bool:
	var cost := float(up["cost"])
	if cost > float(state.get("money", 0.0)):
		return false
	state["money"] = float(state["money"]) - cost
	var u: Dictionary = state.get("upgrades", {})
	var key := String(up["key"])
	u[key] = int(u.get(key, 0)) + 1
	state["upgrades"] = u
	return true


# ======================================================================= golden puck

static func buff_mult(state: Dictionary, now: float, kind: String) -> float:
	var m := 1.0
	for b in state.get("buffs", []):
		var buff: Dictionary = b
		if String(buff.get("kind", "")) == kind and float(buff.get("until", 0.0)) > now:
			m *= float(buff.get("mult", 1.0))
	return m


static func active_buffs(state: Dictionary, now: float) -> Array:
	var out: Array = []
	for b in state.get("buffs", []):
		var buff: Dictionary = b
		if float(buff.get("until", 0.0)) > now:
			out.append(buff)
	state["buffs"] = out
	return out


## Tapping a golden puck. Returns what it did.
static func golden(state: Dictionary, now: float, rng: RandomNumberGenerator) -> String:
	var roll := rng.randf()
	var buffs: Array = active_buffs(state, now)
	if roll < 0.40:
		buffs.append({"kind": "cps", "mult": 7.0, "until": now + 77.0, "name": "Power play"})
		state["buffs"] = buffs
		return "Power play! Income x7 for 77 seconds."
	if roll < 0.55:
		buffs.append({"kind": "click", "mult": 777.0, "until": now + 13.0, "name": "Hat trick"})
		state["buffs"] = buffs
		return "Hat trick! Clicks x777 for 13 seconds."
	if roll < 0.75:
		buffs.append({"kind": "talent", "mult": 10.0, "until": now + 60.0, "name": "Scouts in the stands"})
		state["buffs"] = buffs
		return "Scouts in the stands! Talent x10 for 60 seconds."
	var lucky := minf(float(state.get("money", 0.0)) * 0.15, base_cps(state) * 900.0) + 13.0
	earn(state, lucky)
	return "Bar down! +%s" % money_text(lucky)


# ======================================================================= text

static func money_text(x: float) -> String:
	if x < 1000.0:
		return "$%s" % (("%.1f" % x) if x < 10.0 and absf(x - roundf(x)) > 0.05 else str(int(floor(x))))
	if x < 1.0e6:
		return "$" + _commas(int(floor(x)))
	var e := int(floor(log(x) / log(1000.0)))
	var word_index := clampi(e - 2, 0, NUMBER_WORDS.size() - 1)
	return "$%.3f %s" % [x / pow(1000.0, float(word_index + 2)), String(NUMBER_WORDS[word_index])]


static func number_text(x: float) -> String:
	return money_text(x).substr(1)


static func _commas(n: int) -> String:
	var digits := str(n)
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return out


static func add_feed(state: Dictionary, when: String, text: String) -> void:
	var feed: Array = state.get("feed", [])
	feed.append({"when": when, "text": text})
	if feed.size() > FEED_SIZE:
		feed = feed.slice(feed.size() - FEED_SIZE, feed.size())
	state["feed"] = feed


# ======================================================================= lineup

## How well a player fits a lineup slot: his ability, less if he's out of position.
static func slot_rating(p, slot: int) -> float:
	if p == null:
		return 0.0
	var want := String(SLOTS[slot])
	var pos := String(p.position)
	var fit := 1.0
	if want == "G" or pos == "G":
		fit = 1.0 if want == pos else 0.2
	elif (want in ["LD", "RD"]) != (pos in ["LD", "RD"]):
		fit = 0.75
	elif want != pos:
		fit = 0.92
	return float(p.current_ability) * fit


## Lineup strength. `players` holds the slot's player (or null) for each of the 20 slots.
## Returns {"rating", "chemistry", "filled", "mult"}.
static func squad_strength(players: Array) -> Dictionary:
	players = players.duplicate()
	players.resize(SLOTS.size())
	var total := 0.0
	var filled := 0
	for i in range(SLOTS.size()):
		var p = players[i]
		if p != null:
			filled += 1
			total += slot_rating(p, i)
	var groups: Array = []
	for line in range(4):
		groups.append([players[line * 3], players[line * 3 + 1], players[line * 3 + 2]])
	for pair in range(3):
		groups.append([players[12 + pair * 2], players[13 + pair * 2]])
	var chem := 0.0
	for g in groups:
		chem += LineChemistry.group(g)
	chem /= float(groups.size())
	var rating := total / float(SLOTS.size())
	return {"rating": rating, "chemistry": chem, "filled": filled,
		"mult": 1.0 + SQUAD_PER_POINT * rating * (1.0 + SQUAD_CHEM * chem)}


# ======================================================================= prospects

## How much faster prospects pop up: nation size, Minor Hockey Clubs and Academies (1x-4x).
static func prospect_rate(state: Dictionary) -> float:
	return clampf(1.0 + 0.1 * nation_level(state) + 0.01 * float(owned(state, 2)) + 0.03 * float(owned(state, 6)), 1.0, 4.0)


## Rolls a prospect's rarity (0-3); a big talent day makes the rare ones likelier.
static func roll_prospect_tier(state: Dictionary, rng: RandomNumberGenerator) -> int:
	var bonus := class_bonus(float(state.get("talent", 0.0)))
	var weights: Array = []
	var total := 0.0
	for t in range(PROSPECT_TIERS.size()):
		var w := float(PROSPECT_WEIGHTS[t]) * (1.0 + float(PROSPECT_ODDS_BOOST[t]) * bonus)
		weights.append(w)
		total += w
	var roll := rng.randf() * total
	for t in range(weights.size()):
		roll -= float(weights[t])
		if roll <= 0.0:
			return t
	return 0


static func prospect_roll(tier: int, rng: RandomNumberGenerator) -> float:
	var band: Array = PROSPECT_ROLL[clampi(tier, 0, PROSPECT_ROLL.size() - 1)]
	return clampf(rng.randfn(float(band[0]), float(band[1])), 1.0, 100.0)
