extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

const BASE_DIR := "E:/App/lumen-deep/prototypes/symbiotic_plant_v6_1"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0

const CONCEPTS := ["a", "b", "c", "d", "e"]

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

func _make_plant_sprite(code: String, tile_pos: Vector2i, tile_rows: int) -> Sprite2D:
	var path := "%s/%s.png" % [SPRITE_DIR, code]
	var tex := _load_png_tex(path)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	var target_w := 1.0 * T
	var target_h := float(tile_rows) * T
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := minf(target_w / tw, target_h / th)
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
	# Root base cleanly into floor (+1.5px) so it sits naturally on Glowmoss & dirt
	sp.position = Vector2(
		float(tile_pos.x) * T + T * 0.5 - draw_w * 0.5,
		float(tile_pos.y + 1) * T - draw_h + 1.5
	)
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
			var dist := Vector2(p - hp).length()
			if dist < 1.2 or dist > 4.5:
				continue
			var fk: int = sim.cells.get(p + Vector2i.DOWN, -1)
			var sc := (4.0 if fk == Sim.DIRT else 1.5) - absf(dist - 2.0) * 1.2
			if sc > best_score:
				best_score = sc
				best_p = p
	print("START_SPOT=", best_p, " HOME=", hp)
	return best_p

func _clear_overlay(container: Node2D) -> void:
	for ch in container.get_children():
		ch.queue_free()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(CAP_DIR)
	root.size = Vector2i(1440, 900)

	SaveMgr.set_pending_launch("new", "", 461)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait_frames(5)

	main.speed = 0
	main.set_env_art_preview_mode(true, true)

	var plant_root := Node2D.new()
	plant_root.name = "SymbioticPlantV61PreviewRoot"
	plant_root.z_index = -2
	main.actors.add_child(plant_root)

	var spot := _find_starting_spot(main.sim)
	var hp: Vector2i = main.sim.home_pos

	# 5 rows (A-E) x 4 cols:
	# Col 0: 1x1 @ 2.00x | Col 1: 1x1 @ 4.00x | Col 2: 1x2 @ 2.00x | Col 3: 1x2 @ 4.00x
	var cell_w := 480
	var cell_h := 300
	var grid := Image.create(cell_w * 4, cell_h * 5, false, Image.FORMAT_RGBA8)

	var configs := [
		{"suffix": "1", "rows": 1, "zoom": 2.00},
		{"suffix": "1", "rows": 1, "zoom": 4.00},
		{"suffix": "2", "rows": 2, "zoom": 2.00},
		{"suffix": "2", "rows": 2, "zoom": 4.00},
	]

	for r in range(5):
		var cid: String = CONCEPTS[r]
		for c in range(4):
			var cfg: Dictionary = configs[c]
			_clear_overlay(plant_root)
			var code: String = cid + str(cfg["suffix"])
			var sp := _make_plant_sprite(code, spot, int(cfg["rows"]))
			plant_root.add_child(sp)

			var z: float = float(cfg["zoom"])
			main.magnify = z
			# Frame both the plant and the nearby V4 Glimmers nicely
			var mid_world: Vector2
			if z <= 2.1:
				mid_world = (Vector2(spot) * 0.6 + Vector2(hp) * 0.4) * T + Vector2(12, -8)
			else:
				mid_world = (Vector2(spot) * 0.72 + Vector2(hp) * 0.28) * T + Vector2(12, -10 if int(cfg["rows"]) == 2 else -4)
			main.camera = mid_world
			main.refresh()
			await _wait_frames(3)
			var full := await _capture_viewport()
			var crop := full.get_region(Rect2i((1440 - cell_w) / 2, (900 - cell_h) / 2, cell_w, cell_h))
			grid.blit_rect(crop, Rect2i(0, 0, cell_w, cell_h), Vector2i(c * cell_w, r * cell_h))

	grid.save_png(CAP_DIR + "/sheet_07_raw_grid.png")
	print("CAPTURED_SHEET_07=true")
	quit(0)
