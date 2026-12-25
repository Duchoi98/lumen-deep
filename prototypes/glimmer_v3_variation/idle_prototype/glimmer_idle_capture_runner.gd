extends Node2D
## LUMEN DEEP — First Idle Animation Prototype Verification & Capture Runner (Godot 4.7).
## Strictly isolated inside prototypes/glimmer_v3_variation/idle_prototype/.
## Captures:
##   - Static Technical Screenshot: idle_tech_rig_overlay.png (mesh, bones, regions, anchors)
##   - Video A (Close-Up):          16.0s @ 20 fps (320 frames) Standard Glimmer on neutral bg
##   - Video B (Gameplay Scale):    16.0s @ 20 fps (320 frames) inside real Seed 461 habitat
##   - Video C (Multiple Glimmers): 16.0s @ 20 fps (320 frames) 3 distinct Standard Glimmers

const Sim = preload("res://colony.gd")
const CavernViewScene = preload("res://scenes/world/CavernView.tscn")
const Actors = preload("res://actors.gd")
const IDLE_SCENE: PackedScene = preload("res://prototypes/glimmer_v3_variation/idle_prototype/glimmer_v3_idle.tscn")

const OUT_BASE := "res://prototypes/glimmer_v3_variation/idle_prototype/captures"
const TILE_PX := 24.0
const MASTER_HEIGHT_PX := 675.0
const WORLD_GLIMMER_HEIGHT_PX := 36.0

const FPS := 20.0
const DURATION_SEC := 16.0
const TOTAL_FRAMES := 320 # 16.0s @ 20 fps


class RigDebugOverlay extends Node2D:
	var target_glimmer: GlimmerV3Idle
	var show_regions: bool = false

	const REGION_COLORS := {
		"GroundRoot":   Color(0.47, 0.55, 0.67, 0.45),
		"TorsoLower":   Color(0.35, 0.71, 0.86, 0.45),
		"BellyBreath":  Color(1.00, 0.82, 0.35, 0.58),
		"TorsoUpper":   Color(0.31, 0.84, 0.75, 0.45),
		"Head":         Color(0.43, 0.94, 0.59, 0.36),
		"AntennaBase":  Color(1.00, 0.63, 0.31, 0.52),
		"AntennaMid":   Color(1.00, 0.47, 0.24, 0.52),
		"AntennaTip":   Color(1.00, 0.35, 0.35, 0.52),
		"AntennaBulb":  Color(1.00, 0.92, 0.24, 0.60),
		"GillLeft":     Color(0.96, 0.47, 0.76, 0.52),
		"GillLeftTip":  Color(1.00, 0.27, 0.63, 0.58),
		"GillRight":    Color(0.96, 0.47, 0.76, 0.52),
		"GillRightTip": Color(1.00, 0.27, 0.63, 0.58),
		"TailBase":     Color(0.59, 0.47, 1.00, 0.50),
		"TailMid1":     Color(0.51, 0.37, 1.00, 0.52),
		"TailMid2":     Color(0.41, 0.29, 0.96, 0.55),
		"TailTip":      Color(0.73, 0.37, 1.00, 0.58),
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

		# Draw triangulated mesh wireframe or color-coded deformation regions
		for t in tris:
			var i0 := int(t[0])
			var i1 := int(t[1])
			var i2 := int(t[2])
			var p0 := poly[i0]
			var p1 := poly[i1]
			var p2 := poly[i2]
			if show_regions:
				var best_b := 0
				var best_w := -1.0
				for bi in range(num_b):
					var sw := float(raw_weights[bi][i0]) + float(raw_weights[bi][i1]) + float(raw_weights[bi][i2])
					if sw > best_w:
						best_w = sw
						best_b = bi
				var bname: String = bone_specs[best_b]["name"]
				var col: Color = REGION_COLORS.get(bname, Color(1, 1, 1, 0.3))
				draw_colored_polygon(PackedVector2Array([p0, p1, p2]), col)
				draw_polyline(PackedVector2Array([p0, p1, p2, p0]), Color(1, 1, 1, 0.14), 1.0)
			else:
				draw_polyline(PackedVector2Array([p0, p1, p2, p0]), Color(0.45, 0.88, 1.0, 0.32), 1.0)

		# Draw Skeleton2D bone links and joints
		for spec in bone_specs:
			var bname: String = spec["name"]
			var pname: String = spec["parent"]
			var b: Bone2D = target_glimmer.bones[bname]
			var bpos := target_glimmer.to_local(b.global_position)
			if pname != "":
				var pb: Bone2D = target_glimmer.bones[pname]
				var ppos := target_glimmer.to_local(pb.global_position)
				draw_line(ppos, bpos, Color(1.0, 0.94, 0.42, 0.95), 4.0)
		for spec in bone_specs:
			var b: Bone2D = target_glimmer.bones[spec["name"]]
			var bpos := target_glimmer.to_local(b.global_position)
			draw_circle(bpos, 7.0, Color(1.0, 0.25, 0.25, 1.0))
			draw_arc(bpos, 7.0, 0.0, TAU, 16, Color(1, 1, 1, 1), 2.0)

		# Highlight key attachment anchors
		var anchors := [
			[target_glimmer.ground_anchor, Color(0.3, 1.0, 0.5)],
			[target_glimmer.body_root_anchor, Color(1.0, 0.78, 0.2)],
			[target_glimmer.eye_left_anchor, Color(0.35, 0.85, 1.0)],
			[target_glimmer.eye_right_anchor, Color(0.35, 0.85, 1.0)],
			[target_glimmer.mouth_anchor, Color(1.0, 0.55, 0.75)],
			[target_glimmer.bulb_light_anchor, Color(1.0, 0.95, 0.3)],
		]
		for pair in anchors:
			var m: Marker2D = pair[0]
			var col: Color = pair[1]
			var mp := target_glimmer.to_local(m.global_position)
			draw_arc(mp, 12.0, 0.0, TAU, 20, col, 3.0)
			draw_line(mp + Vector2(-15, 0), mp + Vector2(15, 0), col, 2.0)
			draw_line(mp + Vector2(0, -15), mp + Vector2(0, 15), col, 2.0)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_BASE)
	DirAccess.make_dir_recursive_absolute(OUT_BASE.path_join("frames_A"))
	DirAccess.make_dir_recursive_absolute(OUT_BASE.path_join("frames_B"))
	DirAccess.make_dir_recursive_absolute(OUT_BASE.path_join("frames_C"))

	if not _run_lightweight_checks():
		push_error("[IdlePrototype] Lightweight checks FAILED.")
		get_tree().quit(1)
		return

	await _capture_technical_rig_screenshot()
	await _capture_video_a_closeup()
	await _capture_video_b_gameplay_scale()
	await _capture_video_c_multiple_individuals()

	print("[IdlePrototype] ALL CAPTURES COMPLETED SUCCESSFULLY.")
	get_tree().quit(0)


func _run_lightweight_checks() -> bool:
	var ok := true
	var g := IDLE_SCENE.instantiate() as GlimmerV3Idle
	add_child(g)
	g.idle_controller.auto_advance = false
	g.idle_controller.bind_glimmer(g, 4242)

	var app := GlimmerAppearance.create_2d_reference(0.50, 0.00)
	app.eye_variant = GlimmerAppearance.EyeVariant.ROUND
	app.mouth_variant = GlimmerAppearance.MouthVariant.WAVY_SMILE
	g.apply_appearance(app)
	g.apply_expression(GlimmerExpression.ExpressionState.NEUTRAL)

	var bulb_start := g.bulb_light_anchor.global_position
	var max_bulb_move := 0.0
	var max_ground_drift := 0.0
	var max_blink := 0.0
	var blink_count := 0
	var was_blinking := false

	for i in range(TOTAL_FRAMES):
		g.idle_controller.step(1.0 / FPS)
		var g_drift := g.ground_anchor.global_position.distance_to(g.global_position)
		max_ground_drift = maxf(max_ground_drift, g_drift)
		var b_move := g.bulb_light_anchor.global_position.distance_to(bulb_start)
		max_bulb_move = maxf(max_bulb_move, b_move)
		max_blink = maxf(max_blink, g.blink_amount)
		if g.blink_amount > 0.5 and not was_blinking:
			blink_count += 1
			was_blinking = true
		elif g.blink_amount < 0.1:
			was_blinking = false

	# Verify closed-eye expressions respect already closed eyes
	g.apply_expression(GlimmerExpression.ExpressionState.SLEEPING)
	g.blink_amount = 1.0
	var sleep_lid := float((g.eye_left_sprite.material as ShaderMaterial).get_shader_parameter("upper_lid"))
	if sleep_lid > 0.001:
		push_error("FAIL: Blinking modified closed-eye expression (upper_lid=%.3f)" % sleep_lid)
		ok = false

	if max_ground_drift > 0.01:
		push_error("FAIL: GroundAnchor drifted (%.3f px)" % max_ground_drift)
		ok = false
	if max_bulb_move < 3.0:
		push_error("FAIL: BulbLightAnchor barely moved (%.3f px)" % max_bulb_move)
		ok = false
	if blink_count < 2:
		push_error("FAIL: Too few blinks in 16s (%d)" % blink_count)
		ok = false

	g.queue_free()
	if ok:
		print("[IdlePrototype] PASS: GroundAnchor drift=%.4fpx, BulbLightAnchor travel=%.1fpx, blinks_in_16s=%d (max=%.2f), closed-eye safe." % [max_ground_drift, max_bulb_move, blink_count, max_blink])
	return ok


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


func _capture_technical_rig_screenshot() -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(1320, 820)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1B222C")
	bg.size = Vector2(1320.0, 820.0)
	sv.add_child(bg)

	_add_label(sv, "TECHNICAL RIG ARCHITECTURE — SKELETON2D + WEIGHTED POLYGON2D MESH & ATTACHMENT ANCHORS", Vector2(0, 12), Vector2(1320, 34), 19, Color("#DCE6EE"))

	# Left panel: Mesh wireframe + Skeleton2D + Attachment Anchors
	var p1 := ColorRect.new()
	p1.color = Color("#242D39")
	p1.position = Vector2(28, 68)
	p1.size = Vector2(616, 720)
	sv.add_child(p1)
	_add_label(sv, "Polygon2D Mesh (2,243 verts / 4,056 tris) + 17 Bone2D + Anchors", Vector2(28, 72), Vector2(616, 28), 15, Color("#B8CBD8"))

	var g1 := _spawn_idle_glimmer(sv, _make_ref_appearance(), Vector2(340, 745), 600.0, 1001, false)
	var ov1 := RigDebugOverlay.new()
	ov1.target_glimmer = g1
	ov1.show_regions = false
	ov1.z_index = 10
	g1.add_child(ov1)

	# Anchor callout labels on left panel
	var s1 := 600.0 / MASTER_HEIGHT_PX
	var anchor_notes := [
		["BulbLightAnchor (tracks AntennaBulb)", Vector2(480.5 - 341.5, 129.4 - 745.0), Vector2(14, -18), Color("#FFEE4D")],
		["EyeLeft / EyeRight (parented to Head)", Vector2(311.3 - 341.5, 357.2 - 745.0), Vector2(-210, -42), Color("#59D9FF")],
		["MouthAnchor (parented to Head)", Vector2(400.0 - 341.5, 403.4 - 745.0), Vector2(56, 8), Color("#FF8CBF")],
		["BodyRoot (TorsoLower)", Vector2(358.4 - 341.5, 568.2 - 745.0), Vector2(58, -6), Color("#FFC733")],
		["GroundAnchor (Feet locked 0.0px)", Vector2(0.0, 0.0), Vector2(26, -12), Color("#4DFF80")],
	]
	for note in anchor_notes:
		var pt := g1.position + (note[1] as Vector2) * s1 + (note[2] as Vector2)
		_add_label(sv, note[0], pt, Vector2(260, 22), 13, note[3], HORIZONTAL_ALIGNMENT_LEFT)

	# Right panel: Color-coded Deformation Regions + Legend
	var p2 := ColorRect.new()
	p2.color = Color("#242D39")
	p2.position = Vector2(676, 68)
	p2.size = Vector2(616, 720)
	sv.add_child(p2)
	_add_label(sv, "Geodesic-Isolated Deformation Regions (Zero Cross-Bleed)", Vector2(676, 72), Vector2(616, 28), 15, Color("#B8CBD8"))

	var g2 := _spawn_idle_glimmer(sv, _make_ref_appearance(), Vector2(960, 745), 600.0, 1001, false)
	var ov2 := RigDebugOverlay.new()
	ov2.target_glimmer = g2
	ov2.show_regions = true
	ov2.z_index = 10
	g2.add_child(ov2)

	# Compact legend in top-right of panel 2
	var legend_items := [
		["Rigid Bulb (AntennaBulb)", Color("#FFEE4D")],
		["Flexible Antenna Stalk", Color("#FF8844")],
		["Tip-Weighted Gills", Color("#FF55AA")],
		["Rigid Head / Face", Color("#6EEB96")],
		["Localized Belly Breath", Color("#FFD159")],
		["Torso / Shoulders", Color("#50D6BE")],
		["4-Bone Relaxed Tail", Color("#8C6BFF")],
		["Planted Feet (Locked)", Color("#788CAA")],
	]
	for li in range(legend_items.size()):
		var ly := 112.0 + float(li) * 24.0
		var sw := ColorRect.new()
		sw.color = legend_items[li][1]
		sw.position = Vector2(1078, ly + 4)
		sw.size = Vector2(14, 14)
		sv.add_child(sw)
		_add_label(sv, legend_items[li][0], Vector2(1098, ly), Vector2(186, 22), 12, Color("#DCE6EE"), HORIZONTAL_ALIGNMENT_LEFT)

	for _i in range(4):
		await get_tree().process_frame
	var img := sv.get_texture().get_image()
	var path := OUT_BASE.path_join("idle_tech_rig_overlay.png")
	img.save_png(path)
	print("[IdlePrototype] Saved technical screenshot: ", path)


func _capture_video_a_closeup() -> void:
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

	for f in range(TOTAL_FRAMES):
		g.idle_controller.step(1.0 / FPS)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := sv.get_texture().get_image()
		img.save_jpg(out_dir.path_join("frame_%04d.jpg" % f), 0.93)

	print("[IdlePrototype] Captured Video A Close-Up: %d frames (%.1fs @ %.0f fps)" % [TOTAL_FRAMES, DURATION_SEC, FPS])


func _find_home_floor_cell(sim) -> Vector2i:
	var home: Vector2i = sim.home_pos
	for dy in range(0, 6):
		var c := home + Vector2i(0, dy)
		if sim.air.has(c) and sim.cells.has(c + Vector2i.DOWN):
			return c
	return home


func _capture_video_b_gameplay_scale() -> void:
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
	var floor_cell := _find_home_floor_cell(sim)
	# Place Standard Glimmer slightly left of the nest on a clear floor tile
	var spawn_cell := floor_cell + Vector2i(-3, 0)
	if not (sim.air.has(spawn_cell) and sim.cells.has(spawn_cell + Vector2i.DOWN)):
		spawn_cell = floor_cell + Vector2i(3, 0)
	if not (sim.air.has(spawn_cell) and sim.cells.has(spawn_cell + Vector2i.DOWN)):
		spawn_cell = floor_cell

	var cam_world := Vector2(sim.home_pos.x + 0.5, sim.home_pos.y - 0.5) * TILE_PX
	board.position = (Vector2(400.0, 250.0) - cam_world * magnify).round()
	board.scale = Vector2.ONE * magnify

	var wpos := Vector2(spawn_cell.x * TILE_PX + 12.0, (spawn_cell.y + 1) * TILE_PX)
	var g := _spawn_idle_glimmer(board, _make_ref_appearance(), wpos, WORLD_GLIMMER_HEIGHT_PX, 46102, false)
	var out_dir := OUT_BASE.path_join("frames_B")

	for f in range(TOTAL_FRAMES):
		g.idle_controller.step(1.0 / FPS)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := sv.get_texture().get_image()
		img.save_jpg(out_dir.path_join("frame_%04d.jpg" % f), 0.93)

	print("[IdlePrototype] Captured Video B Seed 461 Gameplay Scale: %d frames (%.1fs @ %.0f fps)" % [TOTAL_FRAMES, DURATION_SEC, FPS])


func _capture_video_c_multiple_individuals() -> void:
	await _clear_stage()
	var sv := SubViewport.new()
	sv.size = Vector2i(960, 440)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.transparent_bg = false
	add_child(sv)

	var bg := ColorRect.new()
	bg.color = Color("#1F2732")
	bg.size = Vector2(960.0, 440.0)
	sv.add_child(bg)

	# 3 Standard Glimmers with distinct pigmentation, markings, eyes, mouths & randomized phases
	var app1 := GlimmerAppearance.create_2d_reference(0.06, -0.90) # Very Pale Cool
	app1.eye_variant = GlimmerAppearance.EyeVariant.ALMOND
	app1.mouth_variant = GlimmerAppearance.MouthVariant.SMALL_SMILE
	app1.marking_type = GlimmerAppearance.MarkingType.FRECKLED
	app1.marking_intensity = 0.68
	app1.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app1.skin_color, app1.pigmentation_depth, true)

	var app2 := GlimmerAppearance.create_2d_reference(0.50, 0.00) # Medium Neutral Lagoon
	app2.eye_variant = GlimmerAppearance.EyeVariant.ROUND
	app2.mouth_variant = GlimmerAppearance.MouthVariant.WAVY_SMILE
	app2.marking_type = GlimmerAppearance.MarkingType.SPOTTED
	app2.marking_intensity = 0.65
	app2.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app2.skin_color, app2.pigmentation_depth, true)

	var app3 := GlimmerAppearance.create_2d_reference(0.80, 0.90) # Deep Warm Jade
	app3.eye_variant = GlimmerAppearance.EyeVariant.GENTLE
	app3.mouth_variant = GlimmerAppearance.MouthVariant.GENTLE_SMILE
	app3.marking_type = GlimmerAppearance.MarkingType.STRIPED
	app3.marking_intensity = 0.72
	app3.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app3.skin_color, app3.pigmentation_depth, false)

	var g1 := _spawn_idle_glimmer(sv, app1, Vector2(180.0, 405.0), 345.0, 1011, false)
	var g2 := _spawn_idle_glimmer(sv, app2, Vector2(490.0, 405.0), 345.0, 2027, false)
	var g3 := _spawn_idle_glimmer(sv, app3, Vector2(790.0, 405.0), 345.0, 3049, true)

	var out_dir := OUT_BASE.path_join("frames_C")
	for f in range(TOTAL_FRAMES):
		g1.idle_controller.step(1.0 / FPS)
		g2.idle_controller.step(1.0 / FPS)
		g3.idle_controller.step(1.0 / FPS)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := sv.get_texture().get_image()
		img.save_jpg(out_dir.path_join("frame_%04d.jpg" % f), 0.93)

	print("[IdlePrototype] Captured Video C Multiple Individuals: %d frames (%.1fs @ %.0f fps)" % [TOTAL_FRAMES, DURATION_SEC, FPS])
