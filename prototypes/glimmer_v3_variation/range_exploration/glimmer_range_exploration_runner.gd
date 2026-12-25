extends Node2D
## LUMEN DEEP — Isolated 2D Pigmentation Range Exploration Runner (Godot 4.7).
## Does NOT modify normal population generation, gameplay, anatomy, or facial artwork.
## Renders 5x3 matrices (Large, 72px, 48px) + Seed 461 live habitat with 6 representative combinations.

const Sim = preload("res://colony.gd")
const CavernViewScene = preload("res://scenes/world/CavernView.tscn")
const Actors = preload("res://actors.gd")
const GLIMMER_SCENE: PackedScene = preload("res://prototypes/glimmer_v3_variation/glimmer_v3.tscn")
const EXPLORE_SHADER: Shader = preload("res://prototypes/glimmer_v3_variation/range_exploration/glimmer_pigmentation_2d_explore.gdshader")

const OUTPUT_DIR := "res://prototypes/glimmer_v3_variation/range_exploration/captures"
const CENTER := Vector2(720.0, 450.0)
const TILE_PX := 24.0
const MASTER_HEIGHT_PX := 675.0
const WORLD_GLIMMER_HEIGHT_PX := 36.0
# Project logical viewport is 1440x900 stretched to 1280x800 (ratio 8/9).
const SCREEN_TO_LOGICAL := 9.0 / 8.0

const DEPTH_LABELS := ["Very Pale", "Light", "Medium", "Deep", "Very Dark"]
const UNDERTONE_LABELS := ["COOL", "NEUTRAL", "WARM"]

# 5 Depths x 3 Aquatic Undertones (Cool / Neutral / Warm)
# Approved references: Glacier (#9ACCE8), Lagoon (#6FD8C8), Jade (#5BC68E), Abyss (#348B96)
const MATRIX_SKIN := [
	[Color("#D4ECFA"), Color("#D2F5EE"), Color("#D6F3DF")], # Very Pale
	[Color("#9ACCE8"), Color("#95E2D6"), Color("#9BE0B8")], # Light
	[Color("#5FA6D8"), Color("#6FD8C8"), Color("#5BC68E")], # Medium
	[Color("#326EA3"), Color("#348B96"), Color("#2E8E64")], # Deep
	[Color("#1C436B"), Color("#1B575E"), Color("#1B5D44")], # Very Dark
]

const MATRIX_BELLY := [
	[Color("#F4F8FC"), Color("#F8F7EC"), Color("#F8F8EC")], # Very Pale
	[Color("#EEF4FA"), Color("#F2F0DC"), Color("#F4F2DF")], # Light
	[Color("#E8EEF2"), Color("#EFEBD2"), Color("#F0EFE0")], # Medium
	[Color("#C8DAE4"), Color("#CBE0DC"), Color("#D4E0CE")], # Deep
	[Color("#AFC4D2"), Color("#B0CCC8"), Color("#B8CEBF")], # Very Dark
]

const DEPTH_GILL := [
	Color("#F2B6BE"), # Very Pale (softer coral-pink)
	Color("#EC9FA9"), # Light
	Color("#E48996"), # Medium (Lagoon ref)
	Color("#D86E7D"), # Deep (richer coral)
	Color("#C95668"), # Very Dark (rich deep coral)
]

const DEPTH_BULB := [
	Color("#F6EBB0"), # Very Pale (pale gold)
	Color("#F1DF9F"), # Light
	Color("#EBD594"), # Medium (Lagoon ref)
	Color("#E6C274"), # Deep (warm gold)
	Color("#E2AE58"), # Very Dark (warm amber)
]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	await _capture_matrix("explore_A_matrix_large.png", 142.0, "LARGE INSPECTION (5x3: Depth x Aquatic Undertone)", false)
	await _capture_matrix("explore_B_matrix_72px.png", 72.0 * SCREEN_TO_LOGICAL, "GAMEPLAY SCALE — EXACT 72 PX TALL", true)
	await _capture_matrix("explore_C_matrix_48px.png", 48.0 * SCREEN_TO_LOGICAL, "COMPACT GAMEPLAY SCALE — EXACT 48 PX TALL", true)
	await _capture_seed461_habitat()
	print("[GlimmerV3 2D Range Exploration] ALL LIVE GODOT CAPTURES COMPLETED SUCCESSFULLY.")
	get_tree().quit(0)


func _clear_stage() -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame


func _make_matrix_appearance(depth_idx: int, undertone_idx: int) -> GlimmerAppearance:
	var app := GlimmerAppearance.new()
	app.body_variant = GlimmerAppearance.BodyVariant.STANDARD
	app.eye_variant = GlimmerAppearance.EyeVariant.ROUND
	app.mouth_variant = GlimmerAppearance.MouthVariant.WAVY_SMILE
	app.skin_color = MATRIX_SKIN[depth_idx][undertone_idx]
	app.belly_color = MATRIX_BELLY[depth_idx][undertone_idx]
	app.gill_color = DEPTH_GILL[depth_idx]
	app.bulb_color = DEPTH_BULB[depth_idx]
	app.marking_type = GlimmerAppearance.MarkingType.PLAIN
	app.marking_intensity = 0.0
	return app


func _spawn_explore_glimmer(parent: Node2D, app: GlimmerAppearance, pos: Vector2, height_px: float, face_left: bool = false) -> GlimmerV3:
	var g := GLIMMER_SCENE.instantiate() as GlimmerV3
	parent.add_child(g)
	# Swap ONLY this preview instance's duplicated ShaderMaterial to the exploration shader
	var mat := ShaderMaterial.new()
	mat.shader = EXPLORE_SHADER
	g.body_sprite.material = mat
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
	print("[GlimmerV3 2D Exploration] Saved ", path, " (", img.get_width(), "x", img.get_height(), ")")


func _add_label(text: String, pos: Vector2, size: Vector2, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.position = pos
	lbl.size = size
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	add_child(lbl)


func _capture_matrix(filename: String, height_logical_px: float, title: String, compact_layout: bool) -> void:
	await _clear_stage()

	# Consistent neutral studio background across all 15 samples
	var bg := ColorRect.new()
	bg.color = Color("#1F2630")
	bg.size = Vector2(1440.0, 900.0)
	add_child(bg)

	_add_label(title, Vector2(0.0, 10.0), Vector2(1440.0, 34.0), 20, Color("#DCE6EE"))

	var col_w := 340.0 if not compact_layout else 220.0
	var row_h := 162.0 if not compact_layout else 132.0
	var start_x := 230.0 if not compact_layout else 420.0
	var start_y := 74.0 if not compact_layout else 118.0
	var gap_x := 20.0
	var gap_y := 6.0 if not compact_layout else 14.0

	for c in range(3):
		var cx := start_x + float(c) * (col_w + gap_x)
		_add_label(UNDERTONE_LABELS[c], Vector2(cx, start_y - 32.0), Vector2(col_w, 28.0), 17, Color("#B8CBD8"))

	for r in range(5):
		var ry := start_y + float(r) * (row_h + gap_y)
		_add_label(DEPTH_LABELS[r], Vector2(start_x - 150.0, ry), Vector2(136.0, row_h), 16, Color("#B8CBD8"), HORIZONTAL_ALIGNMENT_RIGHT)
		for c in range(3):
			var cx := start_x + float(c) * (col_w + gap_x)
			var panel := ColorRect.new()
			panel.color = Color("#28313D")
			panel.position = Vector2(cx, ry)
			panel.size = Vector2(col_w, row_h)
			add_child(panel)

			var app := _make_matrix_appearance(r, c)
			var foot_y := ry + row_h - 10.0 if not compact_layout else ry + (row_h + height_logical_px) * 0.5 - 4.0
			_spawn_explore_glimmer(self, app, Vector2(cx + col_w * 0.5, foot_y), height_logical_px, false)

	await _capture_png(filename)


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


func _capture_seed461_habitat() -> void:
	await _clear_stage()
	var sim = Sim.new(461)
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

	var magnify := 2.0
	var cam_pos := Vector2(sim.home_pos.x + 0.5, sim.home_pos.y - 0.5) * TILE_PX
	board.position = (CENTER - cam_pos * magnify).round()
	board.scale = Vector2.ONE * magnify

	var chamber_floors := _find_connected_chamber_floor_cells(sim)
	var chosen := _pick_spaced_cells(chamber_floors, 6, 2)
	if chosen.size() < 6:
		chosen = _pick_spaced_cells(chamber_floors, 6, 1)

	# 6 representative pigmentation combinations across the 5x3 space:
	# 0: Very Pale Cool, 1: Light Warm, 2: Medium Neutral (Lagoon Ref),
	# 3: Deep Cool, 4: Very Dark Neutral, 5: Very Dark Warm
	var picks := [
		[0, 0], # Very Pale Cool
		[1, 2], # Light Warm
		[2, 1], # Medium Neutral (Lagoon Ref)
		[3, 0], # Deep Cool
		[4, 1], # Very Dark Neutral
		[4, 2], # Very Dark Warm
	]
	for i in range(mini(6, chosen.size())):
		var cell := chosen[i]
		var wpos := Vector2(cell.x * TILE_PX + 12.0, (cell.y + 1) * TILE_PX)
		var app := _make_matrix_appearance(picks[i][0], picks[i][1])
		_spawn_explore_glimmer(board, app, wpos, WORLD_GLIMMER_HEIGHT_PX, i >= 3)

	await _capture_png("explore_D_seed461_habitat.png")
