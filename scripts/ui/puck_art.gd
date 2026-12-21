class_name PuckArt
extends RefCounted
## Pixel art for Puck Clicker: the puck of the day (a 40x40 top-down puck whose crest and
## colours follow the day's ideal, with wear rolled from the date) and the store icons.
## Draw the textures with nearest filtering.

const SIZE := 40
## Crest colour per ideal; "gold" is the golden puck.
const THEME := {
	"Skating": Color(0.45, 0.82, 1.0),
	"Shooting": Color(0.95, 0.30, 0.28),
	"Playmaking": Color(0.42, 0.88, 0.48),
	"Truculence": Color(1.0, 0.60, 0.18),
	"Defense": Color(0.68, 0.52, 1.0),
	"Goaltending": Color(1.0, 0.86, 0.30),
	"gold": Color(1.0, 0.95, 0.70),
}

const PALETTE := {
	"K": Color(0.08, 0.09, 0.11), "W": Color(0.96, 0.97, 0.98), "w": Color(0.74, 0.88, 0.98),
	"R": Color(0.86, 0.22, 0.22), "B": Color(0.22, 0.42, 0.86), "Y": Color(0.98, 0.80, 0.22),
	"G": Color(0.30, 0.70, 0.36), "N": Color(0.55, 0.34, 0.18), "S": Color(0.62, 0.66, 0.72),
	"O": Color(1.0, 0.58, 0.18), "D": Color(0.36, 0.40, 0.46),
}
const ICONS := {
	"backyard": ["............", "..GG........", ".GGGG.......", "GGGGGG......", "..NN.SSSSSS.", ".SSSSwwwwwwS",
		"SwwwwwwRwwwS", "SwwKwwwRwwwS", "SwwwwwwRwwwS", ".SSSSSSSSSS."],
	"tape": ["..........K.", ".........K..", "........K...", ".......K....", "......WW....", ".....WW.....",
		"....K.......", "...K........", ".KKK........", "KKK........."],
	"minor": ["..RR....RR..", ".RRRRWWRRRR.", "RRRRRWWRRRRR", "RR.RRRRRR.RR", "...RRWWRR...", "...RRWWRR...",
		"...RRRRRR...", "...WWWWWW...", "...RRRRRR...", "............"],
	"coach": ["............", "....SSSSS...", "...SSSSSSS..", "..SSSKSSSSSS", "..SSSSSSSSSS", "...SSSSSSS..",
		"....SSSSS...", ".......K....", "......K.....", ".....K......"],
	"resurfacer": ["............", "....SSSS....", "...SwwwS....", "BBBBBBBBBBB.", "BWWBBBBBBBBB", "BBBBBBBBBBBB",
		"BBBBBBBBBBBB", "SSSSSSSSSSSS", ".KK.....KK..", ".KK.....KK.."],
	"junior": ["...BBBBB....", "..BBBBBBB...", ".BBBBBBBBB..", ".BBBWWWBBBB.", ".BBW...WBBB.", ".BBW.K.KBB..",
		".BB.....B...", "..B..KKK....", "............", "............"],
	"academy": [".....R......", ".....RR.....", ".....K......", "...YYYYYY...", "..YYYYYYYY..", ".NNNNNNNNNN.",
		".NWNNWNNWNN.", ".NNNNNNNNNN.", ".NWNNKKNWNN.", ".NNNNKKNNNN."],
	"arena": ["............", "...SSSSSS...", "..SSSSSSSS..", ".SSSSSSSSSS.", "SSSSSSSSSSSS", "SBBBBBBBBBBS",
		"SBWBWBWBWBBS", "SBBBBKKBBBBS", "SSSSSKKSSSSS", "............"],
	"pro": ["YY.YYYYYY.YY", "Y..YYYYYY..Y", "Y..YYYYYY..Y", ".YYYYYYYYYY.", "...YYYYYY...", "....YYYY....",
		".....YY.....", ".....YY.....", "...NNNNNN...", "...NNNNNN..."],
	"centre": ["............", "............", ".KK......KK.", ".KK......KK.", "KKKSSSSSSKKK", "KKKSSSSSSKKK",
		".KK......KK.", ".KK......KK.", "............", "............"],
	"tv": ["...K....K...", "....K..K....", ".....KK.....", "SSSSSSSSSSSS", "SBBBBBBBBBSS", "SBwwwwwwwBSR",
		"SBwwRRwwwBSS", "SBBBBBBBBBSG", "SSSSSSSSSSSS", "..KK....KK.."],
	"host": ["....BBBB....", "..BBGGBBBB..", ".BGGGGBBBBB.", ".BBGGBBBGGB.", "BBBBBBBGGGBB", "BBBGGBBBGGBB",
		".BBGGGBBBBB.", ".BBBGBBBBBB.", "..BBBBBGGB..", "....BBBB...."],
	"disk": ["BBBBBBBBBB..", "BBWWWWWWBB..", "BBWWWWWWBB..", "BBWWWWWWBB..", "BBBBBBBBBB..", "BBSSSSSSBB..",
		"BBSSKSSSBB..", "BBSSKSSSBB..", "BBBBBBBBBB..", "............"],
	"dice": ["............", ".WWWWWWWWW..", ".WKWWWWWKW..", ".WWWWWWWWW..", ".WWWWKWWWW..", ".WWWWWWWWW..",
		".WKWWWWWKW..", ".WWWWWWWWW..", "............", "............"],
	"gear": ["....SS......", ".S.SSSS.S...", "..SSSSSS....", ".SSSKKSSS...", "SSSKKKKSSS..", ".SSSKKSSS...",
		"..SSSSSS....", ".S.SSSS.S...", "....SS......", "............"],
	"star": [".....Y......", "....YYY.....", "....YYY.....", "YYYYYYYYYYY.", ".YYYYYYYYY..", "..YYYYYYY...",
		"..YYY.YYY...", ".YYY...YYY..", ".YY.....YY..", "............"],
}

static var _icon_cache := {}


static func icon(id: String) -> ImageTexture:
	if _icon_cache.has(id):
		return _icon_cache[id]
	var rows: Array = ICONS.get(id, ICONS["star"])
	var h := rows.size()
	var w := String(rows[0]).length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(h):
		var row := String(rows[y])
		for x in range(mini(w, row.length())):
			var ch := row[x]
			if PALETTE.has(ch):
				img.set_pixel(x, y, PALETTE[ch])
	var tex := ImageTexture.create_from_image(img)
	_icon_cache[id] = tex
	return tex


## The puck: "ideal" picks the crest, "seed_text" (the date) the wear and shades.
static func puck(ideal: String, seed_text: String) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(("%s|%s" % [ideal, seed_text]).hash())
	var gold := ideal == "gold"
	var crest: Color = THEME.get(ideal, THEME["Skating"])
	crest = Color.from_hsv(fposmod(crest.h + rng.randf_range(-0.03, 0.03), 1.0), crest.s, crest.v)
	var body := Color(0.10, 0.10, 0.12) if not gold else Color(0.86, 0.66, 0.16)
	body = body.lerp([Color(0.05, 0.06, 0.12), Color(0.14, 0.10, 0.10), Color(0.10, 0.12, 0.10)][rng.randi_range(0, 2)], 0.35) if not gold else body
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := (SIZE - 1) / 2.0
	var grips := 20 + 4 * rng.randi_range(0, 3)
	var ring_r := rng.randf_range(12.0, 13.5)
	for y in range(SIZE):
		for x in range(SIZE):
			var dx := float(x) - c
			var dy := float(y) - c
			var d := sqrt(dx * dx + dy * dy)
			if d > c + 0.3:
				continue
			# Light from the top left.
			var shade := clampf(1.0 - (dx + dy) / (SIZE * 1.4), 0.7, 1.25)
			var col := body * shade
			if d > c - 2.4:
				# The knurled grip around the edge.
				var a := atan2(dy, dx)
				var sector := int(floor((a + PI) / TAU * float(grips)))
				col = body.lightened(0.22 if sector % 2 == 0 else 0.04) * shade
				if d > c - 0.7:
					col = body.darkened(0.45)
			elif absf(d - ring_r) < 0.6:
				col = crest.darkened(0.15)
			elif d < 10.5 and _crest(ideal, dx, dy):
				col = crest * clampf(shade, 0.85, 1.15)
			col.a = 1.0
			img.set_pixel(x, y, col)
	# Shine on the top-left edge.
	for i in range(14):
		var a := -PI * 0.75 + float(i - 7) * 0.06
		var r := c - 4.0
		var px := int(round(c + cos(a) * r))
		var py := int(round(c + sin(a) * r))
		img.set_pixel(px, py, img.get_pixel(px, py).lightened(0.35))
	# Wear: nicks and scuffs from the date.
	for _i in range(rng.randi_range(4, 12)):
		var a := rng.randf() * TAU
		var r := rng.randf_range(3.0, c - 3.0)
		var px := int(round(c + cos(a) * r))
		var py := int(round(c + sin(a) * r))
		img.set_pixel(px, py, img.get_pixel(px, py).lightened(rng.randf_range(0.12, 0.3)))
	return ImageTexture.create_from_image(img)


## Is (dx, dy) on the crest for this ideal?
static func _crest(ideal: String, dx: float, dy: float) -> bool:
	var x := int(round(dx))
	var y := int(round(dy))
	match ideal:
		"Skating":
			# Two chevrons pointing ahead.
			var u := x + absi(y)
			return absi(y) <= 6 and ((u >= -6 and u <= -4) or (u >= 1 and u <= 3))
		"Shooting":
			var d := sqrt(dx * dx + dy * dy)
			return d < 2.3 or (d > 4.6 and d < 6.0) or (d > 8.5 and d < 9.9)
		"Playmaking":
			# The assist: a plus sign with dots between the arms.
			var dot := absi(absi(x) - 5) <= 1 and absi(absi(y) - 5) <= 1
			return (absi(y) <= 1 and absi(x) <= 8) or (absi(x) <= 1 and absi(y) <= 8) or dot
		"Truculence":
			# A lightning bolt.
			if y >= -9 and y <= 0:
				return absf(dx - (3.0 - (dy + 9.0) * 6.0 / 9.0)) <= 1.3 or (y >= -1 and x >= -3 and x <= 3)
			if y > 0 and y <= 9:
				return absf(dx - (3.0 - dy * 6.0 / 9.0)) <= 1.3
			return false
		"Defense":
			# A shield.
			if y < -8 or y > 9:
				return false
			var half := 7 if y < 2 else 7 - (y - 2)
			return absi(x) <= half
		"Goaltending":
			# A mask with a cage.
			var outer := (dx / 7.5) * (dx / 7.5) + (dy / 9.5) * (dy / 9.5) <= 1.0
			var hole := (dx / 5.0) * (dx / 5.0) + (dy / 7.0) * (dy / 7.0) < 1.0
			return outer and (not hole or ((y + 1) % 3 == 0 and y > -4) or (x == 0 and y > -2))
		"gold":
			# A star.
			var ang := atan2(dy, dx) + PI / 2.0
			var spike := 0.5 + 0.5 * cos(ang * 5.0)
			return sqrt(dx * dx + dy * dy) < 3.5 + 5.5 * spike
	return false
