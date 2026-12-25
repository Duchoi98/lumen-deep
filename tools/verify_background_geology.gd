extends SceneTree

const Sim = preload("res://colony.gd")
const MainScene = preload("res://main.tscn")

const OUT_DIR := "user://bg_geology_verify"
const SEEDS := [461, 1024, 8847]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	print("=== PERSISTENT BACKGROUND GEOLOGY VERIFICATION ===")

	var ok := true
	var sims := {}
	for s in SEEDS:
		sims[s] = Sim.new(s)

	# 1. Same-seed reproducibility
	var sim_461_b := Sim.new(461)
	var same_ok: bool = (sims[461].background_geology == sim_461_b.background_geology)
	var fg_same_ok: bool = (sims[461].cells == sim_461_b.cells and sims[461].air == sim_461_b.air)
	print("[1. SAME-SEED REPRODUCIBILITY] bg_identical=%s fg_identical=%s -> %s" % [
		same_ok, fg_same_ok, "PASS" if (same_ok and fg_same_ok) else "FAIL"
	])
	ok = ok and same_ok and fg_same_ok

	# 2. Different-seed variation
	var d_461_1024 := _diff_pct(sims[461].background_geology, sims[1024].background_geology)
	var d_461_8847 := _diff_pct(sims[461].background_geology, sims[8847].background_geology)
	var d_1024_8847 := _diff_pct(sims[1024].background_geology, sims[8847].background_geology)
	var diff_ok := (d_461_1024 > 15.0 and d_461_8847 > 15.0 and d_1024_8847 > 15.0)
	print("[2. DIFFERENT-SEED VARIATION] 461vs1024=%.1f%% 461vs8847=%.1f%% 1024vs8847=%.1f%% -> %s" % [
		d_461_1024, d_461_8847, d_1024_8847, "PASS" if diff_ok else "FAIL"
	])
	ok = ok and diff_ok

	# 3. Geological quality stats per seed & export JSON grids for crisp PNG rendering
	var export_data := {"W": Sim.W, "H": Sim.H, "seeds": {}}
	for s in SEEDS:
		var sim = sims[s]
		var stats := _analyze_geology(sim)
		print("[SEED %d] basalt=%.1f%% dirt=%.1f%% speckles=%d thin_fg_dirt_over_basalt=%d fg_dirt_over_bg_dirt=%d buried_bg_dirt_behind_rock=%d" % [
			s, stats["basalt_pct"], stats["dirt_pct"], stats["speckles"],
			stats["fg_dirt_over_basalt"], stats["fg_dirt_over_dirt"], stats["buried_dirt_behind_rock"]
		])
		var fg_arr: Array = []
		var bg_arr: Array = []
		for y in Sim.H:
			for x in Sim.W:
				var p := Vector2i(x, y)
				fg_arr.append(int(sim.cells.get(p, 0))) # 0=Air, 1=Rock, 3=Bedrock, 5=Dirt
				bg_arr.append(int(sim.get_background_material(p)))
		export_data["seeds"][str(s)] = {
			"fg": fg_arr,
			"bg": bg_arr,
			"home": [sim.home_pos.x, sim.home_pos.y],
			"stats": stats,
		}

	# 4. Excavation, structure, resource preservation
	var sim_exc := Sim.new(461)
	var bg_before: PackedByteArray = sim_exc.background_geology.duplicate()
	var rev_before: int = sim_exc.background_geology_revision
	var dug_cells: Array[Vector2i] = []
	for p in sim_exc.cells.keys():
		if sim_exc.cells[p] in [Sim.ROCK, Sim.DIRT] and dug_cells.size() < 20:
			dug_cells.append(p)
	for p in dug_cells:
		sim_exc.open_cell(p, 1.0)
	# Also place and remove a floor structure and drop/clear a resource
	var air_spot: Vector2i = sim_exc.home_pos + Vector2i(1, 0)
	sim_exc.machines[air_spot] = Sim.FLOOR
	sim_exc.machines.erase(air_spot)
	sim_exc.drop(air_spot, "Stone", 5)
	sim_exc.drops.erase(air_spot)

	var exc_ok: bool = (sim_exc.background_geology == bg_before) and (sim_exc.background_geology_revision == rev_before)
	print("[3. EXCAVATION PRESERVATION] dug=%d cells bg_unchanged=%s rev_unchanged=%s -> %s" % [
		dug_cells.size(), sim_exc.background_geology == bg_before,
		sim_exc.background_geology_revision == rev_before, "PASS" if exc_ok else "FAIL"
	])
	ok = ok and exc_ok

	# 5. Exact save/load persistence (including post-excavation state)
	var save_path := OUT_DIR + "/test_bg_save.dat"
	var ser := sim_exc.serialize_state()
	var fw := FileAccess.open(save_path, FileAccess.WRITE)
	fw.store_var(ser)
	fw.close()
	var fr := FileAccess.open(save_path, FileAccess.READ)
	var loaded_var = fr.get_var()
	fr.close()

	var sim_loaded := Sim.new(1024) # Start with DIFFERENT seed to prove load overwrites cleanly
	var load_ok: bool = sim_loaded.deserialize_state(loaded_var)
	var bg_persist_ok: bool = load_ok and (sim_loaded.background_geology == bg_before) and (sim_loaded.world_seed == 461)
	print("[4. SAVE/LOAD PERSISTENCE] load_ok=%s bg_exact_match=%s seed=%d -> %s" % [
		load_ok, sim_loaded.background_geology == bg_before, sim_loaded.world_seed,
		"PASS" if bg_persist_ok else "FAIL"
	])
	ok = ok and bg_persist_ok

	# 6. Legacy-save deterministic initialization (strip background_geology & world_seed)
	var leg_data: Dictionary = loaded_var.duplicate(true)
	leg_data.erase("background_geology")
	leg_data.erase("world_seed")
	var sim_leg1 := Sim.new()
	var sim_leg2 := Sim.new()
	var l1_ok := sim_leg1.deserialize_state(leg_data.duplicate(true))
	var l2_ok := sim_leg2.deserialize_state(leg_data.duplicate(true))
	var leg_det_ok: bool = l1_ok and l2_ok and (sim_leg1.background_geology == sim_leg2.background_geology)
	var leg_fg_ok: bool = (sim_leg1.cells == sim_exc.cells) and (sim_leg1.air == sim_exc.air)
	print("[5. LEGACY SAVE MIGRATION] deterministic=%s fg_preserved=%s -> %s" % [
		leg_det_ok, leg_fg_ok, "PASS" if (leg_det_ok and leg_fg_ok) else "FAIL"
	])
	ok = ok and leg_det_ok and leg_fg_ok

	# 7. Cell inspection UI check (Cavern Air, Dirt, Stone, Bedrock)
	var main := MainScene.instantiate()
	root.add_child(main)
	var air_p: Vector2i = main.sim.home_pos
	var dirt_p := Vector2i(-1, -1)
	var rock_p := Vector2i(-1, -1)
	for p in main.sim.cells.keys():
		if dirt_p.x < 0 and main.sim.cells[p] == Sim.DIRT:
			dirt_p = p
		elif rock_p.x < 0 and main.sim.cells[p] == Sim.ROCK:
			rock_p = p
	var air_items: Array = main.inspect_items(air_p)
	var dirt_items: Array = main.inspect_items(dirt_p)
	var rock_items: Array = main.inspect_items(rock_p)
	var air_has_bg := _has_bg_in_items(air_items, "air")
	var dirt_has_bg := _has_bg_in_items(dirt_items, "tile")
	var rock_has_bg := _has_bg_in_items(rock_items, "tile")
	var insp_ok := air_has_bg and dirt_has_bg and rock_has_bg
	print("[6. CELL INSPECTION UI] air=%s dirt=%s rock=%s -> %s" % [
		air_has_bg, dirt_has_bg, rock_has_bg, "PASS" if insp_ok else "FAIL"
	])
	ok = ok and insp_ok
	main.queue_free()

	# Save JSON for clean high-res comparison chart
	var json_path := ProjectSettings.globalize_path(OUT_DIR + "/bg_geology_maps.json")
	var jf := FileAccess.open(json_path, FileAccess.WRITE)
	jf.store_string(JSON.stringify(export_data))
	jf.close()
	print("EXPORT_JSON=" + json_path)
	print("OVERALL=" + ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _diff_pct(a: PackedByteArray, b: PackedByteArray) -> float:
	var diff := 0
	for i in range(a.size()):
		if a[i] != b[i]:
			diff += 1
	return 100.0 * float(diff) / maxf(1.0, float(a.size()))


func _analyze_geology(sim) -> Dictionary:
	var basalt := 0
	var dirt := 0
	var speckles := 0
	var fg_dirt_over_basalt := 0
	var fg_dirt_over_dirt := 0
	var buried_dirt_behind_rock := 0
	for y in Sim.H:
		for x in Sim.W:
			var p := Vector2i(x, y)
			var bg: int = sim.get_background_material(p)
			if bg == Sim.BackgroundMaterial.DIRT:
				dirt += 1
			else:
				basalt += 1
			var fg: int = int(sim.cells.get(p, 0))
			if fg == Sim.DIRT:
				if bg == Sim.BackgroundMaterial.DIRT:
					fg_dirt_over_dirt += 1
				else:
					fg_dirt_over_basalt += 1
			elif fg == Sim.ROCK and bg == Sim.BackgroundMaterial.DIRT:
				buried_dirt_behind_rock += 1

			# Count isolated 1-tile speckles (all 4 cardinal neighbors differ)
			var same_card := 0
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var np: Vector2i = p + d
				if Sim.is_valid_cell(np) and sim.get_background_material(np) == bg:
					same_card += 1
			if same_card == 0:
				speckles += 1

	var total := float(Sim.W * Sim.H)
	return {
		"basalt_pct": 100.0 * float(basalt) / total,
		"dirt_pct": 100.0 * float(dirt) / total,
		"speckles": speckles,
		"fg_dirt_over_basalt": fg_dirt_over_basalt,
		"fg_dirt_over_dirt": fg_dirt_over_dirt,
		"buried_dirt_behind_rock": buried_dirt_behind_rock,
	}


func _has_bg_in_items(items: Array, kind_filter: String) -> bool:
	for it in items:
		if str(it.get("kind", "")) == kind_filter:
			for row in it.get("rows", []):
				if row is Array and row.size() >= 2 and str(row[0]) == "Background":
					return true
	return false
