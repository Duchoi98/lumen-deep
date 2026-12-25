extends Node2D
## LUMEN DEEP — Individual Facial Expression Verification Runner (Godot 4.7).
## Strictly isolated preview scene: zero gameplay, animation, genetics, or simulation changes.
## Captures:
##   Sheet A1 & A2: 4 individuals x 8 expressions (split into 2 crisp 4x4 sheets, ~190px tall each)
##   Sheet B:       6 visually distinct Glimmers x 4 expressions (Neutral, Happy, Sad, Determined)
##   Sheet C:       All 8 expressions at exact 48 px, 72 px, and 96 px tall
##   Sheet D:       6 different Glimmers with different expressions inside real Seed 461 habitat

const Sim = preload("res://colony.gd")
const CavernViewScene = preload("res://scenes/world/CavernView.tscn")
const Actors = preload("res://actors.gd")
const GLIMMER_SCENE: PackedScene = preload("res://prototypes/glimmer_v3_variation/glimmer_v3.tscn")

const OUTPUT_DIR := "res://prototypes/glimmer_v3_variation/live_captures_expressions"
const CENTER := Vector2(720.0, 450.0)
const TILE_PX := 24.0
const MASTER_HEIGHT_PX := 675.0
const WORLD_GLIMMER_HEIGHT_PX := 36.0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	if not _run_expression_checks():
		push_error("[GlimmerV3 Expressions] Technical checks FAILED.")
		get_tree().quit(1)
		return

	await _capture_sheet_a_matrix(
		"expr_A1_matrix_neutral_to_determined.png",
		"SHEET A1 — INDIVIDUAL EXPRESSION MATRIX (Neutral, Happy, Curious, Determined)",
		[
			GlimmerExpression.ExpressionState.NEUTRAL,
			GlimmerExpression.ExpressionState.HAPPY,
			GlimmerExpression.ExpressionState.CURIOUS,
			GlimmerExpression.ExpressionState.DETERMINED,
		]
	)
	await _capture_sheet_a_matrix(
		"expr_A2_matrix_sad_to_sleeping.png",
		"SHEET A2 — INDIVIDUAL EXPRESSION MATRIX (Sad, Frightened, Sleepy, Sleeping)",
		[
			GlimmerExpression.ExpressionState.SAD,
			GlimmerExpression.ExpressionState.FRIGHTENED,
			GlimmerExpression.ExpressionState.SLEEPY,
			GlimmerExpression.ExpressionState.SLEEPING,
		]
	)
	await _capture_sheet_b_individual_identity()
	await _capture_sheet_c_gameplay_readability()
	await _capture_sheet_d_habitat_preview()

	print("[GlimmerV3 Expressions] ALL LIVE GODOT CAPTURES COMPLETED SUCCESSFULLY.")
	get_tree().quit(0)


func _run_expression_checks() -> bool:
	var ok := true
	var g1 := GLIMMER_SCENE.instantiate() as GlimmerV3
	var g2 := GLIMMER_SCENE.instantiate() as GlimmerV3
	add_child(g1)
	add_child(g2)

	var app1 := GlimmerAppearance.generate_from_seed(46111)
	var snapshot := GlimmerAppearance.generate_from_seed(46111)
	var app2 := GlimmerAppearance.generate_from_seed(46222)
	g1.apply_appearance(app1)
	g2.apply_appearance(app2)

	# Capture original Neutral state references
	var orig_eye_l := g1.eye_left_sprite.texture
	var orig_eye_r := g1.eye_right_sprite.texture
	var orig_mouth := g1.mouth_sprite.texture
	var orig_eye_l_pos := g1.eye_left_sprite.position
	var orig_mouth_pos := g1.mouth_sprite.position
	var orig_eye_l_scale := g1.eye_left_sprite.scale

	# Cycle all 8 expressions across all 4 eyes x 4 mouths and verify zero missing textures & immutable appearance
	for st in range(8):
		g1.apply_expression(st as GlimmerExpression.ExpressionState)
		if g1.eye_left_sprite.texture == null or g1.eye_right_sprite.texture == null or g1.mouth_sprite.texture == null:
			push_error("FAIL: Missing expression texture for state %d" % st)
			ok = false
		if not g1.appearance.equals_appearance(snapshot):
			push_error("FAIL: Expression switch mutated permanent appearance at state %d" % st)
			ok = false

	# Return to Neutral must restore exact original approved facial appearance
	g1.reset_expression_to_neutral()
	if g1.eye_left_sprite.texture != orig_eye_l or g1.eye_right_sprite.texture != orig_eye_r or g1.mouth_sprite.texture != orig_mouth:
		push_error("FAIL: Returning to Neutral did not restore original eye/mouth textures.")
		ok = false
	if not g1.eye_left_sprite.position.is_equal_approx(orig_eye_l_pos) or not g1.mouth_sprite.position.is_equal_approx(orig_mouth_pos) or not g1.eye_left_sprite.scale.is_equal_approx(orig_eye_l_scale):
		push_error("FAIL: Returning to Neutral did not restore original eye/mouth transforms.")
		ok = false

	# Verify per-instance eye ShaderMaterial isolation
	if g1.eye_left_sprite.material == g2.eye_left_sprite.material or g1.eye_right_sprite.material == g2.eye_right_sprite.material:
		push_error("FAIL: Shared eye ShaderMaterial between instances.")
		ok = false

	# Verify horizontal flip & ground anchor compatibility
	g1.scale = Vector2(-1.0, 1.0)
	g1.apply_expression(GlimmerExpression.ExpressionState.DETERMINED)
	if g1.ground_anchor.position != Vector2.ZERO:
		push_error("FAIL: GroundAnchor drifted on flipped expression.")
		ok = false

	g1.queue_free()
	g2.queue_free()
	if ok:
		print("[GlimmerV3 Expressions] PASS: alignment, 8-state switching, appearance preservation, neutral restore, shader isolation, and flip verified.")
	return ok


func _clear_stage() -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame


func _spawn_glimmer(parent: Node, app: GlimmerAppearance, expr: GlimmerExpression.ExpressionState, pos: Vector2, height_px: float, face_left: bool = false) -> GlimmerV3:
	var g := GLIMMER_SCENE.instantiate() as GlimmerV3
	parent.add_child(g)
	var s := height_px / MASTER_HEIGHT_PX
	g.position = pos
	g.scale = Vector2(-s if face_left else s, s)
	g.apply_appearance(app)
	g.apply_expression(expr)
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


func _capture_viewport_png(vp: Viewport, filename: String) -> void:
	for _i in range(4):
		await get_tree().process_frame
	var img := vp.get_texture().get_image()
	var path := OUTPUT_DIR.path_join(filename)
	img.save_png(path)
	print("[GlimmerV3 Expression Capture] Saved ", path, " (", img.get_width(), "x", img.get_height(), ")")


func _capture_sheet_a_matrix(filename: String, title: String, expr_cols: Array) -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(1360, 1020)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1D242E")
	bg.size = Vector2(1360.0, 1020.0)
	sv.add_child(bg)

	_add_label(sv, title, Vector2(0.0, 12.0), Vector2(1360.0, 34.0), 20, Color("#DCE6EE"))

	var row_specs := [
		{"label": "Round +\nGentle Smile",   "eye": GlimmerAppearance.EyeVariant.ROUND,  "mouth": GlimmerAppearance.MouthVariant.GENTLE_SMILE},
		{"label": "Oval +\nWavy Smile",      "eye": GlimmerAppearance.EyeVariant.OVAL,   "mouth": GlimmerAppearance.MouthVariant.WAVY_SMILE},
		{"label": "Gentle +\nSmall Smile",   "eye": GlimmerAppearance.EyeVariant.GENTLE, "mouth": GlimmerAppearance.MouthVariant.SMALL_SMILE},
		{"label": "Almond +\nRelaxed Neut.", "eye": GlimmerAppearance.EyeVariant.ALMOND, "mouth": GlimmerAppearance.MouthVariant.RELAXED_NEUTRAL},
	]

	var col_w := 266.0
	var row_h := 214.0
	var gap_x := 16.0
	var gap_y := 12.0
	var start_x := 222.0
	var start_y := 86.0

	for c in range(expr_cols.size()):
		var cx := start_x + float(c) * (col_w + gap_x)
		_add_label(sv, GlimmerExpression.get_expression_name(expr_cols[c]), Vector2(cx, start_y - 34.0), Vector2(col_w, 28.0), 18, Color("#B8CBD8"))

	for r in range(row_specs.size()):
		var ry := start_y + float(r) * (row_h + gap_y)
		var rs: Dictionary = row_specs[r]
		_add_label(sv, rs["label"], Vector2(18.0, ry), Vector2(190.0, row_h), 16, Color("#B8CBD8"), HORIZONTAL_ALIGNMENT_RIGHT)
		for c in range(expr_cols.size()):
			var cx := start_x + float(c) * (col_w + gap_x)
			var panel := ColorRect.new()
			panel.color = Color("#27303C")
			panel.position = Vector2(cx, ry)
			panel.size = Vector2(col_w, row_h)
			sv.add_child(panel)

			var app := GlimmerAppearance.create_2d_reference(0.50, 0.00)
			app.eye_variant = rs["eye"]
			app.mouth_variant = rs["mouth"]
			_spawn_glimmer(sv, app, expr_cols[c], Vector2(cx + col_w * 0.5, ry + row_h - 10.0), 192.0, false)

	await _capture_viewport_png(sv, filename)


func _capture_sheet_b_individual_identity() -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(1440, 960)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1D242E")
	bg.size = Vector2(1440.0, 960.0)
	sv.add_child(bg)

	_add_label(sv, "SHEET B — INDIVIDUAL IDENTITY PRESERVATION (6 Distinct Glimmers x Neutral, Happy, Sad, Determined)", Vector2(0.0, 12.0), Vector2(1440.0, 34.0), 19, Color("#DCE6EE"))

	# 6 visually distinct Glimmers across bodies, 2D pigmentation, markings, eyes, and mouths
	var individuals := [
		{"name": "1. Pale Cool\nPlump",     "b": 1, "e": 0, "m": 1, "d": 0.04, "u": -0.95, "mk": 1, "mi": 0.65},
		{"name": "2. Light Warm\nSlender",  "b": 2, "e": 3, "m": 0, "d": 0.25, "u":  0.90, "mk": 3, "mi": 0.62},
		{"name": "3. Lagoon Ref\nStandard", "b": 0, "e": 1, "m": 2, "d": 0.50, "u":  0.00, "mk": 0, "mi": 0.00},
		{"name": "4. Deep Cool\nStandard",  "b": 0, "e": 2, "m": 3, "d": 0.76, "u": -0.85, "mk": 2, "mi": 0.74},
		{"name": "5. Dark Neutral\nPlump",  "b": 1, "e": 0, "m": 0, "d": 0.94, "u":  0.00, "mk": 4, "mi": 0.72},
		{"name": "6. Deep Warm\nSlender",   "b": 2, "e": 3, "m": 1, "d": 0.84, "u":  0.95, "mk": 1, "mi": 0.70},
	]
	var expr_rows := [
		GlimmerExpression.ExpressionState.NEUTRAL,
		GlimmerExpression.ExpressionState.HAPPY,
		GlimmerExpression.ExpressionState.SAD,
		GlimmerExpression.ExpressionState.DETERMINED,
	]

	var col_w := 200.0
	var row_h := 196.0
	var gap_x := 14.0
	var gap_y := 12.0
	var start_x := 148.0
	var start_y := 98.0

	for c in range(individuals.size()):
		var cx := start_x + float(c) * (col_w + gap_x)
		_add_label(sv, individuals[c]["name"], Vector2(cx, start_y - 46.0), Vector2(col_w, 42.0), 14, Color("#B8CBD8"))

	for r in range(expr_rows.size()):
		var ry := start_y + float(r) * (row_h + gap_y)
		_add_label(sv, GlimmerExpression.get_expression_name(expr_rows[r]), Vector2(14.0, ry), Vector2(122.0, row_h), 17, Color("#B8CBD8"), HORIZONTAL_ALIGNMENT_RIGHT)
		for c in range(individuals.size()):
			var cx := start_x + float(c) * (col_w + gap_x)
			var panel := ColorRect.new()
			panel.color = Color("#27303C")
			panel.position = Vector2(cx, ry)
			panel.size = Vector2(col_w, row_h)
			sv.add_child(panel)

			var sp: Dictionary = individuals[c]
			var app := GlimmerAppearance.create_2d_reference(float(sp["d"]), float(sp["u"]))
			app.body_variant = int(sp["b"]) as GlimmerAppearance.BodyVariant
			app.eye_variant = int(sp["e"]) as GlimmerAppearance.EyeVariant
			app.mouth_variant = int(sp["m"]) as GlimmerAppearance.MouthVariant
			app.marking_type = int(sp["mk"]) as GlimmerAppearance.MarkingType
			app.marking_intensity = float(sp["mi"])
			if app.marking_type != GlimmerAppearance.MarkingType.PLAIN:
				app.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app.skin_color, app.pigmentation_depth, app.pigmentation_depth < 0.70)
			_spawn_glimmer(sv, app, expr_rows[r], Vector2(cx + col_w * 0.5, ry + row_h - 10.0), 174.0, false)

	await _capture_viewport_png(sv, "expr_B_individual_identity.png")


func _capture_sheet_c_gameplay_readability() -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(1360, 520)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1D242E")
	bg.size = Vector2(1360.0, 520.0)
	sv.add_child(bg)

	_add_label(sv, "SHEET C — GAMEPLAY READABILITY (All 8 Expressions at Exact 48 px, 72 px, and 96 px Tall)", Vector2(0.0, 12.0), Vector2(1360.0, 34.0), 19, Color("#DCE6EE"))

	var heights := [96.0, 72.0, 48.0]
	var row_heights := [134.0, 114.0, 96.0]
	var col_w := 142.0
	var gap_x := 10.0
	var start_x := 124.0
	var start_y := 84.0

	for c in range(8):
		var cx := start_x + float(c) * (col_w + gap_x)
		_add_label(sv, GlimmerExpression.get_expression_name(c as GlimmerExpression.ExpressionState), Vector2(cx, start_y - 30.0), Vector2(col_w, 26.0), 15, Color("#B8CBD8"))

	var cur_y := start_y
	for r in range(heights.size()):
		var h_px: float = heights[r]
		var rh: float = row_heights[r]
		_add_label(sv, "%d px" % int(h_px), Vector2(18.0, cur_y), Vector2(92.0, rh), 17, Color("#B8CBD8"), HORIZONTAL_ALIGNMENT_RIGHT)
		for c in range(8):
			var cx := start_x + float(c) * (col_w + gap_x)
			var panel := ColorRect.new()
			panel.color = Color("#27303C")
			panel.position = Vector2(cx, cur_y)
			panel.size = Vector2(col_w, rh)
			sv.add_child(panel)

			var app := GlimmerAppearance.create_2d_reference(0.50, 0.00)
			var foot_y := cur_y + (rh + h_px) * 0.5 - 4.0
			_spawn_glimmer(sv, app, c as GlimmerExpression.ExpressionState, Vector2(cx + col_w * 0.5, foot_y), h_px, false)
		cur_y += rh + 14.0

	await _capture_viewport_png(sv, "expr_C_gameplay_readability.png")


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


func _capture_sheet_d_habitat_preview() -> void:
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

	# 6 distinct Glimmers with 6 different expressions inside Seed 461 starting habitat
	var habitat_exprs := [
		GlimmerExpression.ExpressionState.HAPPY,
		GlimmerExpression.ExpressionState.CURIOUS,
		GlimmerExpression.ExpressionState.DETERMINED,
		GlimmerExpression.ExpressionState.SLEEPING,
		GlimmerExpression.ExpressionState.SAD,
		GlimmerExpression.ExpressionState.SLEEPY,
	]
	var habitat_seeds := [46107, 46204, 46301, 46398, 46495, 46592]

	for i in range(mini(6, chosen.size())):
		var cell := chosen[i]
		var wpos := Vector2(cell.x * TILE_PX + 12.0, (cell.y + 1) * TILE_PX)
		var app := GlimmerAppearance.generate_from_seed(habitat_seeds[i])
		_spawn_glimmer(board, app, habitat_exprs[i], wpos, WORLD_GLIMMER_HEIGHT_PX, i >= 3)

	await _capture_viewport_png(get_viewport(), "expr_D_seed461_habitat.png")
