extends Node2D
## LUMEN DEEP — Final Natural Pigmentation Refinement Verification Runner (Godot 4.7).
## Captures actual GPU-rendered Godot screenshots:
##   A. 5x3 Matrix at exact 200px tall per individual (1:1 SubViewport, 1320x1260)
##   B. Original Unlit Lagoon V2 Master beside Medium Neutral + pixel-by-pixel color accuracy check
##   C. Naturally distributed 24-Glimmer population (bodies, eyes, mouths, markings, 2D pigmentation)
##   D. Six representative individuals inside real Seed 461 habitat at normal gameplay zoom (2.0x)

const Sim = preload("res://colony.gd")
const CavernViewScene = preload("res://scenes/world/CavernView.tscn")
const Actors = preload("res://actors.gd")
const GLIMMER_SCENE: PackedScene = preload("res://prototypes/glimmer_v3_variation/glimmer_v3.tscn")

const OUTPUT_DIR := "res://prototypes/glimmer_v3_variation/live_captures_final"
const CENTER := Vector2(720.0, 450.0)
const TILE_PX := 24.0
const MASTER_HEIGHT_PX := 675.0
const WORLD_GLIMMER_HEIGHT_PX := 36.0

const DEPTH_LABELS := ["Very Pale", "Light", "Medium", "Deep", "Very Dark"]
const DEPTH_VALUES := [0.00, 0.25, 0.50, 0.75, 1.00]
const UNDERTONE_LABELS := ["COOL", "NEUTRAL", "WARM"]
const UNDERTONE_VALUES := [-1.00, 0.00, 1.00]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	await _capture_sheet_a_5x3_200px()
	await _capture_sheet_b_color_accuracy()
	await _capture_sheet_c_24_population()
	await _capture_sheet_d_seed461_habitat()
	print("[GlimmerV3 Final Pigmentation] ALL LIVE GODOT CAPTURES COMPLETED SUCCESSFULLY.")
	get_tree().quit(0)


func _clear_stage() -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame


func _spawn_glimmer(parent: Node, app: GlimmerAppearance, pos: Vector2, height_px: float, face_left: bool = false, disable_shader: bool = false) -> GlimmerV3:
	var g := GLIMMER_SCENE.instantiate() as GlimmerV3
	parent.add_child(g)
	var s := height_px / MASTER_HEIGHT_PX
	g.position = pos
	g.scale = Vector2(-s if face_left else s, s)
	g.apply_appearance(app)
	if disable_shader:
		g.body_sprite.material = null
	return g


func _add_label(parent: Node, text: String, pos: Vector2, size: Vector2, font_size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.position = pos
	lbl.size = size
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	parent.add_child(lbl)


func _capture_viewport_png(vp: Viewport, filename: String) -> Image:
	for _i in range(4):
		await get_tree().process_frame
	var img := vp.get_texture().get_image()
	var path := OUTPUT_DIR.path_join(filename)
	img.save_png(path)
	print("[GlimmerV3 Final Capture] Saved ", path, " (", img.get_width(), "x", img.get_height(), ")")
	return img


func _capture_sheet_a_5x3_200px() -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(1320, 1280)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1F2630")
	bg.size = Vector2(1320.0, 1280.0)
	sv.add_child(bg)

	_add_label(sv, "REFINED 5x3 NATURAL PIGMENTATION MATRIX (~200 PX TALL PER INDIVIDUAL)", Vector2(0.0, 12.0), Vector2(1320.0, 36.0), 21, Color("#DCE6EE"))

	var col_w := 340.0
	var row_h := 224.0
	var gap_x := 22.0
	var gap_y := 12.0
	var start_x := 204.0
	var start_y := 86.0

	for c in range(3):
		var cx := start_x + float(c) * (col_w + gap_x)
		_add_label(sv, UNDERTONE_LABELS[c], Vector2(cx, start_y - 34.0), Vector2(col_w, 30.0), 18, Color("#B8CBD8"))

	for r in range(5):
		var ry := start_y + float(r) * (row_h + gap_y)
		_add_label(sv, DEPTH_LABELS[r], Vector2(20.0, ry), Vector2(168.0, row_h), 18, Color("#B8CBD8"), HORIZONTAL_ALIGNMENT_RIGHT)
		for c in range(3):
			var cx := start_x + float(c) * (col_w + gap_x)
			var panel := ColorRect.new()
			panel.color = Color("#28313D")
			panel.position = Vector2(cx, ry)
			panel.size = Vector2(col_w, row_h)
			sv.add_child(panel)

			var app := GlimmerAppearance.create_2d_reference(DEPTH_VALUES[r], UNDERTONE_VALUES[c])
			_spawn_glimmer(sv, app, Vector2(cx + col_w * 0.5, ry + row_h - 10.0), 200.0, false, false)

	await _capture_viewport_png(sv, "final_A_5x3_matrix_200px.png")


func _capture_sheet_b_color_accuracy() -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(1120, 560)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1F2630")
	bg.size = Vector2(1120.0, 560.0)
	sv.add_child(bg)

	_add_label(sv, "COLOR ACCURACY CHECK — ORIGINAL UNLIT LAGOON V2 vs MEDIUM NEUTRAL (SHADER)", Vector2(0.0, 14.0), Vector2(1120.0, 34.0), 20, Color("#DCE6EE"))

	var panel_w := 480.0
	var panel_h := 430.0
	var left_x := 64.0
	var right_x := 576.0
	var py := 74.0

	var p_left := ColorRect.new()
	p_left.color = Color("#28313D")
	p_left.position = Vector2(left_x, py)
	p_left.size = Vector2(panel_w, panel_h)
	sv.add_child(p_left)

	var p_right := ColorRect.new()
	p_right.color = Color("#28313D")
	p_right.position = Vector2(right_x, py)
	p_right.size = Vector2(panel_w, panel_h)
	sv.add_child(p_right)

	var ref_app := GlimmerAppearance.create_2d_reference(0.50, 0.00)
	# Left: Original Unlit Lagoon V2 Master (no shader material at all)
	_spawn_glimmer(sv, ref_app, Vector2(left_x + panel_w * 0.5, py + 390.0), 340.0, false, true)
	# Right: Medium Neutral rendered through glimmer_pigmentation.gdshader
	_spawn_glimmer(sv, ref_app, Vector2(right_x + panel_w * 0.5, py + 390.0), 340.0, false, false)

	_add_label(sv, "Original Unlit Lagoon V2 Master (No Shader)", Vector2(left_x, py + panel_h + 8.0), Vector2(panel_w, 30.0), 17, Color("#CFEAE4"))
	_add_label(sv, "Medium Neutral (Refined Pigmentation Shader)", Vector2(right_x, py + panel_h + 8.0), Vector2(panel_w, 30.0), 17, Color("#CFEAE4"))

	var img := await _capture_viewport_png(sv, "final_B_lagoon_v2_vs_medium_neutral.png")

	# Pixel-by-pixel color accuracy comparison between left panel and right panel
	var max_diff := 0.0
	var sum_diff := 0.0
	var px_count := 0
	for y in range(int(py), int(py + panel_h)):
		for x in range(int(panel_w)):
			var c1 := img.get_pixel(int(left_x) + x, y)
			var c2 := img.get_pixel(int(right_x) + x, y)
			var d := maxf(absf(c1.r - c2.r), maxf(absf(c1.g - c2.g), absf(c1.b - c2.b)))
			if d > max_diff:
				max_diff = d
			sum_diff += d
			px_count += 1
	var mean_diff := sum_diff / maxf(1.0, float(px_count))
	print("[GlimmerV3 Color Accuracy] Original Unlit V2 vs Medium Neutral: max_channel_diff=%.6f mean_channel_diff=%.6f (pixels=%d)" % [max_diff, mean_diff, px_count])


func _capture_sheet_c_24_population() -> void:
	await _clear_stage()
	var bg := ColorRect.new()
	bg.color = Color("#181E26")
	bg.size = Vector2(1440.0, 900.0)
	add_child(bg)

	# 24 naturally distributed individuals combining all bodies, eyes, mouths, markings & 2D pigmentation
	for i in range(24):
		var col := i % 6
		var row := i / 6
		var cell_rect := ColorRect.new()
		cell_rect.color = Color("#202832")
		cell_rect.position = Vector2(44.0 + col * 230.0, 28.0 + row * 214.0)
		cell_rect.size = Vector2(214.0, 198.0)
		add_child(cell_rect)

		var pos := Vector2(44.0 + col * 230.0 + 107.0, 28.0 + row * 214.0 + 188.0)
		var app := GlimmerAppearance.generate_from_seed(46100 + i * 97 + 13)
		_spawn_glimmer(self, app, pos, 168.0, (i % 4 == 3), false)

	await _capture_viewport_png(get_viewport(), "final_C_24_natural_population.png")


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


func _capture_sheet_d_seed461_habitat() -> void:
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

	# Six representative individuals spanning the full refined 2D pigmentation range
	# plus varied bodies, eyes, mouths, and derived markings
	var specs := [
		{"d": 0.00, "u": -1.0, "b": 0, "e": 0, "m": 1, "mk": 0}, # Very Pale Cool (Standard)
		{"d": 0.25, "u":  1.0, "b": 1, "e": 2, "m": 0, "mk": 1}, # Light Warm (Plump, Freckled)
		{"d": 0.50, "u":  0.0, "b": 2, "e": 1, "m": 2, "mk": 0}, # Medium Neutral / Lagoon Ref (Slender)
		{"d": 0.75, "u": -1.0, "b": 0, "e": 3, "m": 3, "mk": 2}, # Deep Cool (Standard, Spotted)
		{"d": 1.00, "u":  0.0, "b": 1, "e": 0, "m": 1, "mk": 4}, # Very Dark Neutral (Plump, Marbled)
		{"d": 1.00, "u":  1.0, "b": 2, "e": 2, "m": 0, "mk": 3}, # Very Dark Warm (Slender, Striped)
	]

	for i in range(mini(6, chosen.size())):
		var cell := chosen[i]
		var wpos := Vector2(cell.x * TILE_PX + 12.0, (cell.y + 1) * TILE_PX)
		var sp: Dictionary = specs[i]
		var app := GlimmerAppearance.create_2d_reference(float(sp["d"]), float(sp["u"]))
		app.body_variant = int(sp["b"]) as GlimmerAppearance.BodyVariant
		app.eye_variant = int(sp["e"]) as GlimmerAppearance.EyeVariant
		app.mouth_variant = int(sp["m"]) as GlimmerAppearance.MouthVariant
		app.marking_type = int(sp["mk"]) as GlimmerAppearance.MarkingType
		if app.marking_type != GlimmerAppearance.MarkingType.PLAIN:
			app.marking_intensity = 0.68
			app.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app.skin_color, app.pigmentation_depth, app.pigmentation_depth < 0.70)
		_spawn_glimmer(board, app, wpos, WORLD_GLIMMER_HEIGHT_PX, i >= 3, false)

	await _capture_viewport_png(get_viewport(), "final_D_seed461_habitat.png")
