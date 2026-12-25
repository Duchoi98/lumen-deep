extends SceneTree

const MainScene = preload("res://main.tscn")
const Sim = preload("res://colony.gd")

const OUT_DIR := "res://tools"


func _initialize() -> void:
	call_deferred("_run")


func _screen_pos_for_cell(main, p: Vector2i) -> Vector2:
	return main.board.position + (Vector2(p) + Vector2(0.5, 0.5)) * (24.0 * main.magnify)


func _move_mouse(main, pos: Vector2) -> void:
	main.test_mouse_pos = pos


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await process_frame


func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var abs_path: String = ProjectSettings.globalize_path(OUT_DIR + "/" + filename)
	var err := img.save_png(abs_path)
	print("CAPTURED %s (%dx%d) err=%d" % [filename, img.get_width(), img.get_height(), err])


func _run() -> void:
	root.size = Vector2i(1440, 900)
	var main = MainScene.instantiate()
	root.add_child(main)
	await _wait_frames(4)

	main.restart()
	main.speed = 0  # Pause so entities stay steady during inspection & capture
	main.magnify = 2.5
	await _wait_frames(3)

	var sim = main.sim
	var all_ok := true

	# 1. Verify buried concealment on solid Dirt, Rock, Bedrock
	var buried_rock := Vector2i(-1, -1)
	var buried_dirt := Vector2i(-1, -1)
	var buried_bedrock := Vector2i(-1, -1)
	for p in sim.cells:
		var k: int = sim.cells[p]
		if k == Sim.ROCK and buried_rock.x < 0:
			buried_rock = p
		elif k == Sim.DIRT and buried_dirt.x < 0:
			buried_dirt = p
		elif k == Sim.BEDROCK and buried_bedrock.x < 0:
			buried_bedrock = p
	var buried_concealed := true
	for tp in [buried_rock, buried_dirt, buried_bedrock]:
		if sim.is_background_exposed(tp):
			buried_concealed = false
		var items: Array = main.inspect_items(tp)
		for it in items:
			if str(it.get("kind", "")) == "background":
				buried_concealed = false
			if "Background" in str(it.get("summary", "")):
				buried_concealed = false
			for row in it.get("rows", []):
				if str(row[0]) == "Background":
					buried_concealed = false
	print("[1. BURIED CONCEALMENT] ok=%s rock=%s dirt=%s bedrock=%s" % [str(buried_concealed), str(buried_rock), str(buried_dirt), str(buried_bedrock)])
	all_ok = all_ok and buried_concealed

	# 2. Verify exposed basalt & dirt walls in the starting habitat (near home_pos)
	var home: Vector2i = sim.home_pos
	var exposed_basalt := Vector2i(-1, -1)
	var exposed_dirt := Vector2i(-1, -1)
	var best_b_dist := 999999.0
	var best_d_dist := 999999.0
	for p in sim.air:
		# Prefer open air tiles with no plants/machines/glimmers for clean A & B shots
		if sim.machines.has(p) or sim.reeds.has(p) or sim.nest_at(p) != null:
			continue
		var has_glimmer := false
		for c in sim.crew:
			if Vector2i(Sim.worker_position(c, 0.0).round()) == p:
				has_glimmer = true
				break
		if has_glimmer:
			continue
		var dist := Vector2(p).distance_to(Vector2(home))
		if sim.is_background_basalt(p) and dist < best_b_dist and dist >= 1.5:
			best_b_dist = dist
			exposed_basalt = p
		elif sim.is_background_dirt(p) and dist < best_d_dist and dist >= 1.5:
			best_d_dist = dist
			exposed_dirt = p

	print("FOUND exposed_basalt=%s exposed_dirt=%s home=%s" % [str(exposed_basalt), str(exposed_dirt), str(home)])

	# 3. Verify interaction safety: cannot dig exposed background wall
	var dig_bg_err: String = sim.dig_error(exposed_basalt)
	var safety_ok: bool = dig_bg_err != ""
	print("[2. INTERACTION SAFETY] dig_exposed_bg_rejected=%s err='%s'" % [str(safety_ok), dig_bg_err])
	all_ok = all_ok and safety_ok

	# 4. Find a multi-item foreground + atmosphere + background coordinate near home
	# Look for a plant or nest cell in the starting cavern
	var cycle_cell := Vector2i(-1, -1)
	var best_c_dist := 999999.0
	for p in sim.air:
		var items: Array = main.inspect_items(p)
		if items.size() >= 3:
			var has_fg := false
			var has_air := false
			var has_bg := false
			for it in items:
				var k := str(it.get("kind", ""))
				if k in ["glimmer", "plant", "structure", "food", "drop"]:
					has_fg = true
				elif k == "air":
					has_air = true
				elif k == "background":
					has_bg = true
			if has_fg and has_air and has_bg:
				var dist := Vector2(p).distance_to(Vector2(home))
				if dist < best_c_dist:
					best_c_dist = dist
					cycle_cell = p

	# Verify exact cycling order on cycle_cell
	var cycle_items: Array = main.inspect_items(cycle_cell)
	var cycle_kinds: Array = []
	for it in cycle_items:
		cycle_kinds.append(str(it.get("kind", "")))
	var cycle_ok: bool = cycle_items.size() >= 3 and cycle_kinds[cycle_kinds.size() - 1] == "background"
	main.clear_inspection()
	for i in range(cycle_items.size()):
		main.inspect_click(cycle_cell)
		var cur: Dictionary = main.current_inspection()
		if cur.is_empty() or str(cur.item.get("kind", "")) != cycle_kinds[i]:
			cycle_ok = false
	# Wrap back to 0
	main.inspect_click(cycle_cell)
	if main.selected_index != 0:
		cycle_ok = false
	print("[3. SELECTION CYCLING] ok=%s cell=%s order=%s" % [str(cycle_ok), str(cycle_cell), str(cycle_kinds)])
	all_ok = all_ok and cycle_ok

	# 5. Capture Screenshot A: Selected exposed Basalt Wall
	# Also place a nearby foreground dig order so visual distinction is immediately clear
	var nearby_dig := Vector2i(-1, -1)
	for dy in range(-3, 4):
		for dx in range(-4, 5):
			var cand := exposed_basalt + Vector2i(dx, dy)
			if sim.cells.has(cand) and sim.dig_error(cand) == "" and cand.distance_to(exposed_basalt) >= 2.0:
				nearby_dig = cand
				break
		if nearby_dig.x >= 0:
			break
	if nearby_dig.x >= 0:
		sim.order(nearby_dig, Sim.DIG)

	main.camera = (Vector2(exposed_basalt) + Vector2(0.5, 0.5)) * 24.0
	main.clear_inspection()
	var b_items: Array = main.inspect_items(exposed_basalt)
	for _i in range(b_items.size()):
		main.inspect_click(exposed_basalt)
		if str(main.current_inspection().get("item", {}).get("kind", "")) == "background":
			break
	var b_cur: Dictionary = main.current_inspection()
	var b_ok: bool = str(b_cur.get("item", {}).get("title", "")) == "Basalt Wall" and str(b_cur.get("item", {}).get("tag", "")) == "Background geology"
	print("[4. BASALT WALL SELECTION] ok=%s item=%s" % [str(b_ok), str(b_cur.get("item", {}))])
	all_ok = all_ok and b_ok
	_move_mouse(main, Vector2(10, 10))
	main.refresh()
	await _wait_frames(4)
	await _capture("bg_select_a_basalt.png")

	# Cancel the temporary dig order before Shot B
	if nearby_dig.x >= 0:
		sim.order(nearby_dig, Sim.CANCEL)

	# 6. Capture Screenshot B: Selected exposed Dirt Wall
	main.camera = (Vector2(exposed_dirt) + Vector2(0.5, 0.5)) * 24.0
	main.clear_inspection()
	var d_items: Array = main.inspect_items(exposed_dirt)
	for _i in range(d_items.size()):
		main.inspect_click(exposed_dirt)
		if str(main.current_inspection().get("item", {}).get("kind", "")) == "background":
			break
	var d_cur: Dictionary = main.current_inspection()
	var d_ok: bool = str(d_cur.get("item", {}).get("title", "")) == "Dirt Wall" and str(d_cur.get("item", {}).get("tag", "")) == "Background geology"
	print("[5. DIRT WALL SELECTION] ok=%s item=%s" % [str(d_ok), str(d_cur.get("item", {}))])
	all_ok = all_ok and d_ok
	_move_mouse(main, Vector2(10, 10))
	main.refresh()
	await _wait_frames(4)
	await _capture("bg_select_b_dirt.png")

	# 7. Capture Screenshot C: Selection cycling at multi-item coordinate (foreground + air + background)
	main.camera = (Vector2(cycle_cell) + Vector2(0.5, 0.5)) * 24.0
	main.clear_inspection()
	# Click through until background is selected, while hovering the exact same tile so the multi-item cycle list is visible
	for _i in range(cycle_items.size()):
		main.inspect_click(cycle_cell)
		if str(main.current_inspection().get("item", {}).get("kind", "")) == "background":
			break
	main.refresh()
	await _wait_frames(2)
	var hover_screen: Vector2 = _screen_pos_for_cell(main, cycle_cell)
	_move_mouse(main, hover_screen)
	main.refresh()
	await _wait_frames(4)
	await _capture("bg_select_c_cycle.png")

	# 8. Verify excavation exposes the exact persistent background material (both basalt & dirt)
	var exc_basalt_cell := Vector2i(-1, -1)
	var exc_dirt_cell := Vector2i(-1, -1)
	for p in sim.cells:
		if sim.cells[p] == Sim.BEDROCK:
			continue
		if sim.is_background_basalt(p) and exc_basalt_cell.x < 0:
			exc_basalt_cell = p
		elif sim.is_background_dirt(p) and exc_dirt_cell.x < 0:
			exc_dirt_cell = p
		if exc_basalt_cell.x >= 0 and exc_dirt_cell.x >= 0:
			break

	var exc_ok := true
	for pair in [[exc_basalt_cell, "Basalt", "Basalt Wall"], [exc_dirt_cell, "Dirt", "Dirt Wall"]]:
		var ep: Vector2i = pair[0]
		var expected_mat: String = pair[1]
		var expected_title: String = pair[2]
		# Before excavation: concealed
		if sim.is_background_exposed(ep):
			exc_ok = false
		# Excavate cell
		sim.cells.erase(ep)
		sim.air[ep] = 1.0
		sim.revision += 1
		# After excavation: exposed and matches exact persistent background material
		if not sim.is_background_exposed(ep):
			exc_ok = false
		if sim.get_background_material_name(ep) != expected_mat:
			exc_ok = false
		var after_items: Array = main.inspect_items(ep)
		if after_items.is_empty() or str(after_items[after_items.size() - 1].get("title", "")) != expected_title:
			exc_ok = false
	print("[6. EXCAVATION EXPOSURE] ok=%s basalt_cell=%s dirt_cell=%s" % [str(exc_ok), str(exc_basalt_cell), str(exc_dirt_cell)])
	all_ok = all_ok and exc_ok

	print("OVERALL=%s" % ("PASS" if all_ok else "FAIL"))
	quit(0 if all_ok else 1)
