extends SceneTree

const MainScene = preload("res://main.tscn")
const Sim = preload("res://colony.gd")

const BASE_DIR := "res://prototypes/nutrient_exchange_organism_v3"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0


func _initialize() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await process_frame


func _load_tex(filename: String) -> ImageTexture:
	var abs_p: String = ProjectSettings.globalize_path(SPRITE_DIR + "/" + filename)
	var img := Image.new()
	var err := img.load(abs_p)
	assert(err == OK, "Failed to load " + abs_p)
	return ImageTexture.create_from_image(img)


func _save_viewport(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var abs_p: String = ProjectSettings.globalize_path(CAP_DIR + "/" + filename)
	var err := img.save_png(abs_p)
	print("SAVED %s (%dx%d) err=%d" % [filename, img.get_width(), img.get_height(), err])


func _is_solid(sim, p: Vector2i) -> bool:
	return sim.cells.has(p)


func _find_ground_y(sim, x: int, start_y: int) -> int:
	var y := start_y
	while y < Sim.H - 2 and not _is_solid(sim, Vector2i(x, y + 1)):
		y += 1
	return y


func _find_ceiling_y(sim, x: int, start_y: int) -> int:
	var y := start_y
	while y > 1 and not _is_solid(sim, Vector2i(x, y - 1)):
		y -= 1
	return y


func _place_ground_sprite(parent: Node2D, filename: String, tile_x: float, floor_y: int, height_tiles: float, flip_h: bool = false) -> Sprite2D:
	var tex: ImageTexture = _load_tex(filename)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	sp.flip_h = flip_h
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := (height_tiles * T) / th
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
	sp.position = Vector2(tile_x * T + T * 0.5 - draw_w * 0.5, float(floor_y + 1) * T - draw_h + 3.0)
	parent.add_child(sp)
	return sp


func _place_ceiling_sprite(parent: Node2D, filename: String, tile_x: float, ceil_y: int, height_tiles: float, flip_h: bool = false) -> Sprite2D:
	var tex: ImageTexture = _load_tex(filename)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	sp.flip_h = flip_h
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := (height_tiles * T) / th
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	sp.position = Vector2(tile_x * T + T * 0.5 - draw_w * 0.5, float(ceil_y) * T - 5.0)
	parent.add_child(sp)
	return sp


func _place_wall_sprite(parent: Node2D, filename: String, wall_tile_x: int, mid_y: float, height_tiles: float, on_left_wall: bool) -> Sprite2D:
	var tex: ImageTexture = _load_tex(filename)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	# Our wall adaptation sprite naturally attaches on its left side and arches rightward
	sp.flip_h = not on_left_wall
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := (height_tiles * T) / th
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
	var x_pos := float(wall_tile_x) * T - 5.0 if on_left_wall else float(wall_tile_x + 1) * T - draw_w + 5.0
	sp.position = Vector2(x_pos, mid_y * T - draw_h * 0.45)
	parent.add_child(sp)
	return sp


func _find_open_chambers(sim, hp: Vector2i) -> Array:
	# Scan open air pockets with solid floor and solid ceiling within reasonable distance of home
	var pockets: Array = []
	for x in range(maxi(4, hp.x - 28), mini(Sim.W - 5, hp.x + 29)):
		for y in range(maxi(4, hp.y - 16), mini(Sim.H - 5, hp.y + 16)):
			var p := Vector2i(x, y)
			if _is_solid(sim, p):
				continue
			if not _is_solid(sim, p + Vector2i.DOWN):
				continue
			# Measure headroom & width
			var cy := _find_ceiling_y(sim, x, y)
			var headroom := y - cy + 1
			if headroom < 3:
				continue
			# Count contiguous walkable floor left/right
			var lx := x
			while lx > 2 and not _is_solid(sim, Vector2i(lx - 1, y)) and _is_solid(sim, Vector2i(lx - 1, y + 1)):
				lx -= 1
			var rx := x
			while rx < Sim.W - 3 and not _is_solid(sim, Vector2i(rx + 1, y)) and _is_solid(sim, Vector2i(rx + 1, y + 1)):
				rx += 1
			var span := rx - lx + 1
			var dist := Vector2(p - hp).length()
			if dist >= 7.0 and span >= 4:
				pockets.append({"x": (lx + rx) / 2, "y": y, "ceil_y": cy, "headroom": headroom, "span": span, "dist": dist, "lx": lx, "rx": rx})
	# Deduplicate pockets that are within 5 tiles of each other, preferring larger span * headroom
	pockets.sort_custom(func(a, b): return (a["span"] * a["headroom"]) > (b["span"] * b["headroom"]))
	var unique: Array = []
	for pk in pockets:
		var ok := true
		for u in unique:
			if abs(pk["x"] - u["x"]) < 6 and abs(pk["y"] - u["y"]) < 4:
				ok = false
				break
		if ok:
			unique.append(pk)
			if unique.size() >= 6:
				break
	return unique


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAP_DIR))
	root.size = Vector2i(1440, 900)

	var main = MainScene.instantiate()
	root.add_child(main)
	await _wait_frames(4)

	main.restart()
	main.speed = 0
	main.hud.visible = false
	await _wait_frames(3)

	var sim = main.sim
	var hp: Vector2i = sim.home_pos
	var ground_y := _find_ground_y(sim, hp.x, hp.y)
	var ceil_y := _find_ceiling_y(sim, hp.x, ground_y)
	print("HOME=%s ground_y=%d ceil_y=%d headroom=%d" % [str(hp), ground_y, ceil_y, ground_y - ceil_y + 1])

	var pockets := _find_open_chambers(sim, hp)
	for i in range(pockets.size()):
		print("POCKET[%d]=%s" % [i, str(pockets[i])])

	var proto_root := Node2D.new()
	proto_root.name = "ProtoOrganismV3"
	proto_root.z_index = -2
	main.actors.add_child(proto_root)

	# =========================================================================
	# PASS 1: STARTING HABITAT (SHEET 9) + 4-ZOOM SCALE COMPARISON (SHEET 8)
	# Place Stage 3 Established in the starting cavern right alongside the 3 V4 Glimmers
	# =========================================================================
	var s3_x := float(hp.x + 1)
	var s3_y := _find_ground_y(sim, hp.x + 1, hp.y)
	var s3_sp := _place_ground_sprite(proto_root, "stage_3_established.png", s3_x, s3_y, 3.65)
	var s3_focus := s3_sp.position + Vector2(s3_sp.texture.get_width() * s3_sp.scale.x * 0.5, s3_sp.texture.get_height() * s3_sp.scale.y * 0.56)

	# Sheet 8 — 4 Gameplay Zoom Levels (1.25x, 2.00x, 3.00x, 4.00x)
	for z_cfg in [
		{"zoom": 1.25, "file": "sheet8_zoom_125.png"},
		{"zoom": 2.00, "file": "sheet8_zoom_200.png"},
		{"zoom": 3.00, "file": "sheet8_zoom_300.png"},
		{"zoom": 4.00, "file": "sheet8_zoom_400.png"},
	]:
		main.magnify = z_cfg["zoom"]
		main.camera = s3_focus
		main.refresh()
		await _wait_frames(4)
		await _save_viewport(z_cfg["file"])

	# Sheet 9 — Starting Habitat Wide (2.20x) & Intimate Close-up (3.50x) centered on Stage 3 + 3 Starting V4 Glimmers
	var hab_center := (Vector2(hp) + Vector2(0.7, -0.8)) * T
	main.magnify = 2.20
	main.camera = hab_center
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet9_start_wide.png")

	main.magnify = 3.50
	main.camera = hab_center + Vector2(6.0, 6.0)
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet9_start_close.png")

	# =========================================================================
	# PASS 2: WIDE NATURAL ECOSYSTEM (SHEET 10) + UNOCCUPIED CAVERN (SHEET 8)
	# Populate starting cavern + neighboring unoccupied caverns with all 5 stages & wall/ceiling adaptations
	# =========================================================================
	# Keep Stage 3 in starting cavern, add Stage 1 Juvenile nearby on left edge of starting cavern
	var s1_x := hp.x - 3
	var s1_y := _find_ground_y(sim, s1_x, hp.y)
	_place_ground_sprite(proto_root, "stage_1_juvenile.png", float(s1_x), s1_y, 1.15)

	# Add Ceiling Overhang adaptation in starting cavern ceiling (offset right so it does not collide with Stage 3)
	var c_x := hp.x + 4
	var c_ground := _find_ground_y(sim, c_x, hp.y)
	var c_ceil := _find_ceiling_y(sim, c_x, c_ground)
	if c_ground - c_ceil >= 3:
		_place_ceiling_sprite(proto_root, "adapt_ceiling_colony.png", float(c_x), c_ceil, 2.55)

	# Place Stage 5 Ancient Colony, Stage 4 Mature, Stage 2 Young, Wall Adaptation, and Ceiling Adaptation in real unoccupied pockets
	var unocc_focus := (Vector2(hp) + Vector2(10.0, 0.0)) * T
	var ancient_focus := unocc_focus
	var ceiling_focus := (Vector2(c_x, (c_ceil + c_ground) * 0.5)) * T

	if pockets.size() >= 1:
		var pk0: Dictionary = pockets[0]
		var h5 := minf(5.6, maxf(3.8, float(pk0["headroom"]) * 0.92))
		var sp5 := _place_ground_sprite(proto_root, "stage_5_ancient.png", float(pk0["x"]), int(pk0["y"]), h5)
		ancient_focus = sp5.position + Vector2(sp5.texture.get_width() * sp5.scale.x * 0.5, sp5.texture.get_height() * sp5.scale.y * 0.55)
		unocc_focus = ancient_focus
		# Also attach a wall colony on the left edge of pk0 if solid wall exists there
		if _is_solid(sim, Vector2i(int(pk0["lx"]) - 1, int(pk0["y"]) - 1)):
			_place_wall_sprite(proto_root, "adapt_wall_colony.png", int(pk0["lx"]), float(pk0["y"]) - 1.5, 2.6, true)

	if pockets.size() >= 2:
		var pk1: Dictionary = pockets[1]
		var h4 := minf(4.4, maxf(3.0, float(pk1["headroom"]) * 0.88))
		_place_ground_sprite(proto_root, "stage_4_mature.png", float(pk1["x"]), int(pk1["y"]), h4)
		# Add a ceiling colony in pk1 if headroom allows
		if int(pk1["headroom"]) >= 4:
			var spc := _place_ceiling_sprite(proto_root, "adapt_ceiling_colony.png", float(pk1["rx"] - 1), int(pk1["ceil_y"]), 2.35, true)
			ceiling_focus = spc.position + Vector2(spc.texture.get_width() * spc.scale.x * 0.5, spc.texture.get_height() * spc.scale.y * 0.55)

	if pockets.size() >= 3:
		var pk2: Dictionary = pockets[2]
		_place_ground_sprite(proto_root, "stage_2_young.png", float(pk2["x"]), int(pk2["y"]), 2.25)
		if _is_solid(sim, Vector2i(int(pk2["rx"]) + 1, int(pk2["y"]) - 1)):
			_place_wall_sprite(proto_root, "adapt_wall_colony.png", int(pk2["rx"]), float(pk2["y"]) - 1.2, 2.3, false)

	if pockets.size() >= 4:
		var pk3: Dictionary = pockets[3]
		_place_ground_sprite(proto_root, "stage_1_juvenile.png", float(pk3["x"]), int(pk3["y"]), 1.15, true)
		_place_ceiling_sprite(proto_root, "adapt_ceiling_colony.png", float(pk3["x"] + 2), int(pk3["ceil_y"]), 2.2)

	# Sheet 8 — Unoccupied Cavern Integration (2.40x)
	main.magnify = 2.40
	main.camera = unocc_focus
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet8_unoccupied_240.png")

	# Sheet 10 — Wide Natural Ecosystem (1.15x centered between populated starting cavern & unoccupied ancient colony)
	var eco_mid := (hab_center * 0.65 + ancient_focus * 0.35)
	main.magnify = 1.15
	main.camera = eco_mid
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet10_wide_ecosystem.png")

	# Sheet 10 — Inset 1: Ancient Colony + Wall Adaptation (Unoccupied Cavern, 2.15x)
	main.magnify = 2.15
	main.camera = ancient_focus
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet10_inset_ancient.png")

	# Sheet 10 — Inset 2: Ceiling Overhang + Mature/Young Adaptation (2.30x)
	main.magnify = 2.30
	main.camera = ceiling_focus
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet10_inset_ceiling.png")

	print("ALL_V3_GODOT_CAPTURES_DONE")
	quit(0)
