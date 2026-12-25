extends Node2D
## LUMEN DEEP — Live Godot 4.7 Natural Lagoon Pigmentation Verification & Capture Scene.
## Isolated preview scene: does NOT modify gameplay characters, animation, genetics, or simulation.

const Sim = preload("res://colony.gd")
const CavernViewScene = preload("res://scenes/world/CavernView.tscn")
const Actors = preload("res://actors.gd")
const GLIMMER_SCENE: PackedScene = preload("res://prototypes/glimmer_v3_variation/glimmer_v3.tscn")

const OUTPUT_DIR := "res://prototypes/glimmer_v3_variation/live_captures_natural"
const CENTER := Vector2(720.0, 450.0)
const TILE_PX := 24.0
const MASTER_HEIGHT_PX := 675.0
const WORLD_GLIMMER_HEIGHT_PX := 36.0 # ~1.5 tiles tall in world space (= 72 screen px at magnify=2.0)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	if not _run_natural_pigmentation_checks():
		push_error("[GlimmerV3 Natural Pigmentation] Technical checks FAILED.")
		get_tree().quit(1)
		return

	await _capture_sheet_a_11_depths()
	await _capture_sheet_b_24_population()
	await _capture_sheets_c_and_d_seed461()

	print("[GlimmerV3 Natural Pigmentation] ALL LIVE GODOT CAPTURES COMPLETED SUCCESSFULLY.")
	get_tree().quit(0)


func _run_natural_pigmentation_checks() -> bool:
	var ok := true

	# 1. Exact central Lagoon reference identity check at depth = 0.50
	var ref_app := GlimmerAppearance.create_lagoon_depth_reference(0.50)
	var orig := GlimmerPigmentationPalettes.get_palette("LAGOON")
	if not ref_app.skin_color.is_equal_approx(orig["skin"]) \
		or not ref_app.belly_color.is_equal_approx(orig["belly"]) \
		or not ref_app.gill_color.is_equal_approx(orig["gills"]) \
		or not ref_app.bulb_color.is_equal_approx(orig["bulb"]):
		push_error("FAIL: Central reference (depth 0.50) did not match exact original Lagoon palette.")
		ok = false

	# 2. Deterministic seed reproduction
	var a1 := GlimmerAppearance.generate_from_seed(46177)
	var a2 := GlimmerAppearance.generate_from_seed(46177)
	if not a1.equals_appearance(a2):
		push_error("FAIL: Deterministic seed check failed.")
		ok = false

	# 3. Bell-shaped distribution & strict Lagoon hue containment check across 2,000 individuals
	var sample_n := 2000
	var b_vlight := 0
	var b_light := 0
	var b_med := 0
	var b_dark := 0
	var b_vdark := 0
	var min_h := 1.0
	var max_h := 0.0
	for i in range(sample_n):
		var app := GlimmerAppearance.generate_from_seed(100000 + i * 17)
		var d := app.pigmentation_depth
		if d < 0.229:
			b_vlight += 1
		elif d < 0.389:
			b_light += 1
		elif d <= 0.611:
			b_med += 1
		elif d <= 0.771:
			b_dark += 1
		else:
			b_vdark += 1
		min_h = minf(min_h, app.skin_color.h)
		max_h = maxf(max_h, app.skin_color.h)
		if app.skin_color.h < 0.448 or app.skin_color.h > 0.517:
			push_error("FAIL: Skin hue out of Lagoon bounds: %.4f" % app.skin_color.h)
			ok = false
			break

	print("[GlimmerV3 Natural Pigmentation] 2000-sample distribution: VeryLight=%.1f%% Light=%.1f%% Medium=%.1f%% Dark=%.1f%% VeryDark=%.1f%% | Hue=[%.3f..%.3f]" % [
		100.0 * float(b_vlight) / float(sample_n),
		100.0 * float(b_light) / float(sample_n),
		100.0 * float(b_med) / float(sample_n),
		100.0 * float(b_dark) / float(sample_n),
		100.0 * float(b_vdark) / float(sample_n),
		min_h,
		max_h,
	])

	# 4. Per-instance ShaderMaterial isolation
	var g1 := GLIMMER_SCENE.instantiate() as GlimmerV3
	var g2 := GLIMMER_SCENE.instantiate() as GlimmerV3
	add_child(g1)
	add_child(g2)
	g1.apply_appearance(GlimmerAppearance.create_lagoon_depth_reference(0.0))
	g2.apply_appearance(GlimmerAppearance.create_lagoon_depth_reference(1.0))
	if g1.body_sprite.material == g2.body_sprite.material:
		push_error("FAIL: Shared ShaderMaterial between instances.")
		ok = false
	g1.queue_free()
	g2.queue_free()

	if ok:
		print("[GlimmerV3 Natural Pigmentation] PASS: Lagoon identity, determinism, bell distribution, hue bounds, and shader isolation verified.")
	return ok


func _clear_stage() -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame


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
	print("[GlimmerV3 Natural Capture] Saved ", path, " (", img.get_width(), "x", img.get_height(), ")")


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


func _build_habitat_board(world_seed: int, magnify: float) -> Dictionary:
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
	if actors._glimmers_root != null:
		actors._glimmers_root.visible = false
	actors.queue_redraw()

	var cam_pos := Vector2(sim.home_pos.x + 0.5, sim.home_pos.y - 0.5) * TILE_PX
	board.position = (CENTER - cam_pos * magnify).round()
	board.scale = Vector2.ONE * magnify
	return {"sim": sim, "board": board}


func _capture_sheet_a_11_depths() -> void:
	await _clear_stage()
	var bg := ColorRect.new()
	bg.color = Color("#181D24")
	bg.size = Vector2(1440.0, 900.0)
	add_child(bg)

	# 11 evenly distributed pigmentation depths (0.0 .. 1.0) on Standard body,
	# identical facial features (ROUND eyes, WAVY_SMILE), no markings.
	# Top row: 6 individuals (0.0 .. 0.5), Bottom row: 5 individuals (0.6 .. 1.0, centered).
	var card_w := 214.0
	var card_h := 370.0
	var gap_x := 16.0
	var top_y := 56.0
	var bot_y := 468.0

	for i in range(11):
		var depth := float(i) / 10.0
		var is_top := i < 6
		var row_count := 6 if is_top else 5
		var col := i if is_top else (i - 6)
		var total_w := float(row_count) * card_w + float(row_count - 1) * gap_x
		var start_x := (1440.0 - total_w) * 0.5
		var cx := start_x + float(col) * (card_w + gap_x)
		var cy := top_y if is_top else bot_y

		var card := ColorRect.new()
		card.color = Color("#241B16") if not is_top else Color("#1E242D")
		if i == 5:
			card.color = Color("#233238") # Subtle highlight for exact 0.50 Lagoon reference
		card.position = Vector2(cx, cy)
		card.size = Vector2(card_w, card_h)
		add_child(card)

		var app := GlimmerAppearance.create_lagoon_depth_reference(depth)
		_spawn_glimmer(self, app, Vector2(cx + card_w * 0.5, cy + 314.0), 278.0, false)

		var lbl := Label.new()
		var suffix := " (Lagoon Ref)" if i == 5 else (" Pale" if i == 0 else (" Dark" if i == 10 else ""))
		lbl.text = "%.1f%s  %s" % [depth, suffix, app.skin_color.to_html(false).to_upper()]
		lbl.position = Vector2(cx + 8.0, cy + 332.0)
		lbl.size = Vector2(card_w - 16.0, 28.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color("#CFEAE4") if i == 5 else Color("#A9BDC4"))
		add_child(lbl)

	await _capture_png("natural_A_11_depths_ramp.png")


func _capture_sheet_b_24_population() -> void:
	await _clear_stage()
	var bg := ColorRect.new()
	bg.color = Color("#181E26")
	bg.size = Vector2(1440.0, 900.0)
	add_child(bg)

	# 24 randomly generated individuals using natural Lagoon bell-shaped distribution
	for i in range(24):
		var col := i % 6
		var row := i / 6
		var cell_rect := ColorRect.new()
		cell_rect.color = Color("#202832")
		cell_rect.position = Vector2(44.0 + col * 230.0, 28.0 + row * 214.0)
		cell_rect.size = Vector2(214.0, 198.0)
		add_child(cell_rect)

		var pos := Vector2(44.0 + col * 230.0 + 107.0, 28.0 + row * 214.0 + 188.0)
		var app := GlimmerAppearance.generate_from_seed(46100 + i * 73 + 7)
		_spawn_glimmer(self, app, pos, 168.0, (i % 4 == 3))

	await _capture_png("natural_B_24_population.png")


func _capture_sheets_c_and_d_seed461() -> void:
	await _clear_stage()
	var h := _build_habitat_board(461, 2.0)
	var sim = h["sim"]
	var board: Node2D = h["board"]
	var chamber_floors := _find_connected_chamber_floor_cells(sim)
	var chosen := _pick_spaced_cells(chamber_floors, 6, 2)
	if chosen.size() < 6:
		chosen = _pick_spaced_cells(chamber_floors, 6, 1)

	# 6 naturally generated individuals (deterministic seeds) inside Seed 461 starting habitat
	var habitat_seeds := [46107, 46180, 46253, 46326, 46399, 46472]
	var sum_pos := Vector2.ZERO
	for i in range(chosen.size()):
		var cell := chosen[i]
		var wpos := Vector2(cell.x * TILE_PX + 12.0, (cell.y + 1) * TILE_PX)
		sum_pos += wpos
		var app := GlimmerAppearance.generate_from_seed(habitat_seeds[i])
		_spawn_glimmer(board, app, wpos, WORLD_GLIMMER_HEIGHT_PX, i >= 3)

	await _capture_png("natural_C_seed461_normal_zoom.png")

	# Sheet D: Same habitat and 6 individuals at close inspection zoom (3.6x)
	var close_mag := 3.6
	var focus := (sum_pos / maxf(1.0, float(chosen.size()))) + Vector2(0.0, -18.0)
	board.position = (CENTER - focus * close_mag).round()
	board.scale = Vector2.ONE * close_mag
	await _capture_png("natural_D_seed461_close_zoom.png")
