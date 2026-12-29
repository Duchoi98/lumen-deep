extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

const BASE_DIR := "E:/App/lumen-deep/prototypes/symbiotic_plant_v71"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0

const CANDIDATES := [
	{"id": "B1", "tw": 1, "th": 1},
	{"id": "B2", "tw": 1, "th": 1},
	{"id": "B3", "tw": 1, "th": 1},
	{"id": "F1", "tw": 1, "th": 2},
	{"id": "F2", "tw": 1, "th": 2},
	{"id": "C1", "tw": 2, "th": 2},
	{"id": "C2", "tw": 2, "th": 2},
	{"id": "E1", "tw": 2, "th": 2},
	{"id": "E2", "tw": 2, "th": 2},
	{"id": "E3", "tw": 2, "th": 2},
]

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

func _make_plant_sprite(pid: String, tile_pos: Vector2i, tw_tiles: int, th_tiles: int, flip_h: bool = false) -> Sprite2D:
	var path := "%s/%s.png" % [SPRITE_DIR, pid]
	var tex := _load_png_tex(path)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	sp.flip_h = flip_h
	var alloc_w := float(tw_tiles) * T
	var alloc_h := float(th_tiles) * T
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	# Exact full-silhouette containment inside allocated tile footprint
	var sc := minf(alloc_w / tw, alloc_h / th)
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
	sp.position = Vector2(
		float(tile_pos.x) * T + alloc_w * 0.5 - draw_w * 0.5,
		float(tile_pos.y + 1) * T - draw_h + 1.0
	)
	return sp

func _fits_footprint(sim, p: Vector2i, tw_tiles: int, th_tiles: int) -> bool:
	for dx in range(tw_tiles):
		# Ground must exist directly below every supporting tile
		if not sim.cells.has(p + Vector2i(dx, 1)):
			return false
		# All occupied air cells must be empty
		for dy in range(th_tiles):
			if sim.cells.has(p + Vector2i(dx, -dy)):
				return false
	return true

func _find_spot_for_footprint(sim, tw_tiles: int, th_tiles: int) -> Vector2i:
	var hp: Vector2i = sim.home_pos
	var best_p := hp + Vector2i(2, 0)
	var best_score := -999.0
	for y in range(maxi(6, hp.y - 5), mini(Sim.H - 6, hp.y + 6)):
		for x in range(maxi(8, hp.x - 8), mini(Sim.W - 8, hp.x + 9)):
			var p := Vector2i(x, y)
			if not _fits_footprint(sim, p, tw_tiles, th_tiles):
				continue
			# Extra margin so it's not jammed on top of home_pos Glimmers
			var cx := float(p.x) + float(tw_tiles) * 0.5 - 0.5
			var dist := Vector2(cx - float(hp.x), float(p.y - hp.y)).length()
			if dist < (1.6 if tw_tiles == 1 else 2.1) or dist > 6.5:
				continue
			var fk: int = sim.cells.get(p + Vector2i.DOWN, -1)
			var sc := (4.0 if fk == Sim.DIRT else 2.0) - absf(dist - (2.4 if tw_tiles == 1 else 3.0)) * 1.1
			if sc > best_score:
				best_score = sc
				best_p = p
	return best_p

func _find_wide_spots(sim, specs: Array) -> Array[Vector2i]:
	var hp: Vector2i = sim.home_pos
	var chosen: Array[Vector2i] = []
	for sp_item in specs:
		var tw_tiles: int = int(sp_item["tw"])
		var th_tiles: int = int(sp_item["th"])
		var best_p := Vector2i(-1, -1)
		var best_score := -999.0
		for y in range(maxi(6, hp.y - 8), mini(Sim.H - 6, hp.y + 9)):
			for x in range(maxi(8, hp.x - 14), mini(Sim.W - 8, hp.x + 15)):
				var p := Vector2i(x, y)
				if not _fits_footprint(sim, p, tw_tiles, th_tiles):
					continue
				var dist_home := Vector2(float(p.x - hp.x), float(p.y - hp.y)).length()
				if dist_home < 1.8 or dist_home > 13.0:
					continue
				var too_close := false
				for ex in chosen:
					if Vector2(p - ex).length() < 4.0:
						too_close = true
						break
				if too_close:
					continue
				var fk: int = sim.cells.get(p + Vector2i.DOWN, -1)
				var sc := (3.5 if fk == Sim.DIRT else 2.2) - absf(dist_home - 6.0) * 0.14
				if sc > best_score:
					best_score = sc
					best_p = p
		chosen.append(best_p)
	return chosen

func _clear_overlay(container: Node2D) -> void:
	for ch in container.get_children():
		ch.queue_free()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(CAP_DIR)
	root.size = Vector2i(1440, 900)

	# 1. Seed 461: Sheet 6 (all 10 candidates at 2x and 4x) + Wide Seed 461
	SaveMgr.set_pending_launch("new", "", 461)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait_frames(5)
	main.speed = 0
	main.set_env_art_preview_mode(true, true)

	var plant_root := Node2D.new()
	plant_root.name = "SymbioticPlantV71PreviewRoot"
	plant_root.z_index = -2
	main.actors.add_child(plant_root)

	var spot_1x1 := _find_spot_for_footprint(main.sim, 1, 1)
	var spot_1x2 := _find_spot_for_footprint(main.sim, 1, 2)
	var spot_2x2 := _find_spot_for_footprint(main.sim, 2, 2)
	var hp: Vector2i = main.sim.home_pos
	print("SPOTS_461 1x1=", spot_1x1, " 1x2=", spot_1x2, " 2x2=", spot_2x2, " HOME=", hp)

	var cell_w := 440
	var cell_h := 280
	# 5 rows x 4 cols: left 2 cols = candidates 0..4 (2x, 4x), right 2 cols = candidates 5..9 (2x, 4x)
	var grid := Image.create(cell_w * 4, cell_h * 5, false, Image.FORMAT_RGBA8)

	for i in range(CANDIDATES.size()):
		var cinfo: Dictionary = CANDIDATES[i]
		var pid: String = str(cinfo["id"])
		var tw_t: int = int(cinfo["tw"])
		var th_t: int = int(cinfo["th"])
		var spot: Vector2i = spot_1x1 if (tw_t == 1 and th_t == 1) else (spot_1x2 if tw_t == 1 else spot_2x2)
		var row := i % 5
		var col_base := 0 if i < 5 else 2

		var zooms := [2.00, 4.00]
		for zi in range(2):
			_clear_overlay(plant_root)
			var sp := _make_plant_sprite(pid, spot, tw_t, th_t, false)
			plant_root.add_child(sp)

			var z: float = zooms[zi]
			main.magnify = z
			var plant_mid := Vector2(float(spot.x) + float(tw_t) * 0.5, float(spot.y + 1) - float(th_t) * 0.45) * T
			var home_mid := Vector2(float(hp.x) + 0.5, float(hp.y) + 0.3) * T
			main.camera = plant_mid * 0.62 + home_mid * 0.38 if z <= 2.1 else plant_mid * 0.78 + home_mid * 0.22
			main.refresh()
			await _wait_frames(3)
			var full := await _capture_viewport()
			var crop := full.get_region(Rect2i((1440 - cell_w) / 2, (900 - cell_h) / 2, cell_w, cell_h))
			grid.blit_rect(crop, Rect2i(0, 0, cell_w, cell_h), Vector2i((col_base + zi) * cell_w, row * cell_h))

	grid.save_png(CAP_DIR + "/v71_sheet_06_raw_grid.png")

	# Wide Ecosystem Seed 461 (compact 1x1 & 1x2 + larger 2x2 together!)
	var wide_roster := [
		{"id": "B2", "tw": 1, "th": 1, "flip": false},
		{"id": "E1", "tw": 2, "th": 2, "flip": false},
		{"id": "F1", "tw": 1, "th": 2, "flip": false},
		{"id": "C1", "tw": 2, "th": 2, "flip": false},
		{"id": "B1", "tw": 1, "th": 1, "flip": true},
		{"id": "E3", "tw": 2, "th": 2, "flip": false},
		{"id": "F2", "tw": 1, "th": 2, "flip": true},
	]
	_clear_overlay(plant_root)
	var spots461 := _find_wide_spots(main.sim, wide_roster)
	for i in range(wide_roster.size()):
		if spots461[i].x >= 0:
			var wr: Dictionary = wide_roster[i]
			plant_root.add_child(_make_plant_sprite(str(wr["id"]), spots461[i], int(wr["tw"]), int(wr["th"]), bool(wr["flip"])))
	main.magnify = 1.80
	main.camera = Vector2(hp) * T + Vector2(12, -16)
	main.refresh()
	await _wait_frames(4)
	var w461 := (await _capture_viewport()).get_region(Rect2i((1440 - 1280) / 2, (900 - 580) / 2, 1280, 580))
	w461.save_png(CAP_DIR + "/v71_wide_seed461.png")

	main.queue_free()
	await _wait_frames(3)

	# 2. Seed 1024: Wide Ecosystem Seed 1024
	SaveMgr.set_pending_launch("new", "", 1024)
	var main2: Node = load("res://main.tscn").instantiate()
	root.add_child(main2)
	await _wait_frames(5)
	main2.speed = 0
	main2.set_env_art_preview_mode(true, true)
	var pr2 := Node2D.new()
	pr2.name = "SymbioticPlantV71PreviewRoot2"
	pr2.z_index = -2
	main2.actors.add_child(pr2)

	var wide_roster2 := [
		{"id": "B3", "tw": 1, "th": 1, "flip": false},
		{"id": "E2", "tw": 2, "th": 2, "flip": false},
		{"id": "F2", "tw": 1, "th": 2, "flip": false},
		{"id": "C2", "tw": 2, "th": 2, "flip": false},
		{"id": "B2", "tw": 1, "th": 1, "flip": true},
		{"id": "E1", "tw": 2, "th": 2, "flip": true},
		{"id": "F1", "tw": 1, "th": 2, "flip": false},
	]
	var spots1024 := _find_wide_spots(main2.sim, wide_roster2)
	for i in range(wide_roster2.size()):
		if spots1024[i].x >= 0:
			var wr: Dictionary = wide_roster2[i]
			pr2.add_child(_make_plant_sprite(str(wr["id"]), spots1024[i], int(wr["tw"]), int(wr["th"]), bool(wr["flip"])))
	var hp2: Vector2i = main2.sim.home_pos
	main2.magnify = 1.80
	main2.camera = Vector2(hp2) * T + Vector2(12, -16)
	main2.refresh()
	await _wait_frames(4)
	var w1024 := (await _capture_viewport()).get_region(Rect2i((1440 - 1280) / 2, (900 - 580) / 2, 1280, 580))
	w1024.save_png(CAP_DIR + "/v71_wide_seed1024.png")

	print("CAPTURED_V71_SHEETS_6_8=true")
	quit(0)
