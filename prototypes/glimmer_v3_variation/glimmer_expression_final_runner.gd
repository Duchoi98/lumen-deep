extends Node2D
## LUMEN DEEP — Facial Expression Final Refinement Runner (Godot 4.7).
## Strictly isolated preview scene: zero gameplay, animation, genetics, or simulation changes.
## Captures:
##   A: Neutral, Curious, and Frightened side by side across all 4 eye types
##   B: All 8 expressions at exact 48, 72, and 96 pixels tall
##   C: Six different Glimmers displaying different expressions inside real Seed 461 habitat
##   D: Close-up facial comparison on Very Pale, Medium Neutral, and Very Dark pigmentation

const Sim = preload("res://colony.gd")
const CavernViewScene = preload("res://scenes/world/CavernView.tscn")
const Actors = preload("res://actors.gd")
const GLIMMER_SCENE: PackedScene = preload("res://prototypes/glimmer_v3_variation/glimmer_v3.tscn")

const OUTPUT_DIR := "res://prototypes/glimmer_v3_variation/live_captures_expressions_final"
const CENTER := Vector2(720.0, 450.0)
const TILE_PX := 24.0
const MASTER_HEIGHT_PX := 675.0
const WORLD_GLIMMER_HEIGHT_PX := 36.0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	if not _run_lightweight_checks():
		push_error("[GlimmerV3 Expression Final] Technical checks FAILED.")
		get_tree().quit(1)
		return

	await _capture_preview_a_neutral_curious_frightened()
	await _capture_preview_b_scales_48_72_96()
	await _capture_preview_c_seed461_habitat()
	await _capture_preview_d_pigmentation_closeup()

	print("[GlimmerV3 Expression Final] ALL 4 LIVE GODOT CAPTURES COMPLETED SUCCESSFULLY.")
	get_tree().quit(0)


func _run_lightweight_checks() -> bool:
	var ok := true
	var g1 := GLIMMER_SCENE.instantiate() as GlimmerV3
	var g2 := GLIMMER_SCENE.instantiate() as GlimmerV3
	add_child(g1)
	add_child(g2)

	# 1. Verify shader isolation on body, left eye, right eye, and mouth
	if g1.body_sprite.material == g2.body_sprite.material:
		push_error("FAIL: Shared body ShaderMaterial.")
		ok = false
	if g1.eye_left_sprite.material == g2.eye_left_sprite.material or g1.eye_right_sprite.material == g2.eye_right_sprite.material:
		push_error("FAIL: Shared eye ShaderMaterial.")
		ok = false
	if g1.mouth_sprite.material == g2.mouth_sprite.material:
		push_error("FAIL: Shared mouth ShaderMaterial.")
		ok = false

	# 2. Verify appearance immutability, zero missing textures, and neutral restore
	var app := GlimmerAppearance.create_2d_reference(0.50, 0.00)
	var snap := GlimmerAppearance.create_2d_reference(0.50, 0.00)
	g1.apply_appearance(app)
	var orig_mouth := g1.mouth_sprite.texture
	var orig_eye_l := g1.eye_left_sprite.texture

	for ev in range(4):
		for mv in range(4):
			app.eye_variant = ev as GlimmerAppearance.EyeVariant
			app.mouth_variant = mv as GlimmerAppearance.MouthVariant
			g1.apply_appearance(app)
			for st in range(8):
				g1.apply_expression(st as GlimmerExpression.ExpressionState)
				if g1.eye_left_sprite.texture == null or g1.eye_right_sprite.texture == null or g1.mouth_sprite.texture == null:
					push_error("FAIL: Missing texture for eye=%d mouth=%d state=%d" % [ev, mv, st])
					ok = false

	app.eye_variant = snap.eye_variant
	app.mouth_variant = snap.mouth_variant
	g1.apply_appearance(app)
	g1.reset_expression_to_neutral()
	if g1.eye_left_sprite.texture != orig_eye_l or g1.mouth_sprite.texture != orig_mouth:
		push_error("FAIL: Neutral restore mismatch.")
		ok = false

	# 3. Verify mouth dark_skin_boost is strictly 0.0 on Medium Neutral and active on Very Dark
	var mmat := g1.mouth_sprite.material as ShaderMaterial
	var med_boost := float(mmat.get_shader_parameter("dark_skin_boost"))
	g2.apply_appearance(GlimmerAppearance.create_2d_reference(0.95, 0.00))
	var dark_boost := float((g2.mouth_sprite.material as ShaderMaterial).get_shader_parameter("dark_skin_boost"))
	if med_boost > 0.001 or dark_boost < 0.70:
		push_error("FAIL: Unexpected dark_skin_boost (med=%.3f, dark=%.3f)" % [med_boost, dark_boost])
		ok = false

	g1.queue_free()
	g2.queue_free()
	if ok:
		print("[GlimmerV3 Expression Final] PASS: 4x4x8 textures, neutral restore, shader isolation (body/eyes/mouth), dark_skin_boost(med=%.2f, dark=%.2f)." % [med_boost, dark_boost])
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
	print("[GlimmerV3 Expression Final] Saved ", path, " (", img.get_width(), "x", img.get_height(), ")")


func _capture_preview_a_neutral_curious_frightened() -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(1140, 1020)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1D242E")
	bg.size = Vector2(1140.0, 1020.0)
	sv.add_child(bg)

	_add_label(sv, "PREVIEW A — NEUTRAL, CURIOUS & FRIGHTENED ACROSS ALL FOUR EYE TYPES", Vector2(0.0, 12.0), Vector2(1140.0, 34.0), 20, Color("#DCE6EE"))

	var expr_cols := [
		GlimmerExpression.ExpressionState.NEUTRAL,
		GlimmerExpression.ExpressionState.CURIOUS,
		GlimmerExpression.ExpressionState.FRIGHTENED,
	]
	var row_specs := [
		{"label": "Round Eyes\n(Gentle Smile)",   "eye": GlimmerAppearance.EyeVariant.ROUND,  "mouth": GlimmerAppearance.MouthVariant.GENTLE_SMILE},
		{"label": "Oval Eyes\n(Wavy Smile)",      "eye": GlimmerAppearance.EyeVariant.OVAL,   "mouth": GlimmerAppearance.MouthVariant.WAVY_SMILE},
		{"label": "Gentle Eyes\n(Small Smile)",   "eye": GlimmerAppearance.EyeVariant.GENTLE, "mouth": GlimmerAppearance.MouthVariant.SMALL_SMILE},
		{"label": "Almond Eyes\n(Relaxed Neut.)", "eye": GlimmerAppearance.EyeVariant.ALMOND, "mouth": GlimmerAppearance.MouthVariant.RELAXED_NEUTRAL},
	]

	var col_w := 284.0
	var row_h := 214.0
	var gap_x := 16.0
	var gap_y := 12.0
	var start_x := 228.0
	var start_y := 86.0

	for c in range(expr_cols.size()):
		var cx := start_x + float(c) * (col_w + gap_x)
		_add_label(sv, GlimmerExpression.get_expression_name(expr_cols[c]), Vector2(cx, start_y - 34.0), Vector2(col_w, 28.0), 18, Color("#B8CBD8"))

	for r in range(row_specs.size()):
		var ry := start_y + float(r) * (row_h + gap_y)
		var rs: Dictionary = row_specs[r]
		_add_label(sv, rs["label"], Vector2(16.0, ry), Vector2(198.0, row_h), 16, Color("#B8CBD8"), HORIZONTAL_ALIGNMENT_RIGHT)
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
			_spawn_glimmer(sv, app, expr_cols[c], Vector2(cx + col_w * 0.5, ry + row_h - 10.0), 196.0, false)

	await _capture_viewport_png(sv, "expr_final_A_neutral_curious_frightened.png")


func _capture_preview_b_scales_48_72_96() -> void:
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

	_add_label(sv, "PREVIEW B — ALL EIGHT EXPRESSIONS AT 96 px, 72 px & 48 px TALL", Vector2(0.0, 12.0), Vector2(1360.0, 34.0), 19, Color("#DCE6EE"))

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

	await _capture_viewport_png(sv, "expr_final_B_readability_48_72_96.png")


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


func _capture_preview_c_seed461_habitat() -> void:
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

	# 6 distinct Glimmers with 6 different expressions (including Curious and Frightened)
	var habitat_exprs := [
		GlimmerExpression.ExpressionState.HAPPY,
		GlimmerExpression.ExpressionState.CURIOUS,
		GlimmerExpression.ExpressionState.FRIGHTENED,
		GlimmerExpression.ExpressionState.DETERMINED,
		GlimmerExpression.ExpressionState.SAD,
		GlimmerExpression.ExpressionState.SLEEPY,
	]
	var habitat_seeds := [46107, 46204, 46301, 46398, 46495, 46592]

	for i in range(mini(6, chosen.size())):
		var cell := chosen[i]
		var wpos := Vector2(cell.x * TILE_PX + 12.0, (cell.y + 1) * TILE_PX)
		var app := GlimmerAppearance.generate_from_seed(habitat_seeds[i])
		_spawn_glimmer(board, app, habitat_exprs[i], wpos, WORLD_GLIMMER_HEIGHT_PX, i >= 3)

	await _capture_viewport_png(get_viewport(), "expr_final_C_seed461_habitat.png")


func _capture_preview_d_pigmentation_closeup() -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(1180, 1020)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1D242E")
	bg.size = Vector2(1180.0, 1020.0)
	sv.add_child(bg)

	_add_label(sv, "PREVIEW D — CLOSE-UP FACIAL COMPARISON (Very Pale, Medium Neutral & Very Dark)", Vector2(0.0, 12.0), Vector2(1180.0, 34.0), 19, Color("#DCE6EE"))

	var pig_cols := [
		{"name": "Very Pale (Neutral)", "depth": 0.04, "undertone": 0.00},
		{"name": "Medium Neutral (Lagoon)", "depth": 0.50, "undertone": 0.00},
		{"name": "Very Dark (Neutral)", "depth": 0.95, "undertone": 0.00},
	]
	var expr_rows := [
		GlimmerExpression.ExpressionState.NEUTRAL,
		GlimmerExpression.ExpressionState.CURIOUS,
		GlimmerExpression.ExpressionState.FRIGHTENED,
		GlimmerExpression.ExpressionState.SAD,
	]

	var col_w := 312.0
	var row_h := 214.0
	var gap_x := 16.0
	var gap_y := 12.0
	var start_x := 184.0
	var start_y := 86.0

	for c in range(pig_cols.size()):
		var cx := start_x + float(c) * (col_w + gap_x)
		_add_label(sv, pig_cols[c]["name"], Vector2(cx, start_y - 34.0), Vector2(col_w, 28.0), 17, Color("#B8CBD8"))

	for r in range(expr_rows.size()):
		var ry := start_y + float(r) * (row_h + gap_y)
		_add_label(sv, GlimmerExpression.get_expression_name(expr_rows[r]), Vector2(16.0, ry), Vector2(154.0, row_h), 17, Color("#B8CBD8"), HORIZONTAL_ALIGNMENT_RIGHT)
		for c in range(pig_cols.size()):
			var cx := start_x + float(c) * (col_w + gap_x)
			var clip_box := Control.new()
			clip_box.position = Vector2(cx, ry)
			clip_box.size = Vector2(col_w, row_h)
			clip_box.clip_contents = true
			sv.add_child(clip_box)

			var panel := ColorRect.new()
			panel.color = Color("#27303C")
			panel.size = Vector2(col_w, row_h)
			clip_box.add_child(panel)

			var pc: Dictionary = pig_cols[c]
			var app := GlimmerAppearance.create_2d_reference(float(pc["depth"]), float(pc["undertone"]))
			app.eye_variant = GlimmerAppearance.EyeVariant.ROUND
			app.mouth_variant = GlimmerAppearance.MouthVariant.WAVY_SMILE
			# Frame closely on the face (master face center ~370px above ground, scaled at 420px body height)
			var face_height := 430.0
			var s := face_height / MASTER_HEIGHT_PX
			var face_above_ground := 368.0 * s
			var spawn_pos := Vector2(col_w * 0.5 - 18.0, row_h * 0.52 + face_above_ground)
			_spawn_glimmer(clip_box, app, expr_rows[r], spawn_pos, face_height, false)

	await _capture_viewport_png(sv, "expr_final_D_dark_readability_closeup.png")
