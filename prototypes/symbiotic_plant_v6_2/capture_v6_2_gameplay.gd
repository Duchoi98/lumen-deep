extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

const BASE_DIR := "E:/App/lumen-deep/prototypes/symbiotic_plant_v6_2"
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

func _make_sprite_bottom_center(fname: String, world_pos: Vector2, target_h: float, z_idx: int, flip_h: bool = false) -> Sprite2D:
	var tex := _load_png_tex("%s/%s" % [SPRITE_DIR, fname])
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	sp.flip_h = flip_h
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := target_h / th
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
	sp.position = Vector2(world_pos.x - draw_w * 0.5, world_pos.y - draw_h + 1.5)
	sp.z_index = z_idx
	return sp

func _find_starting_spot(sim) -> Vector2i:
	var hp: Vector2i = sim.home_pos
	var best_p := hp + Vector2i(2, 0)
	var best_score := -999.0
	for y in range(maxi(6, hp.y - 4), mini(Sim.H - 6, hp.y + 5)):
		for x in range(maxi(10, hp.x - 6), mini(Sim.W - 10, hp.x + 7)):
			var p := Vector2i(x, y)
			if sim.cells.has(p) or not sim.cells.has(p + Vector2i.DOWN):
				continue
			if sim.cells.has(p + Vector2i.UP) or sim.cells.has(p + Vector2i(0, -2)):
				continue
			if not (sim.cells.has(p + Vector2i(-1, 1)) and sim.cells.has(p + Vector2i(1, 1))):
				continue
			if sim.cells.has(p + Vector2i(1, 0)):
				continue
			var dist := Vector2(p - hp).length()
			if dist < 1.2 or dist > 5.0:
				continue
			var fk: int = sim.cells.get(p + Vector2i.DOWN, -1)
			var sc := (4.0 if fk == Sim.DIRT else 1.5) - absf(dist - 2.2) * 1.2
			if sc > best_score:
				best_score = sc
				best_p = p
	return best_p

func _clear_overlay(container: Node2D) -> void:
	for ch in container.get_children():
		ch.queue_free()

func _capture_seed_rows(seed_val: int, rows_cfg: Array, grid: Image, row_offset: int) -> void:
	SaveMgr.set_pending_launch("new", "", seed_val)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait_frames(6)

	main.speed = 0
	main.set_env_art_preview_mode(true, true)
	# Hide HUD layers cleanly
	for ch in main.get_children():
		if ch is CanvasLayer:
			ch.visible = false

	var plant_root := Node2D.new()
	plant_root.name = "SymbioticPlantV62PreviewRoot"
	main.actors.add_child(plant_root)

	var spot := _find_starting_spot(main.sim)
	var hp: Vector2i = main.sim.home_pos
	print("SEED=", seed_val, " SPOT=", spot, " HOME=", hp)

	var cell_w := 480
	var cell_h := 300
	var ground_y := float(spot.y + 1) * T
	var plant_x := float(spot.x) * T + T * 0.5

	for r in range(rows_cfg.size()):
		var cfg: Dictionary = rows_cfg[r]
		var target_h: float = float(cfg["rows"]) * T

		# Cols 0 & 1: Unoccupied (idle plant @ 2.00x and 4.00x)
		_clear_overlay(plant_root)
		var sp_idle := _make_sprite_bottom_center(cfg["idle"], Vector2(plant_x, ground_y), target_h, -2, false)
		plant_root.add_child(sp_idle)

		for zi in range(2):
			var z: float = 2.00 if zi == 0 else 4.00
			main.magnify = z
			var mid_world: Vector2 = (Vector2(spot) * 0.62 + Vector2(hp) * 0.38) * T + Vector2(12, -10 if int(cfg["rows"]) == 2 else -4)
			main.cam_pos = mid_world
			if main.has_method("_apply_cam"):
				main._apply_cam()
			await _wait_frames(3)
			var vp_img := await _capture_viewport()
			var vw := vp_img.get_width()
			var vh := vp_img.get_height()
			var rect := Rect2i((vw - cell_w) / 2, (vh - cell_h) / 2, cell_w, cell_h)
			grid.blit_rect(vp_img, rect, Vector2i(zi * cell_w, (row_offset + r) * cell_h))

		# Cols 2 & 3: Occupied (open-sheath plant + resting Standard Glimmer V4 @ 2.00x and 4.00x)
		_clear_overlay(plant_root)
		var sp_open := _make_sprite_bottom_center(cfg["open"], Vector2(plant_x, ground_y), target_h, -2, false)
		plant_root.add_child(sp_open)
		var sp_glim := _make_sprite_bottom_center("glimmer_rest_standard_1open.png", Vector2(plant_x + 25.0, ground_y), 20.0, -1, false)
		plant_root.add_child(sp_glim)

		for zi in range(2):
			var z: float = 2.00 if zi == 0 else 4.00
			main.magnify = z
			var mid_world: Vector2 = Vector2(plant_x + 10.0, ground_y - (18.0 if int(cfg["rows"]) == 2 else 10.0))
			main.cam_pos = mid_world
			if main.has_method("_apply_cam"):
				main._apply_cam()
			await _wait_frames(3)
			var vp_img := await _capture_viewport()
			var vw := vp_img.get_width()
			var vh := vp_img.get_height()
			var rect := Rect2i((vw - cell_w) / 2, (vh - cell_h) / 2, cell_w, cell_h)
			grid.blit_rect(vp_img, rect, Vector2i((2 + zi) * cell_w, (row_offset + r) * cell_h))

	main.queue_free()
	await _wait_frames(3)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(CAP_DIR)
	root.size = Vector2i(1440, 900)

	var grid := Image.create(480 * 4, 300 * 4, false, Image.FORMAT_RGBA8)
	await _capture_seed_rows(461, [
		{"idle": "a1.png", "open": "a1_open_r.png", "rows": 1},
		{"idle": "a2.png", "open": "a2_open_r.png", "rows": 2},
	], grid, 0)

	await _capture_seed_rows(1024, [
		{"idle": "e1.png", "open": "e1_open_r.png", "rows": 1},
		{"idle": "b1.png", "open": "b1_open_r.png", "rows": 1},
	], grid, 2)

	var out_path := CAP_DIR + "/sheet_08_raw_grid.png"
	grid.save_png(out_path)
	print("CAPTURED_SHEET_08=true PATH=", out_path)
	quit(0)
