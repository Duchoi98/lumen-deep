extends SceneTree

const MainScene = preload("res://main.tscn")
const Sim = preload("res://colony.gd")

const BASE_DIR := "res://prototypes/nutrient_exchange_organism_v4"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0


class GridStageNode extends Node2D:
	var cell_cols: int = 3
	var cell_w_tiles: int = 6
	var cell_h_tiles: int = 3
	var gap_tiles: int = 1
	var occ_w: int = 1
	var occ_h: int = 1
	var wall_mode: bool = false

	func _draw() -> void:
		var total_w := float(cell_cols * cell_w_tiles + (cell_cols - 1) * gap_tiles + 2) * T
		var total_h := float(cell_h_tiles + 2) * T
		draw_rect(Rect2(-T, -T, total_w, total_h), Color(0.086, 0.114, 0.153, 1.0), true)

		for c in range(cell_cols):
			var ox := float(c * (cell_w_tiles + gap_tiles)) * T
			var oy := 0.0
			var box := Rect2(ox, oy, float(cell_w_tiles) * T, float(cell_h_tiles) * T)
			draw_rect(box, Color(0.115, 0.150, 0.200, 1.0), true)

			# Subtle 24x24 tile grid
			for gx in range(cell_w_tiles + 1):
				var x := ox + float(gx) * T
				draw_line(Vector2(x, oy), Vector2(x, oy + float(cell_h_tiles) * T), Color(0.28, 0.37, 0.48, 0.42), 1.0)
			for gy in range(cell_h_tiles + 1):
				var y := oy + float(gy) * T
				draw_line(Vector2(ox, y), Vector2(ox + float(cell_w_tiles) * T, y), Color(0.28, 0.37, 0.48, 0.42), 1.0)

			# Solid ground strip at bottom of cell (y = cell_h_tiles * T)
			draw_rect(Rect2(ox, oy + float(cell_h_tiles) * T, float(cell_w_tiles) * T, 6.0), Color(0.32, 0.25, 0.20, 0.95), true)
			# Optional basalt wall strip on left of occupied zone for 1x2 vertical mode
			if wall_mode:
				draw_rect(Rect2(ox + T - 6.0, oy, 6.0, float(cell_h_tiles) * T), Color(0.24, 0.30, 0.38, 0.95), true)

			# Highlight occupied footprint tiles in cyan
			var occ_x := ox + T
			var occ_y := oy + float(cell_h_tiles - occ_h) * T
			var occ_rect := Rect2(occ_x, occ_y, float(occ_w) * T, float(occ_h) * T)
			draw_rect(occ_rect, Color(0.32, 0.80, 0.92, 0.16), true)
			draw_rect(occ_rect, Color(0.45, 0.88, 0.98, 0.85), false, 1.5)

			# Highlight adjacent Glimmer resting tile in soft gold
			var glim_x := occ_x + float(occ_w) * T + 0.5 * T
			var glim_rect := Rect2(glim_x, oy + float(cell_h_tiles - 1) * T, T, T)
			draw_rect(glim_rect, Color(0.95, 0.82, 0.45, 0.12), true)
			draw_rect(glim_rect, Color(0.95, 0.82, 0.45, 0.65), false, 1.2)

			# Cell border
			draw_rect(box, Color(0.32, 0.42, 0.55, 0.9), false, 1.5)


func _initialize() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await process_frame


func _load_tex(filename: String) -> ImageTexture:
	var abs_p: String = ProjectSettings.globalize_path(SPRITE_DIR + "/" + filename)
	var img := Image.new()
	var err := img.load(abs_p)
	assert(err == OK, "Failed to load " + abs_p)
	return ImageTexture.create_from_image(img)


func _save_viewport(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var abs_p: String = ProjectSettings.globalize_path(CAP_DIR + "/" + filename)
	var err := img.save_png(abs_p)
	print("SAVED %s (%dx%d) err=%d" % [filename, img.get_width(), img.get_height(), err])


func _is_solid(sim, p: Vector2i) -> bool:
	return sim.cells.has(p)


func _find_ground_y(sim, x: int, start_y: int) -> int:
	var y := start_y
	while y < Sim.H - 2 and not _is_solid(sim, Vector2i(x, y + 1)):
		y += 1
	return y


func _find_ceiling_y(sim, x: int, start_y: int) -> int:
	var y := start_y
	while y > 1 and not _is_solid(sim, Vector2i(x, y - 1)):
		y -= 1
	return y


func _place_in_footprint(parent: Node2D, filename: String, tile_x: float, tile_y: float, w_tiles: int, h_tiles: int, anchor: String = "bottom", flip_h: bool = false, flip_v: bool = false) -> Sprite2D:
	# Strictly constrain sprite within w_tiles * T by h_tiles * T (never exceeds envelope!)
	var tex: ImageTexture = _load_tex(filename)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	sp.flip_h = flip_h
	sp.flip_v = flip_v
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var max_w := float(w_tiles) * T * 0.98
	var max_h := float(h_tiles) * T * 0.98
	var sc := minf(max_w / tw, max_h / th)
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
	var box_x := tile_x * T
	var box_y := tile_y * T
	var px := box_x + (float(w_tiles) * T - draw_w) * 0.5
	var py := box_y + float(h_tiles) * T - draw_h
	if anchor == "top":
		py = box_y
	elif anchor == "left":
		px = box_x
		py = box_y + (float(h_tiles) * T - draw_h) * 0.5
	elif anchor == "right":
		px = box_x + float(w_tiles) * T - draw_w
		py = box_y + (float(h_tiles) * T - draw_h) * 0.5
	elif anchor == "center":
		py = box_y + (float(h_tiles) * T - draw_h) * 0.5
	sp.position = Vector2(px, py)
	parent.add_child(sp)
	return sp


func _find_open_chambers(sim, hp: Vector2i) -> Array:
	var pockets: Array = []
	for x in range(maxi(4, hp.x - 28), mini(Sim.W - 5, hp.x + 29)):
		for y in range(maxi(4, hp.y - 16), mini(Sim.H - 5, hp.y + 16)):
			var p := Vector2i(x, y)
			if _is_solid(sim, p):
				continue
			if not _is_solid(sim, p + Vector2i.DOWN):
				continue
			var cy := _find_ceiling_y(sim, x, y)
			var headroom := y - cy + 1
			if headroom < 2:
				continue
			var lx := x
			while lx > 2 and not _is_solid(sim, Vector2i(lx - 1, y)) and _is_solid(sim, Vector2i(lx - 1, y + 1)):
				lx -= 1
			var rx := x
			while rx < Sim.W - 3 and not _is_solid(sim, Vector2i(rx + 1, y)) and _is_solid(sim, Vector2i(rx + 1, y + 1)):
				rx += 1
			var span := rx - lx + 1
			var dist := Vector2(p - hp).length()
			if dist >= 6.0 and span >= 3:
				pockets.append({"x": (lx + rx) / 2, "y": y, "ceil_y": cy, "headroom": headroom, "span": span, "dist": dist, "lx": lx, "rx": rx})
	pockets.sort_custom(func(a, b): return (a["span"] * a["headroom"]) > (b["span"] * b["headroom"]))
	var unique: Array = []
	for pk in pockets:
		var ok := true
		for u in unique:
			if abs(pk["x"] - u["x"]) < 6 and abs(pk["y"] - u["y"]) < 4:
				ok = false
				break
		if ok:
			unique.append(pk)
			if unique.size() >= 10:
				break
	return unique


func _find_wall_spot(sim, cx: int, ground_y: int, ceil_y: int) -> Dictionary:
	# Search left and right within starting cavern for a clean 2-tile-high vertical wall face
	for dx in range(-5, 6):
		var x := cx + dx
		if _is_solid(sim, Vector2i(x, ground_y)) or _is_solid(sim, Vector2i(x, ground_y - 1)):
			continue
		if _is_solid(sim, Vector2i(x - 1, ground_y)) and _is_solid(sim, Vector2i(x - 1, ground_y - 1)):
			return {"ok": true, "x": x, "y": ground_y - 1, "on_left": true}
		if _is_solid(sim, Vector2i(x + 1, ground_y)) and _is_solid(sim, Vector2i(x + 1, ground_y - 1)):
			return {"ok": true, "x": x, "y": ground_y - 1, "on_left": false}
	return {"ok": false}


func _capture_sheet1_matrix_rows(main) -> void:
	# Find the 3 live V4 Glimmer nodes in main.actors
	var glimmers: Array = []
	for ch in main.actors.get_children():
		if ch.has_node("Rig"):
			glimmers.append(ch)
	print("FOUND LIVE GLIMMERS FOR SHEET 1:", glimmers.size())
	if glimmers.size() < 3:
		return

	var orig_pos: Array = []
	var orig_z: Array = []
	for g in glimmers:
		orig_pos.append(g.position)
		orig_z.append(g.z_index)

	var rows := [
		{"name": "sheet1_row_1x1.png", "w": 1, "h": 1, "wall": false, "files": ["v4_1x1_d1_lobed.png", "v4_1x1_d2_membrane.png", "v4_1x1_d3_colonial.png"]},
		{"name": "sheet1_row_1x2.png", "w": 1, "h": 2, "wall": true,  "files": ["v4_1x2_d1_lobed.png", "v4_1x2_d2_membrane.png", "v4_1x2_d3_colonial.png"]},
		{"name": "sheet1_row_2x1.png", "w": 2, "h": 1, "wall": false, "files": ["v4_2x1_d1_lobed.png", "v4_2x1_d2_membrane.png", "v4_2x1_d3_colonial.png"]},
		{"name": "sheet1_row_2x2.png", "w": 2, "h": 2, "wall": false, "files": ["v4_2x2_d1_lobed.png", "v4_2x2_d2_membrane.png", "v4_2x2_d3_colonial.png"]},
	]

	for r in rows:
		var stage := GridStageNode.new()
		stage.z_index = 200
		stage.occ_w = r["w"]
		stage.occ_h = r["h"]
		stage.wall_mode = r["wall"]
		main.actors.add_child(stage)

		for c in range(3):
			var ox_tiles := float(c * (stage.cell_w_tiles + stage.gap_tiles))
			var occ_tx := ox_tiles + 1.0
			var occ_ty := float(stage.cell_h_tiles - int(r["h"]))
			var anchor := "left" if r["wall"] else "bottom"
			_place_in_footprint(stage, r["files"][c], occ_tx, occ_ty, r["w"], r["h"], anchor, false, false)

			# Place real live V4 Glimmer standing on the adjacent gold tile
			var g: Node2D = glimmers[c]
			g.z_index = 210
			var gx := (occ_tx + float(r["w"]) + 1.0) * T
			var gy := float(stage.cell_h_tiles) * T
			g.position = Vector2(gx, gy)

		var total_w_tiles := float(3 * stage.cell_w_tiles + 2 * stage.gap_tiles)
		var center := Vector2(total_w_tiles * 0.5 * T, float(stage.cell_h_tiles) * 0.5 * T)
		main.magnify = 2.85
		main.camera = center
		main.refresh()
		await _wait_frames(4)
		await _save_viewport(r["name"])

		stage.queue_free()
		await _wait_frames(2)

	for i in range(glimmers.size()):
		glimmers[i].position = orig_pos[i]
		glimmers[i].z_index = orig_z[i]


func _populate_starting_habitat(sim, proto_root: Node2D, hp: Vector2i, variant_set: int) -> Vector2:
	var ground_y := _find_ground_y(sim, hp.x, hp.y)
	var ceil_y := _find_ceiling_y(sim, hp.x, ground_y)

	# Find walkable floor range around home
	var lx := hp.x
	while lx > 2 and not _is_solid(sim, Vector2i(lx - 1, ground_y)) and _is_solid(sim, Vector2i(lx - 1, ground_y + 1)):
		lx -= 1
	var rx := hp.x
	while rx < Sim.W - 3 and not _is_solid(sim, Vector2i(rx + 1, ground_y)) and _is_solid(sim, Vector2i(rx + 1, ground_y + 1)):
		rx += 1
	print("START_HABITAT hp=%s ground_y=%d ceil_y=%d floor=[%d..%d]" % [str(hp), ground_y, ceil_y, lx, rx])

	# Choose distinct sprite directions per seed so both habitats look rich and varied
	var f11 := "v4_1x1_d1_lobed.png" if variant_set == 0 else "v4_1x1_d2_membrane.png"
	var f12 := "v4_1x2_d1_lobed.png" if variant_set == 0 else "v4_1x2_d2_membrane.png"
	var f21 := "v4_2x1_d2_membrane.png" if variant_set == 0 else "v4_2x1_d3_colonial.png"
	var f22 := "v4_2x2_d1_lobed.png" if variant_set == 0 else "v4_2x2_d2_membrane.png"

	# 1) 2x2 Established Colony on main floor slightly right of center
	var x22 := clampi(hp.x + 1, lx, rx - 1)
	_place_in_footprint(proto_root, f22, float(x22), float(ground_y - 1), 2, 2, "bottom")

	# 2) 1x1 Compact Organism on opposite side of starting floor
	var x11 := clampi(hp.x - 2, lx, rx)
	if x11 == x22 or x11 == x22 + 1:
		x11 = lx
	_place_in_footprint(proto_root, f11, float(x11), float(ground_y), 1, 1, "bottom")

	# 3) 2x1 Horizontal Organism attached to ceiling overhang (flipped vertically for ceiling!)
	var x21 := clampi(hp.x, lx, rx - 1)
	var c21 := _find_ceiling_y(sim, x21, ground_y)
	var c21_r := _find_ceiling_y(sim, x21 + 1, ground_y)
	var use_ceil := maxi(c21, c21_r)
	if ground_y - use_ceil >= 2:
		_place_in_footprint(proto_root, f21, float(x21), float(use_ceil), 2, 1, "top", false, true)
	else:
		_place_in_footprint(proto_root, f21, float(clampi(hp.x - 1, lx, rx - 1)), float(ground_y), 2, 1, "bottom")

	# 4) 1x2 Vertical Wall Organism on a real vertical wall face in or beside starting cavern
	var wall := _find_wall_spot(sim, hp.x, ground_y, ceil_y)
	if wall["ok"]:
		var on_left: bool = wall["on_left"]
		_place_in_footprint(proto_root, f12, float(wall["x"]), float(wall["y"]), 1, 2, "left" if on_left else "right", not on_left, false)

	return Vector2(float(hp.x + 0.5) * T, float(ground_y - 0.5) * T)


func _populate_wide_ecosystem(sim, proto_root: Node2D, hp: Vector2i, pockets: Array) -> Array:
	# Naturally distribute compact V4 organisms across roughly half of pockets, preserving substantial unoccupied rock/cavern space!
	var focuses: Array = []
	var max_pockets := mini(5, pockets.size())
	for i in range(max_pockets):
		var pk: Dictionary = pockets[i]
		var px: int = pk["x"]
		var py: int = pk["y"]
		var cy: int = pk["ceil_y"]
		var lx: int = pk["lx"]
		var rx: int = pk["rx"]
		var hr: int = pk["headroom"]

		if i == 0:
			# Small connected community: 2x2 + adjacent 1x1 + wall 1x2
			_place_in_footprint(proto_root, "v4_2x2_d3_colonial.png", float(px - 1), float(py - 1), 2, 2, "bottom")
			if px + 1 <= rx:
				_place_in_footprint(proto_root, "v4_1x1_d3_colonial.png", float(px + 1), float(py), 1, 1, "bottom")
			if _is_solid(sim, Vector2i(lx - 1, py)) and _is_solid(sim, Vector2i(lx - 1, py - 1)):
				_place_in_footprint(proto_root, "v4_1x2_d2_membrane.png", float(lx), float(py - 1), 1, 2, "left", false, false)
			focuses.append(Vector2(float(px) * T, float(py - 0.5) * T))
		elif i == 1:
			# Low horizontal 2x1 on floor + 2x1 ceiling overhang
			_place_in_footprint(proto_root, "v4_2x1_d1_lobed.png", float(px - 1), float(py), 2, 1, "bottom")
			if hr >= 3:
				_place_in_footprint(proto_root, "v4_2x1_d2_membrane.png", float(px), float(cy), 2, 1, "top", false, true)
			focuses.append(Vector2(float(px) * T, float(py - 0.5) * T))
		elif i == 2:
			# Compact 1x1 ledge cluster + vertical 1x2 wall organism
			_place_in_footprint(proto_root, "v4_1x1_d2_membrane.png", float(px), float(py), 1, 1, "bottom")
			if _is_solid(sim, Vector2i(rx + 1, py)) and _is_solid(sim, Vector2i(rx + 1, py - 1)):
				_place_in_footprint(proto_root, "v4_1x2_d1_lobed.png", float(rx), float(py - 1), 1, 2, "right", true, false)
		elif i == 3:
			# Single established 2x2 folded membrane colony
			if hr >= 2:
				_place_in_footprint(proto_root, "v4_2x2_d2_membrane.png", float(px - 1), float(py - 1), 2, 2, "bottom")
		elif i == 4:
			# Small 1x1 + 2x1 creeping colonial pair
			_place_in_footprint(proto_root, "v4_2x1_d3_colonial.png", float(px - 1), float(py), 2, 1, "bottom")
			if px + 1 <= rx:
				_place_in_footprint(proto_root, "v4_1x1_d1_lobed.png", float(px + 1), float(py), 1, 1, "bottom")
	return focuses


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAP_DIR))
	root.size = Vector2i(1440, 900)

	var main = MainScene.instantiate()
	root.add_child(main)
	await _wait_frames(4)

	# =========================================================================
	# PASS 1: SHEET 1 — TRUE WORLD SCALE MATRIX (LIVE V4 GLIMMERS + 24x24 GRID)
	# =========================================================================
	main.restart(461)
	main.speed = 0
	main.hud.visible = false
	await _wait_frames(3)
	await _capture_sheet1_matrix_rows(main)

	# =========================================================================
	# PASS 2: SHEET 3 — ACTUAL GAMEPLAY SCALE (1.25x, 2.00x, 3.00x, 4.00x)
	# Showcase ALL 12 concepts in live Seed 461 terrain beside live V4 Glimmers
	# =========================================================================
	main.restart(461)
	main.speed = 0
	main.hud.visible = false
	await _wait_frames(3)

	var sim = main.sim
	var hp: Vector2i = sim.home_pos
	var ground_y := _find_ground_y(sim, hp.x, hp.y)
	var proto3 := Node2D.new()
	proto3.z_index = -2
	main.actors.add_child(proto3)

	# Place all 12 concepts around the starting cavern & adjacent ledges at exact tile sizes
	var lx := hp.x
	while lx > 2 and not _is_solid(sim, Vector2i(lx - 1, ground_y)) and _is_solid(sim, Vector2i(lx - 1, ground_y + 1)):
		lx -= 1
	var rx := hp.x
	while rx < Sim.W - 3 and not _is_solid(sim, Vector2i(rx + 1, ground_y)) and _is_solid(sim, Vector2i(rx + 1, ground_y + 1)):
		rx += 1

	# Inside starting cavern: 1x1 (A1, A2), 2x1 (C1 floor, C2 ceiling), 2x2 (D1), 1x2 (B1 wall)
	_place_in_footprint(proto3, "v4_1x1_d1_lobed.png", float(lx), float(ground_y), 1, 1, "bottom")
	_place_in_footprint(proto3, "v4_2x1_d1_lobed.png", float(lx + 1), float(ground_y), 2, 1, "bottom")
	_place_in_footprint(proto3, "v4_2x2_d1_lobed.png", float(hp.x + 1), float(ground_y - 1), 2, 2, "bottom")
	var c_y := _find_ceiling_y(sim, hp.x, ground_y)
	_place_in_footprint(proto3, "v4_2x1_d2_membrane.png", float(hp.x - 1), float(c_y), 2, 1, "top", false, true)
	var w3 := _find_wall_spot(sim, hp.x, ground_y, c_y)
	if w3["ok"]:
		_place_in_footprint(proto3, "v4_1x2_d1_lobed.png", float(w3["x"]), float(w3["y"]), 1, 2, "left" if w3["on_left"] else "right", not w3["on_left"], false)
	else:
		_place_in_footprint(proto3, "v4_1x2_d1_lobed.png", float(rx), float(ground_y - 1), 1, 2, "right", true, false)

	# Place the remaining 6 concepts (A2, A3, B2, B3, C3, D2, D3) in immediately visible nearby pockets
	var p3 := _find_open_chambers(sim, hp)
	var extra_placements := [
		["v4_1x1_d2_membrane.png", 1, 1],
		["v4_1x1_d3_colonial.png", 1, 1],
		["v4_1x2_d2_membrane.png", 1, 2],
		["v4_1x2_d3_colonial.png", 1, 2],
		["v4_2x1_d3_colonial.png", 2, 1],
		["v4_2x2_d2_membrane.png", 2, 2],
		["v4_2x2_d3_colonial.png", 2, 2],
	]
	for idx in range(mini(extra_placements.size(), p3.size())):
		var pk: Dictionary = p3[idx]
		var ep: Array = extra_placements[idx]
		_place_in_footprint(proto3, ep[0], float(int(pk["x"])), float(int(pk["y"]) - (int(ep[2]) - 1)), int(ep[1]), int(ep[2]), "bottom")

	var focus3 := Vector2(float(hp.x + 0.6) * T, float(ground_y - 0.5) * T)
	for z_cfg in [
		{"zoom": 1.25, "file": "sheet3_zoom_125.png"},
		{"zoom": 2.00, "file": "sheet3_zoom_200.png"},
		{"zoom": 3.00, "file": "sheet3_zoom_300.png"},
		{"zoom": 4.00, "file": "sheet3_zoom_400.png"},
	]:
		main.magnify = z_cfg["zoom"]
		main.camera = focus3
		main.refresh()
		await _wait_frames(4)
		await _save_viewport(z_cfg["file"])

	# =========================================================================
	# PASS 3A & 4A: SEED 461 STARTING HABITAT (SHEET 9) + WIDE ECOSYSTEM (SHEET 10)
	# =========================================================================
	main.restart(461)
	main.speed = 0
	main.hud.visible = false
	await _wait_frames(3)
	sim = main.sim
	hp = sim.home_pos
	var proto461 := Node2D.new()
	proto461.z_index = -2
	main.actors.add_child(proto461)

	var f461 := _populate_starting_habitat(sim, proto461, hp, 0)
	main.magnify = 2.25
	main.camera = f461
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet9_s461_wide.png")

	main.magnify = 3.60
	main.camera = f461 + Vector2(4.0, 4.0)
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet9_s461_close.png")

	var pk461 := _find_open_chambers(sim, hp)
	var foc461 := _populate_wide_ecosystem(sim, proto461, hp, pk461)
	main.magnify = 1.15
	main.camera = Vector2(float(hp.x) * T, float(hp.y - 2) * T)
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet10_s461_wide.png")

	if foc461.size() >= 1:
		main.magnify = 2.65
		main.camera = foc461[0]
		main.refresh()
		await _wait_frames(4)
		await _save_viewport("sheet10_inset_a.png")

	# =========================================================================
	# PASS 3B & 4B: SEED 1024 STARTING HABITAT (SHEET 9) + WIDE ECOSYSTEM (SHEET 10)
	# =========================================================================
	main.restart(1024)
	main.speed = 0
	main.hud.visible = false
	await _wait_frames(3)
	sim = main.sim
	hp = sim.home_pos
	var proto1024 := Node2D.new()
	proto1024.z_index = -2
	main.actors.add_child(proto1024)

	var f1024 := _populate_starting_habitat(sim, proto1024, hp, 1)
	main.magnify = 2.25
	main.camera = f1024
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet9_s1024_wide.png")

	main.magnify = 3.60
	main.camera = f1024 + Vector2(4.0, 4.0)
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet9_s1024_close.png")

	var pk1024 := _find_open_chambers(sim, hp)
	var foc1024 := _populate_wide_ecosystem(sim, proto1024, hp, pk1024)
	main.magnify = 1.15
	main.camera = Vector2(float(hp.x) * T, float(hp.y - 2) * T)
	main.refresh()
	await _wait_frames(4)
	await _save_viewport("sheet10_s1024_wide.png")

	if foc1024.size() >= 1:
		main.magnify = 2.65
		main.camera = foc1024[0]
		main.refresh()
		await _wait_frames(4)
		await _save_viewport("sheet10_inset_b.png")

	print("ALL_V4_GODOT_CAPTURES_DONE")
	quit(0)
