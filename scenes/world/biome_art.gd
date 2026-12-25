extends RefCounted

# Deterministic Native Asteroid Biome pixel-art palettes, seamless 8x8-tile macro
# textures (fractured stone, organic sediment, moist shoreline soil, bedrock),
# Glowmoss strips, and the 6 decorative-only subterranean biodiversity sprites.

const T: int = 24
const MACRO_TILES: int = 8
const MACRO_PX: int = T * MACRO_TILES # 192x192 seamless world-space textures

const STONE_DEEP := Color("#141923")
const STONE_DARK := Color("#252C38")
const STONE_PRIM := Color("#3C4858")
const STONE_SEC  := Color("#505D70")
const STONE_HIGH := Color("#758497")

const SOIL_DEEP := Color("#291E20")
const SOIL_DARK := Color("#49302A")
const SOIL_PRIM := Color("#684535")
const SOIL_ORG  := Color("#81583D")
const SOIL_HIGH := Color("#A07850")

const MOSS_DEEP := Color("#102F32")
const MOSS_DARK := Color("#194A48")
const MOSS_PRIM := Color("#26756A")
const MOSS_LIVE := Color("#42A58D")
const MOSS_TIP  := Color("#77E9CC")
const MOSS_BR   := Color("#B4F9E7")

const WATER_DEEP := Color("#123442")
const WATER_BODY := Color("#185365")
const WATER_SHAL := Color("#287A80")
const WATER_SURF := Color("#65B9AF")
const WATER_REFL := Color("#A1E5D5")

static var _initialized: bool = false
static var stone_macro: Image
static var stone_wet_macro: Image
static var soil_macro: Image
static var soil_moist_macro: Image
static var bedrock_macro: Image
static var deco_sprites: Dictionary = {}

static func ensure_ready() -> void:
	if _initialized:
		return
	_initialized = true
	stone_macro = Image.create(MACRO_PX, MACRO_PX, false, Image.FORMAT_RGBA8)
	stone_wet_macro = Image.create(MACRO_PX, MACRO_PX, false, Image.FORMAT_RGBA8)
	soil_macro = Image.create(MACRO_PX, MACRO_PX, false, Image.FORMAT_RGBA8)
	soil_moist_macro = Image.create(MACRO_PX, MACRO_PX, false, Image.FORMAT_RGBA8)
	bedrock_macro = Image.create(MACRO_PX, MACRO_PX, false, Image.FORMAT_RGBA8)

	# Build seamless periodic Voronoi stone + stratified soil macro maps (192x192)
	var cells_x: int = 10
	var cells_y: int = 12
	var pts: Array[Vector2] = []
	var cids: PackedFloat32Array = PackedFloat32Array()
	pts.resize(cells_x * cells_y)
	cids.resize(cells_x * cells_y)
	for cy in cells_y:
		for cx in cells_x:
			var idx: int = cy * cells_x + cx
			pts[idx] = Vector2(
				float(cx) + 0.16 + h01(cx, cy, 101) * 0.68,
				float(cy) + 0.16 + h01(cx, cy, 137) * 0.68
			)
			cids[idx] = h01(cx, cy, 173)

	var fx_scale: float = float(cells_x) / float(MACRO_PX)
	var fy_scale: float = float(cells_y) / float(MACRO_PX)

	for wy in MACRO_PX:
		var sy: float = float(wy) * fy_scale
		var iy: int = int(floor(sy))
		for wx in MACRO_PX:
			var sx: float = float(wx) * fx_scale
			var ix: int = int(floor(sx))

			# Periodic angular Voronoi rock plate
			var d1 := 99.0
			var d2 := 99.0
			var cid := 0.5
			for oy: int in range(-1, 2):
				var ncy: int = posmod(iy + oy, cells_y)
				var off_y: float = float(iy + oy - ncy)
				for ox: int in range(-1, 2):
					var ncx: int = posmod(ix + ox, cells_x)
					var off_x: float = float(ix + ox - ncx)
					var idx: int = ncy * cells_x + ncx
					var p: Vector2 = pts[idx] + Vector2(off_x, off_y)
					var dx: float = absf(sx - p.x)
					var dy: float = absf(sy - p.y)
					var dist: float = lerpf(sqrt(dx * dx + dy * dy), (dx + dy) * 0.72, 0.35)
					if dist < d1:
						d2 = d1
						d1 = dist
						cid = cids[idx]
					elif dist < d2:
						d2 = dist
			var edge_d: float = d2 - d1

			# Periodic strata wave
			var ang_x: float = float(wx) * TAU / float(MACRO_PX)
			var ang_y: float = float(wy) * TAU / float(MACRO_PX)
			var strata: float = 0.5 + 0.28 * sin(ang_y * 4.0 + sin(ang_x * 2.0) * 0.9) + 0.14 * cos(ang_x * 3.0 - ang_y * 2.0)
			var grain: float = (h01(wx, wy, 307) - 0.5) * 0.12
			var shade: float = cid * 0.54 + strata * 0.46 + grain

			var scol: Color
			if edge_d < 0.068:
				scol = STONE_DEEP
			elif edge_d < 0.135:
				scol = STONE_DARK
			elif shade < 0.34:
				scol = STONE_DARK
			elif shade < 0.66:
				scol = STONE_PRIM
			elif shade < 0.86:
				scol = STONE_SEC
			else:
				scol = STONE_HIGH

			# Thin diagonal mineral veins
			var vein_v: float = absf(sin(ang_x * 2.0 + ang_y * 3.0 + sin(ang_x * 4.0) * 0.65))
			if vein_v < 0.032 and edge_d >= 0.07:
				scol = scol.lerp(STONE_HIGH, 0.62)
				if h01(wx, wy, 433) > 0.78:
					scol = scol.lerp(MOSS_TIP, 0.24)

			# Rare tiny crystalline inclusions
			if h01(wx / 2, wy / 2, 509) > 0.988 and edge_d > 0.14:
				scol = STONE_HIGH.lerp(Color("#9be0d6"), 0.34)

			stone_macro.set_pixel(wx, wy, scol)
			stone_wet_macro.set_pixel(wx, wy, scol.darkened(0.24).lerp(WATER_DEEP, 0.16))

			# Deep dark asteroid bedrock crust
			var bcol := STONE_DEEP.lerp(scol * 0.58, 0.55)
			bcol.a = 1.0
			bedrock_macro.set_pixel(wx, wy, bcol)

			# Organic Soil & Sediment (periodic stratified layers + pebbles + veinroots)
			var s_layer: float = 0.5 + 0.28 * sin(ang_y * 6.0 + sin(ang_x * 3.0) * 0.75) + 0.15 * cos(ang_x * 5.0 + ang_y * 2.0)
			var clod: float = h01(wx / 3, wy / 3, 641)
			var s_val: float = s_layer * 0.56 + clod * 0.28 + h01(wx, wy, 619) * 0.16
			var dcol: Color
			if s_val < 0.24:
				dcol = SOIL_DEEP
			elif s_val < 0.46:
				dcol = SOIL_DARK
			elif s_val < 0.70:
				dcol = SOIL_PRIM
			elif s_val < 0.87:
				dcol = SOIL_ORG
			else:
				dcol = SOIL_HIGH

			if h01(wx / 2, wy / 2, 701) > 0.946:
				dcol = STONE_DARK.lerp(SOIL_DARK, 0.35)
			var r_band: float = absf(sin(ang_y * 5.0 + sin(ang_x * 4.0) * 1.1))
			if r_band < 0.048 and h01(wx / 4, wy / 4, 751) > 0.42:
				dcol = dcol.lerp(SOIL_DEEP, 0.62)

			soil_macro.set_pixel(wx, wy, dcol)
			var mcol := dcol.darkened(0.26).lerp(SOIL_DEEP, 0.22)
			if r_band < 0.048 and h01(wx, wy, 769) > 0.70:
				mcol = mcol.lerp(MOSS_DARK, 0.42)
			soil_moist_macro.set_pixel(wx, wy, mcol)

	for k in ["lichen", "sporebells", "veinroots", "polyps", "immature", "aquatic"]:
		deco_sprites[k] = _make_deco_sprite(k)

static func hash_int(x: int, y: int, s: int) -> int:
	var h: int = (x * 374761393) ^ (y * 668265263) ^ (s * 1442695041)
	h = (h ^ (h >> 13)) * 1274126177
	return (h ^ (h >> 16)) & 0x7fffffff

static func h01(x: int, y: int, s: int) -> float:
	return float(hash_int(x, y, s) % 10000) / 10000.0

static func vnoise(x: float, y: float, s: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var xf := x - float(xi)
	var yf := y - float(yi)
	var u := xf * xf * (3.0 - 2.0 * xf)
	var v := yf * yf * (3.0 - 2.0 * yf)
	return lerpf(
		lerpf(h01(xi, yi, s), h01(xi + 1, yi, s), u),
		lerpf(h01(xi, yi + 1, s), h01(xi + 1, yi + 1, s), u),
		v
	)

static func draw_glowmoss_tile(img: Image, tx: int, ty: int, density: int) -> void:
	# Draws dark teal Glowmoss mat along the bottom edge of open cell (tx, ty)
	# with 1-2px root overlap into the supporting soil tile below (ty + 1).
	if density <= 0:
		return
	var ox: int = tx * T
	var oy: int = (ty + 1) * T
	var seed_val: int = tx * 31 + ty * 17
	for px in T:
		var wx: int = ox + px
		var n: float = vnoise(float(wx) * 0.25, float(ty) * 0.41, 1103)
		var thresh: float = 0.14 if density == 3 else (0.34 if density == 2 else 0.58)
		if n < thresh:
			continue
		var h: int = 2 + int((n - thresh) * (6.2 if density == 3 else (4.4 if density == 2 else 2.8)))
		for dy in range(-h, 2):
			var wy: int = oy + dy
			if wy < 0 or wy >= img.get_height() or wx < 0 or wx >= img.get_width():
				continue
			var col: Color
			if dy >= 0:
				col = MOSS_DEEP
			elif dy > -h + 2:
				col = MOSS_DARK if (wx + dy) % 2 == 0 else MOSS_PRIM
			else:
				col = MOSS_PRIM if h01(wx, dy, seed_val + 9) < 0.65 else MOSS_LIVE
			img.set_pixel(wx, wy, col)
		if h01(wx, ty, 1151) > (0.83 if density == 3 else 0.90) and h >= 3:
			var tip_y: int = oy - h
			if tip_y >= 0 and tip_y < img.get_height():
				img.set_pixel(wx, tip_y, MOSS_TIP if h01(wx, ty, 1187) < 0.72 else MOSS_BR)

static func _make_deco_sprite(kind: String) -> Image:
	var w := 24
	var h := 24
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match kind:
		"lichen":
			var c_blue := Color("#3a5a75")
			var c_teal := Color("#3e8484")
			var c_viol := Color("#746394")
			for pt in [
				[4,14,c_blue],[5,14,c_teal],[6,13,c_teal],[7,12,c_viol],[8,12,c_teal],[9,11,c_blue],
				[6,15,c_blue],[7,16,c_viol],[8,17,c_blue],[10,12,c_teal],[11,13,c_teal],[12,13,c_viol],
				[13,12,c_blue],[14,11,c_teal],[15,10,c_teal],[16,10,c_viol],[17,11,c_blue],[18,12,c_teal],
				[12,14,c_blue],[13,15,c_teal],[14,16,c_viol],[15,16,c_blue],[19,12,c_blue]
			]:
				img.set_pixel(int(pt[0]), int(pt[1]), pt[2])
			for gl: Vector2i in [Vector2i(7,12), Vector2i(15,10), Vector2i(14,16)]:
				img.set_pixel(gl.x, gl.y, MOSS_TIP)
		"sporebells":
			for binfo in [[7, 22, 3, 5], [13, 23, 4, 8], [18, 22, 2, 4]]:
				var cx: int = int(binfo[0])
				var by: int = int(binfo[1])
				var rad: int = int(binfo[2])
				var sh: int = int(binfo[3])
				for y in range(by - sh, by + 1):
					if y >= 0 and y < h:
						img.set_pixel(cx, y, MOSS_DARK)
				var top_y: int = by - sh
				for dy in range(-rad, 2):
					for dx in range(-rad, rad + 1):
						if float(dx * dx) + float(dy * dy) * 1.4 <= float(rad * rad):
							var px: int = cx + dx
							var py: int = top_y + dy
							if px >= 0 and px < w and py >= 0 and py < h:
								var col := Color("#2e666c") if dy < 0 else (MOSS_TIP if dy == 1 else Color("#4fa6a1"))
								img.set_pixel(px, py, col)
		"veinroots":
			var r_dark := Color("#3d2922")
			var r_mid  := Color("#7a533c")
			var r_glow := Color("#46877a")
			for x in range(2, 22):
				var y: int = 10 + int(sin(float(x) * 0.35) * 2.5)
				img.set_pixel(x, y, r_mid)
				if x % 4 == 0:
					for d in range(1, 6):
						img.set_pixel(clampi(x + d / 2, 0, 23), clampi(y + d, 0, 23), r_dark if d > 3 else r_mid)
					if x == 12:
						img.set_pixel(x, y, r_glow)
		"polyps":
			var p_dark := Color("#39465c")
			var p_mid  := Color("#5c6d87")
			var p_tip  := Color("#8eb8be")
			for cl: Vector2i in [Vector2i(7,21), Vector2i(10,22), Vector2i(12,20), Vector2i(15,22), Vector2i(17,21)]:
				img.set_pixel(cl.x, cl.y, p_dark)
				img.set_pixel(cl.x, cl.y - 1, p_mid)
				img.set_pixel(cl.x + 1, cl.y, p_mid)
				img.set_pixel(cl.x, cl.y - 2, p_tip)
		"immature":
			for x: int in [7, 8, 9]:
				img.set_pixel(x, 23, MOSS_DEEP)
			img.set_pixel(8, 22, MOSS_PRIM)
			img.set_pixel(8, 21, Color("#d86a5e"))
			img.set_pixel(15, 23, Color("#7d6a52"))
			img.set_pixel(15, 22, Color("#b59b74"))
			img.set_pixel(16, 21, Color("#dcc89e"))
			img.set_pixel(16, 20, MOSS_TIP)
		"aquatic":
			for x in range(3, 21):
				img.set_pixel(x, 23, MOSS_DEEP)
				img.set_pixel(x, 22, MOSS_DARK if x % 2 == 0 else MOSS_PRIM)
				if x in [6, 10, 14, 18]:
					for dy in range(1, 7):
						var xx: int = x + (1 if dy > 3 else 0)
						img.set_pixel(xx, 22 - dy, MOSS_PRIM if dy < 5 else MOSS_LIVE)
					img.set_pixel(x + 1, 15, MOSS_TIP)
	return img
