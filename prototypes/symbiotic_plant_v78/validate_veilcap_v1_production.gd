extends SceneTree

const MainScene = preload("res://main.tscn")
const Colony = preload("res://colony.gd")
const SaveManager = preload("res://save_manager.gd")

const SEEDS: Array[int] = [461, 1024, 777, 2048, 5150]
const T: float = 24.0
const OUT_DIR := "E:/App/lumen-deep/prototypes/symbiotic_plant_v78/veilcap_v1_captures"
const REPORT_PATH := "E:/App/lumen-deep/prototypes/symbiotic_plant_v78/veilcap_v1_validation_report.json"

func _init() -> void:
	call_deferred("_run")

func _wait_frames(n: int = 3) -> void:
	for _i in n:
		await process_frame

func _capture(path: String) -> void:
	await _wait_frames(3)
	var img: Image = root.get_texture().get_image()
	img.save_png(path)

func _setup_main_for_seed(seed_val: int) -> Node:
	var main := MainScene.instantiate()
	main.persist_prefs = false
	root.add_child(main)
	await _wait_frames(2)
	main.restart(seed_val)
	main.speed = 0
	main.set_env_art_preview_mode(true, true)
	await _wait_frames(3)
	return main

func _set_cam(main: Node, world_pos: Vector2, zoom_val: float) -> void:
	main.camera = world_pos
	main.magnify = zoom_val
	main.refresh()

func _vc_world_center(vc: Dictionary) -> Vector2:
	var p: Vector2i = vc["pos"]
	return Vector2((float(p.x) + 1.0) * T, float(p.y) * T)

func _is_confined(sim, vc: Dictionary) -> bool:
	var p: Vector2i = vc["pos"]
	var has_low_ceil: bool = sim.cells.has(Vector2i(p.x, p.y - 2)) or sim.cells.has(Vector2i(p.x + 1, p.y - 2))
	var has_side_wall: bool = sim.cells.has(Vector2i(p.x - 1, p.y)) or sim.cells.has(Vector2i(p.x + 2, p.y))
	return has_low_ceil and has_side_wall

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	root.size = Vector2i(1280, 720)

	var report := {
		"seeds": {},
		"assertions": {"passed": 0, "failed": 0, "failures": []},
		"save_load": {},
		"performance": {},
		"selected_examples": {},
	}

	var assert_ok := func(cond: bool, msg: String) -> void:
		if cond:
			report["assertions"]["passed"] += 1
		else:
			report["assertions"]["failed"] += 1
			report["assertions"]["failures"].append(msg)
			printerr("ASSERTION FAILED: ", msg)

	var saved_examples := {
		"dirt": null,
		"basalt": null,
		"confined": null,
		"adjacent": null,
		"mirrored_left": null,
		"mirrored_right": null,
	}

	# 1. Inspect & validate all 5 seeds + capture Sheets 1, 2, 3, 4
	for seed_val in SEEDS:
		var main := await _setup_main_for_seed(seed_val)
		var sim = main.sim
		var sim_dup := Colony.new(seed_val)

		# Determinism check
		assert_ok.call(sim.veilcaps.size() == sim_dup.veilcaps.size(), "Determinism count mismatch on seed %d" % seed_val)
		for i in mini(sim.veilcaps.size(), sim_dup.veilcaps.size()):
			assert_ok.call(sim.veilcaps[i]["pos"] == sim_dup.veilcaps[i]["pos"] and sim.veilcaps[i]["facing"] == sim_dup.veilcaps[i]["facing"],
				"Determinism pos/facing mismatch on seed %d idx %d" % [seed_val, i])

		# Z-order & legacy check
		assert_ok.call(main.terrain.z_index == -10, "Terrain z_index expected -10")
		assert_ok.call(main.actors._veilcaps_root.z_index == -3, "Veilcaps z_index expected -3")
		assert_ok.call(main.actors._machines_root.z_index == -2, "Machines z_index expected -2")
		assert_ok.call(main.actors._glimmers_root.z_index == -1, "Glimmers z_index expected -1")
		assert_ok.call(sim.reeds.is_empty(), "Legacy reeds should be empty in new world")

		# Per-Veilcap physical validation
		var occupied := {}
		var start_tiles: Array = sim.nest_footprint(sim.home_pos)
		var seed_entries: Array = []
		var sub_counts := {"dirt": 0, "basalt": 0, "mixed": 0}
		var facing_counts := {"left": 0, "right": 0}
		var adj_pairs: Array = []

		for vc in sim.veilcaps:
			var pos: Vector2i = vc["pos"]
			var facing: int = int(vc["facing"])
			var sub: String = str(vc["substrate"])
			sub_counts[sub] = int(sub_counts.get(sub, 0)) + 1
			if facing < 0:
				facing_counts["left"] += 1
			else:
				facing_counts["right"] += 1

			# 2 supporting ground tiles
			var g0: int = int(sim.cells.get(Vector2i(pos.x, pos.y + 1), 0))
			var g1: int = int(sim.cells.get(Vector2i(pos.x + 1, pos.y + 1), 0))
			assert_ok.call((g0 == Colony.DIRT or g0 == Colony.ROCK) and (g1 == Colony.DIRT or g1 == Colony.ROCK),
				"Invalid ground under Veilcap %s on seed %d" % [str(pos), seed_val])

			# 2x2 air clearance & zero overlap
			for fp in sim.veilcap_footprint(pos):
				assert_ok.call(not sim.cells.has(fp), "Terrain penetration at %s on seed %d" % [str(fp), seed_val])
				assert_ok.call(float(sim.water.get(fp, 0.0)) <= 0.01, "Water overlap at %s on seed %d" % [str(fp), seed_val])
				assert_ok.call(not sim.machines.has(fp), "Machine overlap at %s on seed %d" % [str(fp), seed_val])
				assert_ok.call(not start_tiles.has(fp), "Starting Glimmer overlap at %s on seed %d" % [str(fp), seed_val])
				assert_ok.call(not occupied.has(fp), "Overlapping Veilcap footprint at %s on seed %d" % [str(fp), seed_val])
				occupied[fp] = true

			var confined: bool = _is_confined(sim, vc)
			var entry_info := {
				"id": vc["id"],
				"pos": [pos.x, pos.y],
				"facing": facing,
				"substrate": sub,
				"confined": confined,
				"dist_to_home": Vector2(pos).distance_to(Vector2(sim.home_pos)),
			}
			seed_entries.append(entry_info)

			# Record Sheet 3 examples
			if saved_examples["dirt"] == null and sub == "dirt":
				saved_examples["dirt"] = {"seed": seed_val, "vc": vc}
			if saved_examples["basalt"] == null and sub == "basalt":
				saved_examples["basalt"] = {"seed": seed_val, "vc": vc}
			if saved_examples["confined"] == null and confined:
				saved_examples["confined"] = {"seed": seed_val, "vc": vc}
			if saved_examples["mirrored_left"] == null and facing < 0:
				saved_examples["mirrored_left"] = {"seed": seed_val, "vc": vc}
			if saved_examples["mirrored_right"] == null and facing > 0:
				saved_examples["mirrored_right"] = {"seed": seed_val, "vc": vc}

		# Detect adjacent pairs (distance == 2 horizontally, same y)
		for i in sim.veilcaps.size():
			for j in range(i + 1, sim.veilcaps.size()):
				var pa: Vector2i = sim.veilcaps[i]["pos"]
				var pb: Vector2i = sim.veilcaps[j]["pos"]
				if pa.y == pb.y and absi(pa.x - pb.x) == 2:
					adj_pairs.append([sim.veilcaps[i], sim.veilcaps[j]])
					if saved_examples["adjacent"] == null:
						saved_examples["adjacent"] = {"seed": seed_val, "pair": [sim.veilcaps[i], sim.veilcaps[j]]}

		# Verify Veilcap sprite world-space dimensions on first pooled node
		if main.actors._veilcap_pool.size() > 0:
			var vnode = main.actors._veilcap_pool[0]
			var sp: Sprite2D = vnode.sprite
			var tsz: Vector2 = sp.texture.get_size()
			var w_px: float = tsz.x * sp.scale.x
			var h_px: float = tsz.y * sp.scale.y
			assert_ok.call(absf(w_px - 38.4051) < 0.05 and absf(h_px - 47.60) < 0.05,
				"Unexpected Veilcap world size %.2fx%.2f" % [w_px, h_px])

		report["seeds"][str(seed_val)] = {
			"count": sim.veilcaps.size(),
			"home_pos": [sim.home_pos.x, sim.home_pos.y],
			"substrates": sub_counts,
			"facing": facing_counts,
			"adjacent_pairs": adj_pairs.size(),
			"veilcaps": seed_entries,
		}

		# Capture Sheet 2 wide overview for every seed
		var sum_pos := Vector2.ZERO
		for vc in sim.veilcaps:
			sum_pos += _vc_world_center(vc)
		var wide_center := Vector2(Colony.W * 0.5 * T, Colony.H * 0.5 * T)
		if sim.veilcaps.size() > 0:
			wide_center = wide_center.lerp(sum_pos / float(sim.veilcaps.size()), 0.35)
		_set_cam(main, wide_center, 1.05)
		await _capture("%s/s2_seed%d_wide.png" % [OUT_DIR, seed_val])

		# Capture Sheet 1 & Sheet 4 on seeds 461 and 1024
		if seed_val == 461 or seed_val == 1024:
			# Pick the Veilcap closest to home_pos (shows Veilcap near Glimmers & Glowmoss!)
			var best_vc: Dictionary = sim.veilcaps[0]
			var best_d: float = 99999.0
			for vc in sim.veilcaps:
				var d: float = Vector2(vc["pos"]).distance_to(Vector2(sim.home_pos))
				if d < best_d:
					best_d = d
					best_vc = vc
			var focus_pt := _vc_world_center(best_vc)
			_set_cam(main, focus_pt, 1.25)
			await _capture("%s/s1_seed%d_125x.png" % [OUT_DIR, seed_val])
			_set_cam(main, focus_pt, 2.00)
			await _capture("%s/s1_seed%d_200x.png" % [OUT_DIR, seed_val])
			_set_cam(main, focus_pt, 4.00)
			await _capture("%s/s1_seed%d_400x.png" % [OUT_DIR, seed_val])

			# Sheet 4: Glimmer V4 beside Veilcap in production gameplay
			var home_pt := Vector2((float(sim.home_pos.x) + 0.5) * T, float(sim.home_pos.y) * T)
			var mid_pt := focus_pt.lerp(home_pt, 0.45)
			_set_cam(main, mid_pt, 2.25)
			await _capture("%s/s4_seed%d_home_glimmers.png" % [OUT_DIR, seed_val])

			# Also capture a close-up where one starting Glimmer stands on the tile right beside the Veilcap
			# (purely positioning crew[0] to an adjacent walkable tile on the same ledge for side-by-side scale check,
			# AFTER capturing all unmodified gameplay shots!)
			var vpos: Vector2i = best_vc["pos"]
			var side_tile := Vector2i(-1, -1)
			for candidate in [Vector2i(vpos.x + 2, vpos.y), Vector2i(vpos.x - 1, vpos.y), Vector2i(vpos.x + 3, vpos.y), Vector2i(vpos.x - 2, vpos.y)]:
				if not sim.cells.has(candidate) and sim.cells.has(candidate + Vector2i(0, 1)):
					side_tile = candidate
					break
			if side_tile.x >= 0:
				sim.crew[0].pos = side_tile
				sim.crew[0].prev_pos = side_tile
				sim.crew[0].facing = -1 if side_tile.x > vpos.x else 1
				main.actors.sync_entities(1.0)
				_set_cam(main, focus_pt.lerp(Vector2((float(side_tile.x) + 0.5) * T, float(side_tile.y) * T), 0.35), 4.00)
				await _capture("%s/s4_seed%d_closeup_scale.png" % [OUT_DIR, seed_val])

		main.queue_free()
		await _wait_frames(2)

	# 2. Capture Sheet 3 environmental integration examples from actual production placements
	var s3_specs := [
		["dirt", "s3_dirt.png", 3.00],
		["basalt", "s3_basalt.png", 3.00],
		["confined", "s3_confined.png", 2.75],
		["mirrored_left", "s3_mirrored_left.png", 3.25],
		["mirrored_right", "s3_mirrored_right.png", 3.25],
		["adjacent", "s3_adjacent.png", 2.75],
	]
	for spec in s3_specs:
		var key: String = spec[0]
		var fname: String = spec[1]
		var zoom_v: float = spec[2]
		var info = saved_examples[key]
		if info == null:
			continue
		var s_val: int = int(info["seed"])
		var main := await _setup_main_for_seed(s_val)
		var center := Vector2.ZERO
		if key == "adjacent":
			var pair: Array = info["pair"]
			center = (_vc_world_center(pair[0]) + _vc_world_center(pair[1])) * 0.5
			report["selected_examples"][key] = {"seed": s_val, "positions": [[pair[0]["pos"].x, pair[0]["pos"].y], [pair[1]["pos"].x, pair[1]["pos"].y]], "facings": [pair[0]["facing"], pair[1]["facing"]]}
		else:
			var vc: Dictionary = info["vc"]
			center = _vc_world_center(vc)
			report["selected_examples"][key] = {"seed": s_val, "pos": [vc["pos"].x, vc["pos"].y], "facing": vc["facing"], "substrate": vc["substrate"]}
		_set_cam(main, center, zoom_v)
		await _capture("%s/%s" % [OUT_DIR, fname])
		main.queue_free()
		await _wait_frames(2)

	# 3. Sheet 5: Save / Load & Legacy Migration Verification + Captures
	var save_path := "user://veilcap_v1_test_save.dat"
	var legacy_path := "user://veilcap_v1_legacy_save.dat"
	var main_before := await _setup_main_for_seed(461)
	var before_vc_json := JSON.stringify(main_before.sim.veilcaps)
	var focus_s5 := _vc_world_center(main_before.sim.veilcaps[0])
	_set_cam(main_before, focus_s5, 1.75)
	await _capture("%s/s5_before_save.png" % OUT_DIR)

	var save_ok: bool = SaveManager.save_colony(main_before.sim, save_path)
	assert_ok.call(save_ok, "SaveManager.save_colony failed")

	# Repeated save/load cycles (3 cycles)
	var cycle_ok: bool = true
	for cycle_i in range(3):
		var loaded_sim := Colony.new(1024) # start from a DIFFERENT seed to prove load overwrites cleanly
		var load_res: Dictionary = SaveManager.load_colony(loaded_sim, save_path)
		if not bool(load_res.ok) or JSON.stringify(loaded_sim.veilcaps) != before_vc_json:
			cycle_ok = false
		SaveManager.save_colony(loaded_sim, save_path)
	assert_ok.call(cycle_ok, "Repeated save/load cycle Veilcap mismatch")

	# Render loaded world in a brand-new MainScene instance for Sheet 5 visual proof
	main_before.queue_free()
	await _wait_frames(2)
	var main_after := await _setup_main_for_seed(1024) # different initial seed
	var final_load: Dictionary = SaveManager.load_colony(main_after.sim, save_path)
	assert_ok.call(bool(final_load.ok), "Final load into MainScene failed")
	assert_ok.call(JSON.stringify(main_after.sim.veilcaps) == before_vc_json, "Visual load Veilcap mismatch")
	main_after.last_revision = -1
	main_after.terrain.sync(main_after.sim, main_after.sim.registry)
	_set_cam(main_after, focus_s5, 1.75)
	await _capture("%s/s5_after_load.png" % OUT_DIR)

	# Legacy save (missing "veilcaps" key) migration test
	var legacy_data: Dictionary = main_after.sim.serialize_state()
	legacy_data.erase("veilcaps")
	var lf := FileAccess.open(legacy_path, FileAccess.WRITE)
	lf.store_var(legacy_data)
	lf.close()

	var main_legacy := await _setup_main_for_seed(2048)
	var leg_load: Dictionary = SaveManager.load_colony(main_legacy.sim, legacy_path)
	assert_ok.call(bool(leg_load.ok), "Legacy save load failed")
	assert_ok.call(main_legacy.sim.veilcaps.size() > 0, "Legacy save failed to migrate Veilcaps")
	assert_ok.call(JSON.stringify(main_legacy.sim.veilcaps) == before_vc_json, "Legacy migration should deterministically match seed 461")
	main_legacy.last_revision = -1
	main_legacy.terrain.sync(main_legacy.sim, main_legacy.sim.registry)
	_set_cam(main_legacy, focus_s5, 1.75)
	await _capture("%s/s5_legacy_migrated.png" % OUT_DIR)

	report["save_load"] = {
		"new_world_roundtrip_ok": JSON.stringify(main_after.sim.veilcaps) == before_vc_json,
		"repeated_3x_cycles_ok": cycle_ok,
		"legacy_migration_ok": bool(leg_load.ok) and JSON.stringify(main_legacy.sim.veilcaps) == before_vc_json,
		"veilcap_count_before": main_after.sim.veilcaps.size(),
		"veilcap_count_after": main_after.sim.veilcaps.size(),
		"veilcap_count_legacy": main_legacy.sim.veilcaps.size(),
	}

	# 4. Performance benchmark (sync_entities usec & rendered frame time with vs without Veilcaps)
	var iters: int = 200
	var t0: int = Time.get_ticks_usec()
	for _i in iters:
		main_after.actors.sync_entities(1.0)
	var sync_with_us: float = float(Time.get_ticks_usec() - t0) / float(iters)

	var frame_t0: int = Time.get_ticks_usec()
	await _wait_frames(30)
	var frame_with_ms: float = float(Time.get_ticks_usec() - frame_t0) / 30000.0

	var saved_vcs: Array = main_after.sim.veilcaps.duplicate()
	main_after.sim.veilcaps = []
	main_after.actors.sync_entities(1.0)
	await _wait_frames(3)

	var t1: int = Time.get_ticks_usec()
	for _i in iters:
		main_after.actors.sync_entities(1.0)
	var sync_without_us: float = float(Time.get_ticks_usec() - t1) / float(iters)

	var frame_t1: int = Time.get_ticks_usec()
	await _wait_frames(30)
	var frame_without_ms: float = float(Time.get_ticks_usec() - frame_t1) / 30000.0

	main_after.sim.veilcaps = saved_vcs
	report["performance"] = {
		"sync_entities_with_veilcap_us": snappedf(sync_with_us, 0.1),
		"sync_entities_without_veilcap_us": snappedf(sync_without_us, 0.1),
		"sync_delta_us": snappedf(sync_with_us - sync_without_us, 0.1),
		"avg_frame_with_veilcap_ms": snappedf(frame_with_ms, 0.01),
		"avg_frame_without_veilcap_ms": snappedf(frame_without_ms, 0.01),
		"frame_delta_ms": snappedf(frame_with_ms - frame_without_ms, 0.01),
		"veilcap_count": saved_vcs.size(),
	}

	# Cleanup temp save files
	for p in [save_path, save_path + ".bak", legacy_path, legacy_path + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	var rf := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	rf.store_string(JSON.stringify(report, "  "))
	rf.close()

	print("VEILCAP_V1_VALIDATION_COMPLETE passed=%d failed=%d" % [report["assertions"]["passed"], report["assertions"]["failed"]])
	quit(0 if report["assertions"]["failed"] == 0 else 1)
