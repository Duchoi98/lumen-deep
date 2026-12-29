extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

const BASE_DIR := "E:/App/lumen-deep/prototypes/symbiotic_plant_v78"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0

# Exact measured world-pixel heights at unified scale (all strictly <= 48.0 wpx!)
const WORLD_H := {
	"c0_val.png":  45.92,
	"c4_val.png":  46.63,
	"c4b_val.png": 47.60,
}

var _tex_cache: Dictionary = {}

func _init() -> void:
	call_deferred("_run")

func _wait_frames(n: int = 3) -> void:
	for _i in n:
		await process_frame

func _capture_viewport() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _load_png_tex(path: String) -> ImageTexture:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var img := Image.new()
	var err := img.load(path)
	assert(err == OK, "Failed to load sprite: " + path)
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex

func _make_plant_node(fname: String, tile_pos: Vector2i, flip_x: bool = false) -> Node2D:
	var holder := Node2D.new()
	var tex := _load_png_tex("%s/%s" % [SPRITE_DIR, fname])
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	sp.flip_h = flip_x
	var alloc_w := 2.0 * T
	var draw_h: float = WORLD_H.get(fname, 47.60)
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := draw_h / th
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var px := float(tile_pos.x) * T + alloc_w * 0.5 - draw_w * 0.5
	var py := float(tile_pos.y + 1) * T - draw_h + 1.0
	sp.position = Vector2(px, py)
	holder.add_child(sp)
	return holder

func _fits_footprint(sim, p: Vector2i) -> bool:
	for dx in range(2):
		if not sim.cells.has(p + Vector2i(dx, 1)):
			return false
		for dy in range(2):
			if sim.cells.has(p + Vector2i(dx, -dy)):
				return false
	return true

func _has_low_ceiling(sim, p: Vector2i) -> bool:
	# Solid ceiling directly at dy=2 (exactly 2 tiles tall clearance!)
	return sim.cells.has(p + Vector2i(0, -2)) or sim.cells.has(p + Vector2i(1, -2))

func _find_spots_filtered(sim, count: int, mode: String) -> Array:
	var hp: Vector2i = sim.home_pos
	var candidates: Array = []
	for y in range(6, Sim.H - 6):
		for x in range(6, Sim.W - 8):
			var p := Vector2i(x, y)
			if not _fits_footprint(sim, p):
				continue
			var fk0: int = sim.cells.get(p + Vector2i(0, 1), -1)
			var fk1: int = sim.cells.get(p + Vector2i(1, 1), -1)
			var cx := float(p.x) + 0.5
			var dist := Vector2(cx - float(hp.x), float(p.y - hp.y)).length()
			if mode == "primary":
				if dist < 2.1 or dist > 11.5:
					continue
				var sc := (4.0 if fk0 == Sim.DIRT else 2.0) - absf(dist - 3.4) * 0.85
				candidates.append({"p": p, "sc": sc})
			elif mode == "dirt_open":
				if fk0 != Sim.DIRT or fk1 != Sim.DIRT or _has_low_ceiling(sim, p):
					continue
				if dist < 2.0 or dist > 14.0:
					continue
				candidates.append({"p": p, "sc": -absf(dist - 3.5)})
			elif mode == "basalt":
				if fk0 == Sim.DIRT or fk1 == Sim.DIRT:
					continue
				if dist > 26.0:
					continue
				candidates.append({"p": p, "sc": -absf(dist - 8.0)})
			elif mode == "confined":
				# Strictly 2-tile-high cavern (solid ceiling at y-2 on both columns!)
				if not (sim.cells.has(p + Vector2i(0, -2)) and sim.cells.has(p + Vector2i(1, -2))):
					continue
				if dist > 26.0:
					continue
				candidates.append({"p": p, "sc": -absf(dist - 7.0)})
			elif mode == "adjacent_4wide":
				# 4 contiguous floor tiles with 2-tile clearance so 2 plants fit directly side-by-side!
				if not _fits_footprint(sim, p + Vector2i(2, 0)):
					continue
				if dist < 1.5 or dist > 22.0:
					continue
				candidates.append({"p": p, "sc": (2.0 if fk0 == Sim.DIRT else 0.0) - absf(dist - 5.0)})
	candidates.sort_custom(func(a, b): return a["sc"] > b["sc"])
	var chosen: Array = []
	for c in candidates:
		var p: Vector2i = c["p"]
		var ok := true
		for ex in chosen:
			if abs(p.x - ex.x) < 3 and abs(p.y - ex.y) < 3:
				ok = false
				break
		if ok:
			chosen.append(p)
			if chosen.size() >= count:
				break
	return chosen

func _clear_overlay(container: Node2D) -> void:
	for ch in container.get_children():
		ch.queue_free()

func _capture_crop(cell_w: int, cell_h: int) -> Image:
	var full := await _capture_viewport()
	return full.get_region(Rect2i((1440 - cell_w) / 2, (900 - cell_h) / 2, cell_w, cell_h))

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(CAP_DIR)
	root.size = Vector2i(1440, 900)

	# Grids for Sheets 1, 2, 3, 4
	var s1_cw := 560; var s1_ch := 380
	var grid1 := Image.create(s1_cw * 3, s1_ch * 2, false, Image.FORMAT_RGBA8)

	var s2_cw := 380; var s2_ch := 260
	var grid2 := Image.create(s2_cw * 6, s2_ch * 3, false, Image.FORMAT_RGBA8)

	var s3_cw := 480; var s3_ch := 320
	var grid3 := Image.create(s3_cw * 4, s3_ch * 3, false, Image.FORMAT_RGBA8)

	var s4_cw := 480; var s4_ch := 320
	var grid4 := Image.create(s4_cw * 2, s4_ch * 4, false, Image.FORMAT_RGBA8)

	var seeds := [1024, 461]
	var cands := ["c0_val.png", "c4_val.png", "c4b_val.png"]
	var zooms := [1.25, 2.00, 4.00]

	var s4_done := {"dirt": false, "basalt": false, "confined": false, "adjacent": false}

	for si in range(2):
		var seed_val: int = seeds[si]
		SaveMgr.set_pending_launch("new", "", seed_val)
		var main: Node = load("res://main.tscn").instantiate()
		root.add_child(main)
		await _wait_frames(5)
		main.speed = 0
		main.set_env_art_preview_mode(true, true)

		var plant_root := Node2D.new()
		plant_root.name = "V78FinalValidationRoot"
		plant_root.z_index = -2
		main.actors.add_child(plant_root)

		var spots := _find_spots_filtered(main.sim, 4, "primary")
		var spot0: Vector2i = spots[0]
		var hp: Vector2i = main.sim.home_pos
		var plant_mid := Vector2(float(spot0.x) + 1.0, float(spot0.y + 1) - 0.92) * T
		var home_mid := Vector2(float(hp.x) + 0.5, float(hp.y) + 0.3) * T
		print("VAL SEED=", seed_val, " PRIMARY_SPOTS=", spots, " HOME=", hp)

		# --- SHEET 1 (2.00x) & SHEET 2 (1.25x, 2.00x, 4.00x) ---
		for ci in range(3):
			_clear_overlay(plant_root)
			plant_root.add_child(_make_plant_node(cands[ci], spot0, false))
			for zi in range(3):
				var z: float = zooms[zi]
				main.magnify = z
				if z <= 1.4:
					main.camera = plant_mid * 0.52 + home_mid * 0.48
				elif z <= 2.1:
					main.camera = plant_mid * 0.65 + home_mid * 0.35
				else:
					main.camera = plant_mid * 0.88 + home_mid * 0.12
				main.refresh()
				await _wait_frames(3)
				var full := await _capture_viewport()
				var crop2 := full.get_region(Rect2i((1440 - s2_cw) / 2, (900 - s2_ch) / 2, s2_cw, s2_ch))
				grid2.blit_rect(crop2, Rect2i(0, 0, s2_cw, s2_ch), Vector2i((si * 3 + zi) * s2_cw, ci * s2_ch))
				if zi == 1:
					var crop1 := full.get_region(Rect2i((1440 - s1_cw) / 2, (900 - s1_ch) / 2, s1_cw, s1_ch))
					grid1.blit_rect(crop1, Rect2i(0, 0, s1_cw, s1_ch), Vector2i(ci * s1_cw, si * s1_ch))

		# --- SHEET 3: NATURAL GROUPS A, B, C ---
		var sp_g: Array = spots.slice(0, mini(3, spots.size()))
		var group_defs := [
			# Group A: Three C4b individuals (same orientation)
			[{"fn": "c4b_val.png", "fl": false}, {"fn": "c4b_val.png", "fl": false}, {"fn": "c4b_val.png", "fl": false}],
			# Group B: Mixed C0, C4, C4b individuals
			[{"fn": "c0_val.png",  "fl": false}, {"fn": "c4_val.png",  "fl": true},  {"fn": "c4b_val.png", "fl": false}],
			# Group C: Three C4b individuals with natural mirrored orientations
			[{"fn": "c4b_val.png", "fl": false}, {"fn": "c4b_val.png", "fl": true},  {"fn": "c4b_val.png", "fl": false}],
		]
		var g_zooms := [1.25, 2.00]
		for gi in range(3):
			_clear_overlay(plant_root)
			for k in range(sp_g.size()):
				plant_root.add_child(_make_plant_node(group_defs[gi][k]["fn"], sp_g[k], group_defs[gi][k]["fl"]))
			for zi in range(2):
				main.magnify = g_zooms[zi]
				if sp_g.size() >= 2:
					var p1 := Vector2(float(sp_g[1].x) + 1.0, float(sp_g[1].y + 1) - 0.90) * T
					main.camera = plant_mid * 0.42 + p1 * 0.38 + home_mid * 0.20
				else:
					main.camera = plant_mid * 0.55 + home_mid * 0.45
				main.refresh()
				await _wait_frames(3)
				var crop3 := await _capture_crop(s3_cw, s3_ch)
				grid3.blit_rect(crop3, Rect2i(0, 0, s3_cw, s3_ch), Vector2i((si * 2 + zi) * s3_cw, gi * s3_ch))

		# --- SHEET 4: TERRAIN & CONFINED CAVERN INTEGRATION ---
		var t_specs := [
			{"key": "dirt",     "mode": "dirt_open",      "row": 0, "adj": false},
			{"key": "basalt",   "mode": "basalt",         "row": 1, "adj": false},
			{"key": "confined", "mode": "confined",       "row": 2, "adj": false},
			{"key": "adjacent", "mode": "adjacent_4wide", "row": 3, "adj": true},
		]
		for ts in t_specs:
			if s4_done[ts["key"]]:
				continue
			var found := _find_spots_filtered(main.sim, 1, ts["mode"])
			if found.is_empty():
				print("  [NOTE] Seed ", seed_val, " had no spot for ", ts["key"])
				continue
			var tp: Vector2i = found[0]
			var fk: int = main.sim.cells.get(tp + Vector2i(0, 1), -1)
			print("  TERRAIN_TEST ", ts["key"], " seed=", seed_val, " pos=", tp, " floor_kind=", fk, " ceil_solid=", main.sim.cells.has(tp + Vector2i(0, -2)))
			_clear_overlay(plant_root)
			if ts["adj"]:
				plant_root.add_child(_make_plant_node("c4b_val.png", tp, false))
				plant_root.add_child(_make_plant_node("c4b_val.png", tp + Vector2i(2, 0), true))
			else:
				plant_root.add_child(_make_plant_node("c4b_val.png", tp, false))

			var t_mid := Vector2(float(tp.x) + (2.0 if ts["adj"] else 1.0), float(tp.y + 1) - 0.92) * T
			var t_zooms := [2.00, 4.00]
			for zi in range(2):
				main.magnify = t_zooms[zi]
				main.camera = t_mid
				main.refresh()
				await _wait_frames(3)
				var crop4 := await _capture_crop(s4_cw, s4_ch)
				grid4.blit_rect(crop4, Rect2i(0, 0, s4_cw, s4_ch), Vector2i(zi * s4_cw, ts["row"] * s4_ch))
			s4_done[ts["key"]] = true

		main.queue_free()
		await _wait_frames(3)

	grid1.save_png(CAP_DIR + "/val_sheet_01_raw.png")
	grid2.save_png(CAP_DIR + "/val_sheet_02_raw.png")
	grid3.save_png(CAP_DIR + "/val_sheet_03_raw.png")
	grid4.save_png(CAP_DIR + "/val_sheet_04_raw.png")
	print("CAPTURED_ALL_V78_VALIDATION=true S4_DONE=", s4_done)
	quit(0)
