extends Node

const MainScene = preload("res://main.tscn")
const Sim = preload("res://colony.gd")
const AppearanceCodec = preload("res://scenes/world/glimmer/glimmer_appearance_codec.gd")
const RigScript = preload("res://scenes/world/glimmer/glimmer_rig_v3.gd")
const IdleMotionScript = preload("res://scenes/world/glimmer/glimmer_idle_motion.gd")

const OUT_DIR := "user://glimmer_v3_captures"
const CAPTURE_FPS := 30.0
const DT := 1.0 / CAPTURE_FPS

# Video A: 22s @ 30fps = 660 frames (actual gameplay, normal speed)
const VIDEO_A_FRAMES := 660
# Video B: 15s @ 30fps = 450 frames (close-up of all 3 body variants & idle animation)
const VIDEO_B_FRAMES := 450


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR + "/video_a"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR + "/video_b"))

	print("=== GLIMMER V3 GAMEPLAY INTEGRATION VERIFICATION ===")
	var ok := true
	ok = _verify_all_three_rigs() and ok
	ok = _verify_save_load_and_legacy_migration() and ok
	ok = _verify_gameplay_states_and_expressions() and ok

	if not ok:
		printerr("VERIFICATION FAILED! Aborting capture.")
		get_tree().quit(1)
		return

	print("=== ALL AUTOMATED CHECKS PASSED — STARTING ACTUAL GODOT CAPTURES ===")
	if not FileAccess.file_exists(OUT_DIR + "/image_c_after.png"):
		await _capture_image_c_save_load()
	if not FileAccess.file_exists(OUT_DIR + "/video_b/frame_0449.png"):
		await _capture_video_b_closeup()
	await _capture_video_a_gameplay()

	print("=== ALL CAPTURES COMPLETE ===")
	print("OUT_DIR_ABS=" + ProjectSettings.globalize_path(OUT_DIR))
	get_tree().quit(0)


func _verify_all_three_rigs() -> bool:
	var all_ok := true
	var body_names := ["STANDARD", "PLUMP", "SLENDER"]
	for b_idx in range(3):
		var rig := RigScript.new()
		add_child(rig)
		var app := GlimmerAppearance.create_2d_reference(0.50, 0.00)
		app.body_variant = b_idx as GlimmerAppearance.BodyVariant
		rig.apply_appearance(app)

		var motion := IdleMotionScript.new()
		motion.bind(rig, 1001 + b_idx * 37)

		var data := rig.get_rig_data()
		var raw_poly: Array = data["polygon"]
		var raw_tris: Array = data["polygons"]
		var raw_weights: Array = data["weights"]
		var bulb_verts: Array = data["bulb_vertices"]
		var bone_specs: Array = data["bones"]
		var bone_names: Array = []
		for bs in bone_specs:
			bone_names.append(String(bs["name"]))

		var rest_verts: Array[Vector2] = []
		for p in raw_poly:
			rest_verts.append(Vector2(float(p[0]), float(p[1])))

		# Compute rest bulb pairwise distances
		var bulb_rest_center := Vector2.ZERO
		for vi in bulb_verts:
			bulb_rest_center += rest_verts[int(vi)]
		bulb_rest_center /= maxf(1.0, float(bulb_verts.size()))
		var bulb_rest_radii: Array[float] = []
		for vi in bulb_verts:
			bulb_rest_radii.append(rest_verts[int(vi)].distance_to(bulb_rest_center))

		var max_bulb_err := 0.0
		var max_ground_drift := 0.0
		var inverted_tris := 0

		for frame in range(120):
			motion.step(DT, false)
			# Compute skinning matrices (bone global transform * rest inverse)
			var skin_xforms: Array[Transform2D] = []
			for bn in bone_names:
				var bone: Bone2D = rig.bones[bn]
				var cur_xf := rig.skeleton.get_global_transform().affine_inverse() * bone.get_global_transform()
				var rest_xf := _get_bone_rest_in_skeleton(rig, bone)
				skin_xforms.append(cur_xf * rest_xf.affine_inverse())

			var def_verts: Array[Vector2] = []
			def_verts.resize(rest_verts.size())
			for vi in range(rest_verts.size()):
				var rp := rest_verts[vi]
				var out_p := Vector2.ZERO
				for bi in range(bone_names.size()):
					var w := float(raw_weights[bi][vi])
					if w > 0.0001:
						out_p += (skin_xforms[bi] * rp) * w
				def_verts[vi] = out_p

			var cur_center := Vector2.ZERO
			for vi in bulb_verts:
				cur_center += def_verts[int(vi)]
			cur_center /= maxf(1.0, float(bulb_verts.size()))
			for k in range(bulb_verts.size()):
				var vi := int(bulb_verts[k])
				var err := absf(def_verts[vi].distance_to(cur_center) - bulb_rest_radii[k])
				if err > max_bulb_err:
					max_bulb_err = err

			var gnd_err: float = (rig.bones["GroundRoot"].position - (rig.bone_rest_pos["GroundRoot"] as Vector2)).length()
			if gnd_err > max_ground_drift:
				max_ground_drift = gnd_err

			for tri in raw_tris:
				var p0 := def_verts[int(tri[0])]
				var p1 := def_verts[int(tri[1])]
				var p2 := def_verts[int(tri[2])]
				var area2 := (p1.x - p0.x) * (p2.y - p0.y) - (p1.y - p0.y) * (p2.x - p0.x)
				if area2 <= 0.0:
					inverted_tris += 1

		var passed := (max_bulb_err < 0.01) and (inverted_tris == 0) and (max_ground_drift < 0.001)
		print("[RIG %s] verts=%d tris=%d rigid_bulb=%d max_bulb_err=%.6fpx inv_tris=%d gnd_drift=%.6fpx -> %s" % [
			body_names[b_idx], rest_verts.size(), raw_tris.size(), bulb_verts.size(),
			max_bulb_err, inverted_tris, max_ground_drift, "PASS" if passed else "FAIL"
		])
		if not passed:
			all_ok = false
		rig.queue_free()
	return all_ok


func _get_bone_rest_in_skeleton(rig: RigScript, bone: Bone2D) -> Transform2D:
	var xf := bone.rest
	var cur := bone.get_parent()
	while cur != null and cur != rig.skeleton:
		if cur is Bone2D:
			xf = (cur as Bone2D).rest * xf
		cur = cur.get_parent()
	return xf


func _verify_save_load_and_legacy_migration() -> bool:
	var sim_a := Sim.new()
	if sim_a.crew.size() != 3:
		printerr("Expected 3 starting Glimmers, got ", sim_a.crew.size())
		return false

	var bodies_seen := {}
	var seeds_seen := {}
	for c in sim_a.crew:
		var app: Dictionary = c.get("appearance", {})
		if not AppearanceCodec.is_valid_dict(app):
			printerr("Starting Glimmer missing valid appearance: ", c.name)
			return false
		bodies_seen[int(app["body_variant"])] = true
		seeds_seen[int(app["appearance_seed"])] = true
		print("[STARTER] %s: seed=%d body=%d eye=%d mouth=%d depth=%.2f undertone=%.2f skin=#%s marking=%d(%.2f)" % [
			c.name, int(app["appearance_seed"]), int(app["body_variant"]),
			int(app["eye_variant"]), int(app["mouth_variant"]),
			float(app["pigmentation_depth"]), float(app["pigmentation_undertone"]),
			str(app["skin_color"]), int(app["marking_type"]), float(app["marking_intensity"])
		])

	if bodies_seen.size() != 3 or seeds_seen.size() != 3:
		printerr("Starting 3 Glimmers should have 3 distinct bodies & seeds!")
		return false

	# Test save -> load round-trip via FileAccess.store_var / get_var (same as SaveMgr)
	var tmp_save := OUT_DIR + "/test_save.dat"
	var serialized := sim_a.serialize_state()
	var f_w := FileAccess.open(tmp_save, FileAccess.WRITE)
	f_w.store_var(serialized)
	f_w.close()

	var f_r := FileAccess.open(tmp_save, FileAccess.READ)
	var loaded_data = f_r.get_var()
	f_r.close()

	var sim_b := Sim.new()
	if not sim_b.deserialize_state(loaded_data):
		printerr("deserialize_state failed!")
		return false

	for i in range(sim_a.crew.size()):
		var a1 := AppearanceCodec.from_dict(sim_a.crew[i]["appearance"])
		var a2 := AppearanceCodec.from_dict(sim_b.crew[i]["appearance"])
		if not a1.equals_appearance(a2) or a1.appearance_seed != a2.appearance_seed:
			printerr("Save/Load mismatch for ", sim_a.crew[i].name)
			return false
	print("[SAVE/LOAD] Exact 100% appearance persistence across store_var/get_var -> PASS")

	# Test legacy save migration (strip appearance fields, load twice, confirm identical)
	var legacy_data: Dictionary = loaded_data.duplicate(true)
	for c in legacy_data["crew"]:
		c.erase("appearance")
		c.erase("appearance_seed")

	var sim_leg1 := Sim.new()
	var sim_leg2 := Sim.new()
	sim_leg1.deserialize_state(legacy_data.duplicate(true))
	sim_leg2.deserialize_state(legacy_data.duplicate(true))
	for i in range(sim_leg1.crew.size()):
		var l1 := AppearanceCodec.from_dict(sim_leg1.crew[i]["appearance"])
		var l2 := AppearanceCodec.from_dict(sim_leg2.crew[i]["appearance"])
		if not l1.equals_appearance(l2) or l1.appearance_seed != l2.appearance_seed:
			printerr("Legacy save migration not deterministic for ", sim_leg1.crew[i].name)
			return false
	print("[LEGACY SAVE] Deterministic stable appearance migration -> PASS")
	return true


func _verify_gameplay_states_and_expressions() -> bool:
	var main := MainScene.instantiate()
	add_child(main)
	main.modal = ""
	main.speed = 1
	main.refresh()

	var g_node = main.actors._glimmer_pool[0]
	var c: Dictionary = main.sim.crew[0]

	# Test hatchling scaling
	c.age = 0
	main.refresh()
	var hatch_scale_y: float = g_node.rig.scale.y
	c.age = Sim.MATURITY
	main.refresh()
	var adult_scale_y: float = g_node.rig.scale.y
	if absf((hatch_scale_y / adult_scale_y) - 0.72) > 0.005:
		printerr("Hatchling scale ratio wrong: ", hatch_scale_y / adult_scale_y)
		main.queue_free()
		return false
	print("[HATCHLING SCALE] ratio=%.3f (expected 0.720) -> PASS" % (hatch_scale_y / adult_scale_y))

	# Test pause freeze (speed_scale == 0.0)
	main.speed = 0
	main.refresh()
	var rot_before: float = g_node.rig.bones["AntennaTip"].rotation
	g_node._process(0.25)
	var rot_after: float = g_node.rig.bones["AntennaTip"].rotation
	if absf(rot_after - rot_before) > 0.00001:
		printerr("Pause did not freeze idle rig!")
		main.queue_free()
		return false
	print("[PAUSE FREEZE] delta_rot=%.6f -> PASS" % absf(rot_after - rot_before))

	# Test all 8 expression mappings
	var expr_checks := [
		["SLEEPING", func(): c.sleep = 10; c.reserve = 1.0; c.kcal = 800; c.stamina = 1.0; c.work = false; c.seeking = false, GlimmerExpression.ExpressionState.SLEEPING],
		["FRIGHTENED", func(): c.sleep = 0; c.reserve = 0.45; c.kcal = 800; c.stamina = 1.0; c.work = false; c.seeking = false, GlimmerExpression.ExpressionState.FRIGHTENED],
		["SAD", func(): c.sleep = 0; c.reserve = 1.0; c.kcal = 0; c.starving = 5; c.stamina = 1.0; c.work = false; c.seeking = false, GlimmerExpression.ExpressionState.SAD],
		["SLEEPY", func(): c.sleep = 0; c.reserve = 1.0; c.kcal = 800; c.starving = 0; c.stamina = 0.12; c.work = false; c.seeking = false, GlimmerExpression.ExpressionState.SLEEPY],
		["CURIOUS", func(): c.sleep = 0; c.reserve = 1.0; c.kcal = 800; c.stamina = 1.0; c.work = false; c.seeking = true, GlimmerExpression.ExpressionState.CURIOUS],
		["DETERMINED", func(): c.sleep = 0; c.reserve = 1.0; c.kcal = 800; c.stamina = 1.0; c.work = true; c.seeking = false, GlimmerExpression.ExpressionState.DETERMINED],
		["HAPPY", func(): c.sleep = 0; c.reserve = 1.0; c.kcal = 1200; c.fed_until = main.sim.ticks + 100; c.stamina = 1.0; c.work = false; c.seeking = false; g_node._happy_burst_timer = 2.0, GlimmerExpression.ExpressionState.HAPPY],
		["NEUTRAL", func(): c.sleep = 0; c.reserve = 1.0; c.kcal = 800; c.fed_until = 0; c.stamina = 1.0; c.work = false; c.seeking = false; g_node._happy_burst_timer = 0.0, GlimmerExpression.ExpressionState.NEUTRAL],
	]
	for item in expr_checks:
		item[1].call()
		g_node._expr_hold_timer = 0.0
		main.refresh()
		if g_node._current_expression != item[2]:
			printerr("Expression mismatch for ", item[0], " got=", g_node._current_expression, " expected=", item[2])
			main.queue_free()
			return false
	print("[EXPRESSIONS] All 8 gameplay states mapped cleanly -> PASS")

	main.queue_free()
	return true


func _capture_image_c_save_load() -> void:
	# Instance 1: Before Save
	var main1 := MainScene.instantiate()
	add_child(main1)
	main1.modal = ""
	main1.speed = 0
	main1.hud.visible = false
	# Frame all 3 starting Glimmers cleanly on the starting nest
	var hp: Vector2i = main1.sim.home_pos
	main1.camera = Vector2(hp.x + 0.5, hp.y + 0.25) * 24.0
	main1.magnify = 5.2
	main1.refresh()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img_before := get_viewport().get_texture().get_image()

	# Save to disk
	var save_path := OUT_DIR + "/image_c_save.dat"
	var f_w := FileAccess.open(save_path, FileAccess.WRITE)
	f_w.store_var(main1.sim.serialize_state())
	f_w.close()

	main1.queue_free()
	await get_tree().process_frame

	# Instance 2: Fresh instance -> Load Save -> Capture exact same frame
	var main2 := MainScene.instantiate()
	add_child(main2)
	main2.modal = ""
	main2.speed = 0
	main2.hud.visible = false
	var f_r := FileAccess.open(save_path, FileAccess.READ)
	var data = f_r.get_var()
	f_r.close()
	main2.sim.deserialize_state(data)
	main2.last_revision = -1
	main2.camera = Vector2(hp.x + 0.5, hp.y + 0.25) * 24.0
	main2.magnify = 5.2
	main2.refresh()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img_after := get_viewport().get_texture().get_image()

	main2.queue_free()
	await get_tree().process_frame

	# Save both raw frames for clean side-by-side labeling & exact pixel diff check
	img_before.save_png(OUT_DIR + "/image_c_before.png")
	img_after.save_png(OUT_DIR + "/image_c_after.png")
	print("[IMAGE C] Saved image_c_before.png and image_c_after.png")


func _capture_video_b_closeup() -> void:
	# 15s close-up gameplay showing all 3 body variants (Standard, Plump, Slender) & idle animations
	var main := MainScene.instantiate()
	add_child(main)
	main.modal = ""
	main.speed = 0 # We step idle + well-fed gently at exact 30 FPS so they stay in close-up frame!
	main.hud.visible = false

	# Position the 3 starting Glimmers side-by-side in the starting cavern at close-up scale
	var hp: Vector2i = main.sim.home_pos
	main.sim.crew[0].pos = hp + Vector2i(-1, 0)
	main.sim.crew[0].from = main.sim.crew[0].pos
	main.sim.crew[0].face = 1
	main.sim.crew[1].pos = hp + Vector2i(0, 0)
	main.sim.crew[1].from = main.sim.crew[1].pos
	main.sim.crew[1].face = 1
	main.sim.crew[2].pos = hp + Vector2i(1, 0)
	main.sim.crew[2].from = main.sim.crew[2].pos
	main.sim.crew[2].face = -1
	# Make middle Glimmer well-fed so we also see a natural occasional happy smile burst
	main.sim.crew[1].fed_until = main.sim.ticks + 600

	main.camera = Vector2(hp.x + 0.5, hp.y + 0.25) * 24.0
	main.magnify = 5.4
	main.refresh()
	await RenderingServer.frame_post_draw

	for frame in range(VIDEO_B_FRAMES):
		# Manually step each visible Glimmer at exact 1x real-time DT
		for i in range(main.sim.crew.size()):
			var g_node = main.actors._glimmer_pool[i]
			g_node._speed_scale = 1.0
			g_node._process(DT)
		main.actors.sync_entities(1.0)
		main.actors.queue_redraw()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/video_b/frame_%04d.png" % [OUT_DIR, frame])

	main.queue_free()
	await get_tree().process_frame
	print("[VIDEO B] Captured %d close-up frames (15s @ 30fps)" % VIDEO_B_FRAMES)


func _capture_video_a_gameplay() -> void:
	# 22s actual gameplay at normal speed (1x) with digging, harvesting, hauling, movement, expressions
	var main := MainScene.instantiate()
	add_child(main)
	main.modal = ""
	main.speed = 1 # 1x normal gameplay speed!
	main.hud.visible = true

	var hp: Vector2i = main.sim.home_pos
	# Queue realistic player orders around the starting chamber: harvest a bush + dig nearby dirt/rock
	for bp in main.sim.machines.keys():
		if main.sim.machines[bp] == Sim.BUSH:
			main.sim.order(bp, Sim.HARVEST)
			break
	# Queue 4 reachable dig jobs on nearby dirt/rock wall tiles
	var queued_digs := 0
	for dx in range(-6, 7):
		for dy in range(-2, 2):
			if queued_digs >= 4:
				break
			var p: Vector2i = hp + Vector2i(dx, dy)
			if main.sim.cells.has(p) and main.sim.dig_error(p) == "":
				var adj_air := false
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					if main.sim.air.has(p + d):
						adj_air = true
						break
				if adj_air:
					main.sim.order(p, Sim.DIG)
					queued_digs += 1

	main.camera = Vector2(hp.x + 0.5, hp.y - 0.5) * 24.0
	main.magnify = 2.6
	main.refresh()
	await RenderingServer.frame_post_draw

	# Step the real simulation and rendering at exact 1x speed (DT = 1/30 s)
	var sim_acc := 0.0
	for frame in range(VIDEO_A_FRAMES):
		sim_acc += DT
		while sim_acc >= Sim.STEP:
			sim_acc -= Sim.STEP
			main.sim.tick()
		main.actors.t += DT
		main.accumulator = sim_acc
		main.refresh()
		for i in range(main.sim.crew.size()):
			var g_node = main.actors._glimmer_pool[i]
			g_node._process(DT)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/video_a/frame_%04d.png" % [OUT_DIR, frame])

	main.queue_free()
	await get_tree().process_frame
	print("[VIDEO A] Captured %d gameplay frames (22s @ 30fps)" % VIDEO_A_FRAMES)
