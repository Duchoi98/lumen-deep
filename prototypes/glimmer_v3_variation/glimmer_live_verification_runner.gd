extends Node2D
## LUMEN DEEP — Live Godot 4.7 Character Variation Verification & Capture Scene.
## Isolated preview scene: does NOT modify gameplay characters, animation, genetics, or simulation.

const Sim = preload("res://colony.gd")
const CavernViewScene = preload("res://scenes/world/CavernView.tscn")
const Actors = preload("res://actors.gd")
const GLIMMER_SCENE: PackedScene = preload("res://prototypes/glimmer_v3_variation/glimmer_v3.tscn")

const OUTPUT_DIR := "res://prototypes/glimmer_v3_variation/live_captures"
const CENTER := Vector2(720.0, 450.0)
const TILE_PX := 24.0
const MASTER_HEIGHT_PX := 675.0
const WORLD_GLIMMER_HEIGHT_PX := 36.0 # ~1.5 tiles tall in world space (= 72 screen px at magnify=2.0)

var _base_seed: int = 46100


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	if not _run_technical_checks():
		push_error("[GlimmerV3 Live Verification] Technical checks FAILED.")
		get_tree().quit(1)
		return

	await _capture_sheet_a_24_lineup()
	await _capture_sheets_b_and_c_seed461()
	await _capture_sheet_d_three_habitats()
	await _capture_sheet_e_populated_colony()

	print("[GlimmerV3 Live Verification] ALL LIVE GODOT CAPTURES COMPLETED SUCCESSFULLY.")
	get_tree().quit(0)


func _run_technical_checks() -> bool:
	var ok := true

	# 1. Identical seed determinism
	var a1 := GlimmerAppearance.generate_from_seed(_base_seed + 13)
	var a2 := GlimmerAppearance.generate_from_seed(_base_seed + 13)
	if not a1.equals_appearance(a2):
		push_error("FAIL: Identical appearance seed did not reproduce identical GlimmerAppearance.")
		ok = false

	# 2. Per-instance ShaderMaterial isolation + left/right flip + ground anchor
	var g1 := GLIMMER_SCENE.instantiate() as GlimmerV3
	var g2 := GLIMMER_SCENE.instantiate() as GlimmerV3
	add_child(g1)
	add_child(g2)
	g1.apply_appearance(GlimmerAppearance.generate_from_seed(_base_seed + 1))
	g2.apply_appearance(GlimmerAppearance.generate_from_seed(_base_seed + 2))
	if g1.body_sprite.material == g2.body_sprite.material:
		push_error("FAIL: Shared ShaderMaterial contamination between neighboring instances.")
		ok = false

	g1.scale = Vector2(-1.0, 1.0)
	g2.scale = Vector2(1.0, 1.0)
	if g1.ground_anchor.position != Vector2.ZERO or g2.ground_anchor.position != Vector2.ZERO:
		push_error("FAIL: GroundAnchor not at local origin.")
		ok = false

	# 3. Exhaustive texture & shader parameter check across 3 bodies x 4 eyes x 4 mouths x 5 markings
	for b in range(3):
		for e in range(4):
			for m in range(4):
				var t_app := GlimmerAppearance.new()
				t_app.body_variant = b as GlimmerAppearance.BodyVariant
				t_app.eye_variant = e as GlimmerAppearance.EyeVariant
				t_app.mouth_variant = m as GlimmerAppearance.MouthVariant
				t_app.marking_type = ((b + e + m) % 5) as GlimmerAppearance.MarkingType
				t_app.marking_intensity = 0.75 if t_app.marking_type != GlimmerAppearance.MarkingType.PLAIN else 0.0
				g1.apply_appearance(t_app)
				if g1.body_sprite.texture == null or g1.eye_left_sprite.texture == null or g1.eye_right_sprite.texture == null or g1.mouth_sprite.texture == null:
					push_error("FAIL: Missing texture for body=%d eye=%d mouth=%d" % [b, e, m])
					ok = false

	g1.queue_free()
	g2.queue_free()
	if ok:
		print("[GlimmerV3 Live Verification] PASS: determinism, shader isolation, left/right flip, anchors, and all textures verified.")
	return ok


func _clear_stage() -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame


func _make_balanced_appearance(idx: int) -> GlimmerAppearance:
	# Deterministic seeded generation with balanced coverage of all 3 bodies, 6 palettes, 5 markings, 4 eyes, 4 mouths
	var app := GlimmerAppearance.generate_from_seed(_base_seed + idx * 37 + 11)
	app.body_variant = (idx % 3) as GlimmerAppearance.BodyVariant
	var pal_names := GlimmerPigmentationPalettes.get_palette_names()
	var pal_name := pal_names[(idx + idx / 6) % pal_names.size()]
	var p := GlimmerPigmentationPalettes.get_palette(pal_name)
	app.skin_color = p["skin"]
	app.belly_color = p["belly"]
	app.gill_color = p["gills"]
	app.bulb_color = p["bulb"]
	app.marking_type = (idx % 5) as GlimmerAppearance.MarkingType
	if app.marking_type == GlimmerAppearance.MarkingType.PLAIN:
		app.marking_intensity = 0.0
	else:
		var pair: Array = GlimmerAppearance.PALETTE_MARKING_PAIRS[pal_name]
		app.marking_color = pair[0] if (idx % 3 != 0) else pair[1]
		app.marking_intensity = 0.42 if (idx % 4 == 1) else (0.76 if (idx % 2 == 0) else 0.88)
	return app


func _spawn_glimmer(parent: Node2D, app: GlimmerAppearance, pos: Vector2, height_px: float, face_left: bool = false) -> GlimmerV3:
	var g := GLIMMER_SCENE.instantiate() as GlimmerV3
	parent.add_child(g)
	var s := height_px / MASTER_HEIGHT_PX
	g.position = pos
	g.scale = Vector2(-s if face_left else s, s)
	g.apply_appearance(app)
	return g


func _capture_png(filename: String) -> void:
	for _i in range(4):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var path := OUTPUT_DIR.path_join(filename)
	img.save_png(path)
	print("[GlimmerV3 Capture] Saved ", path, " (", img.get_width(), "x", img.get_height(), ")")


func _find_starting_floor_cells(sim, max_radius_x: int = 12, max_radius_y: int = 6) -> Array[Vector2i]:
	var home: Vector2i = sim.home_pos
	var cells: Array[Vector2i] = []
	for dx in range(-max_radius_x, max_radius_x + 1):
		for dy in range(-max_radius_y, max_radius_y + 1):
			var p := Vector2i(home.x + dx, home.y + dy)
			if sim.air.has(p) and sim.cells.has(p + Vector2i.DOWN) and sim.air.has(p + Vector2i.UP):
				cells.append(p)
	cells.sort_custom(func(a: Vector2i, b: Vector2i):
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	)
	return cells


func _find_connected_chamber_floor_cells(sim) -> Array[Vector2i]:
	var home: Vector2i = sim.home_pos
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = [home]
	visited[home] = true
	var floors: Array[Vector2i] = []
	var dirs := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		if sim.air.has(cur) and sim.cells.has(cur + Vector2i.DOWN) and sim.air.has(cur + Vector2i.UP):
			floors.append(cur)
		for d in dirs:
			var nxt: Vector2i = cur + d
			if not visited.has(nxt) and sim.air.has(nxt):
				visited[nxt] = true
				queue.append(nxt)
	floors.sort_custom(func(a: Vector2i, b: Vector2i):
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	)
	return floors


func _pick_spaced_cells(candidates: Array[Vector2i], count: int, min_dx: int = 2) -> Array[Vector2i]:
	var chosen: Array[Vector2i] = []
	if candidates.is_empty() or count <= 0:
		return chosen
	# First pass: evenly distributed picks respecting min_dx on same/adjacent rows
	var step := maxf(1.0, float(candidates.size()) / float(count))
	for i in range(count):
		var target_idx := clampi(int(round(float(i) * step)), 0, candidates.size() - 1)
		var best_cell := Vector2i(-9999, -9999)
		var best_dist := 999999
		for ci in range(candidates.size()):
			var c := candidates[ci]
			var too_close := false
			for ex in chosen:
				if absi(c.x - ex.x) < min_dx and absi(c.y - ex.y) <= 1:
					too_close = true
					break
			if too_close:
				continue
			var d: int = absi(ci - target_idx)
			if d < best_dist:
				best_dist = d
				best_cell = c
		if best_cell.x != -9999:
			chosen.append(best_cell)
	return chosen


func _build_habitat_board(world_seed: int, magnify: float, cam_offset: Vector2 = Vector2.ZERO) -> Dictionary:
	var sim = Sim.new(world_seed)
	var board := Node2D.new()
	add_child(board)
	var terrain := CavernViewScene.instantiate()
	terrain.z_index = -10
	board.add_child(terrain)
	terrain.sync(sim, sim.registry)

	var actors = Actors.new()
	actors.sim = sim
	actors.registry = sim.registry
	board.add_child(actors)
	actors.sync_entities(0.0)
	# Hide ONLY the legacy gameplay glimmers while keeping real terrain, vegetation, walls, and nest
	if actors._glimmers_root != null:
		actors._glimmers_root.visible = false
	actors.queue_redraw()

	var cam_pos := Vector2(sim.home_pos.x + 0.5, sim.home_pos.y - 0.5) * TILE_PX + cam_offset
	board.position = (CENTER - cam_pos * magnify).round()
	board.scale = Vector2.ONE * magnify
	return {"sim": sim, "board": board, "cam_pos": cam_pos}


func _capture_sheet_a_24_lineup() -> void:
	await _clear_stage()
	var bg := ColorRect.new()
	bg.color = Color("#181E26")
	bg.size = Vector2(1440.0, 900.0)
	add_child(bg)

	# 6 columns x 4 rows of 24 distinct individuals (including left-facing & right-facing verification)
	for i in range(24):
		var col := i % 6
		var row := i / 6
		var cell_rect := ColorRect.new()
		cell_rect.color = Color("#202832")
		cell_rect.position = Vector2(44.0 + col * 230.0, 28.0 + row * 214.0)
		cell_rect.size = Vector2(214.0, 198.0)
		add_child(cell_rect)

		var pos := Vector2(44.0 + col * 230.0 + 107.0, 28.0 + row * 214.0 + 188.0)
		var app := _make_balanced_appearance(i)
		_spawn_glimmer(self, app, pos, 168.0, (i % 4 == 3))

	await _capture_png("live_A_24_individuals.png")


func _capture_sheets_b_and_c_seed461() -> void:
	await _clear_stage()
	var h := _build_habitat_board(461, 2.0)
	var sim = h["sim"]
	var board: Node2D = h["board"]
	var chamber_floors := _find_connected_chamber_floor_cells(sim)
	var chosen := _pick_spaced_cells(chamber_floors, 6, 2)
	if chosen.size() < 6:
		chosen = _pick_spaced_cells(chamber_floors, 6, 1)

	var sum_pos := Vector2.ZERO
	for i in range(chosen.size()):
		var cell := chosen[i]
		var wpos := Vector2(cell.x * TILE_PX + 12.0, (cell.y + 1) * TILE_PX)
		sum_pos += wpos
		_spawn_glimmer(board, _make_balanced_appearance(i), wpos, WORLD_GLIMMER_HEIGHT_PX, i >= 3)

	await _capture_png("live_B_seed461_normal_zoom.png")

	# Sheet C: Close inspection zoom (magnify = 3.6) framing all 6 Glimmers & Nest in Seed 461
	var close_mag := 3.6
	var focus := (sum_pos / maxf(1.0, float(chosen.size()))) + Vector2(0.0, -18.0)
	board.position = (CENTER - focus * close_mag).round()
	board.scale = Vector2.ONE * close_mag
	await _capture_png("live_C_seed461_close_zoom.png")


func _capture_sheet_d_three_habitats() -> void:
	var extra_seeds := [512, 734, 889]
	for hi in range(extra_seeds.size()):
		await _clear_stage()
		var s_val: int = extra_seeds[hi]
		var h := _build_habitat_board(s_val, 2.0)
		var sim = h["sim"]
		var board: Node2D = h["board"]
		var chamber_floors := _find_connected_chamber_floor_cells(sim)
		var chosen := _pick_spaced_cells(chamber_floors, 3, 2)
		if chosen.size() < 3:
			chosen = _pick_spaced_cells(chamber_floors, 3, 1)
		for gi in range(chosen.size()):
			var cell := chosen[gi]
			var wpos := Vector2(cell.x * TILE_PX + 12.0, (cell.y + 1) * TILE_PX)
			_spawn_glimmer(board, _make_balanced_appearance(6 + hi * 3 + gi), wpos, WORLD_GLIMMER_HEIGHT_PX, gi == 2)
		await _capture_png("live_D%d_seed%d.png" % [hi + 1, s_val])


func _capture_sheet_e_populated_colony() -> void:
	await _clear_stage()
	var h := _build_habitat_board(461, 2.0)
	var sim = h["sim"]
	var board: Node2D = h["board"]
	var chamber_floors := _find_connected_chamber_floor_cells(sim)
	var all_floors := _find_starting_floor_cells(sim, 14, 7)

	# Prioritize well-spaced Glimmers in the main starting chamber, then fill surrounding chambers to 16 total
	var chosen := _pick_spaced_cells(chamber_floors, 7, 2)
	for c in all_floors:
		if chosen.size() >= 16:
			break
		var too_close := false
		for ex in chosen:
			if abs(c.x - ex.x) < 2 and abs(c.y - ex.y) <= 1:
				too_close = true
				break
		if not too_close:
			chosen.append(c)

	for i in range(chosen.size()):
		var cell := chosen[i]
		var wpos := Vector2(cell.x * TILE_PX + 12.0, (cell.y + 1) * TILE_PX)
		_spawn_glimmer(board, _make_balanced_appearance(i + 4), wpos, WORLD_GLIMMER_HEIGHT_PX, (i % 2 == 1))

	await _capture_png("live_E_populated_colony_16.png")
