extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

const BASE_DIR := "E:/App/lumen-deep/prototypes/symbiotic_plant_v72"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0

const CE_BEDS := {
	"CE1": {"cx": 0.62, "by": 0.79},
	"CE2": {"cx": 0.59, "by": 0.78},
	"CE3": {"cx": 0.57, "by": 0.69},
	"CE4": {"cx": 0.60, "by": 0.80},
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

func _make_plant_node(pid: String, tile_pos: Vector2i, tw_tiles: int, th_tiles: int, with_sleeper: bool = false) -> Node2D:
	var holder := Node2D.new()
	var path := "%s/%s.png" % [SPRITE_DIR, pid]
	var tex := _load_png_tex(path)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	var alloc_w := float(tw_tiles) * T
	var alloc_h := float(th_tiles) * T
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := minf(alloc_w / tw, alloc_h / th)
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
	var px := float(tile_pos.x) * T + alloc_w * 0.5 - draw_w * 0.5
	var py := float(tile_pos.y + 1) * T - draw_h + 1.0
	sp.position = Vector2(px, py)
	holder.add_child(sp)

	if with_sleeper and CE_BEDS.has(pid):
		var gtex := _load_png_tex(SPRITE_DIR + "/glimmer_rest_standard.png")
		var gsp := Sprite2D.new()
		gsp.texture = gtex
		gsp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		gsp.centered = false
		gsp.flip_h = true
		var g_world_h := 18.5
		var gsc := g_world_h / float(gtex.get_height())
		gsp.scale = Vector2(gsc, gsc)
		var gw := float(gtex.get_width()) * gsc
		var gh := float(gtex.get_height()) * gsc
		var bed: Dictionary = CE_BEDS[pid]
		gsp.position = Vector2(
			px + draw_w * float(bed["cx"]) - gw * 0.5,
			py + draw_h * float(bed["by"]) - gh
		)
		holder.add_child(gsp)
	return holder

func _fits_footprint(sim, p: Vector2i, tw_tiles: int, th_tiles: int) -> bool:
	for dx in range(tw_tiles):
		if not sim.cells.has(p + Vector2i(dx, 1)):
			return false
		for dy in range(th_tiles):
			if sim.cells.has(p + Vector2i(dx, -dy)):
				return false
	return true

func _find_spot(sim, tw_tiles: int, th_tiles: int) -> Vector2i:
	var hp: Vector2i = sim.home_pos
	var best_p := hp + Vector2i(2, 0)
	var best_score := -999.0
	for y in range(maxi(6, hp.y - 5), mini(Sim.H - 6, hp.y + 6)):
		for x in range(maxi(8, hp.x - 8), mini(Sim.W - 8, hp.x + 9)):
			var p := Vector2i(x, y)
			if not _fits_footprint(sim, p, tw_tiles, th_tiles):
				continue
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

func _clear_overlay(container: Node2D) -> void:
	for ch in container.get_children():
		ch.queue_free()

func _capture_seed_rows(seed_val: int, items: Array, grid: Image, col_base: int, cell_w: int, cell_h: int) -> void:
	SaveMgr.set_pending_launch("new", "", seed_val)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait_frames(5)
	main.speed = 0
	main.set_env_art_preview_mode(true, true)

	var plant_root := Node2D.new()
	plant_root.name = "SymbioticPlantV72PreviewRoot"
	plant_root.z_index = -2
	main.actors.add_child(plant_root)

	var spot1 := _find_spot(main.sim, 1, 1)
	var spot2 := _find_spot(main.sim, 2, 2)
	var hp: Vector2i = main.sim.home_pos
	print("SEED=", seed_val, " SPOT1=", spot1, " SPOT2=", spot2, " HOME=", hp)

	var zooms := [2.00, 4.00]
	for r in range(items.size()):
		var it: Dictionary = items[r]
		var pid: String = str(it["id"])
		var tw_t: int = int(it["tw"])
		var th_t: int = int(it["th"])
		var occ: bool = bool(it["occ"])
		var spot: Vector2i = spot1 if tw_t == 1 else spot2
		for zi in range(2):
			_clear_overlay(plant_root)
			plant_root.add_child(_make_plant_node(pid, spot, tw_t, th_t, occ))
			var z: float = zooms[zi]
			main.magnify = z
			var plant_mid := Vector2(float(spot.x) + float(tw_t) * 0.5, float(spot.y + 1) - float(th_t) * 0.45) * T
			var home_mid := Vector2(float(hp.x) + 0.5, float(hp.y) + 0.3) * T
			main.camera = plant_mid * 0.62 + home_mid * 0.38 if z <= 2.1 else plant_mid * 0.78 + home_mid * 0.22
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

	var cell_w := 440
	var cell_h := 270
	# 7 rows (F3, F4, F5, CE1, CE2, CE3, CE4) x 4 cols (Seed 461 2x, 4x; Seed 1024 2x, 4x)
	# For CE rows: Seed 461 shows OCCUPIED living resting habitat; Seed 1024 shows EMPTY natural state!
	var items_461 := [
		{"id": "F3",  "tw": 1, "th": 1, "occ": false},
		{"id": "F4",  "tw": 1, "th": 1, "occ": false},
		{"id": "F5",  "tw": 1, "th": 1, "occ": false},
		{"id": "CE1", "tw": 2, "th": 2, "occ": true},
		{"id": "CE2", "tw": 2, "th": 2, "occ": true},
		{"id": "CE3", "tw": 2, "th": 2, "occ": true},
		{"id": "CE4", "tw": 2, "th": 2, "occ": true},
	]
	var items_1024 := [
		{"id": "F3",  "tw": 1, "th": 1, "occ": false},
		{"id": "F4",  "tw": 1, "th": 1, "occ": false},
		{"id": "F5",  "tw": 1, "th": 1, "occ": false},
		{"id": "CE1", "tw": 2, "th": 2, "occ": false},
		{"id": "CE2", "tw": 2, "th": 2, "occ": false},
		{"id": "CE3", "tw": 2, "th": 2, "occ": false},
		{"id": "CE4", "tw": 2, "th": 2, "occ": false},
	]
	var grid := Image.create(cell_w * 4, cell_h * 7, false, Image.FORMAT_RGBA8)
	await _capture_seed_rows(461, items_461, grid, 0, cell_w, cell_h)
	await _capture_seed_rows(1024, items_1024, grid, 2, cell_w, cell_h)
	grid.save_png(CAP_DIR + "/v72_sheet_08_raw_grid.png")
	print("CAPTURED_V72_SHEET_08=true")
	quit(0)
