class_name ProceduralArt
extends RefCounted

const T = 24
static var _cache: Dictionary = {}

static func make_light_texture() -> GradientTexture2D:
	if _cache.has("light_tex"):
		return _cache["light_tex"]
	var tex := GradientTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = Gradient.new()
	tex.gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
	tex.gradient.colors = PackedColorArray([
		Color(1, 1, 1, 1),
		Color(1, 1, 1, 0.5),
		Color(1, 1, 1, 0.12),
		Color(1, 1, 1, 0.0),
	])
	_cache["light_tex"] = tex
	return tex

static func _fill_rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	var rx := clampi(x, 0, img.get_width())
	var ry := clampi(y, 0, img.get_height())
	var rw := clampi(x + w, 0, img.get_width()) - rx
	var rh := clampi(y + h, 0, img.get_height()) - ry
	if rw > 0 and rh > 0:
		img.fill_rect(Rect2i(rx, ry, rw, rh), col)

static func _hex(v: int, a: float = 1.0) -> Color:
	var c := Color.hex((v << 8) + 255)
	c.a = a
	return c

static func make_fallback_tileset() -> TileSet:
	if _cache.has("tileset"):
		return _cache["tileset"]
	# 6 columns x 2 rows of 24x24 tiles:
	# Row 0: (0,0) Stone, (1,0) Dirt, (2,0) Sunstone, (3,0) Core, (4,0) Bedrock, (5,0) Mossy Top Stone
	# Row 1: (0,1) Ladder, (1,1) Floor
	var atlas_img := Image.create(T * 6, T * 2, false, Image.FORMAT_RGBA8)
	atlas_img.fill(Color(0, 0, 0, 0))

	_paint_rock_tile(atlas_img, 0, 0, _hex(0x2c2a46), _hex(0x3b3556), _hex(0x181930), false)
	_paint_rock_tile(atlas_img, 1, 0, _hex(0x88462f), _hex(0xa35f40), _hex(0x4c2924), false)
	_paint_rock_tile(atlas_img, 2, 0, _hex(0x573645), _hex(0x734342), _hex(0x281826), false)
	_paint_rock_tile(atlas_img, 3, 0, _hex(0x221633), _hex(0x3c275e), _hex(0x140d21), false)
	_paint_rock_tile(atlas_img, 4, 0, _hex(0x15182d), _hex(0x1e2238), _hex(0x0c0f1d), false)
	_paint_rock_tile(atlas_img, 5, 0, _hex(0x4c3d5c), _hex(0x5d496a), _hex(0x181930), true)

	# Sunstone gems on (2,0)
	var sx := 2 * T
	for g in [[5, 7, 4], [14, 6, 4], [10, 14, 5], [17, 16, 3]]:
		_fill_rect(atlas_img, sx + g[0], g[1], g[2], g[2], _hex(0xf49327))
		_fill_rect(atlas_img, sx + g[0] + 1, g[1], maxi(1, g[2] - 2), 2, _hex(0xffdf6e))

	# Lumen core crystal on (3,0)
	var cx := 3 * T
	_fill_rect(atlas_img, cx + 3, 3, 4, 2, _hex(0xc785fc))
	_fill_rect(atlas_img, cx + 17, 3, 4, 2, _hex(0xc785fc))
	_fill_rect(atlas_img, cx + 3, 19, 4, 2, _hex(0xc785fc))
	_fill_rect(atlas_img, cx + 17, 19, 4, 2, _hex(0xc785fc))
	_fill_rect(atlas_img, cx + 8, 6, 8, 12, _hex(0x724ce8))
	_fill_rect(atlas_img, cx + 9, 7, 6, 8, _hex(0xcb89ff))
	_fill_rect(atlas_img, cx + 10, 7, 3, 4, _hex(0xf9dcff))

	# Ladder on (0,1)
	var ly := T
	for dx in [3, 18]:
		_fill_rect(atlas_img, dx - 1, ly, 5, T, _hex(0x101421))
		_fill_rect(atlas_img, dx, ly, 3, T, _hex(0x9c563f))
		_fill_rect(atlas_img, dx, ly, 1, T, _hex(0xf5b66f))
	for ry in [2, 10, 18]:
		_fill_rect(atlas_img, 4, ly + ry, 16, 4, _hex(0x121b2a))
		_fill_rect(atlas_img, 4, ly + ry, 16, 2, _hex(0xcf8355))
		_fill_rect(atlas_img, 6, ly + ry, 12, 1, _hex(0xffd38a))

	# Floor on (1,1)
	var fx := T
	_fill_rect(atlas_img, fx, ly, T, T, _hex(0x101729))
	_fill_rect(atlas_img, fx + 1, ly + 1, T - 2, T - 2, _hex(0x425069))
	_fill_rect(atlas_img, fx + 2, ly + 5, T - 4, 16, _hex(0x20283e))
	_fill_rect(atlas_img, fx + 1, ly, T - 2, 2, _hex(0xa0c7c7))
	for n in range(3, 19, 5):
		_fill_rect(atlas_img, fx + n, ly + 10, 3, 6, _hex(0x566681))
	# Mossy Top Dirt on (2,1)
	_paint_rock_tile(atlas_img, 2, 1, _hex(0x88462f), _hex(0xa35f40), _hex(0x4c2924), true)

	var atlas_tex := ImageTexture.create_from_image(atlas_img)
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	var src := TileSetAtlasSource.new()
	src.texture = atlas_tex
	src.texture_region_size = Vector2i(T, T)
	for col in 6:
		src.create_tile(Vector2i(col, 0))
	for col in 3:
		src.create_tile(Vector2i(col, 1))
	ts.add_source(src, 0)
	_cache["tileset"] = ts
	return ts

static func _paint_rock_tile(img: Image, tx: int, ty: int, base: Color, hi: Color, border: Color, mossy: bool) -> void:
	var ox := tx * T
	var oy := ty * T
	_fill_rect(img, ox, oy, T, T, border)
	_fill_rect(img, ox + 1, oy + 1, T - 2, T - 2, base)
	_fill_rect(img, ox + 2, oy + 2, 9, 8, hi)
	_fill_rect(img, ox + 13, oy + 11, 8, 9, hi)
	_fill_rect(img, ox + 3, oy + 14, 6, 4, border.lerp(base, 0.5))
	_fill_rect(img, ox + 14, oy + 4, 5, 4, border.lerp(base, 0.5))
	if mossy:
		_fill_rect(img, ox, oy, T, 6, _hex(0x154d59))
		_fill_rect(img, ox, oy, T, 4, _hex(0x218c91))
		for i in range(0, T, 3):
			_fill_rect(img, ox + i, oy, 2, 3, _hex(0x4ee6cf))
			if i % 6 == 0:
				_fill_rect(img, ox + i, oy, 2, 1, _hex(0x94ffef))

static func frames_from_texture(tex: Texture2D, anim_names: Array) -> SpriteFrames:
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	for anim in anim_names:
		sf.add_animation(anim)
		sf.set_animation_speed(anim, 4.0)
		sf.add_frame(anim, tex)
	return sf

static func make_glimmer_frames() -> SpriteFrames:
	if _cache.has("glimmer_frames"):
		return _cache["glimmer_frames"]
	# White/pale base so Sprite.modulate cleanly tints each Glimmer's coat color.
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	var idle0 := _paint_glimmer_frame(0, 0, false, false, false)
	var idle1 := _paint_glimmer_frame(0, -1, false, false, false)
	var walk0 := _paint_glimmer_frame(-2, -1, false, false, false)
	var walk1 := _paint_glimmer_frame(2, 0, false, false, false)
	var work0 := _paint_glimmer_frame(1, -1, false, true, false)
	var work1 := _paint_glimmer_frame(-1, 0, false, true, false)
	var carry0 := _paint_glimmer_frame(-1, -1, false, false, true)
	var carry1 := _paint_glimmer_frame(1, 0, false, false, true)
	var sleep0 := _paint_glimmer_frame(0, 1, true, false, false)

	_add_anim(sf, "idle", 2.5, [idle0, idle1])
	_add_anim(sf, "walk", 8.0, [walk0, walk1])
	_add_anim(sf, "work", 7.0, [work0, work1])
	_add_anim(sf, "carry", 7.0, [carry0, carry1])
	_add_anim(sf, "eat", 5.0, [carry0, idle0])
	_add_anim(sf, "sleep", 1.5, [sleep0])
	_cache["glimmer_frames"] = sf
	return sf

static func _add_anim(sf: SpriteFrames, anim_name: String, fps: float, textures: Array) -> void:
	sf.add_animation(anim_name)
	sf.set_animation_speed(anim_name, fps)
	sf.set_animation_loop(anim_name, true)
	for tex in textures:
		sf.add_frame(anim_name, tex)

static func _paint_glimmer_frame(stride: int, bob: int, sleeping: bool, working: bool, carrying: bool) -> ImageTexture:
	# 36x36 fallback canvas for Concept A+ Cave Amphibian (Crown Light)
	var img := Image.create(36, 36, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := 18
	var by := 34
	var y := by + bob
	var shade := _hex(0x13202b)
	var skin := _hex(0x70d8c6)
	var belly := _hex(0xf2dcc4)
	var coral := _hex(0xf29688)
	var frill := _hex(0x5ef0df)
	var bulb := _hex(0xffe066)

	# Shadow
	_fill_rect(img, cx - 9, by - 2, 19, 2, Color(0, 0, 0, 0.35))
	# Curled amphibian tail
	_fill_rect(img, cx - 13, y - 11, 7, 5, shade)
	_fill_rect(img, cx - 12, y - 10, 6, 3, skin)
	_fill_rect(img, cx - 14, y - 14, 4, 5, _hex(0x9cf7eb))
	# Webbed feet
	for d in [-1, 1]:
		_fill_rect(img, cx - 3 + d * 4 + stride * d, by - 5, 6, 5, shade)
		_fill_rect(img, cx - 2 + d * 4 + stride * d, by - 4, 4, 3, skin)
	# Plump body & creamy belly
	_fill_rect(img, cx - 8, y - 13, 16, 10, shade)
	_fill_rect(img, cx - 7, y - 12, 14, 8, skin)
	_fill_rect(img, cx - 2, y - 11, 8, 6, belly)
	# Cheek gill-frills
	for side in [-1, 1]:
		_fill_rect(img, cx + side * 9 - 1, y - 20, 3, 4, coral)
		_fill_rect(img, cx + side * 11 - 1, y - 22, 3, 3, frill)
	# Rounded amphibian head
	_fill_rect(img, cx - 9, y - 19, 19, 9, shade)
	_fill_rect(img, cx - 7, y - 21, 15, 11, shade)
	_fill_rect(img, cx - 8, y - 18, 17, 7, skin)
	_fill_rect(img, cx - 6, y - 20, 13, 9, skin)
	_fill_rect(img, cx - 3, y - 14, 10, 4, belly)
	# Glossy eyes with amber gleam
	for dx in [-4, 4]:
		if sleeping:
			_fill_rect(img, cx + dx, y - 15, 3, 1, shade)
		else:
			_fill_rect(img, cx + dx, y - 18, 3, 4, shade)
			_fill_rect(img, cx + dx, y - 18, 1, 1, Color.WHITE)
			_fill_rect(img, cx + dx + 1, y - 15, 1, 1, _hex(0xe69632))
	# Arching crown light
	_fill_rect(img, cx + 1, y - 25, 2, 4, _hex(0xacd0e8))
	_fill_rect(img, cx + 3, y - 26, 4, 2, _hex(0xacd0e8))
	_fill_rect(img, cx + 6, y - 24, 3, 3, bulb)
	if carrying:
		_fill_rect(img, cx + 6, y - 10, 6, 6, _hex(0xd9484c))
		_fill_rect(img, cx + 7, y - 12, 3, 2, _hex(0x4bc263))
	elif working:
		_fill_rect(img, cx + 7, y - 12, 5, 3, skin)
	return ImageTexture.create_from_image(img)

static func make_machine_frames(kind: int) -> SpriteFrames:
	var cache_key := "machine_%d" % kind
	if _cache.has(cache_key):
		return _cache[cache_key]
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	var off_tex := _paint_machine_frame(kind, false, 0)
	var on0 := _paint_machine_frame(kind, true, 0)
	var on1 := _paint_machine_frame(kind, true, 1)
	_add_anim(sf, "off", 2.0, [off_tex])
	_add_anim(sf, "on", 5.0, [on0, on1])
	_cache[cache_key] = sf
	return sf

static func _paint_machine_frame(kind: int, on: bool, phase: int) -> ImageTexture:
	var img := Image.create(T, T, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var shade := _hex(0x0e1629)
	if kind == 7: # Sim.NEST
		_fill_rect(img, 0, 17, 24, 6, shade)
		_fill_rect(img, 2, 15, 20, 7, _hex(0x723f2c))
		_fill_rect(img, 4, 17, 16, 4, _hex(0x3e2434))
		for dx in range(1, 21, 4):
			_fill_rect(img, dx, 19, 3, 2, _hex(0xbb652d))
			_fill_rect(img, dx, 19, 3, 1, _hex(0xffc767))
		if on:
			_fill_rect(img, 16, 13, 5, 5, _hex(0xf85840))
			_fill_rect(img, 17, 12, 2, 2, _hex(0xa3dd59))
		return ImageTexture.create_from_image(img)

	_fill_rect(img, 1, 19, 22, 5, shade)
	_fill_rect(img, 2, 20, 20, 2, _hex(0x748299))
	match kind:
		3: # Sim.DYNAMO
			_fill_rect(img, 2, 3, 20, 17, shade)
			_fill_rect(img, 4, 2, 16, 17, _hex(0xb96b34))
			_fill_rect(img, 4, 3, 16, 3, _hex(0xffbe51))
			_fill_rect(img, 6, 7, 12, 11, shade)
			for i in 3:
				var col := _hex(0xffdf6e if phase == 1 else 0xffbc39) if on else _hex(0x684744)
				_fill_rect(img, 8 + i * 3, 9, 2, 7, col)
		4: # Sim.VENT (Aerator)
			_fill_rect(img, 2, 2, 20, 19, shade)
			_fill_rect(img, 4, 4, 16, 15, _hex(0x348f98))
			_fill_rect(img, 5, 5, 14, 13, _hex(0x173242))
			if phase == 0 or not on:
				_fill_rect(img, 11, 6, 2, 10, _hex(0x7adfe1))
				_fill_rect(img, 7, 10, 10, 2, _hex(0x7adfe1))
			else:
				_fill_rect(img, 8, 7, 8, 8, _hex(0x52c8d8))
			_fill_rect(img, 10, 9, 4, 4, _hex(0xeaffef))
		5: # Sim.FARM
			_fill_rect(img, 1, 12, 22, 8, shade)
			_fill_rect(img, 3, 14, 18, 5, _hex(0xa65f43))
			_fill_rect(img, 3, 14, 18, 1, _hex(0xffb976))
			for i in [5, 12, 17]:
				var h: int = (7 + (i % 5)) if on else 4
				_fill_rect(img, i, 13 - h, 2, h, _hex(0x89d577))
				_fill_rect(img, i - 2, 12 - h, 4, 4, _hex(0x49ae60))
				if on:
					_fill_rect(img, i, 11 - h + phase, 3, 3, _hex(0xff7961))
	return ImageTexture.create_from_image(img)

static func make_plant_frames(plant_id: String) -> SpriteFrames:
	var cache_key := "plant_%s" % plant_id
	if _cache.has(cache_key):
		return _cache[cache_key]
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	var grow_tex := _paint_plant_frame(plant_id, false, 0)
	var ripe0 := _paint_plant_frame(plant_id, true, 0)
	var ripe1 := _paint_plant_frame(plant_id, true, 1)
	_add_anim(sf, "growing", 2.0, [grow_tex])
	_add_anim(sf, "ripe", 2.5, [ripe0, ripe1])
	_cache[cache_key] = sf
	return sf

static func _paint_plant_frame(plant_id: String, ripe: bool, phase: int) -> ImageTexture:
	if plant_id == "fan_fungus":
		var fimg := Image.create(64, 72, false, Image.FORMAT_RGBA8)
		fimg.fill(Color(0, 0, 0, 0))
		var cx := 32
		var by := 72
		_fill_rect(fimg, cx - 8, by - 55, 17, 48, _hex(0x623447))
		_fill_rect(fimg, cx - 6, by - 55, 11, 38, _hex(0xb55a49))
		_fill_rect(fimg, cx - 4, by - 50, 5, 29, _hex(0xffcb76))
		_fill_rect(fimg, cx - 26, by - 62, 52, 8, _hex(0x0e1629))
		_fill_rect(fimg, cx - 24, by - 61, 48, 6, _hex(0xff8053))
		_fill_rect(fimg, cx - 18, by - 66, 36, 6, _hex(0xff9b66))
		_fill_rect(fimg, cx - 12, by - 69, 24, 4, _hex(0xffcd82))
		for dx in [-18, -6, 6, 18]:
			_fill_rect(fimg, cx + dx - 1, by - 55 + phase, 3, 4, _hex(0xffed9f))
		_fill_rect(fimg, cx - 18, by - 4, 36, 4, _hex(0x4a9158))
		return ImageTexture.create_from_image(fimg)

	var img := Image.create(28, 30, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := 14
	var by := 30
	if plant_id == "reed":
		for d in [-8, -4, 0, 4, 8]:
			var h: int = (24 - abs(d) + phase) if ripe else 6
			_fill_rect(img, cx + d - 1, by - h, 2, h, _hex(0xffcd61))
			if ripe:
				_fill_rect(img, cx + d - 2, by - h, 4, 6, _hex(0xf39a32))
				_fill_rect(img, cx + d - 1, by - h, 2, 3, _hex(0xffeb97))
	else: # sunberry
		for i in range(-2, 3):
			var h: int = 20 - abs(i) * 4
			var xx := cx + i * 4
			_fill_rect(img, xx - 2, by - h, 5, h, _hex(0x187353))
			_fill_rect(img, xx - 1, by - h, 4, maxi(4, h - 4), _hex(0x54c265))
			_fill_rect(img, xx, by - h, 2, 2, _hex(0xbbe873))
		if ripe:
			for bpos in [[0, 20], [7, 14], [-7, 13], [-3, 8], [4, 7]]:
				_fill_rect(img, cx + bpos[0] - 3, by - bpos[1] - 3, 6, 6, _hex(0xff535b))
				_fill_rect(img, cx + bpos[0] - 2, by - bpos[1] - 2, 2, 2, _hex(0xffedb7))
	return ImageTexture.create_from_image(img)
