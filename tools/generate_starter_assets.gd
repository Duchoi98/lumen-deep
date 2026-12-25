extends SceneTree

# Generates a starter set of refined 2x-detail PNG sprite sheets & tileset for Lumen Deep.
# Run via: Godot --headless --path . --script res://tools/generate_starter_assets.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/tilesets"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/sprites"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/sprites/materials"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/sprites/plants"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/sprites/tools"))

	_gen_cavern_tileset().save_png(ProjectSettings.globalize_path("res://assets/tilesets/cavern_tiles.png"))
	_gen_glimmer_sheet().save_png(ProjectSettings.globalize_path("res://assets/sprites/glimmer_sheet.png"))
	_gen_machines_sheet().save_png(ProjectSettings.globalize_path("res://assets/sprites/machines_sheet.png"))
	_gen_nest_sheet().save_png(ProjectSettings.globalize_path("res://assets/sprites/nest_sheet.png"))

	_gen_material_icon("stone").save_png(ProjectSettings.globalize_path("res://assets/sprites/materials/stone.png"))
	_gen_material_icon("dirt").save_png(ProjectSettings.globalize_path("res://assets/sprites/materials/dirt.png"))
	_gen_material_icon("sunstone").save_png(ProjectSettings.globalize_path("res://assets/sprites/materials/sunstone.png"))
	_gen_material_icon("lumen_core").save_png(ProjectSettings.globalize_path("res://assets/sprites/materials/lumen_core.png"))
	_gen_material_icon("fiber").save_png(ProjectSettings.globalize_path("res://assets/sprites/materials/fiber.png"))

	_gen_sunberry_sheet().save_png(ProjectSettings.globalize_path("res://assets/sprites/plants/sunberry_sheet.png"))
	_gen_reed_sheet().save_png(ProjectSettings.globalize_path("res://assets/sprites/plants/reed_sheet.png"))
	_gen_fan_fungus_sheet().save_png(ProjectSettings.globalize_path("res://assets/sprites/plants/fan_fungus_sheet.png"))

	_gen_stone_pick_icon().save_png(ProjectSettings.globalize_path("res://assets/sprites/tools/stone_pick.png"))

	print("Generated starter PNG sprite sheets in res://assets/")
	quit(0)

# --- Drawing primitives ---

func _c(hex: int, a: float = 1.0) -> Color:
	var col := Color.hex((hex << 8) + 255)
	col.a = a
	return col

func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	if col.a >= 0.999:
		img.set_pixel(x, y, col)
	elif col.a > 0.0:
		var dst := img.get_pixel(x, y)
		img.set_pixel(x, y, dst.blend(col))

func _rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	for py in range(y, y + h):
		for px in range(x, x + w):
			_px(img, px, py, col)

func _rrect(img: Image, x: int, y: int, w: int, h: int, r: int, col: Color) -> void:
	for py in range(y, y + h):
		for px in range(x, x + w):
			var dx := 0
			var dy := 0
			if px < x + r:
				dx = (x + r) - px
			elif px >= x + w - r:
				dx = px - (x + w - r - 1)
			if py < y + r:
				dy = (y + r) - py
			elif py >= y + h - r:
				dy = py - (y + h - r - 1)
			if dx * dx + dy * dy <= r * r:
				_px(img, px, py, col)

func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	var x0 := int(floor(cx - rx - 1))
	var x1 := int(ceil(cx + rx + 1))
	var y0 := int(floor(cy - ry - 1))
	var y1 := int(ceil(cy + ry + 1))
	for py in range(y0, y1 + 1):
		for px in range(x0, x1 + 1):
			var nx := (px + 0.5 - cx) / maxf(rx, 0.5)
			var ny := (py + 0.5 - cy) / maxf(ry, 0.5)
			if nx * nx + ny * ny <= 1.0:
				_px(img, px, py, col)

func _line(img: Image, x0: int, y0: int, x1: int, y1: int, col: Color, thick: int = 1) -> void:
	var steps := maxi(abs(x1 - x0), abs(y1 - y0))
	for i in steps + 1:
		var k := float(i) / maxf(1.0, float(steps))
		var px := roundi(lerpf(x0, x1, k))
		var py := roundi(lerpf(y0, y1, k))
		_rect(img, px - thick / 2, py - thick / 2, thick, thick, col)

func _gem(img: Image, cx: int, cy: int, rx: int, ry: int, dark: Color, mid: Color, hi: Color) -> void:
	for dy in range(-ry, ry + 1):
		var span := int(round((1.0 - absf(float(dy)) / float(ry + 1)) * float(rx)))
		for dx in range(-span, span + 1):
			var col := mid
			if dx < -span / 3 and dy < 0:
				col = hi
			elif dx > span / 3 or dy > ry / 3:
				col = dark
			_px(img, cx + dx, cy + dy, col)
	_px(img, cx - maxi(1, rx / 3), cy - maxi(1, ry / 2), Color(1, 1, 1, 0.9))

func _outline(img: Image, ox: int, oy: int, w: int, h: int, col: Color) -> void:
	var marks: Array[Vector2i] = []
	for py in range(oy, oy + h):
		for px in range(ox, ox + w):
			if img.get_pixel(px, py).a < 0.1:
				var touch := false
				for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					var nx: int = px + d.x
					var ny: int = py + d.y
					if nx >= ox and ny >= oy and nx < ox + w and ny < oy + h:
						if img.get_pixel(nx, ny).a > 0.6:
							touch = true
							break
				if touch:
					marks.append(Vector2i(px, py))
	for p in marks:
		img.set_pixel(p.x, p.y, col)

# --- 1. Cavern Tileset (48x48 per tile, 6x2 = 288x96) ---

func _gen_cavern_tileset() -> Image:
	const TS = 48
	var img := Image.create(TS * 6, TS * 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# (0,0) Stone
	_paint_stone_block(img, 0, 0, _c(0x16172a), _c(0x2a2944), _c(0x3a3759), _c(0x4f4970), 101)
	# (1,0) Dirt
	_paint_dirt_block(img, TS, 0)
	# (2,0) Sunstone
	_paint_stone_block(img, TS * 2, 0, _c(0x211524), _c(0x4b2e3d), _c(0x643b47), _c(0x824c50), 202)
	for g in [[12, 16, 6, 8], [32, 14, 7, 9], [22, 30, 8, 10], [36, 34, 5, 6], [10, 36, 5, 6]]:
		_ellipse(img, TS * 2 + g[0], g[1], g[2] + 4, g[3] + 3, _c(0xff9630, 0.22))
		_gem(img, TS * 2 + g[0], g[1], g[2], g[3], _c(0xb84c20), _c(0xf79824), _c(0xffe67a))
	# (3,0) Lumen Core
	_paint_stone_block(img, TS * 3, 0, _c(0x120b1f), _c(0x24163b), _c(0x372257), _c(0x52347a), 303)
	var cx := TS * 3 + 24
	_rrect(img, TS * 3 + 6, 6, 36, 36, 5, _c(0x160d26))
	_rrect(img, TS * 3 + 8, 8, 32, 32, 4, _c(0x2a1847))
	for bpos in [[6, 6], [34, 6], [6, 36], [34, 36]]:
		_rect(img, TS * 3 + bpos[0], bpos[1], 8, 4, _c(0xd59cff))
		_rect(img, TS * 3 + bpos[0], bpos[1] + 4, 8, 2, _c(0x7c4ad9))
	_ellipse(img, cx, 24, 18, 18, _c(0xc95cff, 0.3))
	_gem(img, cx, 24, 11, 15, _c(0x6d3ee3), _c(0xc982ff), _c(0xfce6ff))
	# (4,0) Bedrock
	_paint_stone_block(img, TS * 4, 0, _c(0x090b16), _c(0x131729), _c(0x1c2138), _c(0x2a314f), 404)
	for i in range(-12, 48, 12):
		_line(img, TS * 4 + clampi(i, 2, 45), 2, TS * 4 + clampi(i + 18, 2, 45), 45, _c(0x080a14, 0.7), 2)
	# (5,0) Mossy Top Stone (Bioluminescent Cavern Grass)
	_paint_stone_block(img, TS * 5, 0, _c(0x16172a), _c(0x3a3250), _c(0x504266), _c(0x69557d), 505)
	_paint_moss_cap(img, TS * 5, 0, 909)

	# (0,1) Ladder
	_paint_ladder_tile(img, 0, TS)
	# (1,1) Floor
	_paint_floor_tile(img, TS, TS)
	# (2,1) Mossy Top Dirt (Bioluminescent Cavern Grass)
	_paint_dirt_block(img, TS * 2, TS)
	_paint_moss_cap(img, TS * 2, TS, 917)
	return img

func _paint_stone_block(img: Image, ox: int, oy: int, dark: Color, base: Color, mid: Color, hi: Color, seed_val: int) -> void:
	const TS = 48
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	_rect(img, ox, oy, TS, TS, dark)
	_rrect(img, ox + 2, oy + 2, TS - 4, TS - 4, 4, base)
	# Chiseled layered stone slabs
	_rrect(img, ox + 3, oy + 3, 22, 18, 3, mid)
	_rrect(img, ox + 27, oy + 3, 18, 22, 3, base.lerp(mid, 0.6))
	_rrect(img, ox + 3, oy + 23, 19, 22, 3, base.lerp(mid, 0.5))
	_rrect(img, ox + 24, oy + 27, 21, 18, 3, mid)
	# Top bevel highlights
	_rect(img, ox + 5, oy + 4, 18, 2, hi)
	_rect(img, ox + 29, oy + 4, 14, 2, hi)
	_rect(img, ox + 26, oy + 28, 17, 2, hi)
	_rect(img, ox + 5, oy + 24, 15, 2, hi.lerp(mid, 0.4))
	# Speckles & micro-fissures
	for i in 28:
		var sx := ox + rng.randi_range(4, TS - 6)
		var sy := oy + rng.randi_range(4, TS - 6)
		_rect(img, sx, sy, rng.randi_range(1, 3), rng.randi_range(1, 2), dark.lerp(base, 0.4) if i % 2 == 0 else hi.lerp(mid, 0.5))

func _paint_dirt_block(img: Image, ox: int, oy: int) -> void:
	const TS = 48
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	_rect(img, ox, oy, TS, TS, _c(0x45221a))
	_rrect(img, ox + 2, oy + 2, TS - 4, TS - 4, 5, _c(0x8a472d))
	_rrect(img, ox + 4, oy + 4, TS - 8, 14, 4, _c(0xa85d3c))
	_rect(img, ox + 6, oy + 4, TS - 12, 3, _c(0xd98a57))
	for i in 16:
		var px := ox + rng.randi_range(6, TS - 8)
		var py := oy + rng.randi_range(8, TS - 8)
		var rw := rng.randi_range(3, 6)
		var rh := rng.randi_range(2, 4)
		_rrect(img, px, py, rw, rh, 1, _c(0x5c2f23))
		_rect(img, px + 1, py, maxi(1, rw - 2), 1, _c(0xffbe7d))

func _paint_moss_cap(img: Image, ox: int, oy: int, seed_val: int = 909) -> void:
	# Lush layered bioluminescent cavern turf draping over exposed ledges (matching Concept A+ Environment Preview)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var shadow := _c(0x0c2430)
	var deep := _c(0x154d59)
	var mid := _c(0x218c91)
	var bright := _c(0x4ee6cf)
	var glow := _c(0x94ffef)
	var spark := _c(0xdcfffb)

	# Continuous dark-teal turf lip & contact shadow underneath
	_rect(img, ox, oy, 48, 8, deep)
	_rect(img, ox, oy + 8, 48, 3, shadow)

	# Organic overhanging bioluminescent moss & grass drapes
	for x in range(0, 48, 3):
		var drop: int = rng.randi_range(8, 17)
		if x % 9 == 0:
			drop += rng.randi_range(2, 4)
		# Underside shadow lip
		_rrect(img, ox + x, oy + 2, 4, drop + 2, 2, shadow)
		# Deep teal moss body
		_rrect(img, ox + x, oy, 4, drop, 2, deep)
		# Rich turquoise-teal foliage
		_rrect(img, ox + x, oy, 4, maxi(4, drop - 4), 1, mid)
		# Glowing cyan-mint upper grass clumps
		var tip_h: int = rng.randi_range(3, 7)
		_rect(img, ox + x, oy, 3, tip_h, bright)
		# Bright luminous grass tips along the top edge
		if rng.randf() < 0.72:
			_rect(img, ox + x + (1 if x % 6 == 0 else 0), oy, 2, rng.randi_range(2, 4), glow)
		# Occasional bright bioluminescent spore dot nestled in the turf
		if x % 12 == 3 or (x % 15 == 9):
			_rect(img, ox + x + 1, oy + rng.randi_range(1, 5), 2, 2, spark)
			_px(img, ox + x, oy + 1, glow)

func _paint_ladder_tile(img: Image, ox: int, oy: int) -> void:
	for dx in [7, 35]:
		_rect(img, ox + dx - 2, oy, 10, 48, _c(0x101421))
		_rect(img, ox + dx, oy, 6, 48, _c(0x8c4c36))
		_rect(img, ox + dx, oy, 2, 48, _c(0xf2b068))
		_rect(img, ox + dx + 4, oy, 2, 48, _c(0x5c2e24))
	for ry in [5, 21, 37]:
		_rect(img, ox + 9, oy + ry, 30, 8, _c(0x101726))
		_rect(img, ox + 9, oy + ry + 1, 30, 5, _c(0xc97b4c))
		_rect(img, ox + 11, oy + ry + 1, 26, 2, _c(0xffd78c))
		_rect(img, ox + 9, oy + ry + 5, 30, 1, _c(0x783d29))

func _paint_floor_tile(img: Image, ox: int, oy: int) -> void:
	_rect(img, ox, oy, 48, 48, _c(0x0f1526))
	_rect(img, ox + 2, oy + 2, 44, 44, _c(0x3a4861))
	_rect(img, ox + 4, oy + 10, 40, 32, _c(0x1d253b))
	# Top metallic walkway lip
	_rect(img, ox + 1, oy, 46, 5, _c(0xa9d2d4))
	_rect(img, ox + 1, oy + 5, 46, 3, _c(0x5d728f))
	# Diagonal truss struts
	for sx in range(6, 38, 10):
		_line(img, ox + sx, oy + 36, ox + sx + 8, oy + 16, _c(0x546582), 3)
		_line(img, ox + sx, oy + 35, ox + sx + 7, oy + 16, _c(0x7f95b5), 1)
	# Rivets
	for rx in [6, 18, 30, 40]:
		_rect(img, ox + rx, oy + 6, 2, 2, _c(0xdbf7ff))
		_rect(img, ox + rx, oy + 42, 2, 2, _c(0x7083a3))

# --- 2. Glimmer Sprite Sheet — Concept A+ Cave Amphibian (Crown Light) (96x96 per frame, 4x6 = 384x576) ---

func _gill_frill(img: Image, x0: float, y0: float, x1: float, y1: float, stem_col: Color, stem_hi: Color, tip_col: Color, glow_col: Color) -> void:
	var dx: float = x1 - x0
	var dy: float = y1 - y0
	var length: float = maxf(1.0, sqrt(dx * dx + dy * dy))
	var nx: float = -dy / length
	var ny: float = dx / length
	var steps: int = maxi(8, int(length * 1.4))
	for i in steps + 1:
		var k: float = float(i) / float(steps)
		var px: float = lerpf(x0, x1, k)
		var py: float = lerpf(y0, y1, k)
		var r: float = maxf(1.0, 2.6 * (1.0 - k * 0.55))
		var col: Color = stem_col.lerp(tip_col, smoothstep(0.55, 0.96, k))
		_ellipse(img, px, py, r, r, col)
		if k < 0.65:
			_px(img, roundi(px), roundi(py - 0.8), stem_hi)
	# Feathery translucent mint-cyan barbs fanning from both sides of the coral stem
	for b_idx in [2, 4, 6, 8]:
		var k: float = float(b_idx) / 9.5
		var bx: float = lerpf(x0, x1, k)
		var by: float = lerpf(y0, y1, k)
		var barb_len: float = (5.4 - absf(k - 0.58) * 4.0)
		for side in [-1.0, 1.0]:
			var tx: float = bx + (nx * side * 0.72 + (dx / length) * 0.68) * barb_len
			var ty: float = by + (ny * side * 0.72 + (dy / length) * 0.68) * barb_len
			_line(img, roundi(bx), roundi(by), roundi(tx), roundi(ty), tip_col, 2)
			_px(img, roundi(tx), roundi(ty), glow_col)
	_ellipse(img, x1, y1, 1.6, 1.6, glow_col)

func _curve_stroke(img: Image, p0: Vector2, p1: Vector2, p2: Vector2, r0: float, r1: float, col: Color, hi_col: Color) -> void:
	var steps: int = 22
	for i in steps + 1:
		var t: float = float(i) / float(steps)
		var omt: float = 1.0 - t
		var pt: Vector2 = p0 * (omt * omt) + p1 * (2.0 * omt * t) + p2 * (t * t)
		var r: float = lerpf(r0, r1, t)
		_ellipse(img, pt.x, pt.y, r, r, col)
		_px(img, roundi(pt.x), roundi(pt.y - maxf(0.5, r * 0.45)), hi_col)

func _webbed_foot(img: Image, fx: float, fy: float, col: Color, hi: Color, face_dir: float = 1.0) -> void:
	_ellipse(img, fx, fy, 6.2, 3.4, col)
	# Three splayed webbed toes
	_line(img, roundi(fx + 2 * face_dir), roundi(fy), roundi(fx + 9 * face_dir), roundi(fy - 1), col, 2)
	_line(img, roundi(fx + 2 * face_dir), roundi(fy + 1), roundi(fx + 8 * face_dir), roundi(fy + 2), col, 2)
	_line(img, roundi(fx - 1 * face_dir), roundi(fy + 1), roundi(fx + 4 * face_dir), roundi(fy + 3), col, 2)
	_ellipse(img, fx + 1 * face_dir, fy - 1.0, 3.2, 1.5, hi)

func _gen_glimmer_sheet() -> Image:
	const FW = 96
	const FH = 96
	var img := Image.create(FW * 4, FH * 6, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Row 0: idle (4 frames)
	for f in 4:
		_paint_glimmer(img, f * FW, 0 * FH, 0, -2 if f == 1 or f == 2 else 0, f == 3, false, false, false, false, f)
	# Row 1: walk (4 frames)
	var strides := [-6, 0, 6, 0]
	var bobs := [-3, 0, -3, 0]
	for f in 4:
		_paint_glimmer(img, f * FW, 1 * FH, strides[f], bobs[f], false, false, false, false, false, f)
	# Row 2: work (4 frames)
	for f in 4:
		_paint_glimmer(img, f * FW, 2 * FH, 2 if f % 2 == 0 else -1, -2 if f == 1 else 0, false, false, true, false, false, f)
	# Row 3: carry (4 frames)
	for f in 4:
		_paint_glimmer(img, f * FW, 3 * FH, strides[f] / 2, bobs[f], false, false, false, true, false, f)
	# Row 4: eat (4 frames)
	for f in 4:
		_paint_glimmer(img, f * FW, 4 * FH, 0, -2 if f % 2 == 1 else 0, f == 2, false, false, false, true, f)
	# Row 5: sleep (4 frames)
	for f in 4:
		_paint_glimmer(img, f * FW, 5 * FH, 0, 1 if f >= 2 else 0, true, true, false, false, false, f)

	return img

func _paint_glimmer(img: Image, ox: int, oy: int, stride: int, bob: int, blink: bool, sleeping: bool, working: bool, carrying: bool, eating: bool, phase: int) -> void:
	# Concept A+ — Cave Amphibian (Crown Light):
	# Plump pear-shaped aqua-teal cave amphibian, creamy-peach belly, huge glossy amber-gleam eyes,
	# coral-to-mint translucent gill-frills, curled dorsal-ridged tail, four-fingered nimble forelimbs,
	# webbed feet, and an arching crown bioluminescent bulb.
	var cx: int = ox + 48
	var by: int = oy + 86
	var y: int = by + bob

	var ink := _c(0x13202b)
	var skin_sh := _c(0x2c7874)
	var skin_mid := _c(0x4cb3a6)
	var skin := _c(0x70d8c6)
	var skin_hi := _c(0xa6f5e6)
	var ridge := _c(0x9cf7eb)
	var belly_sh := _c(0xd1ab92)
	var belly := _c(0xf2dcc4)
	var belly_hi := _c(0xfff4e6)
	var frill_coral := _c(0xf29688)
	var frill_hi := _c(0xffc2b5)
	var frill_tip := _c(0x5ef0df)
	var frill_glow := _c(0xc9fff8)
	var stem_sh := _c(0x6e88ab)
	var stem_col := _c(0xacd0e8)
	var stem_hi := _c(0xe6f8ff)
	var bulb_outer := _c(0xf29e29)
	var bulb_mid := _c(0xffe066)
	var bulb_core := _c(0xfffbe0)
	var eye_dark := _c(0x121826)
	var eye_iris := _c(0xe69632)
	var eye_iris_hi := _c(0xffd269)

	# Ground contact shadow
	_ellipse(img, cx, by + 1, 22, 4.0, Color(0, 0, 0, 0.30))

	if sleeping:
		# Curled-up napping cave amphibian with relaxed gill-frills and softly glowing crown bulb
		var breath: int = 1 if phase >= 2 else 0
		var sx: int = cx
		var sy: int = y - 16 + breath
		# Curled tail wrapping snugly around back
		_curve_stroke(img, Vector2(sx - 12, sy + 6), Vector2(sx - 28, sy + 4), Vector2(sx - 23, sy - 10), 6.2, 2.8, skin_sh, skin)
		_curve_stroke(img, Vector2(sx - 11, sy + 4), Vector2(sx - 24, sy + 2), Vector2(sx - 21, sy - 8), 4.0, 1.8, skin, ridge)
		# Relaxed gill-frills behind head
		_gill_frill(img, sx - 10, sy - 5, sx - 25, sy - 13, frill_coral, frill_hi, frill_tip, frill_glow)
		_gill_frill(img, sx - 11, sy, sx - 24, sy - 3, frill_coral, frill_hi, frill_tip, frill_glow)
		# Plump sleeping torso & head tucked low
		_ellipse(img, sx - 2, sy + 2, 20, 12, skin_sh)
		_ellipse(img, sx - 1, sy, 19, 11, skin)
		_ellipse(img, sx + 3, sy + 4, 13, 6.5, belly)
		_ellipse(img, sx - 3, sy - 5, 12, 5.0, skin_hi)
		# Resting cheek/head
		_ellipse(img, sx + 9, sy - 2, 13, 10, skin)
		_ellipse(img, sx + 10, sy - 5, 8.5, 4.5, skin_hi)
		_ellipse(img, sx + 12, sy + 3, 9.0, 4.5, belly)
		# Peaceful closed happy eye & tiny smile
		_line(img, sx + 8, sy - 2, sx + 14, sy - 1, eye_dark, 2)
		_px(img, sx + 15, sy - 2, eye_dark)
		_line(img, sx + 13, sy + 4, sx + 18, sy + 3, skin_sh, 1)
		# Drooping crown light stem + warm dimmed bulb
		var s_bulb := Vector2(sx + 23, sy - 13 + breath)
		_curve_stroke(img, Vector2(sx + 7, sy - 11), Vector2(sx + 16, sy - 20), s_bulb, 2.0, 1.3, stem_col, stem_hi)
		_ellipse(img, s_bulb.x, s_bulb.y, 4.2, 4.6, bulb_outer)
		_ellipse(img, s_bulb.x, s_bulb.y - 0.5, 2.8, 3.0, bulb_mid)
		_ellipse(img, s_bulb.x - 0.5, s_bulb.y - 1.0, 1.3, 1.4, bulb_core)
		_outline(img, ox, oy, 96, 96, ink)
		_outline(img, ox, oy, 96, 96, ink)
		# Soft warm ember halo (after outline so glow stays luminous)
		_ellipse(img, s_bulb.x, s_bulb.y, 8.0, 8.0, _c(0xffb538, 0.20))
		return

	var hop: int = stride / 2
	var lean_x: int = 0
	var crouch_y: int = 0
	if working:
		var leans: Array[int] = [3, 6, 4, 1]
		var crouches: Array[int] = [1, 3, 2, 0]
		lean_x = leans[phase % 4]
		crouch_y = crouches[phase % 4]
	var bcx: int = cx + lean_x
	var by_body: int = y + crouch_y
	var wag: float = sin(float(phase) * PI * 0.5) * (4.5 if working else 3.0)
	var frill_sway: float = sin(float(phase) * PI * 0.5) * 2.2

	# --- 1. Plump Curled Amphibian Tail with Translucent Dorsal Ridge ---
	var t0 := Vector2(bcx - 9, by_body - 16)
	var t1 := Vector2(bcx - 27, by_body - 14 + wag * 0.4)
	var t2 := Vector2(bcx - 29, by_body - 35 + wag)
	# Translucent pale-cyan dorsal ridge along upper tail edge
	_curve_stroke(img, t0 + Vector2(0, -4), t1 + Vector2(-1, -5), t2 + Vector2(2, -1), 4.0, 2.4, ridge, skin_hi)
	# Main tail body
	_curve_stroke(img, t0, t1, t2, 7.6, 2.6, skin_sh, skin)
	_curve_stroke(img, t0 + Vector2(0, -1), t1 + Vector2(1, -2), t2 + Vector2(1, 0), 5.6, 1.8, skin, skin_hi)
	# Warm cream underside accent along tail curve
	_curve_stroke(img, t0 + Vector2(0, 4), t1 + Vector2(1, 3), t2 + Vector2(-2, 4), 2.2, 0.9, belly_sh, belly)

	# --- 2. Back Webbed Foot (far side) ---
	var bf_x: float = float((cx - 10 if working else cx - 7) - hop)
	var bf_y: float = float(by - 4 - (2 if hop > 0 and not working else 0))
	_webbed_foot(img, bf_x, bf_y, skin_sh, skin_mid, 1.0)

	# --- 3. Plump Pear-Shaped Amphibian Torso & Creamy-Peach Belly ---
	_ellipse(img, bcx - 1, by_body - 22, 16.5, 16.5, skin_sh)
	_ellipse(img, bcx, by_body - 23, 15.2, 15.2, skin)
	_ellipse(img, bcx - 5, by_body - 27, 8.5, 9.0, skin_hi)
	# Subtle bioluminescent skin speckles along back
	_ellipse(img, bcx - 9, by_body - 26, 1.6, 1.6, skin_hi)
	_ellipse(img, bcx - 11, by_body - 21, 1.4, 1.4, ridge)
	# Creamy-peach belly curving smoothly across front torso
	_ellipse(img, bcx + 4, by_body - 20, 11.2, 13.0, belly_sh)
	_ellipse(img, bcx + 5, by_body - 21, 10.2, 11.8, belly)
	_ellipse(img, bcx + 6, by_body - 23, 6.2, 7.2, belly_hi)

	# --- 4. Front Webbed Foot & Haunch (near side) ---
	var ff_x: float = float((cx + 8 if working else cx + 6) + hop)
	var ff_y: float = float(by - 4 - (2 if hop < 0 and not working else 0))
	_ellipse(img, bcx - 4, by_body - 13, 8.5, 7.5, skin_mid)
	_ellipse(img, bcx - 4, by_body - 14, 6.8, 5.8, skin)
	_webbed_foot(img, ff_x, ff_y, skin_mid, skin_hi, 1.0)

	# --- 5. Far-Side Gill-Frills (peeking behind right cheek) ---
	var hx: int = bcx + (3 if working else 1)
	var hy: int = by_body - 47 + (2 if working else 0)
	_gill_frill(img, hx + 12, hy - 5, hx + 24, hy - 14 - frill_sway * 0.6, frill_coral, frill_hi, frill_tip, frill_glow)
	_gill_frill(img, hx + 13, hy + 1, hx + 25, hy - 3 - frill_sway * 0.4, frill_coral, frill_hi, frill_tip, frill_glow)

	# --- 6. Big Expressive Rounded Amphibian Head ---
	_ellipse(img, hx, hy, 19.5, 15.2, skin_sh)
	_ellipse(img, hx, hy - 0.5, 18.4, 14.2, skin)
	# Soft chubby lower cheeks & creamy jaw
	_ellipse(img, hx + 1, hy + 4, 19.2, 10.2, skin)
	_ellipse(img, hx + 3, hy + 9.5, 14.5, 5.2, belly)
	_ellipse(img, hx + 4, hy + 10.0, 10.0, 3.2, belly_hi)
	# Smooth forehead sheen
	_ellipse(img, hx - 2, hy - 7, 11.5, 5.5, skin_hi)

	# --- 7. Near-Side Feathery Gill-Frills (signature Concept A+ cheek silhouette) ---
	_gill_frill(img, hx - 13, hy - 6, hx - 29, hy - 18 + frill_sway, frill_coral, frill_hi, frill_tip, frill_glow)
	_gill_frill(img, hx - 14, hy + 1, hx - 29, hy - 3 + frill_sway * 0.7, frill_coral, frill_hi, frill_tip, frill_glow)

	# --- 8. Expressive Glossy Amphibian Eyes & Gentle Smile ---
	var eye_y: int = hy + 1
	var eyes := [[hx - 3, 5.3, 5.7], [hx + 11, 4.6, 5.4]]
	for e in eyes:
		var ex: float = float(e[0])
		var erx: float = float(e[1])
		var ery: float = float(e[2])
		if blink:
			_line(img, roundi(ex - erx + 1), eye_y, roundi(ex + erx - 1), eye_y, eye_dark, 2)
			_px(img, roundi(ex - erx + 1), eye_y + 1, eye_dark)
			_px(img, roundi(ex + erx - 1), eye_y + 1, eye_dark)
		else:
			_ellipse(img, ex, eye_y, erx, ery, eye_dark)
			# Warm amber-gold lower iris gleam
			_ellipse(img, ex + 0.5, eye_y + 2.4, erx * 0.62, ery * 0.36, eye_iris)
			_ellipse(img, ex + 0.4, eye_y + 2.6, erx * 0.34, ery * 0.20, eye_iris_hi)
			# Glossy upper-left white specular highlight + tiny lower sparkle
			_ellipse(img, ex - 1.6 + (0.6 if working else 0.0), eye_y - 1.8, 2.0, 2.2, Color.WHITE)
			_px(img, roundi(ex + 1.8), roundi(eye_y - 0.6), Color(1, 1, 1, 0.85))
	# Cute soft coral cheek blush dots
	_ellipse(img, hx - 9, hy + 6, 2.2, 1.3, _c(0xf29688, 0.55))
	_ellipse(img, hx + 15, hy + 6, 1.8, 1.2, _c(0xf29688, 0.45))
	# Gentle wide amphibian smile (or happy nibble when eating)
	if eating:
		var chomp: int = 3 if phase % 2 == 0 else 1
		_ellipse(img, hx + 5, hy + 8, 4.2, float(chomp) + 1.2, _c(0x4a2433))
		_ellipse(img, hx + 5, hy + 8 + chomp * 0.4, 2.4, 1.2, frill_coral)
	else:
		_line(img, hx - 3, hy + 7, hx + 4, hy + 8, skin_sh, 2)
		_line(img, hx + 4, hy + 8, hx + 12, hy + 7, skin_sh, 2)

	# --- 9. Nimble Four-Fingered Forelimbs (No baked-in clothing or gear) ---
	if carrying:
		# Cradling a glowing crimson sunberry cleanly in front of chest
		_ellipse(img, bcx + 15, by_body - 22, 7.6, 7.6, _c(0x9e3038))
		_ellipse(img, bcx + 14, by_body - 23, 6.0, 6.0, _c(0xd9484c))
		_ellipse(img, bcx + 12, by_body - 26, 2.4, 2.0, _c(0xffe6b3))
		_rect(img, bcx + 13, by_body - 31, 4, 3, _c(0x4bc263))
		_line(img, bcx + 3, by_body - 26, bcx + 11, by_body - 22, skin, 5)
		_ellipse(img, bcx + 11, by_body - 22, 3.6, 3.0, skin_hi)
		_ellipse(img, bcx + 20, by_body - 22, 3.2, 2.8, skin_mid)
	elif eating:
		var munch: int = -3 if phase % 2 == 0 else 1
		_ellipse(img, bcx + 11, by_body - 34 + munch, 5.8, 5.8, _c(0xc94246))
		_ellipse(img, bcx + 10, by_body - 36 + munch, 2.0, 1.8, _c(0xffe6b3))
		_line(img, bcx + 2, by_body - 26, bcx + 7, by_body - 32 + munch, skin, 4)
		_ellipse(img, bcx + 7, by_body - 32 + munch, 3.4, 2.8, skin_hi)
		_ellipse(img, bcx + 15, by_body - 32 + munch, 3.0, 2.6, skin_mid)
	elif working:
		# Nimble forelimbs reaching forward actively toward adjacent target block
		var p1x: Array[int] = [19, 25, 16, 18]
		var p1y: Array[int] = [-32, -22, -16, -26]
		var p2x: Array[int] = [13, 17, 24, 15]
		var p2y: Array[int] = [-18, -30, -20, -22]
		var fx1: int = bcx + p1x[phase % 4]
		var fy1: int = by_body + p1y[phase % 4]
		var fx2: int = bcx + p2x[phase % 4]
		var fy2: int = by_body + p2y[phase % 4]
		# Far forelimb
		_line(img, bcx + 8, by_body - 24, fx2, fy2, skin_sh, 5)
		_ellipse(img, fx2, fy2, 4.0, 3.4, skin_mid)
		# Near forelimb with tiny splayed fingers
		_line(img, bcx + 5, by_body - 26, fx1, fy1, skin, 5)
		_ellipse(img, fx1, fy1, 4.4, 3.6, skin_hi)
		_px(img, fx1 + 4, fy1 - 2, skin_hi)
		_px(img, fx1 + 4, fy1 + 1, skin_hi)
	else:
		# Relaxed nimble amphibian forelimbs resting naturally along creamy belly
		var pw: int = 1 if phase % 2 == 1 else 0
		# Far arm peeking on right edge of belly
		_line(img, bcx + 11, by_body - 28, bcx + 13, by_body - 19 - pw, skin_mid, 4)
		_ellipse(img, bcx + 13, by_body - 19 - pw, 3.2, 2.8, skin)
		# Near arm curving softly across front of belly with cute little fingers
		_line(img, bcx - 3, by_body - 28, bcx + 2, by_body - 19 + pw, skin, 5)
		_ellipse(img, bcx + 2, by_body - 19 + pw, 3.6, 3.0, skin_hi)
		_px(img, bcx + 5, by_body - 18 + pw, skin_hi)
		_px(img, bcx + 4, by_body - 16 + pw, skin)

	# --- 10. Arching Translucent Crown Stem & Warm Golden Bioluminescent Bulb (Concept B feature) ---
	var light_bob: float = sin(float(phase) * PI * 0.5) * 1.8
	var stem_base := Vector2(hx + 1, hy - 14)
	var stem_ctrl := Vector2(hx + 9, hy - 31 + light_bob * 0.5)
	var bulb_pos := Vector2(hx + 21, hy - 20 + light_bob)
	_curve_stroke(img, stem_base, stem_ctrl, bulb_pos + Vector2(-1, -3), 2.3, 1.4, stem_sh, stem_col)
	_curve_stroke(img, stem_base + Vector2(0, -0.6), stem_ctrl + Vector2(0, -0.6), bulb_pos + Vector2(-1, -3.5), 1.4, 0.9, stem_col, stem_hi)
	# Teardrop glowing golden-amber bulb
	var pulse: float = 0.5 if (phase == 1 or phase == 2) else 0.0
	_ellipse(img, bulb_pos.x, bulb_pos.y, 4.6 + pulse * 0.4, 5.4 + pulse * 0.4, bulb_outer)
	_ellipse(img, bulb_pos.x, bulb_pos.y - 0.5, 3.3 + pulse * 0.3, 4.0 + pulse * 0.3, bulb_mid)
	_ellipse(img, bulb_pos.x - 0.5, bulb_pos.y - 1.2, 1.8, 2.2, bulb_core)

	# Crisp double-pass ink outline matching Lumen Deep's pixel-art style
	_outline(img, ox, oy, 96, 96, ink)
	_outline(img, ox, oy, 96, 96, ink)

	# Soft translucent golden-amber crown-light aura painted AFTER outline so it glows cleanly
	_ellipse(img, bulb_pos.x, bulb_pos.y, 10.5 + pulse, 10.5 + pulse, _c(0xffb433, 0.24 + pulse * 0.08))
	_ellipse(img, bulb_pos.x, bulb_pos.y, 6.5 + pulse * 0.5, 6.8 + pulse * 0.5, _c(0xffe67a, 0.28))
	_ellipse(img, bulb_pos.x - 0.5, bulb_pos.y - 1.0, 1.8, 2.1, bulb_core)


# --- 3. Machines Sprite Sheet (48x48 per frame, 4x4 = 192x192) ---

func _gen_machines_sheet() -> Image:
	const TS = 48
	var img := Image.create(TS * 4, TS * 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for f in 4:
		_paint_dynamo(img, f * TS, 0 * TS, f > 0, f)
		_paint_aerator(img, f * TS, 1 * TS, f > 0, f)
		_paint_farm(img, f * TS, 2 * TS, f > 0, f)
		_paint_nest(img, f * TS, 3 * TS, f > 0, f)
	return img

func _paint_dynamo(img: Image, ox: int, oy: int, on: bool, phase: int) -> void:
	# Base plate
	_rrect(img, ox + 4, oy + 38, 40, 8, 2, _c(0x4b5870))
	_rect(img, ox + 6, oy + 38, 36, 2, _c(0x8fa3bf))
	# Copper chassis
	_rrect(img, ox + 7, oy + 6, 34, 34, 5, _c(0x8f4c24))
	_rrect(img, ox + 9, oy + 8, 30, 30, 4, _c(0xc26e35))
	_rect(img, ox + 11, oy + 8, 26, 4, _c(0xffc966))
	# Inner core chamber
	_rrect(img, ox + 13, oy + 15, 22, 19, 3, _c(0x161a2e))
	# 3 glowing plasma coils
	for i in 3:
		var gx := ox + 16 + i * 6
		var bright := on and ((phase + i) % 3 == 0)
		var col := _c(0xfff08a) if bright else (_c(0xffa930) if on else _c(0x523c3c))
		_rect(img, gx, oy + 18, 4, 13, col)
		if on:
			_rect(img, gx + 1, oy + 19, 2, 11, _c(0xfff8c4, 0.75))
	if on:
		_ellipse(img, ox + 24, oy + 24, 14, 12, _c(0xffb433, 0.25))
	_outline(img, ox, oy, 48, 48, _c(0x0f1424))

func _paint_aerator(img: Image, ox: int, oy: int, on: bool, phase: int) -> void:
	_rrect(img, ox + 4, oy + 38, 40, 8, 2, _c(0x4b5870))
	_rect(img, ox + 6, oy + 38, 36, 2, _c(0x8fa3bf))
	# Teal housing
	_rrect(img, ox + 6, oy + 6, 36, 34, 6, _c(0x216570))
	_rrect(img, ox + 8, oy + 8, 32, 30, 5, _c(0x369ba6))
	_rect(img, ox + 11, oy + 8, 26, 3, _c(0x8df0f2))
	# Turbine housing
	_ellipse(img, ox + 24, oy + 23, 13, 13, _c(0x122838))
	var base_ang := (phase * PI / 6.0) if on else 0.0
	for i in 4:
		var ang := base_ang + i * PI * 0.5
		var tx := ox + 24 + roundi(cos(ang) * 10.0)
		var ty := oy + 23 + roundi(sin(ang) * 10.0)
		_line(img, ox + 24, oy + 23, tx, ty, _c(0x7be8eb), 4)
	_ellipse(img, ox + 24, oy + 23, 4, 4, _c(0xeafff7))
	# Rising O2 bubbles when active
	if on:
		for i in 3:
			var bx := ox + 12 + i * 12
			var by := oy + 2 + ((phase * 3 + i * 4) % 7)
			_ellipse(img, bx, by, 2.2, 2.2, _c(0x99fff9, 0.9))
	_outline(img, ox, oy, 48, 48, _c(0x0f1424))

func _paint_farm(img: Image, ox: int, oy: int, on: bool, phase: int) -> void:
	# Planter bed
	_rrect(img, ox + 3, oy + 26, 42, 16, 4, _c(0x7a412d))
	_rrect(img, ox + 5, oy + 28, 38, 12, 3, _c(0xad6342))
	_rect(img, ox + 6, oy + 27, 36, 3, _c(0xffc280))
	# Soil strip
	_rect(img, ox + 7, oy + 25, 34, 4, _c(0x472821))
	# 3 hydroponic plants
	for idx in 3:
		var px := ox + 12 + idx * 12
		var h := (15 + (idx % 2) * 3) if on else 8
		_line(img, px, oy + 26, px, oy + 26 - h, _c(0x5ec968), 3)
		_ellipse(img, px - 4, oy + 25 - h + 3, 4.5, 3.0, _c(0x3ba359))
		_ellipse(img, px + 4, oy + 25 - h + 2, 4.5, 3.0, _c(0x7ce374))
		if on:
			var bob := -1 if (phase + idx) % 2 == 0 else 0
			_ellipse(img, px, oy + 23 - h + bob, 4.0, 4.0, _c(0xff5b54))
			_px(img, px - 1, oy + 22 - h + bob, _c(0xfff0b0))
	# Top grow lamp bar when powered
	if on:
		_rect(img, ox + 8, oy + 3, 32, 3, _c(0x9eff82))
		_rect(img, ox + 10, oy + 6, 28, 3, _c(0x88f569, 0.25))
	_outline(img, ox, oy, 48, 48, _c(0x0f1424))

func _paint_nest(img: Image, ox: int, oy: int, has_food: bool, phase: int) -> void:
	# Hand-woven fibrous net/nest built from braided dried plant fibers, lashed reed stakes & twine knots.
	var fiber_dark := _c(0x523920)
	var fiber_mid := _c(0x8f693b)
	var fiber_tan := _c(0xc2995b)
	var fiber_hi := _c(0xdec083)
	var shadow_bed := _c(0x2e2118)

	# Ground shadow
	_ellipse(img, ox + 24, oy + 45, 21, 3.0, Color(0, 0, 0, 0.36))

	# Lashed reed support stakes at left & right ends
	_line(img, ox + 5, oy + 44, ox + 9, oy + 24, fiber_dark, 4)
	_line(img, ox + 5, oy + 44, ox + 9, oy + 24, fiber_mid, 2)
	_line(img, ox + 43, oy + 44, ox + 39, oy + 24, fiber_dark, 4)
	_line(img, ox + 43, oy + 44, ox + 39, oy + 24, fiber_mid, 2)

	# Inner hollowed bedding of shredded dry fiber
	_ellipse(img, ox + 24, oy + 35, 17, 7.5, shadow_bed)
	_ellipse(img, ox + 24, oy + 36, 15, 5.5, fiber_dark)
	for sx in range(11, 37, 4):
		_line(img, ox + sx, oy + 35, ox + sx + 4, oy + 37, fiber_mid, 1)

	# Criss-cross woven fiber net mesh forming the hammock/basket body
	_ellipse(img, ox + 24, oy + 40, 19, 6.5, fiber_dark)
	for i in range(6, 38, 5):
		_line(img, ox + i, oy + 44, ox + i + 7, oy + 33, fiber_mid, 2)
		_line(img, ox + i, oy + 43, ox + i + 6, oy + 33, fiber_tan, 1)
	for i in range(10, 42, 5):
		_line(img, ox + i, oy + 44, ox + i - 7, oy + 33, fiber_mid, 2)
		_line(img, ox + i, oy + 43, ox + i - 6, oy + 34, fiber_hi, 1)

	# Thick braided fiber rim & lashed corner knots
	for wx in range(8, 39, 4):
		_rect(img, ox + wx, oy + 32, 3, 3, fiber_tan if (wx / 4) % 2 == 0 else fiber_mid)
		_px(img, ox + wx, oy + 32, fiber_hi)
	# Twine knots tying net to stakes
	_rrect(img, ox + 5, oy + 28, 6, 5, 1, fiber_tan)
	_rect(img, ox + 6, oy + 29, 4, 1, fiber_hi)
	_rrect(img, ox + 37, oy + 28, 6, 5, 1, fiber_tan)
	_rect(img, ox + 38, oy + 29, 4, 1, fiber_hi)

	# Loose frayed fiber strands sticking out realistically
	_line(img, ox + 5, oy + 35, ox + 2, oy + 32, fiber_tan, 1)
	_line(img, ox + 7, oy + 42, ox + 3, oy + 44, fiber_hi, 1)
	_line(img, ox + 43, oy + 35, ox + 46, oy + 32, fiber_tan, 1)
	_line(img, ox + 41, oy + 42, ox + 45, oy + 44, fiber_hi, 1)
	_line(img, ox + 20, oy + 45, ox + 25, oy + 46, fiber_tan, 1)

	# Stored berries nestled in the woven fiber pocket
	if has_food:
		var settle: int = 1 if phase == 2 else 0
		_ellipse(img, ox + 28, oy + 31 + settle, 4.5, 4.5, _c(0x8c2932))
		_ellipse(img, ox + 28, oy + 30 + settle, 3.5, 3.5, _c(0xc94246))
		_px(img, ox + 27, oy + 29 + settle, _c(0xf2bfa0))
		_rect(img, ox + 27, oy + 25 + settle, 3, 2, _c(0x638a46))
		_ellipse(img, ox + 21, oy + 32 + settle, 3.8, 3.8, _c(0x9e3239))
		_ellipse(img, ox + 21, oy + 31 + settle, 2.8, 2.8, _c(0xd14c4c))
	_outline(img, ox, oy, 48, 48, _c(0x141217))

func _gen_nest_sheet() -> Image:
	# 3-tile-wide hand-woven plant-fiber Simple nest (144x48 per frame, 4 frames = 576x48)
	const FW = 144
	const FH = 48
	var img := Image.create(FW * 4, FH, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for f in 4:
		_paint_wide_nest(img, f * FW, 0, f > 0, f)
	return img

func _paint_wide_nest(img: Image, ox: int, oy: int, has_stock: bool, phase: int) -> void:
	var fiber_dark := _c(0x4f361e)
	var fiber_mid := _c(0x8c6537)
	var fiber_tan := _c(0xc2995b)
	var fiber_hi := _c(0xe0c488)
	var moss := _c(0x507843)
	var moss_hi := _c(0x7ca362)
	var shadow_bed := _c(0x2b1e15)
	var ink := _c(0x141210)

	# Ground contact shadow across all 3 tiles
	_ellipse(img, ox + 72, oy + 45, 67, 3.5, Color(0, 0, 0, 0.36))

	# Back woven fiber windscreen & lashed reed stakes at ends and 1/3 dividers
	for sx in [8, 48, 96, 136]:
		var top_y: int = 21 if (sx == 8 or sx == 136) else 25
		_line(img, ox + sx, oy + 44, ox + sx + (2 if sx < 72 else -2), oy + top_y, fiber_dark, 5)
		_line(img, ox + sx, oy + 44, ox + sx + (2 if sx < 72 else -2), oy + top_y, fiber_mid, 2)
	# Horizontal braided back rail tying the 3-tile shelter together
	_rrect(img, ox + 8, oy + 26, 128, 5, 2, fiber_dark)
	_rect(img, ox + 10, oy + 27, 124, 3, fiber_mid)
	for wx in range(12, 132, 6):
		_rect(img, ox + wx, oy + 27, 3, 2, fiber_tan)

	# Three cozy woven sleeping hollows (one per tile: x = 28, 72, 116)
	for cx in [28, 72, 116]:
		_ellipse(img, ox + cx, oy + 36, 20, 7.0, shadow_bed)
		_ellipse(img, ox + cx, oy + 37, 17, 5.2, fiber_dark)
		# Soft dry grass & moss bedding inside each sleeping pad
		_ellipse(img, ox + cx, oy + 38, 14, 3.8, moss)
		_ellipse(img, ox + cx - 2, oy + 37, 9, 2.2, moss_hi)
		for sx in range(cx - 12, cx + 12, 4):
			_line(img, ox + sx, oy + 36, ox + sx + 3, oy + 39, fiber_tan, 1)

	# Continuous criss-cross woven fiber front wall across all 3 tiles
	_rrect(img, ox + 6, oy + 36, 132, 9, 3, fiber_dark)
	for i in range(8, 130, 6):
		_line(img, ox + i, oy + 44, ox + i + 6, oy + 35, fiber_mid, 2)
		_line(img, ox + i, oy + 43, ox + i + 5, oy + 35, fiber_tan, 1)
	for i in range(14, 136, 6):
		_line(img, ox + i, oy + 44, ox + i - 6, oy + 35, fiber_mid, 2)
		_line(img, ox + i, oy + 43, ox + i - 5, oy + 36, fiber_hi, 1)
	# Braided front rim & lashed twine knots
	for wx in range(8, 136, 5):
		_rect(img, ox + wx, oy + 34, 4, 3, fiber_tan if (wx / 5) % 2 == 0 else fiber_mid)
		_px(img, ox + wx, oy + 34, fiber_hi)
	for kx in [6, 46, 94, 132]:
		_rrect(img, ox + kx, oy + 26, 6, 5, 1, fiber_tan)
		_rect(img, ox + kx + 1, oy + 27, 4, 1, fiber_hi)

	# Loose realistic frayed straw wisps at edges
	_line(img, ox + 6, oy + 36, ox + 2, oy + 33, fiber_tan, 1)
	_line(img, ox + 138, oy + 36, ox + 142, oy + 33, fiber_tan, 1)

	# Stored berries & tied material bundles tucked along the back rim when stocked
	if has_stock:
		var settle: int = 1 if phase == 2 else 0
		# Woven material pouch on left-center divider
		_ellipse(img, ox + 48, oy + 24 + settle, 6.0, 4.5, _c(0x94795c))
		_ellipse(img, ox + 47, oy + 23 + settle, 4.2, 3.0, _c(0xc2a988))
		# Stored sunberries on right-center divider
		_ellipse(img, ox + 96, oy + 24 + settle, 4.5, 4.5, _c(0x9e3038))
		_ellipse(img, ox + 96, oy + 23 + settle, 3.4, 3.4, _c(0xd1464a))
		_px(img, ox + 95, oy + 22 + settle, _c(0xffe6b3))
		_ellipse(img, ox + 102, oy + 25 + settle, 3.8, 3.8, _c(0xc94246))

	_outline(img, ox, oy, 144, 48, ink)

# --- 4. Material Drop Pile Icons (32x24) ---

func _gen_material_icon(kind: String) -> Image:
	var img := Image.create(32, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_ellipse(img, 16, 21, 13, 2.5, Color(0, 0, 0, 0.35))
	match kind:
		"stone":
			_rrect(img, 4, 12, 12, 9, 3, _c(0x586d8a))
			_rrect(img, 16, 13, 12, 8, 3, _c(0x6c84a3))
			_rrect(img, 9, 6, 14, 13, 4, _c(0x95b3d1))
			_rect(img, 11, 7, 10, 3, _c(0xe8f4ff))
		"dirt":
			_ellipse(img, 10, 17, 7, 4.5, _c(0x783e2a))
			_ellipse(img, 22, 17, 7, 4.5, _c(0x8c4a31))
			_ellipse(img, 16, 14, 8, 6.0, _c(0xb96940))
			_ellipse(img, 15, 11, 5, 2.5, _c(0xffbe7d))
		"sunstone":
			_ellipse(img, 16, 14, 12, 9, _c(0xff9d22, 0.3))
			_gem(img, 9, 15, 5, 6, _c(0xb84c20), _c(0xf79824), _c(0xffed69))
			_gem(img, 23, 15, 5, 6, _c(0xb84c20), _c(0xf79824), _c(0xffed69))
			_gem(img, 16, 12, 6, 8, _c(0xca552c), _c(0xffa429), _c(0xfff49c))
		"lumen_core":
			_ellipse(img, 16, 12, 12, 10, _c(0xc37bff, 0.38))
			_gem(img, 16, 12, 8, 10, _c(0x6d3ee3), _c(0xcb89ff), _c(0xfce6ff))
		"fiber":
			for row in 3:
				var yy := 10 + row * 4
				_rrect(img, 4 + (row % 2) * 2, yy, 22, 4, 1, _c(0xc6782c))
				_rect(img, 5 + (row % 2) * 2, yy, 20, 2, _c(0xffdf79))
			for bx in [10, 20]:
				_rect(img, bx, 9, 3, 13, _c(0x7a3928))
				_rect(img, bx, 10, 1, 10, _c(0xd46748))
	_outline(img, 0, 0, 32, 24, _c(0x0f1424))
	return img

# --- 5. Plant Sprite Sheets (2x detail) ---

func _gen_sunberry_sheet() -> Image:
	# 56x60 per frame, 4 cols: col 0 = growing, cols 1..3 = ripe sway
	const FW = 56
	const FH = 60
	var img := Image.create(FW * 4, FH, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for f in 4:
		_paint_sunberry(img, f * FW, 0, f > 0, f)
	return img

func _paint_sunberry(img: Image, ox: int, oy: int, ripe: bool, phase: int) -> void:
	var cx: int = ox + 28
	var by: int = oy + 58
	var sway: int = [0, -1, 0, 1][phase]
	_ellipse(img, cx, by - 1, 18, 3.5, Color(0, 0, 0, 0.3))
	# Woody stems & leafy clusters
	for i in range(-2, 3):
		var h: int = (44 - abs(i) * 9) if ripe else (30 - abs(i) * 6)
		var tx: int = cx + i * 9 + sway
		_line(img, cx, by - 3, tx, by - h, _c(0x13473e), 4)
		_line(img, cx, by - 3, tx, by - h, _c(0x45a860), 2)
		for side in [-1, 1]:
			var lx: int = tx + side * 6
			var ly: int = by - h + 4
			_ellipse(img, lx, ly, 7.5, 5.0, _c(0x16634b))
			_ellipse(img, lx, ly - 1, 6.0, 3.8, _c(0x4bc263))
			_ellipse(img, lx - 1, ly - 2, 3.0, 1.8, _c(0xb7eb75))
	# Glowing crimson sunberries
	if ripe:
		var berries := [[0, 40], [14, 28], [-14, 26], [-7, 16], [9, 14]]
		for b_idx in berries.size():
			var bx: int = cx + int(berries[b_idx][0]) + sway
			var byy: int = by - int(berries[b_idx][1]) + (1 if (phase + b_idx) % 2 == 0 else 0)
			_ellipse(img, bx, byy, 8.0, 8.0, _c(0xff5b59, 0.22))
			_ellipse(img, bx, byy, 5.5, 5.8, _c(0xa32645))
			_ellipse(img, bx, byy - 1, 4.8, 4.8, _c(0xff4d5a))
			_ellipse(img, bx - 1.5, byy - 2.5, 2.0, 1.8, _c(0xfff0b8))
			_rect(img, bx - 1, byy - 7, 4, 3, _c(0x9ee048))
	_outline(img, ox, oy, 56, 60, _c(0x0d1b29))

func _gen_reed_sheet() -> Image:
	# 56x60 per frame, 4 cols: col 0 = growing shoots, cols 1..3 = tall swaying golden reeds
	const FW = 56
	const FH = 60
	var img := Image.create(FW * 4, FH, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for f in 4:
		_paint_reed(img, f * FW, 0, f > 0, f)
	return img

func _paint_reed(img: Image, ox: int, oy: int, ripe: bool, phase: int) -> void:
	var cx: int = ox + 28
	var by: int = oy + 58
	var sway: int = [0, -2, 0, 2][phase]
	_ellipse(img, cx, by - 1, 16, 3.0, Color(0, 0, 0, 0.28))
	for d in [-14, -7, 0, 7, 14]:
		var h: int = (50 - abs(d) * 1) if ripe else (14 - abs(d) / 3)
		var top_x: int = cx + d + (sway if ripe else 0)
		var base_x: int = cx + d / 2
		_line(img, base_x, by - 3, top_x, by - h, _c(0x876a2e), 4)
		_line(img, base_x, by - 3, top_x, by - h, _c(0xffcc59), 2)
		if ripe:
			# Side blade leaf
			_line(img, base_x, by - 14, top_x + signi(d) * 7, by - 28, _c(0x8bb846), 3)
			# Golden seed head
			_ellipse(img, top_x, by - h + 4, 6.0, 8.0, _c(0xffb845, 0.22))
			_rrect(img, top_x - 3, by - h - 2, 7, 12, 3, _c(0x8a4822))
			_rrect(img, top_x - 2, by - h - 2, 5, 11, 2, _c(0xf59d31))
			_rect(img, top_x - 1, by - h - 1, 2, 7, _c(0xfff0a3))
		else:
			_rect(img, top_x - 1, by - h - 2, 3, 4, _c(0xb7e364))
	_outline(img, ox, oy, 56, 60, _c(0x0f1826))

func _gen_fan_fungus_sheet() -> Image:
	# 128x144 per frame, 3 cols = gentle bioluminescent spore pulse
	const FW = 128
	const FH = 144
	var img := Image.create(FW * 3, FH, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for f in 3:
		_paint_fan_fungus(img, f * FW, 0, f)
	return img

func _paint_fan_fungus(img: Image, ox: int, oy: int, phase: int) -> void:
	var cx: int = ox + 64
	var by: int = oy + 140
	# Warm ambient halo behind giant cap
	_ellipse(img, cx, by - 96, 56, 40, _c(0xff8c4a, 0.16 + 0.04 * float(phase == 1)))
	# Roots & side stalks
	for side in [-1, 1]:
		for i in 3:
			var rx: int = cx + side * (22 + i * 15)
			var rh: int = 72 - i * 14
			_line(img, rx, by - rh, cx + side * (8 + i * 6), by - 6, _c(0x5c3044), 7)
			_line(img, rx, by - rh, cx + side * (8 + i * 6), by - 6, _c(0xe89b66), 3)
			_paint_fungus_cap(img, rx, by - rh, 18 - i * 2, _c(0xd95062), _c(0xff9470))
	# Main trunk
	_rrect(img, cx - 15, by - 112, 30, 102, 6, _c(0x5e2f42))
	_rrect(img, cx - 11, by - 110, 20, 92, 5, _c(0xb85848))
	_rrect(img, cx - 7, by - 102, 9, 76, 4, _c(0xffcf7d))
	# Upper branches
	for side in [-1, 1]:
		_line(img, cx + side * 6, by - 54, cx + side * 36, by - 84, _c(0x7a3b4f), 9)
		_line(img, cx + side * 7, by - 54, cx + side * 36, by - 84, _c(0xffaa63), 4)
		_paint_fungus_cap(img, cx + side * 40, by - 86, 24, _c(0xe65864), _c(0xffa670))
	# Giant central canopy cap
	_paint_fungus_cap(img, cx, by - 114, 46, _c(0xff794d), _c(0xffcf78))
	# Hanging bioluminescent spore tendrils
	for i in range(-34, 35, 11):
		var drop: int = 10 + int(round(sin(float(i) * 0.3 + float(phase) * 2.1) * 4.0))
		_rect(img, cx + i, by - 108, 2, drop, _c(0xe0a663))
		_ellipse(img, cx + i + 1, by - 108 + drop, 3.2, 3.2, _c(0xfff0a3))
	# Mossy root base
	_rrect(img, cx - 38, by - 9, 76, 8, 3, _c(0x472630))
	for i in range(-32, 33, 8):
		_ellipse(img, cx + i, by - 8, 5.5, 4.0, _c(0x3a8552))
		_rect(img, cx + i - 2, by - 10, 4, 2, _c(0x7ee088))
	_outline(img, ox, oy, 128, 144, _c(0x111526))

func _paint_fungus_cap(img: Image, cx: int, cy: int, rad: int, body: Color, hi: Color) -> void:
	# Glowing gills underneath
	_ellipse(img, cx, cy + 3, float(rad) * 0.92, float(rad) * 0.22, _c(0xffdf99))
	# Dome cap
	_ellipse(img, cx, cy - 2, float(rad), float(rad) * 0.38, body)
	_ellipse(img, cx, cy - 6, float(rad) * 0.78, float(rad) * 0.28, body.lerp(hi, 0.35))
	_ellipse(img, cx - float(rad) * 0.15, cy - 9, float(rad) * 0.42, float(rad) * 0.15, hi)
	# Bioluminescent spots
	for sx in range(-rad + 10, rad - 8, 12):
		_ellipse(img, cx + sx, cy - 5 + (abs(sx) % 4), 3.0, 2.0, _c(0xffeda3))

# --- 6. Modular Equipped Tool Icons (48x48) ---

func _gen_stone_pick_icon() -> Image:
	var img := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := _c(0x141714)
	# Sturdy wood handle
	_line(img, 10, 38, 32, 16, _c(0x6b472b), 6)
	_line(img, 11, 37, 31, 17, _c(0x9c6e46), 3)
	# Chipped stone pick head
	_line(img, 19, 8, 40, 29, _c(0x5d6770), 7)
	_line(img, 20, 9, 39, 28, _c(0x98a4ad), 4)
	_line(img, 22, 9, 37, 24, _c(0xd3dce3), 2)
	# Plant-fiber lashing at the joint
	_rrect(img, 26, 14, 9, 9, 2, _c(0xb38a4c))
	_line(img, 27, 15, 34, 22, _c(0x78592d), 2)
	_line(img, 34, 15, 27, 22, _c(0xe0bd79), 2)
	_outline(img, 0, 0, 48, 48, ink)
	return img
