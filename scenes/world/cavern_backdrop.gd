extends Node2D

const Sim = preload("res://colony.gd")
const BgGeologyShader = preload("res://scenes/world/bg_geology.gdshader")
const BgContactShadowShader = preload("res://scenes/world/bg_contact_shadow.gdshader")
const BG_BASALT_TEX_PATH := "res://assets/textures/bg_basalt_weathered_seamless.png"
const BG_DIRT_TEX_PATH := "res://assets/textures/bg_dirt_weathered_seamless.png"

const T: int = 24
const VARIANTS_PER_KIND: int = 16
const ROW_STONE: int = 0
const ROW_DIRT: int = 1
const ROW_MIXED: int = 2

const VOID_COLOR := Color("#0a0e15")

var _wall_layer: TileMapLayer
var _strata_overlay: _StrataOverlay
var _bg_geology_sprite: Sprite2D
var _bg_basalt_mask_img: Image
var _bg_basalt_mask_tex: ImageTexture
var _bg_basalt_tex: Texture2D
var _bg_dirt_tex: Texture2D
var _recessed_shadow_sprite: Sprite2D
var _fg_solid_mask_img: Image
var _fg_solid_mask_tex: ImageTexture
var _atlas_tileset: TileSet

var _synced_sim_id: int = -1
var _synced_bg_rev: int = -1
var _synced_fg_rev: int = -1

func _ready() -> void:
	_ensure_layers()
	_paint_placeholder_basalt()

func _ensure_layers() -> void:
	if _wall_layer != null:
		return
	_atlas_tileset = _build_backwall_tileset()

	_wall_layer = TileMapLayer.new()
	_wall_layer.name = "BackWallLayer"
	_wall_layer.tile_set = _atlas_tileset
	_wall_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_wall_layer)

	_strata_overlay = _StrataOverlay.new()
	_strata_overlay.name = "StrataOverlay"
	add_child(_strata_overlay)

	# Unified high-resolution background geology layer (Concept C — Weathered Moist Interior).
	# Renders approved Background Basalt V1 and Background Dirt V1 in a single pass with
	# continuous stationary world-space geological transitions driven by colony.gd background_geology.
	_bg_basalt_mask_img = Image.create(Sim.W, Sim.H, false, Image.FORMAT_R8)
	_bg_basalt_mask_img.fill(Color(1.0, 0.0, 0.0, 1.0))
	_bg_basalt_mask_tex = ImageTexture.create_from_image(_bg_basalt_mask_img)
	_bg_basalt_tex = _load_bg_basalt_tex(BG_BASALT_TEX_PATH)
	_bg_dirt_tex = _load_bg_basalt_tex(BG_DIRT_TEX_PATH)

	var white_img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	white_img.set_pixel(0, 0, Color(1, 1, 1, 1))
	var white_tex := ImageTexture.create_from_image(white_img)

	_bg_geology_sprite = Sprite2D.new()
	_bg_geology_sprite.name = "BgGeologySprite"
	_bg_geology_sprite.centered = false
	_bg_geology_sprite.texture = white_tex
	_bg_geology_sprite.scale = Vector2(float(Sim.W * T), float(Sim.H * T))
	_bg_geology_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var gmat := ShaderMaterial.new()
	gmat.shader = BgGeologyShader
	gmat.set_shader_parameter("bg_basalt_tex", _bg_basalt_tex)
	gmat.set_shader_parameter("bg_dirt_tex", _bg_dirt_tex)
	gmat.set_shader_parameter("bg_mask_tex", _bg_basalt_mask_tex)
	gmat.set_shader_parameter("map_size", Vector2(float(Sim.W), float(Sim.H)))
	gmat.set_shader_parameter("tex_tiles", 16.0)
	_bg_geology_sprite.material = gmat
	add_child(_bg_geology_sprite)

	# Continuous shader-based recessed contact shadow layer (above background geology, below foreground).
	_fg_solid_mask_img = Image.create(Sim.W, Sim.H, false, Image.FORMAT_R8)
	_fg_solid_mask_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	_fg_solid_mask_tex = ImageTexture.create_from_image(_fg_solid_mask_img)

	_recessed_shadow_sprite = Sprite2D.new()
	_recessed_shadow_sprite.name = "RecessedShadowSprite"
	_recessed_shadow_sprite.centered = false
	_recessed_shadow_sprite.texture = white_tex
	_recessed_shadow_sprite.scale = Vector2(float(Sim.W * T), float(Sim.H * T))
	_recessed_shadow_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var smat := ShaderMaterial.new()
	smat.shader = BgContactShadowShader
	smat.set_shader_parameter("fg_solid_tex", _fg_solid_mask_tex)
	smat.set_shader_parameter("map_size", Vector2(float(Sim.W), float(Sim.H)))
	_recessed_shadow_sprite.material = smat
	add_child(_recessed_shadow_sprite)

func _load_bg_basalt_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	var img := Image.new()
	var abs_path := ProjectSettings.globalize_path(path)
	if img.load(abs_path) == OK:
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	return null

func _draw() -> void:
	# Solid dark asteroid interior fill extending well beyond world bounds
	# so no sky, void, or horizon ever shows when panning or zooming.
	var pad := 640.0
	draw_rect(
		Rect2(-pad, -pad, Sim.W * T + pad * 2.0, Sim.H * T + pad * 2.0),
		VOID_COLOR,
		true
	)

func sync_world(sim) -> void:
	_ensure_layers()
	if sim == null:
		return
	var sim_id: int = sim.get_instance_id()
	var bg_rev: int = int(sim.background_geology_revision)
	var fg_rev: int = int(sim.get("revision")) if sim.get("revision") != null else -2
	if _synced_sim_id != sim_id or _synced_bg_rev != bg_rev:
		_synced_sim_id = sim_id
		_synced_bg_rev = bg_rev
		_synced_fg_rev = -1
		_paint_back_wall(sim)
		_strata_overlay.queue_redraw()
	if _synced_fg_rev != fg_rev:
		_synced_fg_rev = fg_rev
		_update_fg_solid_mask(sim)

func _update_fg_solid_mask(sim) -> void:
	if _fg_solid_mask_img == null or _fg_solid_mask_tex == null:
		return
	var solid_cells: Dictionary = sim.cells
	for y in Sim.H:
		for x in Sim.W:
			var is_solid: bool = solid_cells.has(Vector2i(x, y))
			_fg_solid_mask_img.set_pixel(x, y, Color(1.0 if is_solid else 0.0, 0.0, 0.0, 1.0))
	_fg_solid_mask_tex.update(_fg_solid_mask_img)

func _paint_placeholder_basalt() -> void:
	if _synced_sim_id != -1:
		return
	_wall_layer.clear()
	for y in Sim.H:
		for x in Sim.W:
			var variant: int = _hash_int(x, y, 401) % VARIANTS_PER_KIND
			_wall_layer.set_cell(Vector2i(x, y), 0, Vector2i(variant, ROW_STONE))

func _value_noise(x: float, y: float, seed_val: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var xf := x - float(xi)
	var yf := y - float(yi)
	var u := xf * xf * (3.0 - 2.0 * xf)
	var v := yf * yf * (3.0 - 2.0 * yf)
	var a := _hash01(xi, yi, seed_val)
	var b := _hash01(xi + 1, yi, seed_val)
	var c := _hash01(xi, yi + 1, seed_val)
	var d := _hash01(xi + 1, yi + 1, seed_val)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)

func _hash_int(x: int, y: int, seed_val: int) -> int:
	var h: int = (x * 374761393) ^ (y * 668265263) ^ (seed_val * 1442695041)
	h = (h ^ (h >> 13)) * 1274126177
	return (h ^ (h >> 16)) & 0x7fffffff

func _hash01(x: int, y: int, seed_val: int) -> float:
	return float(_hash_int(x, y, seed_val) % 10000) / 10000.0

func _paint_back_wall(sim) -> void:
	_wall_layer.clear()
	for y in Sim.H:
		for x in Sim.W:
			var p := Vector2i(x, y)
			var mat: int = sim.get_background_material(p)
			var is_basalt: bool = (mat == Sim.BackgroundMaterial.BASALT)
			if _bg_basalt_mask_img != null:
				_bg_basalt_mask_img.set_pixel(x, y, Color(1.0 if is_basalt else 0.0, 0.0, 0.0, 1.0))
			var row: int = ROW_DIRT if mat == Sim.BackgroundMaterial.DIRT else ROW_STONE
			# Renderer-derived visual boundary transition between basalt and dirt formations.
			var has_other_neighbor: bool = false
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var np: Vector2i = p + d
				if Sim.is_valid_cell(np) and sim.get_background_material(np) != mat:
					has_other_neighbor = true
					break
			if has_other_neighbor and (_hash_int(x, y, 811) % 100) < 42:
				row = ROW_MIXED
			var variant: int = _hash_int(x, y, 401 + row * 97) % VARIANTS_PER_KIND
			_wall_layer.set_cell(p, 0, Vector2i(variant, row))
	if _bg_basalt_mask_tex != null and _bg_basalt_mask_img != null:
		_bg_basalt_mask_tex.update(_bg_basalt_mask_img)

func _build_backwall_tileset() -> TileSet:
	var atlas_w: int = VARIANTS_PER_KIND * T
	var atlas_h: int = 3 * T
	var img := Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)

	for v in VARIANTS_PER_KIND:
		_draw_stone_tile(img, v * T, ROW_STONE * T, v)
		_draw_dirt_tile(img, v * T, ROW_DIRT * T, v)
		_draw_mixed_tile(img, v * T, ROW_MIXED * T, v)

	var tex := ImageTexture.create_from_image(img)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(T, T)
	for row in 3:
		for col in VARIANTS_PER_KIND:
			src.create_tile(Vector2i(col, row))

	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	ts.add_source(src, 0)
	return ts

func _draw_stone_tile(img: Image, ox: int, oy: int, variant: int) -> void:
	# ~44-48% luminance of new fractured asteroid stone (#141923-#758497).
	# Reduced contrast, angular rock plates, subtle fractures & mineral staining (no masonry blocks).
	var rng := RandomNumberGenerator.new()
	rng.seed = 12000 + variant * 997

	var base := Color("#19202b")
	var shift := rng.randf_range(-0.008, 0.008)
	base = Color(base.r + shift, base.g + shift, base.b + shift * 1.15)
	var seam := Color("#10151d")
	var light_band := Color("#232c39")
	var crack_col := Color("#0c1017")
	var speck_col := Color("#2f3a4a")
	var stain_col := Color("#162a2e")

	var strata_y: int = rng.randi_range(4, 19)
	var slope: float = rng.randf_range(-0.35, 0.35)
	var diag_off: float = rng.randf_range(4.0, 20.0)
	var plate_a := rng.randf_range(-0.011, 0.011)
	var plate_b := rng.randf_range(-0.011, 0.011)

	for py in T:
		for px in T:
			# Angular geological plate division instead of horizontal/vertical masonry seams
			var diag_d: float = float(py) - (diag_off + float(px) * slope)
			var tint: float = plate_a if diag_d < 0.0 else plate_b

			var g: float = (_hash01(px + variant * 29, py + variant * 17, 73) - 0.5) * 0.020
			var col := Color(base.r + tint + g, base.g + tint + g, base.b + tint * 1.1 + g)

			# Subtle angled sediment / metamorphic band
			var band_y: int = strata_y + int(round(float(px) * slope * 0.5))
			if py == band_y or (py == band_y + 1 and (px + variant) % 3 != 0):
				col = col.lerp(light_band, 0.42)

			# Soft angular fracture line
			if absf(diag_d) < 0.65 and (px + variant) % 6 != 0:
				col = col.lerp(seam, 0.58)
			elif diag_d >= 0.65 and diag_d < 1.55 and (px + variant) % 4 != 0:
				col = col.lerp(light_band, 0.22)

			# Subtle mineral staining in recessed corners
			if _value_noise(float(px) * 0.18 + float(variant) * 2.3, float(py) * 0.18, 911) > 0.74:
				col = col.lerp(stain_col, 0.32)

			img.set_pixel(ox + px, oy + py, col)

	# Subtle fractures (~65% of stone tiles)
	if variant % 3 != 0:
		var cx: int = rng.randi_range(4, 18)
		var cy: int = rng.randi_range(4, 18)
		var steps: int = rng.randi_range(5, 10)
		for _s in steps:
			if cx >= 1 and cx < T - 1 and cy >= 1 and cy < T - 1:
				var prev := img.get_pixel(ox + cx, oy + cy)
				img.set_pixel(ox + cx, oy + cy, prev.lerp(crack_col, 0.64))
			cx += rng.randi_range(-1, 1)
			cy += rng.randi_range(0, 1) if (variant % 2 == 0) else rng.randi_range(-1, 1)

	# Sparse mineral speckles
	var specks: int = rng.randi_range(2, 4)
	for _k in specks:
		var sx: int = rng.randi_range(2, T - 3)
		var sy2: int = rng.randi_range(2, T - 3)
		var prev := img.get_pixel(ox + sx, oy + sy2)
		img.set_pixel(ox + sx, oy + sy2, prev.lerp(speck_col, 0.52))

func _draw_dirt_tile(img: Image, ox: int, oy: int, variant: int) -> void:
	# ~44-48% luminance of new organic soil (#291E20-#A07850).
	# Dark reddish-brown compacted sediment with wavy strata, embedded rock fragments & fine fissures.
	var rng := RandomNumberGenerator.new()
	rng.seed = 24000 + variant * 1013

	var base := Color("#2e1f1c")
	var shift := rng.randf_range(-0.009, 0.009)
	base = Color(base.r + shift, base.g + shift * 0.78, base.b + shift * 0.68)
	var dark_earth := Color("#1c1415")
	var clay_band := Color("#3c2821")
	var pebble_col := Color("#252c36")
	var crack_col := Color("#160f10")

	var band1_y: int = rng.randi_range(4, 9)
	var band2_y: int = rng.randi_range(14, 19)
	var phase: float = rng.randf_range(0.0, TAU)

	for py in T:
		for px in T:
			var g: float = (_hash01(px + variant * 31, py + variant * 23, 191) - 0.5) * 0.022
			var col := Color(base.r + g, base.g + g * 0.8, base.b + g * 0.7)

			# Wavy horizontal sediment layers
			var wave: int = int(round(sin(float(px) * 0.35 + phase) * 1.1))
			if py == band1_y + wave or py == band1_y + wave + 1:
				col = col.lerp(clay_band, 0.40)
			elif py == band2_y - wave:
				col = col.lerp(dark_earth, 0.44)

			# Soft irregular earth clod mottling
			var clod := _hash01((px / 3) + variant * 13, (py / 3) + variant * 7, 313)
			if clod > 0.72:
				col = col.lerp(clay_band, 0.24)
			elif clod < 0.24:
				col = col.lerp(dark_earth, 0.28)

			img.set_pixel(ox + px, oy + py, col)

	# Small muted embedded rock fragments (2-3 per tile)
	var pebbles: int = rng.randi_range(2, 3)
	for _p in pebbles:
		var px0: int = rng.randi_range(2, T - 4)
		var py0: int = rng.randi_range(2, T - 4)
		var pw: int = rng.randi_range(1, 2)
		var ph: int = rng.randi_range(1, 2)
		for dy in ph:
			for dx in pw:
				var prev := img.get_pixel(ox + px0 + dx, oy + py0 + dy)
				img.set_pixel(ox + px0 + dx, oy + py0 + dy, prev.lerp(pebble_col, 0.58))

	# Occasional subtle dry fissure (~50% of dirt tiles)
	if variant % 2 == 0:
		var fx: int = rng.randi_range(4, 18)
		var fy: int = rng.randi_range(4, 18)
		var steps: int = rng.randi_range(4, 7)
		for _s in steps:
			if fx >= 1 and fx < T - 1 and fy >= 1 and fy < T - 1:
				var prev := img.get_pixel(ox + fx, oy + fy)
				img.set_pixel(ox + fx, oy + fy, prev.lerp(crack_col, 0.56))
			fx += rng.randi_range(-1, 1)
			fy += rng.randi_range(0, 1)

func _draw_mixed_tile(img: Image, ox: int, oy: int, variant: int) -> void:
	# Natural stone-and-dirt transition tile: embedded stone fragments in dark compacted soil.
	_draw_stone_tile(img, ox, oy, variant)
	var tmp := Image.create(T, T, false, Image.FORMAT_RGBA8)
	_draw_dirt_tile(tmp, 0, 0, variant)

	var rng := RandomNumberGenerator.new()
	rng.seed = 36000 + variant * 881
	var phase: float = rng.randf_range(0.0, TAU)
	for py in T:
		for px in T:
			var n := _value_noise(float(px) * 0.22 + float(variant) * 3.1, float(py) * 0.22 + phase, 617)
			if n > 0.48:
				var stone_c := img.get_pixel(ox + px, oy + py)
				var dirt_c := tmp.get_pixel(px, py)
				var blend := clampf((n - 0.48) * 3.8, 0.0, 1.0)
				img.set_pixel(ox + px, oy + py, stone_c.lerp(dirt_c, blend))


class _StrataOverlay extends Node2D:
	# Draws subtle, large-scale geological strata bands and gentle depth mottling
	# across the entire wall once (cached by Godot's 2D display list; zero per-frame work).
	func _draw() -> void:
		var world_w: float = float(Sim.W * T)
		var world_h: float = float(Sim.H * T)
		var rng := RandomNumberGenerator.new()
		rng.seed = 90421

		# Subtle dipping geological strata ribbons spanning multiple tiles
		for i in 14:
			var y0: float = rng.randf_range(24.0, world_h - 24.0)
			var slope: float = rng.randf_range(-0.07, 0.07)
			var thickness: float = rng.randf_range(6.0, 18.0)
			var is_dark: bool = (i % 2 == 0)
			var col := Color(0.03, 0.04, 0.06, 0.14) if is_dark else Color(0.24, 0.26, 0.30, 0.05)
			var pts := PackedVector2Array()
			var segs: int = 18
			for s in range(segs + 1):
				var sx: float = (float(s) / float(segs)) * world_w
				var sy: float = y0 + sx * slope + sin(sx * 0.011 + float(i)) * 8.0
				pts.append(Vector2(sx, sy))
			for s in range(segs, -1, -1):
				var sx: float = (float(s) / float(segs)) * world_w
				var sy: float = y0 + sx * slope + sin(sx * 0.011 + float(i)) * 8.0 + thickness
				pts.append(Vector2(sx, sy))
			draw_colored_polygon(pts, col)

		# Subtle vertical/angled macro rock joints (faint, broken)
		for j in 26:
			var x0: float = rng.randf_range(36.0, world_w - 36.0)
			var y0: float = rng.randf_range(36.0, world_h - 36.0)
			var length: float = rng.randf_range(28.0, 74.0)
			var dx: float = rng.randf_range(-12.0, 12.0)
			draw_line(
				Vector2(x0, y0),
				Vector2(x0 + dx, y0 + length),
				Color(0.02, 0.03, 0.05, 0.18),
				1.0
			)


class _ContactShadowOverlay extends Node2D:
	# Soft recessed ambient-occlusion contact shadows where solid foreground
	# terrain meets exposed back wall. Rebuilt only when sim.revision changes.
	var _solid_cells: Dictionary = {}

	func update_shadows(sim) -> void:
		_solid_cells = sim.cells
		queue_redraw()

	func _draw() -> void:
		if _solid_cells.is_empty():
			return

		for y in Sim.H:
			for x in Sim.W:
				var p := Vector2i(x, y)
				if _solid_cells.has(p):
					continue
				var rx: float = float(x * T)
				var ry: float = float(y * T)

				var up: bool = _solid_cells.has(Vector2i(x, y - 1))
				var down: bool = _solid_cells.has(Vector2i(x, y + 1))
				var left: bool = _solid_cells.has(Vector2i(x - 1, y))
				var right: bool = _solid_cells.has(Vector2i(x + 1, y))

				# Top overhang / ceiling drop shadow (strongest for physical recess depth)
				if up:
					draw_rect(Rect2(rx, ry, T, 2.0), Color(0.01, 0.015, 0.025, 0.56), true)
					draw_rect(Rect2(rx, ry + 2.0, T, 3.0), Color(0.01, 0.015, 0.025, 0.34), true)
					draw_rect(Rect2(rx, ry + 5.0, T, 4.0), Color(0.01, 0.015, 0.025, 0.16), true)
					draw_rect(Rect2(rx, ry + 9.0, T, 3.0), Color(0.01, 0.015, 0.025, 0.06), true)

				# Left wall contact shadow
				if left:
					draw_rect(Rect2(rx, ry, 2.0, T), Color(0.01, 0.015, 0.025, 0.44), true)
					draw_rect(Rect2(rx + 2.0, ry, 3.0, T), Color(0.01, 0.015, 0.025, 0.24), true)
					draw_rect(Rect2(rx + 5.0, ry, 3.0, T), Color(0.01, 0.015, 0.025, 0.10), true)

				# Right wall contact shadow
				if right:
					draw_rect(Rect2(rx + T - 2.0, ry, 2.0, T), Color(0.01, 0.015, 0.025, 0.44), true)
					draw_rect(Rect2(rx + T - 5.0, ry, 3.0, T), Color(0.01, 0.015, 0.025, 0.24), true)
					draw_rect(Rect2(rx + T - 8.0, ry, 3.0, T), Color(0.01, 0.015, 0.025, 0.10), true)

				# Floor / ground base contact shadow
				if down:
					draw_rect(Rect2(rx, ry + T - 2.0, T, 2.0), Color(0.01, 0.015, 0.025, 0.34), true)
					draw_rect(Rect2(rx, ry + T - 5.0, T, 3.0), Color(0.01, 0.015, 0.025, 0.15), true)

				# Outer corner occlusion (diagonal foreground block jutting into open space)
				if not up and not left and _solid_cells.has(Vector2i(x - 1, y - 1)):
					draw_rect(Rect2(rx, ry, 4.0, 4.0), Color(0.01, 0.015, 0.025, 0.24), true)
					draw_rect(Rect2(rx, ry, 7.0, 7.0), Color(0.01, 0.015, 0.025, 0.09), true)
				if not up and not right and _solid_cells.has(Vector2i(x + 1, y - 1)):
					draw_rect(Rect2(rx + T - 4.0, ry, 4.0, 4.0), Color(0.01, 0.015, 0.025, 0.24), true)
					draw_rect(Rect2(rx + T - 7.0, ry, 7.0, 7.0), Color(0.01, 0.015, 0.025, 0.09), true)
				if not down and not left and _solid_cells.has(Vector2i(x - 1, y + 1)):
					draw_rect(Rect2(rx, ry + T - 4.0, 4.0, 4.0), Color(0.01, 0.015, 0.025, 0.16), true)
				if not down and not right and _solid_cells.has(Vector2i(x + 1, y + 1)):
					draw_rect(Rect2(rx + T - 4.0, ry + T - 4.0, 4.0, 4.0), Color(0.01, 0.015, 0.025, 0.16), true)
