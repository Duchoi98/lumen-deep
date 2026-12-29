extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

const BASE_DIR := "E:/App/lumen-deep/prototypes/symbiotic_plant_v78"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0
# Sprites are 756x928 (24px top headroom above the 904px = 48.0 wpx baseline)
const HEIGHT_RATIO := 928.0 / 904.0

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
	var alloc_h := 2.0 * T * HEIGHT_RATIO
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

func _find_spots(sim, count: int = 5) -> Array:
	var hp: Vector2i = sim.home_pos
	var candidates: Array = []
	for y in range(maxi(6, hp.y - 7), mini(Sim.H - 6, hp.y + 8)):
		for x in range(maxi(6, hp.x - 14), mini(Sim.W - 8, hp.x + 15)):
			var p := Vector2i(x, y)
			if not _fits_footprint(sim, p):
				continue
			var cx := float(p.x) + 0.5
			var dist := Vector2(cx - float(hp.x), float(p.y - hp.y)).length()
			if dist < 2.1 or dist > 13.5:
				continue
			var fk: int = sim.cells.get(p + Vector2i.DOWN, -1)
			var sc := (4.0 if fk == Sim.DIRT else 2.0) - absf(dist - 3.6) * 0.65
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

func _capture_sheet3(cell_w: int, cell_h: int) -> void:
	SaveMgr.set_pending_launch("new", "", 1024)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait_frames(5)
	main.speed = 0
	main.set_env_art_preview_mode(true, true)

	var plant_root := Node2D.new()
	plant_root.name = "SymbioticPlantV78Sheet3Root"
	plant_root.z_index = -2
	main.actors.add_child(plant_root)

	var spots := _find_spots(main.sim, 3)
	var spot0: Vector2i = spots[0]
	var hp: Vector2i = main.sim.home_pos
	print("V78 SHEET3 SEED=1024 SPOT0=", spot0, " HOME=", hp)

	var files := ["c0.png", "c1.png", "c2.png", "c3.png", "c4.png"]
	var zooms := [1.25, 2.00, 4.00]
	var grid := Image.create(cell_w * 3, cell_h * 5, false, Image.FORMAT_RGBA8)

	for r in range(5):
		_clear_overlay(plant_root)
		plant_root.add_child(_make_plant_node(files[r], spot0, false))
		for zi in range(3):
			var z: float = zooms[zi]
			main.magnify = z
			var plant_mid := Vector2(float(spot0.x) + 1.0, float(spot0.y + 1) - 0.92) * T
			var home_mid := Vector2(float(hp.x) + 0.5, float(hp.y) + 0.3) * T
			if z <= 1.4:
				main.camera = plant_mid * 0.52 + home_mid * 0.48
			elif z <= 2.1:
				main.camera = plant_mid * 0.65 + home_mid * 0.35
			else:
				main.camera = plant_mid * 0.88 + home_mid * 0.12
			main.refresh()
			await _wait_frames(3)
			var full := await _capture_viewport()
			var crop := full.get_region(Rect2i((1440 - cell_w) / 2, (900 - cell_h) / 2, cell_w, cell_h))
			grid.blit_rect(crop, Rect2i(0, 0, cell_w, cell_h), Vector2i(zi * cell_w, r * cell_h))

	grid.save_png(CAP_DIR + "/v78_sheet_03_raw_grid.png")
	main.queue_free()
	await _wait_frames(3)
	print("CAPTURED_V78_SHEET_03=true")

func _capture_sheet4(cell_w: int, cell_h: int) -> void:
	# 2 rows (C1 strongest restrained, C4 strongest translucent) x 4 cols:
	# Col 0: Seed 1024 1.25x wide group, Col 1: Seed 1024 2.0x mid group
	# Col 2: Seed 461 1.25x wide group,  Col 3: Seed 461 2.0x mid group
	var grid := Image.create(cell_w * 4, cell_h * 2, false, Image.FORMAT_RGBA8)
	var seeds := [1024, 461]
	var cands := ["c1.png", "c4.png"]
	var zooms := [1.25, 2.00]

	for si in range(2):
		SaveMgr.set_pending_launch("new", "", seeds[si])
		var main: Node = load("res://main.tscn").instantiate()
		root.add_child(main)
		await _wait_frames(5)
		main.speed = 0
		main.set_env_art_preview_mode(true, true)

		var plant_root := Node2D.new()
		plant_root.name = "SymbioticPlantV78Sheet4Root"
		plant_root.z_index = -2
		main.actors.add_child(plant_root)

		var spots := _find_spots(main.sim, 5)
		var hp: Vector2i = main.sim.home_pos
		print("V78 SHEET4 SEED=", seeds[si], " SPOTS=", spots, " HOME=", hp)

		for ri in range(2):
			_clear_overlay(plant_root)
			for i in range(spots.size()):
				var flip := (i % 2 == 1)
				plant_root.add_child(_make_plant_node(cands[ri], spots[i], flip))

			for zi in range(2):
				var z: float = zooms[zi]
				main.magnify = z
				var p0 := Vector2(float(spots[0].x) + 1.0, float(spots[0].y + 1) - 0.90) * T
				var home_mid := Vector2(float(hp.x) + 0.5, float(hp.y) + 0.3) * T
				if spots.size() >= 2:
					var p1 := Vector2(float(spots[1].x) + 1.0, float(spots[1].y + 1) - 0.90) * T
					main.camera = p0 * 0.42 + p1 * 0.38 + home_mid * 0.20
				else:
					main.camera = p0 * 0.55 + home_mid * 0.45
				main.refresh()
				await _wait_frames(3)
				var full := await _capture_viewport()
				var crop := full.get_region(Rect2i((1440 - cell_w) / 2, (900 - cell_h) / 2, cell_w, cell_h))
				grid.blit_rect(crop, Rect2i(0, 0, cell_w, cell_h), Vector2i((si * 2 + zi) * cell_w, ri * cell_h))

		main.queue_free()
		await _wait_frames(3)

	grid.save_png(CAP_DIR + "/v78_sheet_04_raw_grid.png")
	print("CAPTURED_V78_SHEET_04=true")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(CAP_DIR)
	root.size = Vector2i(1440, 900)
	await _capture_sheet3(460, 260)
	await _capture_sheet4(520, 340)
	quit(0)
