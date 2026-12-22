class_name BadgeArt
extends RefCounted
## Pixel-art badge icons in two sizes, drawn from one 9x9 symbol per badge:
##   small (13x13): a coloured tile, a thin metal rim and the symbol, for condensed cards.
##   large (26x26): a dark outline, a bevelled metal ring, a shaded tile and the symbol at
##   double size with a drop shadow, for the full player card.
## The tile colour says what kind of badge it is; the metal says its level: bronze 1, silver 2,
## gold 3 (the large icons also get 2 or 3 studs).
## Draw the textures with nearest filtering.

const SYMBOLS := {
	"burner": ["#.......#", "##.....##", "###...###", "####.####", ".###.###.", "..##.##..", "...#.#...", "#.......#", ".##...##."],
	"creator": ["..##.##..", ".#..#..#.", "#.#...#.#", "#..##...#", "#.#..##.#", ".#.....#.", "..#####..", ".....#...", ".....#..."],
	"sniper": ["....#....", "..#####..", ".#..#..#.", ".#..#..#.", "#########", ".#..#..#.", ".#..#..#.", "..#####..", "....#...."],
	"power_driver": ["..###....", "..#.#....", "######..#", "######.##", "#######.#", "######..#", "########.", "#.#.#.#..", "########."],
	"quick_hands": [".........", "##...###.", "....#####", "###.#####", "....#####", "##...###.", ".........", "#########", "........."],
	"closer": ["........#", ".......##", "......##.", ".....##..", "#...##...", "##.##....", ".###.....", "..#......", "........."],
	"two_way_brain": ["..#...#..", ".###..#..", "#####.#..", "..#...#..", "..#...#..", "..#.#####", "..#..###.", "..#...#..", "........."],
	"disruptor": ["#.......#", "##.....##", ".##...##.", "..##.##..", "...###...", "..##.##..", ".##...##.", "##.....##", "#.......#"],
	"anchor": ["...###...", "...#.#...", "...###...", "....#....", ".#######.", "....#....", "#...#...#", ".#..#..#.", "..#####.."],
	"transition_operator": ["#...#....", ".#...#...", "..#...#..", "...#...#.", "....#...#", "...#...#.", "..#...#..", ".#...#...", "#...#...."],
	"support_engine": ["...###...", "...###...", "...###...", "#########", "#########", "#########", "...###...", "...###...", "...###..."],
	"net_driver": ["#########", "#.#.#.#.#", "#########", "#.#.#.#.#", "#########", "#.#.#.#.#", "#########", "#.......#", "#.......#"],
	"gap_control": ["#.......#", "#.#...#.#", "#.##.##.#", "#.#####.#", "#.##.##.#", "#.#...#.#", "#.......#", ".........", "........."],
	"board_battler": ["#########", "#...#...#", "#...#...#", "#...#...#", "#########", "#########", "#########", ".........", "#########"],
	"shot_disruptor": ["#########", "#########", "##.....##", "##.....##", ".##...##.", ".##...##.", "..##.##..", "...###...", "....#...."],
	"heavyweight": [".##.##.##", "#########", "#.#.#.#.#", "#########", "#####.###", ".#######.", "..######.", "..#####..", "..#####.."],
	"spark_plug": ["#...#...#", ".#..#..#.", "..#.#.#..", "...###...", "#########", "...###...", "..#.#.#..", ".#..#..#.", "#...#...#"],
	"puck_reader": [".........", "..#####..", ".#.....#.", "#..###..#", "#..###..#", ".#.....#.", "..#####..", ".........", "........."],
	"big_save": ["#########", "#...#...#", "#########", "..#...#..", "#########", "#...#...#", "#########", "..#...#..", "#########"],
	"scrambler": ["#########", "........#", "#######.#", "#.....#.#", "#.###.#.#", "#.#...#.#", "#.#####.#", "#.......#", "#########"],
}
## What kind of badge: scoring, defence, playmaking and transition, fighting, goaltending.
const KIND := {
	"burner": "score", "creator": "play", "sniper": "score", "power_driver": "score", "quick_hands": "score",
	"closer": "score", "two_way_brain": "defend", "disruptor": "defend", "anchor": "defend",
	"transition_operator": "play", "support_engine": "play", "net_driver": "score", "gap_control": "defend",
	"board_battler": "defend", "shot_disruptor": "defend", "heavyweight": "fight", "spark_plug": "fight",
	"puck_reader": "goalie", "big_save": "goalie", "scrambler": "goalie",
}
const KIND_COLORS := {
	"score": Color(0.78, 0.24, 0.24), "defend": Color(0.22, 0.42, 0.80), "play": Color(0.24, 0.62, 0.36),
	"fight": Color(0.86, 0.50, 0.16), "goalie": Color(0.52, 0.32, 0.78),
}
const BRONZE := Color(0.80, 0.54, 0.30)
const SILVER := Color(0.78, 0.82, 0.88)
const GOLD := Color(1.0, 0.83, 0.30)
const OUTLINE := Color(0.06, 0.06, 0.08)
const SYMBOL := Color(0.98, 0.97, 0.92)

static var _cache := {}


## The badge's icon texture: small (13x13) or large (26x26), level 1 or 2.
static func icon(badge_id: String, level: int, large: bool = false) -> ImageTexture:
	var key := "%s|%d|%s" % [badge_id, level, "L" if large else "S"]
	if _cache.has(key):
		return _cache[key]
	var img := _large(badge_id, level) if large else _small(badge_id, level)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func _colors(badge_id: String, level: int) -> Array:
	var tile: Color = KIND_COLORS.get(String(KIND.get(badge_id, "play")), KIND_COLORS["play"])
	var metal := GOLD if level >= 3 else (SILVER if level == 2 else BRONZE)
	return [tile, metal]


static func _symbol(badge_id: String) -> Array:
	return SYMBOLS.get(badge_id, SYMBOLS["support_engine"])


static func _small(badge_id: String, level: int) -> Image:
	var c := _colors(badge_id, level)
	var tile: Color = c[0]
	var metal: Color = c[1]
	var img := Image.create(13, 13, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(13):
		for x in range(13):
			var corner := (x == 0 or x == 12) and (y == 0 or y == 12)
			if corner:
				continue
			var edge := x == 0 or x == 12 or y == 0 or y == 12
			img.set_pixel(x, y, metal if edge else tile)
	var rows := _symbol(badge_id)
	for y in range(9):
		var row := String(rows[y])
		for x in range(9):
			if row[x] == "#":
				img.set_pixel(x + 2, y + 2, SYMBOL)
	return img


static func _large(badge_id: String, level: int) -> Image:
	var c := _colors(badge_id, level)
	var tile: Color = c[0]
	var metal: Color = c[1]
	var img := Image.create(26, 26, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(26):
		for x in range(26):
			var d := mini(mini(x, 25 - x), mini(y, 25 - y))
			# Rounded corners.
			if (x < 2 or x > 23) and (y < 2 or y > 23) and not ((x == 1 or x == 24) and (y == 1 or y == 24)):
				continue
			var col: Color
			if d == 0 or ((x == 1 or x == 24) and (y == 1 or y == 24)):
				col = OUTLINE
			elif d <= 2:
				# Bevelled ring: lit from the top left.
				col = metal.lightened(0.30) if x + y < 26 else metal.darkened(0.30)
				if d == 2:
					col = metal
			else:
				# Shaded tile, lighter at the top.
				col = tile.lightened(0.18 * (1.0 - float(y) / 26.0)).darkened(0.12 * float(y) / 26.0)
			img.set_pixel(x, y, col)
	# The symbol at double size with a drop shadow.
	var rows := _symbol(badge_id)
	for pass_i in range(2):
		var off := 1 if pass_i == 0 else 0
		var colr := tile.darkened(0.55) if pass_i == 0 else SYMBOL
		for y in range(9):
			var row := String(rows[y])
			for x in range(9):
				if row[x] != "#":
					continue
				for dy in range(2):
					for dx in range(2):
						img.set_pixel(4 + x * 2 + dx + off, 4 + y * 2 + dy + off, colr)
	# Silver: two studs on the bottom of the ring; gold: three.
	var studs: Array = [10, 15] if level == 2 else ([8, 12, 17] if level >= 3 else [])
	for sx in studs:
		img.set_pixel(int(sx), 24, Color(1, 1, 1))
		img.set_pixel(int(sx) + 1, 24, Color(1, 1, 1, 0.6))
	return img
