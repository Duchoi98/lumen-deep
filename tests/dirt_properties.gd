extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

var failures: Array[String] = []

func expect(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
		push_error("FAIL: " + msg)

func _initialize() -> void:
	var s1 := Sim.new()
	var s2 := Sim.new()

	# 1. Value generation & valid percentage ranges
	var dirt_cells: Array[Vector2i] = []
	for p in s1.cells:
		if s1.cells[p] == Sim.DIRT:
			dirt_cells.append(p)
	expect(dirt_cells.size() > 20, "Expected at least 20 dirt cells in initial map")

	var min_r := 999.0
	var max_r := -1.0
	var min_m := 999.0
	var max_m := -1.0
	for p in dirt_cells:
		var r1: float = s1.get_dirt_richness(p)
		var m1: float = s1.get_dirt_moisture(p)
		var r2: float = s2.get_dirt_richness(p)
		var m2: float = s2.get_dirt_moisture(p)
		expect(r1 >= 0.0 and r1 <= 100.0, "Richness out of range at %s: %f" % [p, r1])
		expect(m1 >= 0.0 and m1 <= 100.0, "Moisture out of range at %s: %f" % [p, m1])
		expect(absf(r1 - r2) < 0.0001, "Richness not deterministic at %s" % p)
		expect(absf(m1 - m2) < 0.0001, "Moisture not deterministic at %s" % p)
		min_r = minf(min_r, r1)
		max_r = maxf(max_r, r1)
		min_m = minf(min_m, m1)
		max_m = maxf(max_m, m1)

	expect(max_r - min_r > 15.0, "Richness should vary across deposits (span=%.1f)" % (max_r - min_r))
	expect(max_m - min_m > 15.0, "Moisture should vary across deposits (span=%.1f)" % (max_m - min_m))

	# 2. Spatial smoothness & environmental bias (water -> moisture, flora -> richness)
	var adj_r_sum := 0.0
	var adj_m_sum := 0.0
	var adj_count := 0
	var diff_rm_sum := 0.0
	for p in dirt_cells:
		diff_rm_sum += absf(s1.get_dirt_richness(p) - s1.get_dirt_moisture(p))
		for nb in [p + Vector2i.RIGHT, p + Vector2i.DOWN]:
			if s1.cells.get(nb) == Sim.DIRT:
				adj_r_sum += absf(s1.get_dirt_richness(p) - s1.get_dirt_richness(nb))
				adj_m_sum += absf(s1.get_dirt_moisture(p) - s1.get_dirt_moisture(nb))
				adj_count += 1
	var avg_adj_r := adj_r_sum / maxf(1.0, float(adj_count))
	var avg_adj_m := adj_m_sum / maxf(1.0, float(adj_count))
	var avg_diff_rm := diff_rm_sum / maxf(1.0, float(dirt_cells.size()))
	expect(avg_adj_r < 12.0, "Neighboring dirt richness should vary gradually (avg delta=%.2f)" % avg_adj_r)
	expect(avg_adj_m < 12.0, "Neighboring dirt moisture should vary gradually (avg delta=%.2f)" % avg_adj_m)
	expect(avg_diff_rm > 4.0, "Richness and moisture should be independent (avg |R-M|=%.2f)" % avg_diff_rm)

	# Moisture near pond (24,20) vs far from pond (1,4)
	var pond_moist: float = s1.get_dirt_moisture(Vector2i(26, 22))
	var far_moist: float = s1.get_dirt_moisture(Vector2i(1, 4))
	expect(pond_moist > far_moist, "Dirt near water should have higher moisture (pond=%.1f vs far=%.1f)" % [pond_moist, far_moist])

	# Richness near starting flora floor (x=20..32, y=17) vs isolated corner dirt (1,4)
	var flora_rich_sum := 0.0
	var flora_n := 0
	for x in [19, 23, 28, 32]:
		var fp := Vector2i(x, 17)
		if s1.cells.get(fp) == Sim.DIRT:
			flora_rich_sum += s1.get_dirt_richness(fp)
			flora_n += 1
	var flora_rich_avg := flora_rich_sum / maxf(1.0, float(flora_n))
	var far_rich: float = s1.get_dirt_richness(Vector2i(1, 4))
	expect(flora_rich_avg > far_rich, "Dirt near vegetation should favor higher richness (flora=%.1f vs far=%.1f)" % [flora_rich_avg, far_rich])

	# 3. Getter & setter functionality + clamping + excavation cleanup
	var tp: Vector2i = dirt_cells[0]
	s1.set_dirt_richness(tp, 75.4)
	s1.set_dirt_moisture(tp, 60.25)
	expect(absf(s1.get_dirt_richness(tp) - 75.4) < 0.001, "Continuous richness setter/getter mismatch")
	expect(absf(s1.get_dirt_moisture(tp) - 60.25) < 0.001, "Continuous moisture setter/getter mismatch")
	s1.set_dirt_richness(tp, 145.0)
	s1.set_dirt_moisture(tp, -20.0)
	expect(absf(s1.get_dirt_richness(tp) - 100.0) < 0.001, "Richness clamp max failed")
	expect(absf(s1.get_dirt_moisture(tp) - 0.0) < 0.001, "Moisture clamp min failed")
	s1.set_dirt_properties(tp, 82.5, 41.75)
	var props := s1.get_dirt_properties(tp)
	expect(absf(float(props["richness"]) - 82.5) < 0.001 and absf(float(props["moisture"]) - 41.75) < 0.001, "get/set_dirt_properties failed")

	# 4. Save and load persistence
	var tmp_save := "user://test_dirt_props.dat"
	var save_ok: bool = SaveMgr.save_colony(s1, tmp_save)
	expect(save_ok, "Save colony failed")
	var loaded := Sim.new()
	var load_res: Dictionary = SaveMgr.load_colony(loaded, tmp_save)
	expect(bool(load_res.ok), "Load colony failed")
	expect(absf(loaded.get_dirt_richness(tp) - 82.5) < 0.001, "Richness did not persist across save/load")
	expect(absf(loaded.get_dirt_moisture(tp) - 41.75) < 0.001, "Moisture did not persist across save/load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save + ".bak"))

	# 5. Older save compatibility (missing dirt_richness / dirt_moisture keys)
	var legacy_data: Dictionary = s2.serialize_state()
	var orig_cells: Dictionary = s2.cells.duplicate()
	legacy_data.erase("dirt_richness")
	legacy_data.erase("dirt_moisture")
	var migrated := Sim.new()
	var ok_mig: bool = migrated.deserialize_state(legacy_data)
	expect(ok_mig, "Older save without dirt properties failed to load")
	expect(migrated.cells.size() == orig_cells.size(), "Older save migration altered terrain cell count")
	for p in orig_cells:
		expect(migrated.cells.get(p) == orig_cells[p], "Older save migration altered terrain at %s" % p)
	for p in dirt_cells:
		var mr: float = migrated.get_dirt_richness(p)
		var mm: float = migrated.get_dirt_moisture(p)
		expect(mr >= 0.0 and mr <= 100.0 and mm >= 0.0 and mm <= 100.0, "Migrated dirt props out of range at %s" % p)
		expect(absf(mr - s2.get_dirt_richness(p)) < 0.001, "Migrated richness not deterministic at %s" % p)
		expect(absf(mm - s2.get_dirt_moisture(p)) < 0.001, "Migrated moisture not deterministic at %s" % p)

	# 6. Excavation cleans up dirt properties
	s1.open_cell(tp, 0.9)
	expect(not s1.dirt_richness.has(tp) and not s1.dirt_moisture.has(tp), "open_cell should erase dirt properties")

	print("Dirt cells: %d | Richness: %.1f..%.1f (avg adj Δ=%.2f) | Moisture: %.1f..%.1f (avg adj Δ=%.2f)" % [
		dirt_cells.size(), min_r, max_r, avg_adj_r, min_m, max_m, avg_adj_m
	])
	if failures.is_empty():
		print("PASS: dirt_properties.gd (all checks passed)")
		quit(0)
	else:
		print("FAILED: %d checks" % failures.size())
		quit(1)
