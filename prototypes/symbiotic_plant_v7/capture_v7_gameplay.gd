extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

const BASE_DIR := "E:/App/lumen-deep/prototypes/symbiotic_plant_v7"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0

const PLANTS := [
	{"id": "A", "world_h": 48.0},
	{"id": "B", "world_h": 30.0},
	{"id": "C", "world_h": 46.0},
	{"id": "D", "world_h": 48.0},
	{"id": "E", "world_h": 28.0},
	{"id": "F", "world_h": 48.0},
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

func _make_plant_sprite(pid: String, tile_pos: Vector2i, world_h: float, flip_h: bool = false) -> Sprite2D:
	var path := "%s/plant_%s.png" % [SPRITE_DIR, pid]
	var tex := _load_png_tex(path)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	sp.flip_h = flip_h
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := world_h / th
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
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
			var sc := (4.0 if fk == Sim.DIRT else 1.5) - absf(dist - 2.2) * 1.1
			if sc > best_score:
				best_score = sc
				best_p = p
	print("START_SPOT=", best_p, " HOME=", hp)
	return best_p

func _find_wide_spots(sim, count: int) -> Array[Vector2i]:
	var hp: Vector2i = sim.home_pos
	var cands: Array[Dictionary] = []
	for y in range(maxi(6, hp.y - 8), mini(Sim.H - 6, hp.y + 9)):
		for x in range(maxi(8, hp.x - 14), mini(Sim.W - 8, hp.x + 15)):
			var p := Vector2i(x, y)
			if sim.cells.has(p) or not sim.cells.has(p + Vector2i.DOWN):
				continue
			if sim.cells.has(p + Vector2i.UP) or sim.cells.has(p + Vector2i(0, -2)):
				continue
			if not (sim.cells.has(p + Vector2i(-1, 1)) and sim.cells.has(p + Vector2i(1, 1))):
				continue
			var dist := Vector2(p - hp).length()
			if dist < 1.4 or dist > 13.0:
				continue
			var fk: int = sim.cells.get(p + Vector2i.DOWN, -1)
			var sc := (3.5 if fk == Sim.DIRT else 2.2) - absf(dist - 6.0) * 0.15
			cands.append({"p": p, "sc": sc})
	cands.sort_custom(func(a, b): return a["sc"] > b["sc"])
	var chosen: Array[Vector2i] = []
	for c in cands:
		var p: Vector2i = c["p"]
		var ok := true
		for ex in chosen:
			if Vector2(p - ex).length() < 4.2:
				ok = false
				break
		if ok:
			chosen.append(p)
			if chosen.size() >= count:
				break
	print("WIDE_SPOTS=", chosen)
	return chosen

func _clear_overlay(container: Node2D) -> void:
	for ch in container.get_children():
		ch.queue_free()

func _capture_seed_into_grid(seed_val: int, col_offset: int, grid: Image, cell_w: int, cell_h: int, wide_out: String) -> void:
	SaveMgr.set_pending_launch("new", "", seed_val)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait_frames(5)

	main.speed = 0
	main.set_env_art_preview_mode(true, true)

	var plant_root := Node2D.new()
	plant_root.name = "SymbioticPlantV7PreviewRoot"
	plant_root.z_index = -2
	main.actors.add_child(plant_root)

	var spot := _find_starting_spot(main.sim)
	var hp: Vector2i = main.sim.home_pos

	var zooms := [2.00, 4.00]
	for r in range(PLANTS.size()):
		var pinfo: Dictionary = PLANTS[r]
		var pid: String = str(pinfo["id"])
		var wh: float = float(pinfo["world_h"])
		for zi in range(zooms.size()):
			_clear_overlay(plant_root)
			var sp := _make_plant_sprite(pid, spot, wh, false)
			plant_root.add_child(sp)

			var z: float = zooms[zi]
			main.magnify = z
			var mid_world: Vector2
			if z <= 2.1:
				mid_world = (Vector2(spot) * 0.58 + Vector2(hp) * 0.42) * T + Vector2(12, -10)
			else:
				mid_world = (Vector2(spot) * 0.72 + Vector2(hp) * 0.28) * T + Vector2(12, -12 if wh > 36.0 else -5)
			main.camera = mid_world
			main.refresh()
			await _wait_frames(3)
			var full := await _capture_viewport()
			var crop := full.get_region(Rect2i((1440 - cell_w) / 2, (900 - cell_h) / 2, cell_w, cell_h))
			grid.blit_rect(crop, Rect2i(0, 0, cell_w, cell_h), Vector2i((col_offset + zi) * cell_w, r * cell_h))

	# Wide ecosystem composition for Sheet 6
	_clear_overlay(plant_root)
	var wide_spots := _find_wide_spots(main.sim, 6)
	# Distribute strongest diverse species naturally across cavern ledges
	var wide_roster := [
		{"id": "A", "world_h": 48.0, "flip": false},
		{"id": "B", "world_h": 30.0, "flip": false},
		{"id": "D", "world_h": 48.0, "flip": true},
		{"id": "F", "world_h": 48.0, "flip": false},
		{"id": "E", "world_h": 28.0, "flip": false},
		{"id": "C", "world_h": 46.0, "flip": false},
	]
	for i in range(mini(wide_spots.size(), wide_roster.size())):
		var wr: Dictionary = wide_roster[i]
		var sp := _make_plant_sprite(str(wr["id"]), wide_spots[i], float(wr["world_h"]), bool(wr["flip"]))
		plant_root.add_child(sp)

	main.magnify = 1.80
	main.camera = Vector2(hp) * T + Vector2(12, -16)
	main.refresh()
	await _wait_frames(4)
	var wfull := await _capture_viewport()
	var wcrop := wfull.get_region(Rect2i((1440 - 1280) / 2, (900 - 580) / 2, 1280, 580))
	wcrop.save_png(wide_out)

	main.queue_free()
	await _wait_frames(3)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(CAP_DIR)
	root.size = Vector2i(1440, 900)

	var cell_w := 460
	var cell_h := 290
	var grid := Image.create(cell_w * 4, cell_h * PLANTS.size(), false, Image.FORMAT_RGBA8)

	await _capture_seed_into_grid(461, 0, grid, cell_w, cell_h, CAP_DIR + "/v7_wide_seed461.png")
	await _capture_seed_into_grid(1024, 2, grid, cell_w, cell_h, CAP_DIR + "/v7_wide_seed1024.png")

	grid.save_png(CAP_DIR + "/v7_sheet_05_raw_grid.png")
	print("CAPTURED_V7_SHEETS_5_6=true")
	quit(0)
