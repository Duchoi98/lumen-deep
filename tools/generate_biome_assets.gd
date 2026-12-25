extends SceneTree

# Generates production-ready Native Asteroid Biome plant sprite sheets & SpriteFrames:
# - assets/sprites/plants/sunberry_sheet.png + sunberry_frames.tres (4 food states: depleted, growing, mature, abundant)
# - assets/sprites/plants/reed_sheet.png + reed_frames.tres (3 fiber states: harvested, regrowing, ripe/mature)

const SOIL_DEEP := Color("#291E20")
const MOSS_DEEP := Color("#102F32")
const MOSS_DARK := Color("#194A48")
const MOSS_PRIM := Color("#26756A")
const MOSS_LIVE := Color("#42A58D")
const MOSS_TIP  := Color("#77E9CC")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_build_sunberry()
	_build_reed()
	print("Generated production Native Asteroid Biome plant assets.")
	quit(0)

func _upscale_nearest(src: Image, factor: int) -> Image:
	var w := src.get_width() * factor
	var h := src.get_height() * factor
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in src.get_height():
		for x in src.get_width():
			var c := src.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			for dy in factor:
				for dx in factor:
					out.set_pixel(x * factor + dx, y * factor + dy, c)
	return out

func _make_sunberry_frame(state: String) -> Image:
	# 28x30 native pixel art (upscaled 4x -> 112x120, flush-bottom anchored at y=29)
	var w := 28
	var h := 30
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Contact shadow + fine subterranean roots penetrating the soil
	for x in range(7, 21):
		img.set_pixel(x, 28, Color(0.05, 0.08, 0.11, 0.55))
	for rx: int in [9, 11, 14, 17, 19]:
		img.set_pixel(rx, 28, SOIL_DEEP)
		img.set_pixel(rx + (1 if rx > 14 else -1), 29, MOSS_DEEP)
		if rx in [11, 14, 17]:
			img.set_pixel(rx, 29, MOSS_DARK)

	# Short, thick fleshy stalks
	var stalks := [
		[Vector2(14, 28), Vector2(14, 16), 2.2],
		[Vector2(13, 26), Vector2(8, 19), 1.8],
		[Vector2(15, 26), Vector2(20, 18), 1.8],
		[Vector2(14, 22), Vector2(10, 13), 1.4],
		[Vector2(14, 21), Vector2(18, 12), 1.4],
	]
	for st in stalks:
		var a: Vector2 = st[0]
		var b: Vector2 = st[1]
		var rad: float = float(st[2])
		for t_i in 18:
			var t := float(t_i) / 17.0
			var p := a.lerp(b, t)
			var r := rad * (1.0 - t * 0.35)
			for dy in range(-3, 4):
				for dx in range(-3, 4):
					if dx * dx + dy * dy <= r * r:
						var px: int = int(round(p.x)) + dx
						var py: int = int(round(p.y)) + dy
						if px >= 0 and px < w and py >= 0 and py < h:
							var c := MOSS_DEEP if dx > 0 else (MOSS_DARK if t < 0.5 else MOSS_PRIM)
							if dx < 0 and t > 0.35:
								c = MOSS_LIVE.lerp(MOSS_PRIM, 0.5)
							img.set_pixel(px, py, c)

	# Small sensory-like translucent filaments
	for fpt: Vector2i in [Vector2i(6, 16), Vector2i(5, 14), Vector2i(22, 15), Vector2i(23, 13), Vector2i(14, 9)]:
		img.set_pixel(fpt.x, fpt.y, MOSS_LIVE)
	img.set_pixel(5, 13, MOSS_TIP)
	img.set_pixel(23, 12, MOSS_TIP)

	# Translucent coral / warm pink / amber nutrient sacs with internal luminous veins
	var sac_deep := Color("#8c303a")
	var sac_mid  := Color("#d85d58")
	var sac_warm := Color("#f59467")
	var sac_glow := Color("#ffd99e")

	var sacs := []
	match state:
		"depleted":
			for c_pt: Vector2i in [Vector2i(8, 18), Vector2i(14, 14), Vector2i(20, 17)]:
				for dx in range(-1, 2):
					img.set_pixel(c_pt.x + dx, c_pt.y, sac_deep)
				img.set_pixel(c_pt.x, c_pt.y - 1, MOSS_DARK)
		"growing":
			sacs = [[Vector2i(8, 18), 2.1], [Vector2i(14, 14), 2.4], [Vector2i(20, 17), 2.0]]
		"mature":
			sacs = [[Vector2i(8, 17), 3.1], [Vector2i(14, 13), 3.6], [Vector2i(20, 16), 3.1], [Vector2i(11, 10), 2.6], [Vector2i(18, 10), 2.6]]
		"abundant":
			sacs = [[Vector2i(7, 18), 3.3], [Vector2i(14, 13), 4.0], [Vector2i(21, 17), 3.3], [Vector2i(10, 10), 3.2], [Vector2i(18, 9), 3.2], [Vector2i(14, 6), 2.8], [Vector2i(13, 20), 2.6]]

	for sc in sacs:
		var c_pt: Vector2i = sc[0]
		var r: float = float(sc[1])
		for dy in range(-5, 6):
			for dx in range(-5, 6):
				var d := sqrt(float(dx * dx + dy * dy))
				if d <= r:
					var px: int = c_pt.x + dx
					var py: int = c_pt.y + dy
					if px >= 0 and px < w and py >= 0 and py < h:
						var col := sac_mid
						if d > r - 0.85:
							col = sac_deep
						elif dx < 0 and dy < 0 and d < r * 0.65:
							col = sac_glow
						elif dy <= 0:
							col = sac_warm
						if dx == 0 and dy <= 1 and dy >= -int(r * 0.6):
							col = col.lerp(sac_glow, 0.55)
						img.set_pixel(px, py, col)
	return _upscale_nearest(img, 4)

func _make_reed_frame(state: String, sway: float = 0.0) -> Image:
	# 28x30 native pixel art (upscaled 4x -> 112x120, flush-bottom anchored at y=29)
	var w := 28
	var h := 30
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var fib_dark := Color("#4e4236")
	var fib_mid  := Color("#9c8360")
	var fib_pale := Color("#d8c398")
	var fib_hi   := Color("#f4ebd0")
	var joint_gl := Color("#9cf0da")

	for x in range(6, 22):
		img.set_pixel(x, 28, fib_dark)
		if x >= 8 and x <= 19:
			img.set_pixel(x, 27, fib_mid.lerp(fib_dark, 0.4))
		if x % 3 == 0:
			img.set_pixel(x, 29, SOIL_DEEP)
			img.set_pixel(x + 1, 29, MOSS_DEEP)

	var tubes := []
	if state == "harvested":
		tubes = [
			[9, 27, 8, 23, 0.0],
			[12, 27, 12, 22, 0.0],
			[15, 27, 16, 23, 0.0],
			[18, 27, 19, 24, 0.0],
		]
	elif state == "regrowing":
		tubes = [
			[9, 27, 7, 18, -1.2],
			[12, 27, 11, 15, -0.5],
			[15, 27, 16, 14, 0.8],
			[18, 27, 20, 17, 1.4],
		]
	else:
		tubes = [
			[8, 27, 4 + sway, 10, -2.8],
			[11, 27, 8 + sway, 5, -1.8],
			[14, 27, 13 + sway, 3, -0.4],
			[16, 27, 19 + sway, 6, 1.8],
			[19, 27, 23 + sway, 11, 2.8],
		]

	for tb in tubes:
		var x0 := float(tb[0])
		var y0 := float(tb[1])
		var x1 := float(tb[2])
		var y1 := float(tb[3])
		var bend := float(tb[4])
		var steps := 26
		for s in range(steps + 1):
			var t := float(s) / float(steps)
			var cx := lerpf(x0, x1, t) + sin(t * PI) * bend
			var cy := lerpf(y0, y1, t)
			var px: int = int(round(cx))
			var py: int = int(round(cy))
			var thick: int = 1 if (state == "mature" and t < 0.72) else 0
			for dx in range(-thick, thick + 1):
				var xx: int = px + dx
				if xx >= 0 and xx < w and py >= 0 and py < h:
					var col := fib_mid if dx > 0 else (fib_pale if dx == 0 else fib_hi)
					if t < 0.15:
						col = fib_dark.lerp(fib_mid, 0.5)
					if state != "harvested" and (absf(t - 0.55) < 0.05 or absf(t - 0.96) < 0.05):
						col = joint_gl if dx == 0 else fib_hi
					img.set_pixel(xx, py, col)
	return _upscale_nearest(img, 4)

func _atlas(tex: Texture2D, col: int) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(col * 112, 0, 112, 120)
	return at

func _build_sunberry() -> void:
	var sheet := Image.create(448, 120, false, Image.FORMAT_RGBA8)
	var states := ["depleted", "growing", "mature", "abundant"]
	for i in states.size():
		var f := _make_sunberry_frame(states[i])
		sheet.blit_rect(f, Rect2i(0, 0, 112, 120), Vector2i(i * 112, 0))
	sheet.save_png("D:/App/NewProject/lumen-deep/assets/sprites/plants/sunberry_sheet.png")

	var tex: Texture2D = load("res://assets/sprites/plants/sunberry_sheet.png")
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	for anim_info in [["depleted", 0], ["growing", 1], ["mature", 2], ["ripe", 2], ["abundant", 3]]:
		var aname: String = anim_info[0]
		var col: int = anim_info[1]
		sf.add_animation(aname)
		sf.set_animation_speed(aname, 2.0)
		sf.set_animation_loop(aname, true)
		sf.add_frame(aname, _atlas(tex, col))
	ResourceSaver.save(sf, "res://assets/sprites/plants/sunberry_frames.tres")

func _build_reed() -> void:
	var sheet := Image.create(448, 120, false, Image.FORMAT_RGBA8)
	var f0 := _make_reed_frame("harvested", 0.0)
	var f1 := _make_reed_frame("regrowing", 0.0)
	var f2 := _make_reed_frame("mature", 0.0)
	var f3 := _make_reed_frame("mature", 0.8)
	sheet.blit_rect(f0, Rect2i(0, 0, 112, 120), Vector2i(0, 0))
	sheet.blit_rect(f1, Rect2i(0, 0, 112, 120), Vector2i(112, 0))
	sheet.blit_rect(f2, Rect2i(0, 0, 112, 120), Vector2i(224, 0))
	sheet.blit_rect(f3, Rect2i(0, 0, 112, 120), Vector2i(336, 0))
	sheet.save_png("D:/App/NewProject/lumen-deep/assets/sprites/plants/reed_sheet.png")

	var tex: Texture2D = load("res://assets/sprites/plants/reed_sheet.png")
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	for single in [["harvested", 0], ["regrowing", 1], ["growing", 1]]:
		sf.add_animation(single[0])
		sf.set_animation_speed(single[0], 2.0)
		sf.set_animation_loop(single[0], true)
		sf.add_frame(single[0], _atlas(tex, single[1]))
	for multi in ["ripe", "mature"]:
		sf.add_animation(multi)
		sf.set_animation_speed(multi, 2.2)
		sf.set_animation_loop(multi, true)
		sf.add_frame(multi, _atlas(tex, 2))
		sf.add_frame(multi, _atlas(tex, 3))
	ResourceSaver.save(sf, "res://assets/sprites/plants/reed_frames.tres")
