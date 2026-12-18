class_name FaceRenderer
extends RefCounted
## Turns a face recipe (a Dictionary, see FaceGenerator) into pixel art.
## This is a line-for-line port of tools/faces/facecore.py; both read data/faces/face_parts.json
## and produce identical pixels.  Keep the two in step when changing either.

const GW := 51
const GH := 65
const CX := 25
const SCALE := 3
const OUT_W := 157
const OUT_H := 200
const BODY_TOP := 57

const K := 0x0C0A10          # outline (12, 10, 16)
const WHITE := 0xFFFFFF
const PUPIL := 0x181428      # (24, 20, 40)
const NONE := -1

# regions, in z-order (outlines are drawn on the lower region where two meet)
const R_NONE := 0
const R_BACKHAIR := 1
const R_BODY := 2
const R_NECK := 3
const R_EAR := 4
const R_FACE := 5
const R_BEARD := 6
const R_HAIR := 7
const R_ACC := 8

static var _cache: Dictionary = {}     # recipe hash -> ImageTexture


# ================================================================ public API
## Portrait texture (157 x 200), cached by recipe.
static func get_texture(genome: Dictionary) -> ImageTexture:
	var key := hash(genome)
	if _cache.has(key):
		return _cache[key]
	var tex := ImageTexture.create_from_image(render_image(genome))
	if _cache.size() > 600:
		_cache.clear()
	_cache[key] = tex
	return tex


static func clear_cache() -> void:
	_cache.clear()


## Full-size portrait image (157 x 200, transparent background).
static func render_image(genome: Dictionary, mouth_set: String = "mouths") -> Image:
	var small := render_small(genome, mouth_set)
	small.resize(GW * SCALE, GH * SCALE, Image.INTERPOLATE_NEAREST)
	var out := Image.create(OUT_W, OUT_H, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	out.blit_rect(small, Rect2i(0, 0, GW * SCALE, GH * SCALE), Vector2i(_idiv(OUT_W - GW * SCALE, 2), OUT_H - GH * SCALE))
	return out


## The raw 51 x 65 pixel-art grid as an image (used by the pixel tests).
static func render_small(genome: Dictionary, mouth_set: String = "mouths") -> Image:
	var g := render_grid(genome, mouth_set)
	var img := Image.create(GW, GH, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(GH):
		for x in range(GW):
			var c: int = g.c[y * GW + x]
			if c != NONE:
				img.set_pixel(x, y, Color8((c >> 16) & 255, (c >> 8) & 255, c & 255, 255))
	return img


static func render_grid(gn: Dictionary, mouth_set: String = "mouths") -> Grid:
	var data := FaceData.get_data()
	var rng := XorShift32.new(int(gn["seed"]))
	var skin := _palette(data["skins"][int(gn["skin"])])
	var hair := _palette(data["hairs"][int(gn["hair_color"])])
	var iris := FaceData.color_from(data["irises"][int(gn["iris"])])
	var h := Head.new(gn, data)
	var g := Grid.new()
	_draw_back_hair(g, h, gn, hair, data)
	var team := _draw_body(g, h, gn, skin, data)
	_draw_ears(g, h, skin)
	_draw_face(g, h, skin)
	_draw_paint(g, h, gn, team)
	_draw_facial_hair(g, h, gn, skin, hair, data)
	_draw_hair(g, h, gn, skin, hair, rng, data)
	_cast_shadow(g, skin)
	_outline(g)
	_draw_features(g, h, gn, skin, hair, iris, data, mouth_set)
	_draw_mark(g, h, gn)
	return g


# ================================================================ helpers
static func _idiv(a: int, b: int) -> int:
	return floori(float(a) / float(b))


static func _imod(a: int, b: int) -> int:
	return a - b * floori(float(a) / float(b))


static func _rnd(x: float) -> int:
	return floori(x + 0.5)


static func _mix(a: int, b: int, t: float) -> int:
	var ar := (a >> 16) & 255
	var ag := (a >> 8) & 255
	var ab: int = a & 255
	var br := (b >> 16) & 255
	var bg := (b >> 8) & 255
	var bb: int = b & 255
	var r := int(ar + (br - ar) * t)
	var gg := int(ag + (bg - ag) * t)
	var b2 := int(ab + (bb - ab) * t)
	return (r << 16) | (gg << 8) | b2


static func _rgb(r: int, g: int, b: int) -> int:
	return (r << 16) | (g << 8) | b


static func _ch(c: int, i: int) -> int:
	return (c >> (16 - 8 * i)) & 255


static func _ell(x: float, y: float, cx: float, cy: float, rx: float, ry: float) -> float:
	var dx := (x - cx) / rx
	var dy := (y - cy) / ry
	return dx * dx + dy * dy


static func _palette(p) -> Array:
	return [FaceData.color_from(p[0]), FaceData.color_from(p[1]), FaceData.color_from(p[2])]


class XorShift32:
	var s: int

	func _init(seed_value: int) -> void:
		s = seed_value & 0xFFFFFFFF
		if s == 0:
			s = 0x9E3779B9

	func next() -> int:
		var x := s
		x ^= (x << 13) & 0xFFFFFFFF
		x ^= x >> 17
		x ^= (x << 5) & 0xFFFFFFFF
		s = x & 0xFFFFFFFF
		return s

	func randf() -> float:
		return float(next()) / 4294967296.0

	func randint(a: int, b: int) -> int:
		return a + next() % (b - a + 1)

	func pick(seq: Array):
		return seq[next() % seq.size()]

	func uniform(a: float, b: float) -> float:
		return a + (b - a) * randf()


class Grid:
	var c := PackedInt32Array()
	var r := PackedByteArray()

	func _init() -> void:
		c.resize(FaceRenderer.GW * FaceRenderer.GH)
		c.fill(FaceRenderer.NONE)
		r.resize(FaceRenderer.GW * FaceRenderer.GH)
		r.fill(0)

	func ok(x: int, y: int) -> bool:
		return x >= 0 and x < FaceRenderer.GW and y >= 0 and y < FaceRenderer.GH

	func set_px(x: int, y: int, col: int, reg: int = -1) -> void:
		if ok(x, y) and col != FaceRenderer.NONE:
			c[y * FaceRenderer.GW + x] = col
			if reg >= 0:
				r[y * FaceRenderer.GW + x] = reg

	func reg(x: int, y: int) -> int:
		if ok(x, y):
			return r[y * FaceRenderer.GW + x]
		return 0

	func col(x: int, y: int) -> int:
		if ok(x, y):
			return c[y * FaceRenderer.GW + x]
		return FaceRenderer.NONE

	func fill(pred: Callable, colv, reg_id: int) -> void:
		var is_fn: bool = colv is Callable
		for y in range(FaceRenderer.GH):
			for x in range(FaceRenderer.GW):
				if pred.call(x, y):
					set_px(x, y, colv.call(x, y) if is_fn else int(colv), reg_id)

	func paint(x: int, y: int, col_v: int) -> void:
		if ok(x, y) and c[y * FaceRenderer.GW + x] != FaceRenderer.NONE:
			c[y * FaceRenderer.GW + x] = col_v


class Head:
	var R: int
	var cy := 24
	var jaw_start := 33
	var pts: Array
	var chin_y: int
	var chin: int
	var top: int
	var skull_pts
	var ry: int
	var dy: int
	var definition: String
	var brow_y := 23
	var eye_y := 28
	var nose_y := 37
	var mouth_y := 43

	func _init(gn: Dictionary, data: Dictionary) -> void:
		R = int(gn["head_r"])
		var jaw: Dictionary = data["jaws"][gn["jaw"]]
		pts = jaw["pts"]
		chin_y = 51 + int(jaw["chin_dy"])
		chin = maxi(1, FaceRenderer._rnd(R * float(pts[pts.size() - 1][1])))
		var sk: Dictionary = data["skulls"][gn["skull"]]
		top = int(sk["top"])
		skull_pts = sk["pts"]
		ry = cy - top
		dy = top - 5
		definition = String(gn["definition"])

	static func interp(p: Array, t: float, default_value: float) -> float:
		for i in range(p.size() - 1):
			var t0 := float(p[i][0])
			var w0 := float(p[i][1])
			var t1 := float(p[i + 1][0])
			var w1 := float(p[i + 1][1])
			if t <= t1:
				return w0 + (w1 - w0) * (t - t0) / maxf(0.000001, t1 - t0)
		return default_value

	func skull_frac(t: float) -> float:
		if skull_pts is String:
			var u := 1.0 - t
			return sqrt(maxf(0.0, 1.0 - u * u))
		return interp(skull_pts, t, 1.0)

	func skull_hw(y: float, pad: float = 0.0) -> float:
		var yy := y + pad
		if yy < top:
			return -1.0
		if yy >= cy:
			return R + pad
		return R * skull_frac((yy - top) / float(ry)) + pad

	func hw(y: int) -> float:
		if y < top or y > chin_y:
			return -1.0
		if y <= cy:
			return skull_hw(y)
		if y <= jaw_start:
			var k := float(y - cy) / float(jaw_start - cy)
			return R * (1.0 + (float(pts[0][1]) - 1.0) * k)
		var t := float(y - jaw_start) / float(chin_y - jaw_start)
		return R * interp(pts, t, float(pts[pts.size() - 1][1]))

	func inside(x: int, y: int) -> bool:
		var h := hw(y)
		return h >= 0.0 and absi(x - FaceRenderer.CX) <= h + 0.35


static func _skull_outline(h: Head, pad: float, a0: float, a1: float, step: float) -> Array:
	var out: Array = []
	var a := a0
	while a <= a1 + 0.000001:
		var ux := cos(deg_to_rad(a))
		var uy := sin(deg_to_rad(a))
		var d := 0.0
		while d < 60.0:
			var x := CX + ux * d
			var y := h.cy + uy * d
			var w := h.skull_hw(_rnd(y), pad)
			if w < 0.0 or absf(x - CX) > w:
				break
			d += 0.5
		out.append(Vector2(CX + ux * d, h.cy + uy * d))
		a += step
	return out


static func _fill_tri(g: Grid, a: Vector2, b: Vector2, c: Vector2, colf: Callable, reg_id: int) -> void:
	var minx := floori(minf(a.x, minf(b.x, c.x)))
	var maxx := floori(maxf(a.x, maxf(b.x, c.x)))
	var miny := floori(minf(a.y, minf(b.y, c.y)))
	var maxy := floori(maxf(a.y, maxf(b.y, c.y)))
	for y in range(miny - 1, maxy + 2):
		for x in range(minx - 1, maxx + 2):
			var d1 := _side(a, b, x, y)
			var d2 := _side(b, c, x, y)
			var d3 := _side(c, a, x, y)
			var neg := d1 < 0 or d2 < 0 or d3 < 0
			var pos := d1 > 0 or d2 > 0 or d3 > 0
			if not (neg and pos):
				g.set_px(x, y, colf.call(x, y), reg_id)


static func _side(p: Vector2, q: Vector2, x: float, y: float) -> float:
	return (x - q.x) * (p.y - q.y) - (p.x - q.x) * (y - q.y)


# ================================================================ body
static func _draw_body(g: Grid, h: Head, gn: Dictionary, skin: Array, data: Dictionary) -> Array:
	var t: Array = data["teams"][int(gn["jersey"])]
	var base := FaceData.color_from(t[0])
	var shade := FaceData.color_from(t[1])
	var trim := FaceData.color_from(t[2])
	var top := BODY_TOP
	var body_hw := func(y: int) -> int: return mini(26, 12 + (y - top) * 6)
	g.fill(func(x: int, y: int): return y >= top and absi(x - CX) <= body_hw.call(y),
		func(x: int, y: int): return shade if (x - CX > body_hw.call(y) - 4 or (x > CX + 9 and y > 61)) else base, R_BODY)
	var nw := int(gn["neck"])
	g.fill(func(x: int, y: int): return y >= h.chin_y - 8 and y <= top + 1 and absi(x - CX) <= nw,
		func(x: int, y: int): return skin[1] if (y <= h.chin_y + 2 or x >= CX + nw - 1) else skin[0], R_NECK)
	var style := String(gn["collar"])
	if style == "crew":
		g.fill(func(x: int, y: int): return (y == top + 1 or y == top + 2) and absi(x - CX) <= nw + 2, trim, R_BODY)
	elif style == "v":
		g.fill(func(x: int, y: int): return y >= top + 1 and y <= top + 6 and absi(x - CX) <= 7 - (y - top - 1), skin[1], R_NECK)
		g.fill(func(x: int, y: int): return y >= top + 1 and y <= top + 7 and absi(x - CX) > 7 - (y - top - 1) and absi(x - CX) <= 9 - (y - top - 1),
			trim, R_BODY)
	elif style == "laced":
		g.fill(func(x: int, y: int): return (y == top + 1 or y == top + 2) and absi(x - CX) <= nw + 2, trim, R_BODY)
		g.fill(func(x: int, y: int): return y >= top + 3 and absi(x - CX) <= 1, base, R_BODY)
		for y in range(top + 3, GH, 2):
			g.set_px(CX, y, trim, R_BODY)
	else:
		g.fill(func(x: int, y: int): return y >= top - 1 and y <= top + 2 and absi(x - CX) <= nw + 1, trim, R_BODY)
	if bool(gn["stripe"]):
		g.fill(func(x: int, y: int): return y >= top + 3 and absi(x - CX) >= 21 and absi(x - CX) <= 22 and g.reg(x, y) == R_BODY, trim, R_BODY)
	return [base, trim]


static func _draw_ears(g: Grid, h: Head, skin: Array) -> void:
	for s in [-1, 1]:
		var ex: int = CX + s * (h.R + 1)
		var colv: int = skin[1] if s > 0 else skin[0]
		g.fill(func(x: int, y: int): return _ell(x, y, ex, 29.5, 2.8, 5.0) <= 1.0 and y <= h.jaw_start \
				and absi(x - CX) <= h.hw(mini(y + 2, h.jaw_start)) + 3.0,
			colv, R_EAR)
		for y in range(28, 33):
			g.set_px(ex, y, skin[1])


static func _draw_face(g: Grid, h: Head, skin: Array) -> void:
	var base: int = skin[0]
	var shade: int = skin[1]
	var light: int = skin[2]
	g.fill(func(x: int, y: int): return h.inside(x, y),
		func(x: int, y: int): return shade if (x - CX > h.hw(y) - 4.0 and y > 18) else base, R_FACE)
	for y in range(h.chin_y - 3, h.chin_y + 1):
		for x in range(CX + 2, GW):
			if h.inside(x, y):
				g.paint(x, y, shade)
	for x in range(CX - 2, CX + 1):
		g.paint(x, 14, light)
	_define_face(g, h, skin)


static func _pf(g: Grid, x: int, y: int, colv: int) -> void:
	if g.reg(x, y) == R_FACE:
		g.paint(x, y, colv)


static func _edge(h: Head, y: int, s: int) -> int:
	return CX + s * int(h.hw(y) + 0.35)


static func _define_face(g: Grid, h: Head, skin: Array) -> void:
	var base: int = skin[0]
	var shade: int = skin[1]
	var light: int = skin[2]
	var deep := _mix(shade, K, 0.22)
	var soft := _mix(base, shade, 0.5)
	var R := h.R
	var kind := h.definition
	var lower_start := h.jaw_start + int(0.35 * (h.chin_y - h.jaw_start))
	if kind == "plain":
		for x in range(CX - R + 4, CX - R + 8):
			_pf(g, x, 36, light)
	elif kind == "chiseled":
		for s in [-1, 1]:
			var hi: int = light if s < 0 else soft
			for i in range(6):
				_pf(g, CX + s * (R - 2 - i), 33, hi)
				if i < 4:
					_pf(g, CX + s * (R - 3 - i), 34, hi)
			for y in range(35, 43):
				var w := 3 if y < 39 else (2 if y < 41 else 1)
				for k in range(1, w + 1):
					_pf(g, _edge(h, y, s) - s * k, y, shade if s < 0 else deep)
		for y in range(lower_start, h.chin_y):
			_pf(g, _edge(h, y, -1) + 1, y, shade)
			_pf(g, _edge(h, y, -1) + 2, y, soft)
			_pf(g, _edge(h, y, 1) - 1, y, deep)
			_pf(g, _edge(h, y, 1) - 2, y, deep)
		_pf(g, CX - 1, h.chin_y - 2, light)
		_pf(g, CX, h.chin_y - 2, light)
		_pf(g, CX - 1, h.chin_y - 3, light)
		for x in range(CX - 1, CX + 2):
			_pf(g, x, h.mouth_y + 3, soft)
	elif kind == "ugly":
		var bump := _mix(base, shade, 0.4)
		for lump in [[CX - R + 5, 38, 3.4, 2.4], [CX + R - 5, 37, 2.6, 2.0], [CX - 3, 17, 3.0, 1.4]]:
			var bx := float(lump[0])
			var by := float(lump[1])
			var rx := float(lump[2])
			var ry := float(lump[3])
			for yy in range(int(by - ry) - 1, int(by + ry) + 2):
				for xx in range(int(bx - rx) - 1, int(bx + rx) + 2):
					var e := _ell(xx, yy, bx, by, rx, ry)
					if e <= 1.0:
						_pf(g, xx, yy, shade if (e > 0.6 and yy > by) else bump)
			_pf(g, int(bx) - 1, int(by - ry) + 1, light)
		for s in [-1, 1]:
			var y0 := h.jaw_start + int(0.55 * (h.chin_y - h.jaw_start))
			for k in range(4):
				for j in range(2):
					_pf(g, _edge(h, y0 + k, s) - s * (1 + j + _idiv(k, 2)), y0 + k, shade if s < 0 else deep)
		for pm in [[-10, 41], [7, 40], [11, 34]]:
			_pf(g, CX + int(pm[0]), int(pm[1]), deep)
		for d in range(4):
			_pf(g, CX - 7 - _idiv(d, 2), h.mouth_y - 3 + d, shade)
	elif kind == "soft":
		var rosy := _mix(base, _rgb(255, 110, 120), 0.3)
		for s in [-1, 1]:
			var cx0: int = CX + s * (R - 6)
			for yy in range(35, 40):
				for xx in range(cx0 - 3, cx0 + 4):
					if _ell(xx, yy, cx0, 37, 3.0, 1.8) <= 1.0:
						_pf(g, xx, yy, rosy)
			_pf(g, cx0 - 1, 36, light)
		for x in range(CX - 2, CX + 3):
			_pf(g, x, h.chin_y, soft)


# ================================================================ face paint
static func _draw_paint(g: Grid, h: Head, gn: Dictionary, team: Array) -> void:
	var kind := String(gn["paint"])
	if kind == "clown":
		g.fill(func(x: int, y: int): return g.reg(x, y) == R_FACE,
			func(x: int, y: int): return _rgb(214, 214, 226) if x - CX > h.hw(y) - 4.0 else _rgb(246, 246, 250), R_FACE)
		var red := _rgb(220, 30, 50)
		g.fill(func(x: int, y: int): return g.reg(x, y) == R_FACE and _ell(x, y, CX, h.mouth_y, 8.0, 3.6) <= 1.0, red, R_FACE)
		g.fill(func(x: int, y: int): return g.reg(x, y) == R_FACE and _ell(x, y, CX, h.nose_y - 1, 2.6, 2.2) <= 1.0, red, R_FACE)
		for s in [-1, 1]:
			var ex: int = CX + s * 8
			for d in range(5):
				g.paint(ex, h.eye_y - 4 - d, _rgb(60, 80, 220))
				g.paint(ex, h.eye_y + 4 + d, _rgb(60, 80, 220))
	elif kind == "half":
		g.fill(func(x: int, y: int): return g.reg(x, y) == R_FACE and x < CX and y >= h.brow_y - 4 and y <= h.nose_y + 2, team[0], R_FACE)
	elif kind == "eyeblack":
		for s in [-1, 1]:
			for i in range(7):
				var x: int = CX + s * (6 + i)
				g.paint(x, h.eye_y + 5, K)
				g.paint(x, h.eye_y + 6, K)


# ================================================================ facial hair
static func _draw_facial_hair(g: Grid, h: Head, gn: Dictionary, skin: Array, hair: Array, data: Dictionary) -> void:
	var style := String(gn["beard"])
	var base: int = hair[0]
	var shade: int = hair[1]
	var my := h.mouth_y
	var cyb := h.chin_y
	var tex := func(x: int, y: int): return shade if (x > CX + 6 or _imod(x * 3 + y, 5) == 0) else base
	var stache_tex := func(x: int, y: int): return shade if (x > CX + 3 or (_imod(x, 2) == 0 and y > my - 4)) else base
	var mouth_hole := func(x: int, y: int): return absi(x - CX) <= 5 and y >= my - 1 and y <= my + 2
	var cheek := func(x: int, y: int, k: float): return h.inside(x, y) and absi(x - CX) >= h.hw(y) - k

	for part in data["facial_hair"][style]["parts"]:
		match String(part):
			"stubble1", "stubble2", "shadow", "patchy":
				var amt: float = {"stubble1": 0.3, "stubble2": 0.45, "shadow": 0.28, "patchy": 0.45}[part]
				var colv := _mix(skin[0], shade, amt)
				for y in range(h.eye_y + 6, cyb + 1):
					for x in range(GW):
						if g.reg(x, y) != R_FACE or mouth_hole.call(x, y):
							continue
						var on: bool = (y >= my - 4 or cheek.call(x, y, 4.0)) and not (absi(x - CX) <= 4 and y < my - 4)
						if not on:
							continue
						var hit := false
						if part == "shadow":
							hit = true
						elif part == "stubble2":
							hit = _imod(x + y, 3) != 0
						elif part == "stubble1":
							hit = _imod(x + y, 2) == 0
						else:
							var hsh := ((_idiv(x, 2) * 73856093) ^ (_idiv(y, 2) * 19349663)) & 0x7FFFFFFF
							hit = _imod(hsh, 7) < 2 or (absi(x - CX) <= 5 and (y == my - 3 or y == my - 2) and _imod(x, 2) == 1)
						if hit:
							g.paint(x, y, colv)
			"pencil":
				g.fill(func(x: int, y: int): return y == my - 2 and absi(x - CX) >= 1 and absi(x - CX) <= 6, base, R_BEARD)
			"chevron":
				g.fill(func(x: int, y: int): return y >= my - 4 and y <= my - 2 and absi(x - CX) <= 6 - (1 if y == my - 4 else 0), stache_tex, R_BEARD)
			"painter":
				g.fill(func(x: int, y: int): return y >= my - 4 and y <= my - 2 and absi(x - CX) <= 4, stache_tex, R_BEARD)
			"walrus":
				g.fill(func(x: int, y: int): return (y >= my - 5 and y <= my + 1 and absi(x - CX) <= 7 + (1 if y >= my - 2 else 0) - (2 if y == my - 5 else 0)) \
						or (y > my + 1 and y <= my + 3 and absi(x - CX) >= 5 and absi(x - CX) <= 8), stache_tex, R_BEARD)
			"horseshoe":
				g.fill(func(x: int, y: int): return (y >= my - 4 and y <= my - 2 and absi(x - CX) <= 7) \
						or (y >= my - 2 and y <= cyb + 2 and absi(x - CX) >= 6 and absi(x - CX) <= 8), stache_tex, R_BEARD)
			"handlebar":
				var handlebar := func(x: int, y: int) -> bool:
					var ax := absi(x - CX)
					return (y >= my - 4 and y <= my - 2 and ax <= 4) or (y == my - 3 and ax <= 7) \
						or (ax == 8 and y == my - 4) or (ax == 9 and y == my - 5) \
						or (ax == 9 and y == my - 6) or (ax == 8 and y == my - 7)
				g.fill(handlebar, stache_tex, R_BEARD)
			"fumanchu":
				g.fill(func(x: int, y: int): return (y == my - 2 and absi(x - CX) <= 6) or (absi(x - CX) == 6 and y >= my - 2 and y <= cyb + 5),
					base, R_BEARD)
			"dali":
				g.fill(func(x: int, y: int): return (y >= my - 3 and y <= my - 2 and absi(x - CX) <= 3) \
						or (absi(x - CX) == 4 + _idiv(my - 3 - y, 4) and y >= h.eye_y + 2 and y <= my - 3), base, R_BEARD)
			"pornstache":
				g.fill(func(x: int, y: int): return (y >= my - 5 and y <= my - 2 and absi(x - CX) <= 7 - (2 if y == my - 5 else 0)) \
						or (y >= my - 2 and y <= my and absi(x - CX) >= 6 and absi(x - CX) <= 7), stache_tex, R_BEARD)
			"soulpatch":
				g.fill(func(x: int, y: int): return y >= my + 3 and y <= my + 4 and absi(x - CX) <= 1, base, R_BEARD)
			"goatee":
				g.fill(func(x: int, y: int): return y >= my + 3 and y <= cyb + 2 and absi(x - CX) <= 4 - (1 if y > cyb else 0), tex, R_BEARD)
				g.fill(func(x: int, y: int): return y >= my - 2 and y <= my + 3 and absi(x - CX) >= 5 and absi(x - CX) <= 6, tex, R_BEARD)
			"vandyke":
				g.fill(func(x: int, y: int): return y >= my + 3 and y <= cyb + 4 and absi(x - CX) <= maxf(0.0, 4.0 - maxi(0, y - cyb) * 1.4), tex, R_BEARD)
			"anchor":
				g.fill(func(x: int, y: int): return (y >= my + 3 and y <= cyb + 1 and absi(x - CX) <= 1) \
						or (y >= cyb - 2 and y <= cyb + 1 and absi(x - CX) <= h.chin + 2), tex, R_BEARD)
			"chinstrap":
				g.fill(func(x: int, y: int): return (h.inside(x, y) and y >= h.eye_y + 4 and cheek.call(x, y, 2.0)) \
						or (y >= cyb - 1 and y <= cyb + 1 and absi(x - CX) <= h.chin + 1), base, R_BEARD)
			"curtain":
				g.fill(func(x: int, y: int): return (h.inside(x, y) and y >= h.eye_y + 4 and cheek.call(x, y, 3.0)) \
						or (y >= cyb - 3 and y <= cyb + 3 and absi(x - CX) <= h.chin + 3 - maxi(0, y - cyb)), tex, R_BEARD)
			"mutton":
				g.fill(func(x: int, y: int): return h.inside(x, y) and y >= h.eye_y + 2 and y <= my + 3 and cheek.call(x, y, 6.0), tex, R_BEARD)
			"neckbeard":
				g.fill(func(x: int, y: int): return y >= cyb - 1 and y <= cyb + 6 and absi(x - CX) <= h.chin + 4 - maxi(0, y - cyb - 3) \
						and not h.inside(x, y - 1), tex, R_BEARD)
			"beard_short":
				_full_beard(g, h, 1, 3, "round", tex, mouth_hole, cheek)
			"beard_full":
				_full_beard(g, h, 3, 4, "round", tex, mouth_hole, cheek)
			"beard_boxed":
				_full_beard(g, h, 3, 4, "box", tex, mouth_hole, cheek)
			"beard_big":
				_full_beard(g, h, 7, 5, "round", tex, mouth_hole, cheek)
			"beard_round":
				_full_beard(g, h, 6, 6, "round", tex, mouth_hole, cheek)
			"beard_duck":
				_full_beard(g, h, 7, 4, "point", tex, mouth_hole, cheek)
			"beard_mega":
				_full_beard(g, h, 4, 5, "round", tex, mouth_hole, cheek)
				var top: int = cyb - 2
				var mega := func(x: int, y: int) -> bool:
					if y < top:
						return false
					var q := float(y - top) / float(GH - 1 - top)
					return absi(x - CX) <= (h.chin + 6) * (1.0 - 0.55 * q * q)
				g.fill(mega, func(x: int, y: int): return shade if (_imod(x - CX, 3) == 0 or x > CX + 5) else base, R_BEARD)
			"beard_wizard":
				_full_beard(g, h, 3, 4, "round", tex, mouth_hole, cheek)
				var top2: int = cyb - 1
				g.fill(func(x: int, y: int): return y >= top2 and absi(x - CX) <= maxf(1.0, (h.chin + 3) - (y - top2) * 0.35),
					func(x: int, y: int): return shade if _imod(x + y, 4) == 0 else base, R_BEARD)
			"beard_viking":
				_full_beard(g, h, 3, 4, "fork", tex, mouth_hole, cheek)
				for s in [-1, 1]:
					var x0: int = CX + s * 3
					g.fill(func(x: int, y: int): return y >= cyb + 2 and y < GH - 1 and absi(x - x0) <= 1,
						func(x: int, y: int): return shade if _imod(y + x, 3) == 0 else base, R_BEARD)
					for yb in [cyb + 7, GH - 3]:
						g.fill(func(x: int, y: int): return y == yb and absi(x - x0) <= 1, _rgb(220, 180, 60), R_ACC)


static func _full_beard(g: Grid, h: Head, ext: int, kk: int, bottom: String, tex: Callable, mouth_hole: Callable, cheek: Callable) -> void:
	var my := h.mouth_y
	var cyb := h.chin_y
	var pred := func(x: int, y: int) -> bool:
		if y <= cyb:
			if not h.inside(x, y):
				return false
			if y >= my - 4 and not mouth_hole.call(x, y):
				return true
			return y >= h.eye_y + 5 and cheek.call(x, y, float(kk + _idiv(maxi(0, y - h.eye_y - 5), 2)))
		var d := y - cyb
		if d > ext:
			return false
		var wd := 0.0
		if bottom == "box":
			wd = h.chin + 4
		elif bottom == "point":
			wd = maxf(0.0, (h.chin + 4) - d * (h.chin + 4) / float(maxi(1, ext)))
		elif bottom == "fork":
			wd = h.chin + 4 - d * 0.6
			if d > ext * 0.5 and absi(x - CX) <= 1:
				return false
		else:
			var q := float(d) / float(maxi(1, ext))
			wd = (h.chin + 4) * sqrt(maxf(0.0, 1.0 - q * q))
		return absi(x - CX) <= wd
	g.fill(pred, tex, R_BEARD)


# ================================================================ hair
static func style_spec(name: String) -> Dictionary:
	var spec: Dictionary = FaceData.get_data()["hairstyles"][name]["spec"].duplicate()
	var defaults := {"pad": 1.6, "hl": 7, "fringe": "short", "sides": "normal", "crown": "full",
		"back": "none", "texture": "strands", "extra": []}
	for k in defaults:
		if not spec.has(k):
			spec[k] = defaults[k]
	return spec


static func _draw_back_hair(g: Grid, h: Head, gn: Dictionary, hair: Array, _data: Dictionary) -> void:
	var spec := style_spec(String(gn["hair"]))
	var base: int = hair[0]
	var shade: int = hair[1]
	var R := h.R
	var back := String(spec["back"])
	var shapes := {"flow": [30, h.chin_y + 1, R + 2], "mullet": [30, 62, R + 1], "curlymullet": [28, 62, R + 3],
		"long": [22, 64, R + 4], "verylong": [20, 64, R + 6], "shoulder": [26, h.chin_y + 3, R + 3],
		"dreads": [22, 64, R + 5], "wavy": [24, h.chin_y + 4, R + 4]}
	if not shapes.has(back):
		return
	var y0: int = shapes[back][0]
	var y1: int = shapes[back][1]
	var wd: int = shapes[back][2]
	var bumpy: bool = back in ["curlymullet", "wavy", "dreads"]
	var pred := func(x: int, y: int) -> bool:
		if y < y0 or y > y1:
			return false
		var w: int = wd - maxi(0, y - (y1 - 3))
		if bumpy and _imod(_idiv(y, 2), 2) == 1:
			w += 1
		return absi(x - CX) <= w
	var colf := func(x: int, y: int) -> int:
		if back == "dreads":
			return shade if _imod(x - CX, 3) == 0 else base
		return shade if (x > CX or (bumpy and _imod(x * 5 + y * 3, 7) == 0)) else base
	g.fill(pred, colf, R_BACKHAIR)
	if back in ["flow", "shoulder", "wavy"]:
		for s in [-1, 1]:
			for k in range(4):
				var cc: int = base if s < 0 else shade
				g.set_px(CX + s * (wd + 1 + _idiv(k, 2)), y1 - 2 + _idiv(k, 2), cc, R_BACKHAIR)
				g.set_px(CX + s * (wd + _idiv(k, 2)), y1 - 1 + _idiv(k, 2), cc, R_BACKHAIR)


static func _draw_hair(g: Grid, h: Head, gn: Dictionary, skin: Array, hair: Array, rng: XorShift32, data: Dictionary) -> void:
	var spec := style_spec(String(gn["hair"]))
	var base: int = hair[0]
	var shade: int = hair[1]
	var light: int = hair[2]
	var R := h.R
	var cy := h.cy
	var dy := h.dy
	var hl: int = h.top + int(spec["hl"]) + int(rng.pick([0, 0, 1]))
	var sb: int = int(spec["sb"]) if spec.has("sb") else int(rng.pick([27, 29, 31]))
	var pad := float(spec["pad"])
	var fringe := String(spec["fringe"])
	var sides := String(spec["sides"])
	var crown := String(spec["crown"])
	var tex := String(spec["texture"])
	var extra: Array = spec["extra"]
	var topw := float(spec.get("topw", 1.0)) * R
	var stubble := _mix(skin[0], shade, 0.35)

	var hair_col := func(x: int, y: int):
		if _ell(x, y, CX - 6, h.top + 3, 5.5, 2.6) <= 1.0:
			return light
		if x > CX + 7 and y > h.top + 4:
			return shade
		return base

	var bangs := {}
	if fringe == "spikybangs":
		var x := CX - R
		while x <= CX + R:
			var w := rng.randint(3, 5)
			var tip := rng.randint(h.brow_y - 4, h.brow_y - 1)
			for xx in range(x, x + w):
				bangs[xx] = tip - int(absf(xx - (x + (w - 1) / 2.0)) * 1.8)
			x += w
	elif fringe == "choppy":
		var x := CX - R
		while x <= CX + R:
			var w := rng.randint(2, 4)
			var d: int = hl + rng.randint(1, 3)
			for xx in range(x, x + w):
				bangs[xx] = d
			x += w

	var front := func(x: int) -> int:
		var dx := absi(x - CX)
		match fringe:
			"bowl":
				return h.brow_y - 3 if dx <= R - 2 else h.eye_y - 1
			"side":
				return mini(h.brow_y - 2, hl + 1 + _idiv(maxi(0, CX + 5 - x), 2))
			"middle":
				return hl - 3 + _idiv(mini(dx, 9), 2) if dx < R - 3 else hl + 6
			"curtain":
				return hl - 3 + _idiv(dx, 2) if dx < 8 else mini(h.eye_y, hl + 2 + (dx - 4))
			"emo":
				return mini(h.eye_y + 1, hl + maxi(0, CX + 6 - x)) if x < CX + 6 else hl
			"widow":
				return hl + 2 - _idiv(mini(dx, 6), 2)
			"slick":
				return hl - 1
			"receding":
				return hl - 4 + _idiv(dx - 3, 3) if (dx >= 3 and dx <= R - 3) else hl
			"deeprecede":
				return hl - 7 + _idiv(dx - 2, 2) if (dx >= 2 and dx <= R - 2) else hl - 1
			"spikybangs", "choppy":
				return int(bangs.get(x, hl))
		if dx > R - 4:
			return hl + 3
		return hl + (1 if _imod(x * 7, 5) == 0 else 0)

	var cap := func(x: int, y: int, p: float) -> bool:
		var dx := absi(x - CX)
		var side_p := minf(p, 1.0)
		var w := h.skull_hw(y, p) if y < cy - 6 else h.skull_hw(y, side_p)
		if w < 0.0 or dx > w:
			return false
		if y <= front.call(x):
			return true
		return (sides == "normal" or sides == "long") and y <= sb and dx >= h.hw(y) - 0.6

	if crown == "bare":
		for pt in [[CX - 7, h.top + 5], [CX - 6, h.top + 4], [CX - 5, h.top + 4], [CX - 8, h.top + 6]]:
			g.paint(pt[0], pt[1], WHITE)
		return

	var shaved_sides: bool = sides in ["fade", "shaved", "mohawk"]
	var keep := func(x: int, y: int) -> bool:
		var dx := absi(x - CX)
		if shaved_sides and dx > topw and y < cy - 2:
			return false
		if crown == "bald" and y <= hl + 3 and dx < R * 0.72:
			return false
		return true

	if shaved_sides or crown == "bald":
		for y in range(GH):
			for x in range(GW):
				if g.reg(x, y) == R_FACE and cap.call(x, y, 0.3) and not keep.call(x, y):
					if crown == "bald" and absi(x - CX) < R * 0.72:
						continue
					if sides == "fade" or _imod(x + y, 2) == 0:
						g.paint(x, y, stubble)
		if crown == "bald":
			for pt in [[CX - 5, h.top + 3], [CX - 4, h.top + 2], [CX - 3, h.top + 2]]:
				g.paint(pt[0], pt[1], WHITE)

	g.fill(func(x: int, y: int): return cap.call(x, y, pad) and keep.call(x, y), hair_col, R_HAIR)
	if sides == "mohawk":
		g.fill(func(x: int, y: int): return absi(x - CX) <= maxf(2.0, topw) and y >= maxi(0, h.top - 2) and y <= hl + 2 and h.skull_hw(y, 3.0) >= 0.0,
			hair_col, R_HAIR)

	var lift := int(spec.get("lift", 0))
	if lift != 0:
		var lw: float = topw if shaved_sides else float(R - 3)
		g.fill(func(x: int, y: int): return _ell(x, y, CX - 1, h.top + 2 - _idiv(lift, 2), maxf(2.5, lw), lift / 1.6) <= 1.0 and y <= hl,
			hair_col, R_HAIR)
	var flat := int(spec.get("flat", 0))
	if flat != 0:
		var fw := int(h.skull_hw(h.top + 3, pad))
		g.fill(func(x: int, y: int): return y >= h.top - flat and y <= h.top + 3 and absi(x - CX) <= fw, hair_col, R_HAIR)
	var ht := int(spec.get("hightop", 0))
	if ht != 0:
		var hw2 := int(minf(topw, R - 2))
		g.fill(func(x: int, y: int): return y >= h.top - ht and y <= hl and absi(x - CX) <= hw2 - (1 if y == h.top - ht else 0), hair_col, R_HAIR)
	var af := int(spec.get("afro", 0))
	if af != 0:
		g.fill(func(x: int, y: int): return _ell(x, y, CX, cy - 7 + _idiv(dy, 2), R + af, 13 + af - _idiv(dy, 2)) <= 1.0 \
				and (y <= hl or absi(x - CX) > h.hw(y) - 1.5) and y <= cy + 6, hair_col, R_HAIR)
	var cu := float(spec.get("curls", 0))
	if cu != 0.0:
		for p in _skull_outline(h, pad * 0.6, 185.0, 355.0, 13.0):
			if (sides == "fade" or sides == "shaved") and absf(p.x - CX) > topw + 1.0:
				continue
			var ax: float = p.x
			var ay: float = p.y
			g.fill(func(x: int, y: int): return _ell(x, y, ax, ay, cu, cu) <= 1.0 and y <= hl + 3, hair_col, R_HAIR)
	if spec.has("spikes"):
		var sp: Array = spec["spikes"]
		var n := int(sp[0])
		var L := float(sp[1])
		var wd := float(sp[2])
		var a0 := float(sp[3])
		var a1 := float(sp[4])
		for k in range(n):
			var a := a0 + (k * (a1 - a0) / float(maxi(1, n - 1))) + rng.uniform(-4.0, 4.0)
			var bp: Vector2 = _skull_outline(h, 0.2, a, a, 1.0)[0]
			var bx := bp.x
			var by := bp.y
			if shaved_sides and absf(bx - CX) > topw + 1.5:
				bx = CX + (topw if bx > CX else -topw)
				by = h.top + 1
			var ux := cos(deg_to_rad(a))
			var uy := sin(deg_to_rad(a))
			var ln := L + pad + int(rng.pick([-1, 0, 0, 1]))
			_fill_tri(g, Vector2(bx - uy * wd, by + ux * wd), Vector2(bx + uy * wd, by - ux * wd),
				Vector2(bx + ux * ln, by + uy * ln), hair_col, R_HAIR)

	var region: Array = []
	for y in range(GH):
		for x in range(GW):
			if g.reg(x, y) == R_HAIR and g.col(x, y) != light:
				region.append(Vector2i(x, y))
	match tex:
		"strands":
			var inreg := {}
			for p in region:
				inreg[p] = true
			var x0 := CX - R + 2
			while x0 < CX + R - 1:
				var s := -1 if x0 < CX else 1
				for t in range(6):
					var x := x0 + _idiv(s * t, 3)
					var y: int = front.call(x0) - 1 - t
					if inreg.has(Vector2i(x, y)):
						g.paint(x, y, shade)
				x0 += 3
		"wavy":
			for p in region:
				if _imod(p.y + int(1.5 * sin(p.x / 2.0)), 4) == 0:
					g.paint(p.x, p.y, shade)
		"curly":
			for p in region:
				var m := _imod(p.x * 7 + p.y * 13, 9)
				if m == 0 or m == 4:
					g.paint(p.x, p.y, shade)
		"dreads":
			for p in region:
				if _imod(p.x - CX, 3) == 0 or (_imod(p.y, 4) == 0 and _imod(p.x - CX, 3) == 1):
					g.paint(p.x, p.y, shade)
		"cornrows":
			for p in region:
				if _imod(p.x - CX, 3) == 0:
					g.paint(p.x, p.y, shade)
				elif _imod(p.x - CX, 3) == 1 and _imod(p.y, 2) == 0:
					g.paint(p.x, p.y, light)
		"spiky":
			for p in region:
				if _imod(p.x + 2 * p.y, 5) == 0:
					g.paint(p.x, p.y, shade)
		"buzz":
			var bc := _mix(skin[0], base, 0.6)
			var bd := _mix(bc, shade, 0.4)
			for p in region:
				g.paint(p.x, p.y, bd if _imod(p.x + p.y, 2) == 1 else bc)
	if fringe == "middle" or fringe == "curtain":
		for y in range(h.top - 1, hl - 2):
			if g.reg(CX, y) == R_HAIR:
				g.paint(CX, y, shade)

	if "frosted" in extra or "twotone" in extra:
		var tip := _rgb(250, 240, 190) if "frosted" in extra else _mix(light, WHITE, 0.6)
		var marks: Array = []
		for y in range(GH):
			for x in range(GW):
				if g.reg(x, y) == R_HAIR:
					if "frosted" in extra and (g.reg(x, y - 1) != R_HAIR or g.reg(x, y - 2) != R_HAIR):
						marks.append(Vector2i(x, y))
					elif "twotone" in extra and y < h.top + 3:
						marks.append(Vector2i(x, y))
		for p in marks:
			g.paint(p.x, p.y, tip)
	if "streak" in extra:
		var sc := FaceData.color_from(rng.pick(data["streak_colors"]))
		for y in range(GH):
			for x in [CX - 4, CX - 3]:
				if g.reg(x, y) == R_HAIR:
					g.paint(x, y, sc)
	if "shavedline" in extra:
		for i in range(5):
			var x := CX - R + 2 + i
			var y := h.top + 7 - _idiv(i, 2)
			if g.reg(x, y) == R_HAIR:
				g.paint(x, y, skin[0])
	if "topknot" in extra or "manbun" in extra or "halfbun" in extra:
		var big := "manbun" in extra
		var cy0 := h.top - (3 if big else 2)
		var rx := 5.0 if big else 4.2
		var ryy := 3.8 if big else 3.4
		g.fill(func(x: int, y: int): return _ell(x, y, CX, cy0, rx, ryy) <= 1.0, func(x: int, y: int): return shade if x > CX + 1 else base, R_HAIR)
		g.fill(func(x: int, y: int): return y == cy0 + 3 and absi(x - CX) <= 2, _rgb(200, 40, 50), R_ACC)
	if "pineapple" in extra:
		g.fill(func(x: int, y: int): return absi(x - CX) <= 1 and y >= h.top - 1 and y <= h.top + 1, _rgb(60, 60, 70), R_ACC)
		for k in range(5):
			var a := 230.0 + k * 20
			var ux := cos(deg_to_rad(a))
			var uy := sin(deg_to_rad(a))
			_fill_tri(g, Vector2(CX - 2, h.top - 1), Vector2(CX + 2, h.top - 1), Vector2(CX + ux * 9, h.top - 1 + uy * 9), hair_col, R_HAIR)
	if "ponytail" in extra:
		g.fill(func(x: int, y: int): return y >= 30 and y <= 60 and x >= CX + R - 1 and x <= CX + R + 2 - (1 if y > 55 else 0) \
				and g.reg(x, y) != R_FACE, func(x: int, y: int): return shade if _imod(y, 3) == 0 else base, R_HAIR)
	if "rattail" in extra:
		g.fill(func(x: int, y: int): return y >= 34 and y <= 62 and x >= CX + R - 2 and x <= CX + R - 1 and g.reg(x, y) != R_FACE,
			func(x: int, y: int): return shade if _imod(y, 2) == 1 else base, R_HAIR)
	if "braids" in extra:
		for s in [-1, 1]:
			var bx0: int = CX + s * (R - 1)
			g.fill(func(x: int, y: int): return y >= 26 and y <= 62 and absi(x - bx0) <= 1 and g.reg(x, y) != R_FACE,
				func(x: int, y: int): return shade if _imod(y + x, 3) == 0 else base, R_HAIR)
	if "cowlick" in extra:
		var cp: Vector2 = _skull_outline(h, pad * 0.7, 300.0, 300.0, 1.0)[0]
		_fill_tri(g, Vector2(cp.x - 2, cp.y + 1), Vector2(cp.x + 1, cp.y + 1), Vector2(cp.x + 3, cp.y - 4), hair_col, R_HAIR)
	if "ahoge" in extra:
		var ap: Vector2 = _skull_outline(h, pad * 0.7, 265.0, 265.0, 1.0)[0]
		for i in range(6):
			var off := _idiv(i, 2) if i < 4 else 3 - (i - 4)
			g.set_px(int(ap.x) + off, int(ap.y) - i, base, R_HAIR)
	if "sidespike" in extra:
		var sp2: Vector2 = _skull_outline(h, pad * 0.7, 200.0, 200.0, 1.0)[0]
		_fill_tri(g, Vector2(sp2.x + 1, sp2.y - 3), Vector2(sp2.x + 1, sp2.y + 3), Vector2(sp2.x - 7, sp2.y - 2), hair_col, R_HAIR)
	if "flick" in extra:
		for s in [-1, 1]:
			var fx: int = CX + s * (R + 1)
			for k in range(3):
				g.set_px(fx + s * k, sb - 1 + _idiv(k, 2), base if s < 0 else shade, R_HAIR)
	if "bandana" in extra:
		var bcol := FaceData.color_from(rng.pick(data["bandana_colors"]))
		var bdark := _mix(bcol, K, 0.25)
		g.fill(func(x: int, y: int): return y >= h.top - 2 and y <= h.top + 6 and (g.reg(x, y) == R_HAIR or g.reg(x, y) == R_FACE) \
				and absi(x - CX) <= h.skull_hw(y, pad),
			func(x: int, y: int): return bdark if _imod(x + y, 5) == 0 else bcol, R_ACC)
		for k in range(4):
			g.set_px(CX + R + 1 + k, h.top + 6 + k, bcol, R_ACC)
	if "headband" in extra:
		var hcol := FaceData.color_from(rng.pick(data["headband_colors"]))
		g.fill(func(x: int, y: int): return y >= h.top + 7 and y <= h.top + 9 and (g.reg(x, y) == R_HAIR or g.reg(x, y) == R_FACE), hcol, R_ACC)
	if "wet" in extra or "shine" in extra:
		for pt in [[CX - 6, h.top + 2], [CX - 5, h.top + 2], [CX - 4, h.top + 3], [CX + 3, h.top + 1]]:
			if g.reg(pt[0], pt[1]) == R_HAIR:
				g.paint(pt[0], pt[1], WHITE)


static func _cast_shadow(g: Grid, skin: Array) -> void:
	for y in range(GH - 1, 0, -1):
		for x in range(GW):
			var above := g.reg(x, y - 1)
			if g.reg(x, y) == R_FACE and (above == R_HAIR or above == R_ACC):
				g.paint(x, y, skin[1])
				if g.reg(x, y + 1) == R_FACE:
					g.paint(x, y + 1, skin[1])


static func _outline(g: Grid) -> void:
	var out := g.c.duplicate()
	for y in range(GH):
		for x in range(GW):
			var rg := g.reg(x, y)
			if rg == R_NONE:
				continue
			for nb_pos in [Vector2i(x + 1, y), Vector2i(x - 1, y), Vector2i(x, y + 1), Vector2i(x, y - 1)]:
				var nb := g.reg(nb_pos.x, nb_pos.y)
				if nb == R_NONE or nb > rg:
					out[y * GW + x] = K
					break
	g.c = out


# ================================================================ features
static func _stamp(g: Grid, tpl: Array, x0: int, y0: int, cmap: Dictionary, mirror: bool = false) -> void:
	var w: int = String(tpl[0]).length()
	for j in range(tpl.size()):
		var row := String(tpl[j])
		for i in range(row.length()):
			var ch := row[i]
			if ch == ".":
				continue
			var x := x0 + (w - 1 - i if mirror else i)
			g.set_px(x, y0 + j, int(cmap[ch]))


static func _draw_features(g: Grid, h: Head, gn: Dictionary, skin: Array, hair: Array, iris: int, data: Dictionary, mouth_set: String) -> void:
	var lid := _mix(skin[1], K, 0.35)
	var cmap := {"K": K, "W": WHITE, "H": WHITE, "I": iris, "P": PUPIL, "L": lid,
		"R": _rgb(220, 60, 60), "S": skin[1], "B": _mix(skin[1], _rgb(90, 60, 120), 0.45),
		"V": _mix(skin[1], _rgb(110, 60, 150), 0.6)}
	# brows
	var browc := _mix(hair[1], K, 0.55)
	var bmap := {"K": browc, "D": _mix(browc, K, 0.5), "L": _mix(browc, hair[2], 0.5), "X": _rgb(14, 10, 14)}
	var b: Dictionary = data["brows"][gn["brow"]]
	var bl: Array = b["left"]
	var br: Array = b["right"] if b["right"] != null else bl
	_stamp(g, bl, CX - 15, h.brow_y + 2 - bl.size(), bmap)
	_stamp(g, br, CX + 5, h.brow_y + 2 - br.size(), bmap, true)
	if "connect" in b["flags"]:
		for x in range(CX - 5, CX + 6):
			g.set_px(x, h.brow_y, browc)
			g.set_px(x, h.brow_y + 1 if absi(x - CX) > 1 else h.brow_y - 1, browc)
	# eyes
	var e: Dictionary = data["eyes"][gn["eye"]]
	var el: Array = e["left"]
	var er: Array = e["right"] if e["right"] != null else el
	for spec in [[el, CX - 14, false], [er, CX + 4, bool(e["mirror_right"])]]:
		var tpl: Array = spec[0]
		var top := h.eye_y + 1 - _idiv(tpl.size(), 2) - (1 if tpl.size() >= 6 else 0)
		_stamp(g, tpl, spec[1], top, cmap, spec[2])
	# nose
	var n: Dictionary = data["noses"][gn["nose"]]
	var s0: int = skin[0]
	var lum := (0.3 * _ch(s0, 0) + 0.59 * _ch(s0, 1) + 0.11 * _ch(s0, 2)) / 255.0
	var nshade := _mix(_mix(skin[1], _rgb(110, 50, 30), 0.25), K, 0.2 + 0.35 * (1.0 - lum))
	var nmap := {"K": K, "S": nshade, "D": _mix(nshade, K, 0.5), "H": _mix(skin[2], WHITE, 0.15 * (1.0 - lum)),
		"R": _rgb(214, 70, 70), "V": _mix(skin[1], _rgb(110, 60, 150), 0.6), "X": _rgb(150, 60, 60),
		"W": _rgb(250, 236, 210), "G": _rgb(250, 210, 60)}
	var ntpl: Array = n["tpl"]
	_stamp(g, ntpl, CX - 5, h.nose_y + 2 - ntpl.size(), nmap, bool(n["mirror"]))
	# mouth
	if not (String(gn["beard"]) in data["hides_mouth"]):
		var m: Dictionary = data[mouth_set][gn["mouth"]]
		var guards: Array = data["guard_colors"]
		var mmap := {"K": K, "W": _rgb(250, 250, 245), "R": _rgb(110, 30, 40), "S": skin[1],
			"P": _mix(skin[0], _rgb(210, 110, 110), 0.3), "M": _mix(skin[1], K, 0.55),
			"U": _mix(skin[1], _rgb(150, 60, 70), 0.35), "g": _rgb(196, 196, 206), "Q": _rgb(230, 130, 140),
			"T": _rgb(230, 110, 130), "X": _rgb(40, 16, 24), "G": _rgb(240, 200, 60),
			"V": _mix(skin[1], _rgb(120, 60, 140), 0.55), "D": _rgb(150, 210, 255),
			"B": FaceData.color_from(guards[int(gn.get("guard", 0)) % guards.size()])}
		if mouth_set == "mouths_outlined":
			mmap["W"] = WHITE
			mmap["R"] = _rgb(150, 20, 40)
			mmap["P"] = _mix(skin[1], _rgb(190, 70, 80), 0.35)
		_stamp(g, m["tpl"], CX - 6, h.mouth_y - 1, mmap)


static func _draw_mark(g: Grid, h: Head, gn: Dictionary) -> void:
	match String(gn["mark"]):
		"scar":
			for i in range(8):
				g.set_px(CX + 9 + _idiv(i, 2), h.brow_y - 4 + i, _rgb(120, 40, 50))
		"bandaid":
			var y0 := h.nose_y - 7
			for x in range(CX - 4, CX + 5):
				g.set_px(x, y0, K)
				g.set_px(x, y0 + 3, K)
				g.set_px(x, y0 + 1, _rgb(250, 226, 180))
				g.set_px(x, y0 + 2, _rgb(250, 226, 180))
			for y in [y0 + 1, y0 + 2]:
				g.set_px(CX - 5, y, K)
				g.set_px(CX + 5, y, K)
		"shiner":
			for x in range(CX + 5, CX + 14):
				for y in [h.eye_y + 3, h.eye_y + 4]:
					var cc := g.col(x, y)
					if cc != K and cc != WHITE and cc != PUPIL:
						g.set_px(x, y, _rgb(110, 70, 150))
		"earring":
			g.set_px(CX - h.R - 1, 33, _rgb(250, 210, 60))
			g.set_px(CX - h.R - 1, 34, _rgb(250, 210, 60))
