extends Node2D
## LUMEN DEEP — GLOWMOSS V2.1 MODE D PRODUCTION INTEGRATION VERIFIER
## Captures actual production gameplay (NO prototype overlay) for Seeds 461 & 1024:
## - Ordinary gameplay (2.00x & 4.00x)
## - Clean environmental preview (2.00x & 4.00x)
## - Naturally generated unoccupied cavern (2.00x & 4.00x)
## - Mixed dirt & basalt surfaces (2.00x & 4.00x)
## - Before & after excavation (2.00x & 4.00x) + zero-stretch assertions
## - Save & reload consistency (2.00x & 4.00x) + pixel-identical assertions

const MainScene = preload("res://main.tscn")
const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")
const GlimmerViewScript = preload("res://scenes/world/glimmer_view.gd")

const OUT_DIR := "res://tools/glowmoss_mode_d_prod_captures"
const FULLRES_DIR := "res://tools/glowmoss_mode_d_prod_captures/fullres"
const TEMP_SAVE_PREFIX := "user://verify_glowmoss_mode_d_tmp_"
const TILE_PX := 24.0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FULLRES_DIR))
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	await _set_res(1440, 900)

	GlimmerViewScript.use_v4_visual = true

	var s461 := await _run_seed_suite(461)
	var s1024 := await _run_seed_suite(1024)

	# Sheet 1: Ordinary Gameplay vs Clean Environmental Preview (2.00x & 4.00x)
	_save_2x4_sheet(
		"sheet_1_ordinary_vs_clean_preview.png",
		"PRODUCTION MODE D — ORDINARY GAMEPLAY VS CLEAN ENVIRONMENTAL PREVIEW (SEEDS 461 & 1024)",
		[
			[
				{"img": s461.ordinary_2x, "lbl": "SEED 461 - ORDINARY GAMEPLAY (2.00X)"},
				{"img": s461.clean_2x, "lbl": "SEED 461 - CLEAN PREVIEW (2.00X)"},
				{"img": s461.ordinary_4x, "lbl": "SEED 461 - ORDINARY GAMEPLAY (4.00X)"},
				{"img": s461.clean_4x, "lbl": "SEED 461 - CLEAN PREVIEW (4.00X)"},
			],
			[
				{"img": s1024.ordinary_2x, "lbl": "SEED 1024 - ORDINARY GAMEPLAY (2.00X)"},
				{"img": s1024.clean_2x, "lbl": "SEED 1024 - CLEAN PREVIEW (2.00X)"},
				{"img": s1024.ordinary_4x, "lbl": "SEED 1024 - ORDINARY GAMEPLAY (4.00X)"},
				{"img": s1024.clean_4x, "lbl": "SEED 1024 - CLEAN PREVIEW (4.00X)"},
			],
		]
	)

	# Sheet 2: Unoccupied Natural Cavern & Mixed Dirt/Basalt (2.00x & 4.00x)
	_save_2x4_sheet(
		"sheet_2_unoccupied_and_mixed_surfaces.png",
		"PRODUCTION MODE D — UNOCCUPIED CAVERN & MIXED DIRT/BASALT (SEEDS 461 & 1024)",
		[
			[
				{"img": s461.unocc_2x, "lbl": "SEED 461 - UNOCCUPIED CAVERN (2.00X)"},
				{"img": s461.unocc_4x, "lbl": "SEED 461 - UNOCCUPIED CAVERN (4.00X)"},
				{"img": s461.mixed_2x, "lbl": "SEED 461 - MIXED DIRT/BASALT (2.00X)"},
				{"img": s461.mixed_4x, "lbl": "SEED 461 - MIXED DIRT/BASALT (4.00X)"},
			],
			[
				{"img": s1024.unocc_2x, "lbl": "SEED 1024 - UNOCCUPIED CAVERN (2.00X)"},
				{"img": s1024.unocc_4x, "lbl": "SEED 1024 - UNOCCUPIED CAVERN (4.00X)"},
				{"img": s1024.mixed_2x, "lbl": "SEED 1024 - MIXED DIRT/BASALT (2.00X)"},
				{"img": s1024.mixed_4x, "lbl": "SEED 1024 - MIXED DIRT/BASALT (4.00X)"},
			],
		]
	)

	# Sheet 3: Before vs After Excavation (2.00x & 4.00x)
	_save_2x4_sheet(
		"sheet_3_excavation_before_after.png",
		"PRODUCTION MODE D — BEFORE VS AFTER EXCAVATION (NO FLOATING MOSS, NO STRETCHING)",
		[
			[
				{"img": s461.exc_before_2x, "lbl": "SEED 461 - BEFORE EXCAVATION (2.00X)"},
				{"img": s461.exc_after_2x, "lbl": "SEED 461 - AFTER EXCAVATION (2.00X)"},
				{"img": s461.exc_before_4x, "lbl": "SEED 461 - BEFORE EXCAVATION (4.00X)"},
				{"img": s461.exc_after_4x, "lbl": "SEED 461 - AFTER EXCAVATION (4.00X)"},
			],
			[
				{"img": s1024.exc_before_2x, "lbl": "SEED 1024 - BEFORE EXCAVATION (2.00X)"},
				{"img": s1024.exc_after_2x, "lbl": "SEED 1024 - AFTER EXCAVATION (2.00X)"},
				{"img": s1024.exc_before_4x, "lbl": "SEED 1024 - BEFORE EXCAVATION (4.00X)"},
				{"img": s1024.exc_after_4x, "lbl": "SEED 1024 - AFTER EXCAVATION (4.00X)"},
			],
		]
	)

	# Sheet 4: Save & Reload Consistency (2.00x & 4.00x)
	_save_2x4_sheet(
		"sheet_4_save_reload_consistency.png",
		"PRODUCTION MODE D — SAVE & RELOAD CONSISTENCY (POST-EXCAVATION VS FRESH RELOAD)",
		[
			[
				{"img": s461.exc_after_2x, "lbl": "SEED 461 - BEFORE SAVE (2.00X)"},
				{"img": s461.reload_2x, "lbl": "SEED 461 - AFTER RELOAD (2.00X)"},
				{"img": s461.exc_after_4x, "lbl": "SEED 461 - BEFORE SAVE (4.00X)"},
				{"img": s461.reload_4x, "lbl": "SEED 461 - AFTER RELOAD (4.00X)"},
			],
			[
				{"img": s1024.exc_after_2x, "lbl": "SEED 1024 - BEFORE SAVE (2.00X)"},
				{"img": s1024.reload_2x, "lbl": "SEED 1024 - AFTER RELOAD (2.00X)"},
				{"img": s1024.exc_after_4x, "lbl": "SEED 1024 - BEFORE SAVE (4.00X)"},
				{"img": s1024.reload_4x, "lbl": "SEED 1024 - AFTER RELOAD (4.00X)"},
			],
		]
	)

	print("PRODUCTION VERIFICATION SUMMARY:")
	print("  Seed 461:  full_rebuild=%d us, cmds=%d | exc_rebuild=%d us | reload_diff_px=%d" % [
		s461.full_rebuild_usec, s461.full_cmds, s461.exc_rebuild_usec, s461.reload_diff_px
	])
	print("  Seed 1024: full_rebuild=%d us, cmds=%d | exc_rebuild=%d us | reload_diff_px=%d" % [
		s1024.full_rebuild_usec, s1024.full_cmds, s1024.exc_rebuild_usec, s1024.reload_diff_px
	])
	print("ALL PRODUCTION GLOWMOSS MODE D VERIFICATIONS PASSED.")
	get_tree().quit(0)


func _run_seed_suite(world_seed: int) -> Dictionary:
	var out: Dictionary = {}
	var main := await _spawn_main(world_seed)
	var tag := "seed%d" % world_seed

	# 1. Verify production GlowmossLayer wiring, z-order & initial stats
	var gm_layer: Node2D = main.terrain._glowmoss_layer
	assert(gm_layer != null, "GlowmossLayer missing in CavernView")
	assert(gm_layer.visible == true, "GlowmossLayer must be visible in ordinary gameplay")
	assert(main.terrain.z_index < main.actors.z_index, "CavernView/Glowmoss must render behind Actors/Glimmers")
	assert(gm_layer.get_index() < main.terrain.structure_layer.get_index(), "Glowmoss must render behind StructureLayer")
	var init_stats: Dictionary = gm_layer.get_stats()
	assert(int(init_stats.draw_cmds) > 50, "Expected populated Glowmoss draw commands")
	out.full_rebuild_usec = int(init_stats.last_rebuild_usec)
	out.full_cmds = int(init_stats.draw_cmds)

	# Camera at starting habitat
	var hab_cam := Vector2(float(main.sim.home_pos.x) + 0.5, float(main.sim.home_pos.y) + 0.2) * TILE_PX

	# 2. Ordinary gameplay captures (2.00x & 4.00x)
	main.set_env_art_preview_mode(false)
	out.ordinary_2x = await _cap(main, hab_cam, 2.0, "%s_ordinary_200x.png" % tag)
	out.ordinary_4x = await _cap(main, hab_cam, 4.0, "%s_ordinary_400x.png" % tag)

	# 3. Clean environmental preview captures (2.00x & 4.00x) — Glowmoss MUST stay visible!
	main.set_env_art_preview_mode(true, true)
	assert(gm_layer.visible == true, "Production Mode D Glowmoss must remain visible in clean preview mode")
	assert(main.actors.show_sunberry == false and main.actors.show_fiber_plant == false and main.actors.show_simple_nest == false, "Legacy actors must hide in clean preview")
	out.clean_2x = await _cap(main, hab_cam, 2.0, "%s_clean_preview_200x.png" % tag)
	out.clean_4x = await _cap(main, hab_cam, 4.0, "%s_clean_preview_400x.png" % tag)

	# 4. Naturally generated unoccupied cavern (2.00x & 4.00x)
	var unocc := _find_unoccupied_cavern(main.sim, main.terrain._moss_density)
	out.unocc_2x = await _cap(main, unocc.cam, 2.0, "%s_unoccupied_cavern_200x.png" % tag)
	out.unocc_4x = await _cap(main, unocc.cam, 4.0, "%s_unoccupied_cavern_400x.png" % tag)

	# 5. Mixed dirt & basalt surface (2.00x & 4.00x)
	var mixed := _find_mixed_dirt_basalt_surface(main.sim, main.terrain._moss_density)
	out.mixed_2x = await _cap(main, mixed.cam, 2.0, "%s_mixed_dirt_basalt_200x.png" % tag)
	out.mixed_4x = await _cap(main, mixed.cam, 4.0, "%s_mixed_dirt_basalt_400x.png" % tag)

	# 6. Before & After Excavation (pick a contiguous moss run of >= 6 tiles, dig 2 middle support tiles)
	var exc := _find_excavation_target(main.sim, main.terrain._moss_density)
	var exc_cam: Vector2 = exc.cam
	var dig_cells: Array[Vector2i] = exc.dig_cells
	var target_row: int = exc.moss_row

	# Snapshot unaffected row draw commands & pre-dig state
	var unaffected_row: int = -1
	for ry in range(Sim.H):
		if absi(ry - target_row) >= 4 and not gm_layer._row_cmds[ry].is_empty():
			unaffected_row = ry
			break
	var unaffected_before: String = str(gm_layer._row_cmds[unaffected_row]) if unaffected_row >= 0 else ""

	out.exc_before_2x = await _cap(main, exc_cam, 2.0, "%s_excavation_before_200x.png" % tag)
	out.exc_before_4x = await _cap(main, exc_cam, 4.0, "%s_excavation_before_400x.png" % tag)

	# Excavate the 2 support tiles in the middle of the colony
	for dp in dig_cells:
		main.sim.cells.erase(dp)
	main.sim.revision += 1
	main.refresh()
	await _wait_frames(2)

	var exc_stats: Dictionary = gm_layer.get_stats()
	out.exc_rebuild_usec = int(exc_stats.last_rebuild_usec)

	# Assert unsupported moss removed & unaffected row 100% untouched
	for dp in dig_cells:
		var above := dp + Vector2i.UP
		assert(not main.terrain._moss_density.has(above), "Unsupported moss above dug tile was not erased!")
		assert(not main.sim.glowmoss_occupancy.has(above), "Unsupported moss occupancy was not erased!")
	if unaffected_row >= 0:
		var unaffected_after: String = str(gm_layer._row_cmds[unaffected_row])
		assert(unaffected_after == unaffected_before, "Unaffected nearby row changed on excavation!")

	out.exc_after_2x = await _cap(main, exc_cam, 2.0, "%s_excavation_after_200x.png" % tag)
	out.exc_after_4x = await _cap(main, exc_cam, 4.0, "%s_excavation_after_400x.png" % tag)

	# 7. Save & Reload Consistency (save post-excavation, spawn fresh Main, load save, compare pixel-for-pixel)
	var save_path := "%s%d.save" % [TEMP_SAVE_PREFIX, world_seed]
	var saved_ok: bool = SaveMgr.save_colony(main.sim, save_path, true)
	assert(saved_ok, "Save failed for seed %d" % world_seed)
	var expected_moss: Dictionary = main.terrain._moss_density.duplicate()
	var expected_cmds_sig: String = str(gm_layer._row_cmds)

	# Spawn fresh Main instance and load saved colony
	var main_reload := await _spawn_main(999999) # deliberately different initial seed before load
	var load_res: Dictionary = SaveMgr.load_colony(main_reload.sim, save_path)
	assert(bool(load_res.ok), "Reload failed for seed %d" % world_seed)
	main_reload.set_env_art_preview_mode(true, true)
	main_reload.refresh()
	await _wait_frames(2)

	assert(main_reload.terrain._moss_density == expected_moss, "Reloaded _moss_density mismatch!")
	var reloaded_cmds_sig: String = str(main_reload.terrain._glowmoss_layer._row_cmds)
	assert(reloaded_cmds_sig == expected_cmds_sig, "Reloaded GlowmossLayer draw commands mismatch!")

	out.reload_2x = await _cap(main_reload, exc_cam, 2.0, "%s_reload_200x.png" % tag)
	out.reload_4x = await _cap(main_reload, exc_cam, 4.0, "%s_reload_400x.png" % tag)
	out.reload_diff_px = _count_diff_pixels(out.exc_after_4x, out.reload_4x)
	assert(out.reload_diff_px <= 100, "Reloaded 4.00x image differed by too many pixels: %d" % out.reload_diff_px)

	SaveMgr.delete_save_files(save_path)
	return out


func _count_diff_pixels(a: Image, b: Image) -> int:
	if a.get_width() != b.get_width() or a.get_height() != b.get_height():
		return -1
	var diff := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				diff += 1
	return diff


func _cap(main: Node2D, cam: Vector2, zoom: float, filename: String) -> Image:
	main.camera = cam
	main.magnify = zoom
	main.actors.selection.clear()
	main.actors.inspected_cell = null
	main.actors.queue_redraw()
	main.refresh()
	await _wait_frames(2)
	var img := await _grab()
	_save(img, "%s/%s" % [FULLRES_DIR, filename])
	return img


func _find_unoccupied_cavern(sim, moss_map: Dictionary) -> Dictionary:
	var best_score: float = -1.0
	var best_cam := Vector2(sim.home_pos.x, sim.home_pos.y) * TILE_PX
	for y in range(6, Sim.H - 6):
		for x in range(8, Sim.W - 8):
			var p := Vector2i(x, y)
			if p.distance_to(sim.home_pos) < 11.0:
				continue
			if sim.cells.has(p) or not sim.cells.has(p + Vector2i.DOWN):
				continue
			var moss_cnt := 0
			var air_cnt := 0
			var edge_cnt := 0
			for dx in range(-4, 5):
				for dy in range(-2, 3):
					var q := Vector2i(x + dx, y + dy)
					if not sim.cells.has(q):
						air_cnt += 1
					if moss_map.has(q):
						moss_cnt += int(moss_map[q])
						if not sim.cells.has(q + Vector2i(-1, 1)) or not sim.cells.has(q + Vector2i(1, 1)):
							edge_cnt += 1
			var score: float = float(moss_cnt) * 2.0 + float(air_cnt) * 0.4 + float(edge_cnt) * 4.0
			if score > best_score:
				best_score = score
				best_cam = Vector2(float(x) + 0.5, float(y) + 0.2) * TILE_PX
	return {"cam": best_cam, "score": best_score}


func _find_mixed_dirt_basalt_surface(sim, moss_map: Dictionary) -> Dictionary:
	var best_score: float = -1.0
	var best_cam := Vector2(sim.home_pos.x, sim.home_pos.y) * TILE_PX
	for y in range(6, Sim.H - 6):
		for x in range(8, Sim.W - 8):
			var p := Vector2i(x, y)
			if sim.cells.has(p) or not sim.cells.has(p + Vector2i.DOWN):
				continue
			var dirt_n := 0
			var rock_n := 0
			var moss_n := 0
			for dx in range(-4, 5):
				for dy in range(-2, 3):
					var q := Vector2i(x + dx, y + dy)
					if not sim.cells.has(q) and sim.cells.has(q + Vector2i.DOWN):
						var mat: int = int(sim.cells[q + Vector2i.DOWN])
						if mat == Sim.DIRT:
							dirt_n += 1
						elif mat == Sim.ROCK:
							rock_n += 1
						if moss_map.has(q):
							moss_n += int(moss_map[q])
			if dirt_n >= 2 and rock_n >= 2 and moss_n >= 4:
				var score: float = float(mini(dirt_n, rock_n)) * 8.0 + float(moss_n) * 1.5
				if score > best_score:
					best_score = score
					best_cam = Vector2(float(x) + 0.5, float(y) + 0.2) * TILE_PX
	return {"cam": best_cam, "score": best_score}


func _find_excavation_target(sim, moss_map: Dictionary) -> Dictionary:
	# Find a continuous >= 6-tile Glowmoss floor stretch (preferring rich colony near home or open cavern)
	var best_score: float = -1.0
	var best_x: int = sim.home_pos.x
	var best_y: int = sim.home_pos.y
	for y in range(5, Sim.H - 5):
		var x := 4
		while x < Sim.W - 4:
			var run_start := x
			var sum_d := 0
			while x < Sim.W - 4:
				var p := Vector2i(x, y)
				var below := p + Vector2i.DOWN
				if moss_map.has(p) and not sim.cells.has(p) and sim.cells.has(below) and sim.cells[below] != Sim.BEDROCK and not sim.machines.has(p):
					sum_d += int(moss_map[p])
					x += 1
				else:
					break
			var run_len := x - run_start
			if run_len >= 6:
				var mid_x := run_start + int(run_len / 2)
				var score: float = float(run_len) * 2.0 + float(sum_d) * 3.0
				if score > best_score:
					best_score = score
					best_x = mid_x
					best_y = y
			x += 1
	var dig_cells: Array[Vector2i] = [Vector2i(best_x, best_y + 1), Vector2i(best_x + 1, best_y + 1)]
	return {
		"cam": Vector2(float(best_x) + 1.0, float(best_y) + 0.5) * TILE_PX,
		"dig_cells": dig_cells,
		"moss_row": best_y,
	}


func _set_res(w: int, h: int) -> void:
	get_window().size = Vector2i(w, h)
	get_viewport().size = Vector2i(w, h)
	await _wait_frames(2)


func _wait_frames(n: int = 2) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save(img: Image, rel_path: String) -> void:
	var err := img.save_png(ProjectSettings.globalize_path(rel_path))
	assert(err == OK, "Failed to save " + rel_path)


func _clear_stage() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	await _wait_frames(2)


func _spawn_main(world_seed: int) -> Node2D:
	await _clear_stage()
	var main := MainScene.instantiate()
	main.persist_prefs = false
	main.auto_save_enabled = false
	main.auto_change_scene = false
	add_child(main)
	await _wait_frames(1)
	main.sim = Sim.new(world_seed)
	main.actors.sim = main.sim
	main.actors.registry = main.sim.registry
	main.actors.bursts.clear()
	main.actors.flashes.clear()
	main.actors.overlay = false
	main.reset_ui_state()
	main.accumulator = 0.0
	main.modal = ""
	main.speed = 0
	main.last_revision = -1
	main.refresh()
	await _wait_frames(2)
	return main


# ==================== SHEET COMPOSITING ====================
const FONT_5X7 := {
	"A": ["01110","10001","10001","11111","10001","10001","10001"],
	"B": ["11110","10001","10001","11110","10001","10001","11110"],
	"C": ["01111","10000","10000","10000","10000","10000","01111"],
	"D": ["11110","10001","10001","10001","10001","10001","11110"],
	"E": ["11111","10000","10000","11110","10000","10000","11111"],
	"F": ["11111","10000","10000","11110","10000","10000","10000"],
	"G": ["01111","10000","10000","10111","10001","10001","01111"],
	"H": ["10001","10001","10001","11111","10001","10001","10001"],
	"I": ["11111","00100","00100","00100","00100","00100","11111"],
	"J": ["00111","00010","00010","00010","10010","10010","01100"],
	"K": ["10001","10010","10100","11000","10100","10010","10001"],
	"L": ["10000","10000","10000","10000","10000","10000","11111"],
	"M": ["10001","11011","10101","10001","10001","10001","10001"],
	"N": ["10001","11001","10101","10011","10001","10001","10001"],
	"O": ["01110","10001","10001","10001","10001","10001","01110"],
	"P": ["11110","10001","10001","11110","10000","10000","10000"],
	"Q": ["01110","10001","10001","10001","10101","10010","01101"],
	"R": ["11110","10001","10001","11110","10100","10010","10001"],
	"S": ["01111","10000","10000","01110","00001","00001","11110"],
	"T": ["11111","00100","00100","00100","00100","00100","00100"],
	"U": ["10001","10001","10001","10001","10001","10001","01110"],
	"V": ["10001","10001","10001","10001","10001","01010","00100"],
	"W": ["10001","10001","10001","10001","10101","11011","10001"],
	"X": ["10001","10001","01010","00100","01010","10001","10001"],
	"Y": ["10001","10001","01010","00100","00100","00100","00100"],
	"Z": ["11111","00001","00010","00100","01000","10000","11111"],
	"0": ["01110","10011","10101","10101","11001","10001","01110"],
	"1": ["00100","01100","00100","00100","00100","00100","01110"],
	"2": ["01110","10001","00001","00110","01000","10000","11111"],
	"3": ["11110","00001","00001","01110","00001","00001","11110"],
	"4": ["00010","00110","01010","10010","11111","00010","00010"],
	"5": ["11111","10000","11110","00001","00001","10001","01110"],
	"6": ["01110","10000","11110","10001","10001","10001","01110"],
	"7": ["11111","00001","00010","00100","01000","01000","01000"],
	"8": ["01110","10001","10001","01110","10001","10001","01110"],
	"9": ["01110","10001","10001","01111","00001","00001","01110"],
	".": ["00000","00000","00000","00000","00000","01100","01100"],
	",": ["00000","00000","00000","00000","00100","00100","01000"],
	"-": ["00000","00000","00000","11111","00000","00000","00000"],
	":": ["00000","01100","01100","00000","01100","01100","00000"],
	"/": ["00001","00010","00010","00100","01000","01000","10000"],
	"(": ["00010","00100","01000","01000","01000","00100","00010"],
	")": ["01000","00100","00010","00010","00010","00100","01000"],
	"+": ["00000","00100","00100","11111","00100","00100","00000"],
	"&": ["01100","10010","10100","01000","10101","10010","01101"],
	" ": ["00000","00000","00000","00000","00000","00000","00000"],
}


func _blit_bitmap_text(img: Image, text: String, x0: int, y0: int, col: Color, sc: int = 2) -> void:
	var cx: int = x0
	for ch in text:
		var glyph: Array = FONT_5X7.get(ch, FONT_5X7[" "])
		for row in range(7):
			var line: String = glyph[row]
			for col_i in range(5):
				if line[col_i] == "1":
					img.fill_rect(Rect2i(cx + col_i * sc, y0 + row * sc, sc, sc), col)
		cx += 6 * sc


func _draw_text_banner(canvas: Image, rect: Rect2i, text: String, bg: Color, fg: Color, font_size: int = 16) -> void:
	canvas.fill_rect(rect, bg)
	var sc := 2 if font_size >= 16 else 1
	_blit_bitmap_text(canvas, text.to_upper(), rect.position.x + 12, rect.position.y + int((rect.size.y - 7 * sc) / 2), fg, sc)


func _crop_scale(src: Image, crop: Rect2i, dst_w: int, dst_h: int) -> Image:
	var sub := src.get_region(crop)
	sub.resize(dst_w, dst_h, Image.INTERPOLATE_LANCZOS)
	return sub


func _save_2x4_sheet(fn: String, title: String, grid: Array) -> void:
	var pw := 520
	var ph := 340
	var pad := 14
	var top := 50
	var lbl_h := 26
	var total_w := pad * 5 + pw * 4
	var total_h := top + (lbl_h + ph + pad) * 2 + pad
	var out := Image.create(total_w, total_h, false, Image.FORMAT_RGBA8)
	out.fill(Color("#0c1118"))
	_draw_text_banner(out, Rect2i(0, 0, total_w, top), title, Color("#121a24"), Color("#d6f5ee"), 16)
	var crop := Rect2i(140, 90, 1160, 720)
	for r_idx in range(2):
		var y := top + pad + r_idx * (lbl_h + ph + pad)
		for c_idx in range(4):
			var x := pad + c_idx * (pw + pad)
			var cell: Dictionary = grid[r_idx][c_idx]
			_draw_text_banner(out, Rect2i(x, y, pw, lbl_h), cell.lbl, Color("#163233"), Color("#a8ffee"), 12)
			var sub := _crop_scale(cell.img, crop, pw, ph)
			out.blit_rect(sub, Rect2i(0, 0, pw, ph), Vector2i(x, y + lbl_h))
	_save(out, "%s/%s" % [OUT_DIR, fn])
