extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

const BASE_DIR := "E:/App/lumen-deep/prototypes/symbiotic_plant_v77"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0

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
	var alloc_h := 2.0 * T
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := alloc_h / th
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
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

func _find_spots(sim, count: int = 3) -> Array:
	var hp: Vector2i = sim.home_pos
	var candidates: Array = []
	for y in range(maxi(6, hp.y - 6), mini(Sim.H - 6, hp.y + 7)):
		for x in range(maxi(6, hp.x - 12), mini(Sim.W - 8, hp.x + 13)):
			var p := Vector2i(x, y)
			if not _fits_footprint(sim, p):
				continue
			var cx := float(p.x) + 0.5
			var dist := Vector2(cx - float(hp.x), float(p.y - hp.y)).length()
			if dist < 2.1 or dist > 11.0:
				continue
			var fk: int = sim.cells.get(p + Vector2i.DOWN, -1)
			var sc := (4.0 if fk == Sim.DIRT else 2.0) - absf(dist - 3.4) * 0.9
			candidates.append({"p": p, "sc": sc})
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
	if chosen.is_empty():
		chosen.append(hp + Vector2i(2, 0))
	return chosen

func _clear_overlay(container: Node2D) -> void:
	for ch in container.get_children():
		ch.queue_free()

func _capture_seed_block(seed_val: int, grid: Image, col_base: int, cell_w: int, cell_h: int) -> void:
	SaveMgr.set_pending_launch("new", "", seed_val)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait_frames(5)
	main.speed = 0
	main.set_env_art_preview_mode(true, true)

	var plant_root := Node2D.new()
	plant_root.name = "SymbioticPlantV77PreviewRoot"
	plant_root.z_index = -2
	main.actors.add_child(plant_root)

	var spots := _find_spots(main.sim, 3)
	var spot0: Vector2i = spots[0]
	var hp: Vector2i = main.sim.home_pos
	print("SEED=", seed_val, " SPOTS=", spots, " HOME=", hp)

	var zooms := [1.25, 2.00, 4.00]
	var row_configs := [
		[{"fn": "plant_r4b_empty.png", "spot": 0, "flip": false}],
		[{"fn": "plant_r4b_occupied_std.png", "spot": 0, "flip": false}],
		[{"fn": "plant_r4b_connected_std.png", "spot": 0, "flip": false}],
		[
			{"fn": "plant_r4b_connected_std.png", "spot": 0, "flip": false},
			{"fn": "plant_r4b_empty.png", "spot": mini(1, spots.size()-1), "flip": true},
			{"fn": "plant_r4b_connected_juv.png", "spot": mini(2, spots.size()-1), "flip": false},
		],
	]

	for r in range(4):
		for zi in range(3):
			_clear_overlay(plant_root)
			var used_spots := {}
			for item in row_configs[r]:
				var sp_idx: int = item["spot"]
				if used_spots.has(sp_idx):
					continue
				used_spots[sp_idx] = true
				plant_root.add_child(_make_plant_node(item["fn"], spots[sp_idx], item["flip"]))

			var z: float = zooms[zi]
			main.magnify = z
			var plant_mid := Vector2(float(spot0.x) + 1.0, float(spot0.y + 1) - 0.90) * T
			var home_mid := Vector2(float(hp.x) + 0.5, float(hp.y) + 0.3) * T
			if r == 3 and spots.size() >= 2 and z <= 2.1:
				var p1 := Vector2(float(spots[1].x) + 1.0, float(spots[1].y + 1) - 0.90) * T
				main.camera = plant_mid * 0.48 + p1 * 0.34 + home_mid * 0.18
			elif z <= 1.4:
				main.camera = plant_mid * 0.52 + home_mid * 0.48
			elif z <= 2.1:
				main.camera = plant_mid * 0.65 + home_mid * 0.35
			else:
				main.camera = plant_mid * 0.84 + home_mid * 0.16
			main.refresh()
			await _wait_frames(3)
			var full := await _capture_viewport()
			var crop := full.get_region(Rect2i((1440 - cell_w) / 2, (900 - cell_h) / 2, cell_w, cell_h))
			grid.blit_rect(crop, Rect2i(0, 0, cell_w, cell_h), Vector2i((col_base + zi) * cell_w, r * cell_h))

	main.queue_free()
	await _wait_frames(3)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(CAP_DIR)
	root.size = Vector2i(1440, 900)
	var cell_w := 340
	var cell_h := 240
	var grid := Image.create(cell_w * 6, cell_h * 4, false, Image.FORMAT_RGBA8)
	await _capture_seed_block(1024, grid, 0, cell_w, cell_h)
	await _capture_seed_block(461, grid, 3, cell_w, cell_h)
	grid.save_png(CAP_DIR + "/v77_sheet_08_raw_grid.png")
	print("CAPTURED_V77_SHEET_08=true")
	quit(0)
