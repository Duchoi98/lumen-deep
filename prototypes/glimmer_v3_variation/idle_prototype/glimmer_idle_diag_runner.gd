extends Node2D
## LUMEN DEEP — V3 Idle Rig Deformation Diagnosis Validation & Capture Runner (Godot 4.7).
## Captures directly from actual running Godot scenes:
##   - Lightweight geometric validation (bulb boundary distance invariance, triangle inversion, stretch)
##   - VIDEO A: 60 FPS x 15.0s (900 frames) close-up Standard Glimmer on neutral background
##   - VIDEO B: 30 FPS x 10.0s (300 frames) 3 independently animated Standard Glimmers in Seed 461 habitat
##   - IMAGE C: Single high-res PNG comparing enlarged Antenna Bulb & Curled Tail at rest vs extremes + mesh/weights

const Sim = preload("res://colony.gd")
const CavernViewScene = preload("res://scenes/world/CavernView.tscn")
const Actors = preload("res://actors.gd")
const IDLE_SCENE: PackedScene = preload("res://prototypes/glimmer_v3_variation/idle_prototype/glimmer_v3_idle.tscn")

const OUT_BASE := "res://prototypes/glimmer_v3_variation/idle_prototype/captures_v2"
const TILE_PX := 24.0
const MASTER_HEIGHT_PX := 675.0
const WORLD_GLIMMER_HEIGHT_PX := 36.0


class CloseupMeshOverlay extends Node2D:
	var target_glimmer: GlimmerV3Idle
	var show_weights: bool = true

	const REGION_COLORS := {
		"GroundRoot":   Color(0.47, 0.55, 0.67, 0.38),
		"TorsoLower":   Color(0.35, 0.71, 0.86, 0.38),
		"BellyBreath":  Color(1.00, 0.82, 0.35, 0.45),
		"TorsoUpper":   Color(0.31, 0.84, 0.75, 0.38),
		"Head":         Color(0.43, 0.94, 0.59, 0.32),
		"AntennaBase":  Color(1.00, 0.63, 0.31, 0.48),
		"AntennaMid":   Color(1.00, 0.47, 0.24, 0.48),
		"AntennaTip":   Color(1.00, 0.35, 0.35, 0.48),
		"AntennaBulb":  Color(1.00, 0.92, 0.24, 0.52),
		"GillLeft":     Color(0.96, 0.47, 0.76, 0.45),
		"GillLeftTip":  Color(1.00, 0.27, 0.63, 0.48),
		"GillRight":    Color(0.96, 0.47, 0.76, 0.45),
		"GillRightTip": Color(1.00, 0.27, 0.63, 0.48),
		"TailBase":     Color(0.59, 0.47, 1.00, 0.45),
		"TailMid1":     Color(0.51, 0.37, 1.00, 0.48),
		"TailMid2":     Color(0.41, 0.29, 0.96, 0.50),
		"TailTip":      Color(0.73, 0.37, 1.00, 0.55),
	}

	func _draw() -> void:
		if target_glimmer == null:
			return
		var data := target_glimmer.get_rig_data()
		var poly: PackedVector2Array = target_glimmer.body_mesh.polygon
		var tris: Array = data["polygons"]
		var raw_weights: Array = data["weights"]
		var bone_specs: Array = data["bones"]
		var num_b := bone_specs.size()

		for t in tris:
			var i0 := int(t[0])
			var i1 := int(t[1])
			var i2 := int(t[2])
			var p0 := poly[i0]
			var p1 := poly[i1]
			var p2 := poly[i2]
			if show_weights:
				var best_b := 0
				var best_w := -1.0
				for bi in range(num_b):
					var sw := float(raw_weights[bi][i0]) + float(raw_weights[bi][i1]) + float(raw_weights[bi][i2])
					if sw > best_w:
						best_w = sw
						best_b = bi
				var bname: String = bone_specs[best_b]["name"]
				var col: Color = REGION_COLORS.get(bname, Color(1, 1, 1, 0.25))
				draw_colored_polygon(PackedVector2Array([p0, p1, p2]), col)
			draw_polyline(PackedVector2Array([p0, p1, p2, p0]), Color(0.55, 0.92, 1.0, 0.42), 1.0)

		for spec in bone_specs:
			var bname: String = spec["name"]
			var pname: String = spec["parent"]
			var b: Bone2D = target_glimmer.bones[bname]
			var bpos := target_glimmer.to_local(b.global_position)
			if pname != "":
				var pb: Bone2D = target_glimmer.bones[pname]
				var ppos := target_glimmer.to_local(pb.global_position)
				draw_line(ppos, bpos, Color(1.0, 0.95, 0.40, 0.95), 3.0)
		for spec in bone_specs:
			var b: Bone2D = target_glimmer.bones[spec["name"]]
			var bpos := target_glimmer.to_local(b.global_position)
			draw_circle(bpos, 5.5, Color(1.0, 0.25, 0.25, 1.0))
			draw_arc(bpos, 5.5, 0.0, TAU, 16, Color(1, 1, 1, 1), 1.5)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_BASE)
	DirAccess.make_dir_recursive_absolute(OUT_BASE.path_join("frames_A"))
	DirAccess.make_dir_recursive_absolute(OUT_BASE.path_join("frames_B"))

	var extremes := _run_geometry_validation()
	if not extremes["ok"]:
		push_error("[IdleDiag] Geometric validation FAILED.")
		get_tree().quit(1)
		return

	await _capture_image_c_deformation_comparison(extremes)
	await _capture_video_a_60fps()
	await _capture_video_b_30fps_seed461()

	print("[IdleDiag] ALL DIAGNOSTIC VALIDATIONS AND CAPTURES COMPLETED SUCCESSFULLY.")
	get_tree().quit(0)


func _compute_skinned_positions(g: GlimmerV3Idle, data: Dictionary, bone_rest_world_inv: Array[Transform2D]) -> PackedVector2Array:
	var poly: PackedVector2Array = g.body_mesh.polygon
	var bone_specs: Array = data["bones"]
	var raw_weights: Array = data["weights"]
	var num_b := bone_specs.size()
	var num_v := poly.size()

	var skin_xforms: Array[Transform2D] = []
	skin_xforms.resize(num_b)
	for bi in range(num_b):
		var b: Bone2D = g.bones[bone_specs[bi]["name"]]
		var cur_local: Transform2D = g.global_transform.affine_inverse() * b.global_transform
		skin_xforms[bi] = cur_local * bone_rest_world_inv[bi]

	var out := PackedVector2Array()
	out.resize(num_v)
	for vi in range(num_v):
		var p := poly[vi]
		var acc := Vector2.ZERO
		for bi in range(num_b):
			var w := float(raw_weights[bi][vi])
			if w > 0.0:
				acc += (skin_xforms[bi] * p) * w
		out[vi] = acc
	return out


func _run_geometry_validation() -> Dictionary:
	var g := IDLE_SCENE.instantiate() as GlimmerV3Idle
	add_child(g)
	g.idle_controller.auto_advance = false
	g.apply_appearance(_make_ref_appearance())
	g.apply_expression(GlimmerExpression.ExpressionState.NEUTRAL)

	var data := g.get_rig_data()
	var bone_specs: Array = data["bones"]
	var num_b := bone_specs.size()

	# Capture exact rest world-to-glimmer inverse transforms
	var rest_inv: Array[Transform2D] = []
	rest_inv.resize(num_b)
	for bi in range(num_b):
		var b: Bone2D = g.bones[bone_specs[bi]["name"]]
		var rest_local: Transform2D = g.global_transform.affine_inverse() * b.global_transform
		rest_inv[bi] = rest_local.affine_inverse()

	var rest_pos := _compute_skinned_positions(g, data, rest_inv)
	var tris: Array = data["polygons"]
	var bulb_verts: Array = data.get("bulb_vertices", [])
	var sample_bulb: Array[int] = []
	var stride := maxi(1, int(bulb_verts.size() / 18))
	for i in range(0, bulb_verts.size(), stride):
		sample_bulb.append(int(bulb_verts[i]))

	# Precompute rest pairwise distances among representative bulb vertices
	var rest_bulb_dists := {}
	for i in range(sample_bulb.size()):
		for j in range(i + 1, sample_bulb.size()):
			var vi := sample_bulb[i]
			var vj := sample_bulb[j]
			rest_bulb_dists[Vector2i(vi, vj)] = rest_pos[vi].distance_to(rest_pos[vj])

	# Precompute rest edge lengths for stretch ratio audit
	var rest_tri_edges: Array = []
	rest_tri_edges.resize(tris.size())
	for ti in range(tris.size()):
		var t: Array = tris[ti]
		var a := rest_pos[int(t[0])]
		var b := rest_pos[int(t[1])]
		var c := rest_pos[int(t[2])]
		rest_tri_edges[ti] = Vector3(a.distance_to(b), b.distance_to(c), c.distance_to(a))

	# Step across full 15.0s @ 60fps (validate every 3rd frame = 300 samples across full motion)
	g.idle_controller.bind_glimmer(g, 46101)
	var max_bulb_dist_err := 0.0
	var inverted_tris := 0
	var max_stretch_ratio := 1.0
	var max_ground_drift := 0.0

	var bulb_min_x := 1e9
	var bulb_max_x := -1e9
	var t_bulb_min := 0.0
	var t_bulb_max := 0.0

	var tail_min_x := 1e9
	var tail_max_x := -1e9
	var t_tail_min := 0.0
	var t_tail_max := 0.0

	for f in range(900):
		g.idle_controller.step(1.0 / 60.0)
		var cur_t := float(f + 1) / 60.0
		var b_x := (g.bones["AntennaBulb"] as Bone2D).global_position.x
		if b_x < bulb_min_x:
			bulb_min_x = b_x
			t_bulb_min = cur_t
		if b_x > bulb_max_x:
			bulb_max_x = b_x
			t_bulb_max = cur_t

		var tail_x := (g.bones["TailTip"] as Bone2D).global_position.x
		if tail_x < tail_min_x:
			tail_min_x = tail_x
			t_tail_min = cur_t
		if tail_x > tail_max_x:
			tail_max_x = tail_x
			t_tail_max = cur_t

		if f % 3 != 0:
			continue

		var g_drift := g.ground_anchor.global_position.distance_to(g.global_position)
		max_ground_drift = maxf(max_ground_drift, g_drift)

		var def_pos := _compute_skinned_positions(g, data, rest_inv)

		# 1. Bulb pairwise distance invariance
		for pair in rest_bulb_dists.keys():
			var d_cur := def_pos[pair.x].distance_to(def_pos[pair.y])
			var err := absf(d_cur - float(rest_bulb_dists[pair]))
			if err > max_bulb_dist_err:
				max_bulb_dist_err = err

		# 2. Triangle inversion & edge stretch ratio across all 4,527 triangles
		for ti in range(tris.size()):
			var t: Array = tris[ti]
			var p0 := def_pos[int(t[0])]
			var p1 := def_pos[int(t[1])]
			var p2 := def_pos[int(t[2])]
			var area2 := (p1.x - p0.x) * (p2.y - p0.y) - (p1.y - p0.y) * (p2.x - p0.x)
			if area2 <= 0.0:
				inverted_tris += 1
			var re: Vector3 = rest_tri_edges[ti]
			var r0 := p0.distance_to(p1) / maxf(re.x, 0.001)
			var r1 := p1.distance_to(p2) / maxf(re.y, 0.001)
			var r2 := p2.distance_to(p0) / maxf(re.z, 0.001)
			var mr := maxf(r0, maxf(r1, r2))
			if mr > max_stretch_ratio:
				max_stretch_ratio = mr

	g.queue_free()
	var ok := (max_bulb_dist_err < 0.01) and (inverted_tris == 0) and (max_ground_drift < 0.001)
	print("[IdleDiag] GEOMETRY VALIDATION (%s): verts=%d, tris=%d, bulb_verts=%d, max_bulb_dist_err=%.6fpx, inverted_tris=%d, max_edge_stretch=%.4fx, ground_drift=%.5fpx" % [
		"PASS" if ok else "FAIL",
		rest_pos.size(), tris.size(), bulb_verts.size(),
		max_bulb_dist_err, inverted_tris, max_stretch_ratio, max_ground_drift
	])
	print("[IdleDiag] Extremes found: bulb_min_t=%.2fs, bulb_max_t=%.2fs, tail_min_t=%.2fs, tail_max_t=%.2fs" % [
		t_bulb_min, t_bulb_max, t_tail_min, t_tail_max
	])
	return {
		"ok": ok,
		"t_bulb_min": t_bulb_min,
		"t_bulb_max": t_bulb_max,
		"t_tail_min": t_tail_min,
		"t_tail_max": t_tail_max,
	}


func _clear_stage() -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame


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


func _make_ref_appearance() -> GlimmerAppearance:
	var app := GlimmerAppearance.create_2d_reference(0.50, 0.00)
	app.body_variant = GlimmerAppearance.BodyVariant.STANDARD
	app.eye_variant = GlimmerAppearance.EyeVariant.ROUND
	app.mouth_variant = GlimmerAppearance.MouthVariant.WAVY_SMILE
	app.marking_type = GlimmerAppearance.MarkingType.PLAIN
	app.marking_intensity = 0.0
	return app


func _spawn_idle_glimmer(parent: Node, app: GlimmerAppearance, pos: Vector2, height_px: float, seed_val: int, face_left: bool = false) -> GlimmerV3Idle:
	var g := IDLE_SCENE.instantiate() as GlimmerV3Idle
	parent.add_child(g)
	var s := height_px / MASTER_HEIGHT_PX
	g.position = pos
	g.scale = Vector2(-s if face_left else s, s)
	g.idle_controller.auto_advance = false
	g.apply_appearance(app)
	g.apply_expression(GlimmerExpression.ExpressionState.NEUTRAL)
	g.idle_controller.bind_glimmer(g, seed_val)
	return g


func _advance_to_time(g: GlimmerV3Idle, target_sec: float) -> void:
	var steps := int(round(target_sec * 60.0))
	for _i in range(steps):
		g.idle_controller.step(1.0 / 60.0)


func _capture_image_c_deformation_comparison(extremes: Dictionary) -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(1440, 960)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1B222C")
	bg.size = Vector2(1440.0, 960.0)
	sv.add_child(bg)

	_add_label(sv, "IMAGE C — DEFORMATION COMPARISON: ANTENNA BULB & CURLED TAIL (REST VS. EXTREMES + ADAPTIVE MESH)", Vector2(0, 14), Vector2(1440, 34), 20, Color("#DCE6EE"))

	var col_w := 326.0
	var row_h := 390.0
	var gap_x := 18.0
	var gap_y := 54.0
	var start_x := 40.0
	var start_y := 94.0

	# Row 1: Enlarged Antenna Bulb (Rest, Extreme Left, Extreme Right, Adaptive Mesh + Rigid Weights)
	var row1_specs := [
		{"title": "Antenna Bulb — Rest Pose", "t": -1.0, "mesh": false},
		{"title": "Antenna Bulb — Max Left Extreme (%.1fs)" % extremes["t_bulb_min"], "t": float(extremes["t_bulb_min"]), "mesh": false},
		{"title": "Antenna Bulb — Max Right Extreme (%.1fs)" % extremes["t_bulb_max"], "t": float(extremes["t_bulb_max"]), "mesh": false},
		{"title": "Adaptive Mesh + Rigid Bulb Weights", "t": -1.0, "mesh": true},
	]
	for c in range(4):
		var cx := start_x + float(c) * (col_w + gap_x)
		var ry := start_y
		_add_label(sv, row1_specs[c]["title"], Vector2(cx, ry - 30.0), Vector2(col_w, 26.0), 14, Color("#B8CBD8"))
		var clip := Control.new()
		clip.position = Vector2(cx, ry)
		clip.size = Vector2(col_w, row_h)
		clip.clip_contents = true
		sv.add_child(clip)

		var panel := ColorRect.new()
		panel.color = Color("#242D39")
		panel.size = Vector2(col_w, row_h)
		clip.add_child(panel)

		# Frame enlarged antenna stalk + bulb (master bulb at (480.5, 129.4), ground at (341.5, 745.0))
		var scale_h := 1180.0
		var s := scale_h / MASTER_HEIGHT_PX
		var focus_local := Vector2(418.0 - 341.5, 152.0 - 745.0)
		var spawn_pos := Vector2(col_w * 0.5, row_h * 0.52) - focus_local * s
		var g := _spawn_idle_glimmer(clip, _make_ref_appearance(), spawn_pos, scale_h, 46101, false)
		if float(row1_specs[c]["t"]) >= 0.0:
			_advance_to_time(g, float(row1_specs[c]["t"]))
		else:
			# Exact neutral rest pose
			for bname in g.bones.keys():
				var b: Bone2D = g.bones[bname]
				b.transform = b.rest
		if row1_specs[c]["mesh"]:
			var ov := CloseupMeshOverlay.new()
			ov.target_glimmer = g
			ov.show_weights = true
			ov.z_index = 10
			g.add_child(ov)

	# Row 2: Enlarged Curled Tail (Rest, Max Curl Extreme, Max Uncurl Extreme, Adaptive Mesh + Tail Weights)
	var row2_specs := [
		{"title": "Curled Tail — Rest Pose", "t": -1.0, "mesh": false},
		{"title": "Curled Tail — Max Outer Extreme (%.1fs)" % extremes["t_tail_min"], "t": float(extremes["t_tail_min"]), "mesh": false},
		{"title": "Curled Tail — Max Inner Curl (%.1fs)" % extremes["t_tail_max"], "t": float(extremes["t_tail_max"]), "mesh": false},
		{"title": "Adaptive Mesh + 4-Bone Tail Weights", "t": -1.0, "mesh": true},
	]
	for c in range(4):
		var cx := start_x + float(c) * (col_w + gap_x)
		var ry := start_y + row_h + gap_y
		_add_label(sv, row2_specs[c]["title"], Vector2(cx, ry - 30.0), Vector2(col_w, 26.0), 14, Color("#B8CBD8"))
		var clip := Control.new()
		clip.position = Vector2(cx, ry)
		clip.size = Vector2(col_w, row_h)
		clip.clip_contents = true
		sv.add_child(clip)

		var panel := ColorRect.new()
		panel.color = Color("#242D39")
		panel.size = Vector2(col_w, row_h)
		clip.add_child(panel)

		# Frame enlarged curled tail (master tail center ~(148, 565), ground at (341.5, 745.0))
		var scale_h := 960.0
		var s := scale_h / MASTER_HEIGHT_PX
		var focus_local := Vector2(152.0 - 341.5, 560.0 - 745.0)
		var spawn_pos := Vector2(col_w * 0.5, row_h * 0.50) - focus_local * s
		var g := _spawn_idle_glimmer(clip, _make_ref_appearance(), spawn_pos, scale_h, 46101, false)
		if float(row2_specs[c]["t"]) >= 0.0:
			_advance_to_time(g, float(row2_specs[c]["t"]))
		else:
			for bname in g.bones.keys():
				var b: Bone2D = g.bones[bname]
				b.transform = b.rest
		if row2_specs[c]["mesh"]:
			var ov := CloseupMeshOverlay.new()
			ov.target_glimmer = g
			ov.show_weights = true
			ov.z_index = 10
			g.add_child(ov)

	for _i in range(4):
		await get_tree().process_frame
	var img := sv.get_texture().get_image()
	var path := OUT_BASE.path_join("idle_C_deformation_comparison.png")
	img.save_png(path)
	print("[IdleDiag] Saved Image C: ", path, " (", img.get_width(), "x", img.get_height(), ")")


func _capture_video_a_60fps() -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(540, 620)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1F2732")
	bg.size = Vector2(540.0, 620.0)
	sv.add_child(bg)

	var g := _spawn_idle_glimmer(sv, _make_ref_appearance(), Vector2(280.0, 565.0), 495.0, 46101, false)
	var out_dir := OUT_BASE.path_join("frames_A")

	# 60 FPS x 15.0 seconds = 900 frames directly from running Godot scene
	for f in range(900):
		g.idle_controller.step(1.0 / 60.0)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := sv.get_texture().get_image()
		img.save_jpg(out_dir.path_join("frame_%04d.jpg" % f), 0.90)

	print("[IdleDiag] Captured Video A: 900 frames (15.0s @ 60 FPS)")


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


func _capture_video_b_30fps_seed461() -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(800, 500)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var sim = Sim.new(461)
	var board := Node2D.new()
	sv.add_child(board)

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
	var cam_world := Vector2(sim.home_pos.x + 0.5, sim.home_pos.y - 0.5) * TILE_PX
	board.position = (Vector2(400.0, 250.0) - cam_world * magnify).round()
	board.scale = Vector2.ONE * magnify

	var floors := _find_connected_chamber_floor_cells(sim)
	# Pick 3 well-spaced floor cells inside the visible Seed 461 chamber
	var chosen: Array[Vector2i] = []
	if floors.size() >= 3:
		chosen = [floors[int(floors.size() * 0.18)], floors[int(floors.size() * 0.50)], floors[int(floors.size() * 0.82)]]
	else:
		chosen = floors

	# 3 distinct Standard Glimmers (different pigmentation, markings, eyes, mouths, and independent phases)
	var app1 := GlimmerAppearance.create_2d_reference(0.08, -0.85) # Very Pale Cool + Freckled
	app1.eye_variant = GlimmerAppearance.EyeVariant.ALMOND
	app1.mouth_variant = GlimmerAppearance.MouthVariant.SMALL_SMILE
	app1.marking_type = GlimmerAppearance.MarkingType.FRECKLED
	app1.marking_intensity = 0.68
	app1.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app1.skin_color, app1.pigmentation_depth, true)

	var app2 := GlimmerAppearance.create_2d_reference(0.50, 0.00) # Medium Neutral Lagoon + Spotted
	app2.eye_variant = GlimmerAppearance.EyeVariant.ROUND
	app2.mouth_variant = GlimmerAppearance.MouthVariant.WAVY_SMILE
	app2.marking_type = GlimmerAppearance.MarkingType.SPOTTED
	app2.marking_intensity = 0.65
	app2.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app2.skin_color, app2.pigmentation_depth, true)

	var app3 := GlimmerAppearance.create_2d_reference(0.82, 0.90) # Deep Warm Jade + Striped
	app3.eye_variant = GlimmerAppearance.EyeVariant.GENTLE
	app3.mouth_variant = GlimmerAppearance.MouthVariant.GENTLE_SMILE
	app3.marking_type = GlimmerAppearance.MarkingType.STRIPED
	app3.marking_intensity = 0.72
	app3.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app3.skin_color, app3.pigmentation_depth, false)

	var apps := [app1, app2, app3]
	var seeds := [1011, 2027, 3049]
	var flips := [false, false, true]
	var glimmers: Array[GlimmerV3Idle] = []

	for i in range(mini(3, chosen.size())):
		var cell := chosen[i]
		var wpos := Vector2(cell.x * TILE_PX + 12.0, (cell.y + 1) * TILE_PX)
		glimmers.append(_spawn_idle_glimmer(board, apps[i], wpos, WORLD_GLIMMER_HEIGHT_PX, seeds[i], flips[i]))

	var out_dir := OUT_BASE.path_join("frames_B")
	# 30 FPS x 10.0 seconds = 300 frames directly from running Godot scene
	for f in range(300):
		for g in glimmers:
			g.idle_controller.step(1.0 / 30.0)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := sv.get_texture().get_image()
		img.save_jpg(out_dir.path_join("frame_%04d.jpg" % f), 0.88)

	print("[IdleDiag] Captured Video B: 300 frames (10.0s @ 30 FPS, 3 Glimmers in Seed 461)")
