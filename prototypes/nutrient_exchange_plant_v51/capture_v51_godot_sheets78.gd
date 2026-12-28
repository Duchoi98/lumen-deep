extends SceneTree

const MainScene = preload("res://main.tscn")
const Sim = preload("res://colony.gd")

const BASE_DIR := "res://prototypes/nutrient_exchange_plant_v51"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0

const PLANTS := [
	{"id": "a1", "file": "v51_a1_bulb.png",   "h_tiles": 1},
	{"id": "a2", "file": "v51_a2_lobes.png",  "h_tiles": 1},
	{"id": "a3", "file": "v51_a3_folded.png", "h_tiles": 1},
	{"id": "b1", "file": "v51_b1_bulb.png",   "h_tiles": 2},
	{"id": "b2", "file": "v51_b2_lobes.png",  "h_tiles": 2},
	{"id": "b3", "file": "v51_b3_folded.png", "h_tiles": 2},
]


class GridOverlay1Tile extends Node2D:
	var origin_tile: Vector2i = Vector2i.ZERO
	var span_x: int = 7
	var span_y: int = 5
	var occ_tile: Vector2i = Vector2i.ZERO
	var occ_h_tiles: int = 1

	func _draw() -> void:
		var x0 := float(origin_tile.x) * T
		var y0 := float(origin_tile.y) * T
		var w := float(span_x) * T
		var h := float(span_y) * T
		for gx in range(span_x + 1):
			var x := x0 + float(gx) * T
			draw_line(Vector2(x, y0), Vector2(x, y0 + h), Color(0.55, 0.72, 0.88, 0.30), 1.0)
		for gy in range(span_y + 1):
			var y := y0 + float(gy) * T
			draw_line(Vector2(x0, y), Vector2(x0 + w, y), Color(0.55, 0.72, 0.88, 0.30), 1.0)

		var ox := float(occ_tile.x) * T
		var floor_y := float(occ_tile.y + 1) * T
		var fh := float(occ_h_tiles) * T
		var occ_rect := Rect2(ox, floor_y - fh, T, fh)
		draw_rect(occ_rect, Color(0.32, 0.86, 0.94, 0.16), true)
		draw_rect(occ_rect, Color(0.45, 0.94, 1.0, 0.94), false, 1.5)

		# Highlight single supporting ground tile below
		var g_rect := Rect2(ox, floor_y, T, 6.0)
		draw_rect(g_rect, Color(0.96, 0.82, 0.42, 0.65), true)

		# Adjacent sleeping space (1 tile each side)
		var l_rect := Rect2(ox - T, floor_y - T, T, T)
		var r_rect := Rect2(ox + T, floor_y - T, T, T)
		draw_rect(l_rect, Color(0.96, 0.84, 0.48, 0.10), true)
		draw_rect(l_rect, Color(0.96, 0.84, 0.48, 0.65), false, 1.1)
		draw_rect(r_rect, Color(0.96, 0.84, 0.48, 0.10), true)
		draw_rect(r_rect, Color(0.96, 0.84, 0.48, 0.65), false, 1.1)

		# Reach arc (1.45 tiles = 34.8 px) from connector base
		var base_y := floor_y - (11.0 if occ_h_tiles == 1 else 28.0)
		var base_pt := Vector2(ox + T * 0.5, base_y)
		draw_circle(base_pt, 2.0, Color(0.98, 0.86, 0.45, 0.95))
		draw_arc(base_pt, 34.8, deg_to_rad(180.0), deg_to_rad(360.0), 32, Color(0.84, 0.70, 0.95, 0.82), 1.3)


var _tex_cache: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await process_frame


func _load_tex(filename: String) -> ImageTexture:
	if _tex_cache.has(filename):
		return _tex_cache[filename]
	var abs_p: String = ProjectSettings.globalize_path(SPRITE_DIR + "/" + filename)
	var img := Image.new()
	var err := img.load(abs_p)
	assert(err == OK, "Failed to load " + abs_p)
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[filename] = tex
	return tex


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


func _place_plant(parent: Node2D, pinfo: Dictionary, tile_x: int, floor_tile_y: int) -> Sprite2D:
	var tex: ImageTexture = _load_tex(pinfo["file"])
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var env_w := T
	var env_h := float(pinfo["h_tiles"]) * T
	var sc := minf((env_w * 0.96) / tw, (env_h * 0.96) / th)
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
	var px := float(tile_x) * T + (env_w - draw_w) * 0.5
	var py := float(floor_tile_y + 1) * T - draw_h + 1.0
	sp.position = Vector2(px, py)
	parent.add_child(sp)
	return sp


func _find_confined_pockets(sim, hp: Vector2i, min_headroom: int, count: int, used: Array) -> Array:
	var results: Array = []
	for dist_ring in range(5, 28):
		for dx in range(-dist_ring, dist_ring + 1):
			for dy in range(-14, 15):
				var p := Vector2i(hp.x + dx, hp.y + dy)
				if p.x < 5 or p.x > Sim.W - 6 or p.y < 5 or p.y > Sim.H - 6:
					continue
				if Vector2(p - hp).length() < 5.5:
					continue
				# Must have solid ground directly beneath, open tile at p, and open headroom
				if not _is_solid(sim, Vector2i(p.x, p.y + 1)):
					continue
				var clear := true
				for hy in range(min_headroom):
					if _is_solid(sim, Vector2i(p.x, p.y - hy)):
						clear = false
						break
				if not clear:
					continue
				# Prefer confined caverns (ceiling within 2..4 tiles above, and at least 1 walkable adjacent tile)
				var has_adj := (not _is_solid(sim, Vector2i(p.x - 1, p.y)) and _is_solid(sim, Vector2i(p.x - 1, p.y + 1))) \
					or (not _is_solid(sim, Vector2i(p.x + 1, p.y)) and _is_solid(sim, Vector2i(p.x + 1, p.y + 1)))
				if not has_adj:
					continue
				var too_close := false
				for u in used:
					if Vector2(p - u).length() < 6.0:
						too_close = true
						break
				if too_close:
					continue
				results.append(p)
				used.append(p)
				if results.size() >= count:
					return results
	return results


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAP_DIR))
	root.size = Vector2i(1440, 900)
	var main = MainScene.instantiate()
	root.add_child(main)
	await _wait_frames(4)

	# =========================================================
	# SEED 461 — Sheet 7 (All 6 designs at identical location + Zooms) & Sheet 8 (3 confined pockets)
	# =========================================================
	main.restart(461)
	main.speed = 0
	main.hud.visible = false
	await _wait_frames(3)

	var sim = main.sim
	var hp: Vector2i = sim.home_pos
	var ground_y := _find_ground_y(sim, hp.x, hp.y)
	var lx := hp.x
	while lx > 2 and not _is_solid(sim, Vector2i(lx - 1, ground_y)) and _is_solid(sim, Vector2i(lx - 1, ground_y + 1)):
		lx -= 1
	var rx := hp.x
	while rx < Sim.W - 3 and not _is_solid(sim, Vector2i(rx + 1, ground_y)) and _is_solid(sim, Vector2i(rx + 1, ground_y + 1)):
		rx += 1
	var plant_x := clampi(hp.x + 2, lx, rx)
	var focus_home := Vector2((float(plant_x) + 0.0) * T, float(ground_y) * T - 6.0)
	print("s461 hp=%s ground_y=%d floor=[%d..%d] plant_x=%d" % [str(hp), ground_y, lx, rx, plant_x])

	var proto := Node2D.new()
	proto.z_index = -2
	main.actors.add_child(proto)

	# Capture all 6 designs separately at IDENTICAL Seed 461 location (3.00x occupied)
	for pinfo in PLANTS:
		var sp := _place_plant(proto, pinfo, plant_x, ground_y)
		main.magnify = 3.00
		main.camera = focus_home
		main.refresh()
		await _wait_frames(3)
		await _save_viewport("s7_461_%s_300.png" % pinfo["id"])

		# Extra zoom levels on representative 1x1 (a2) and 1x2 (b2)
		if pinfo["id"] == "a2":
			main.magnify = 1.25
			main.camera = focus_home
			main.refresh()
			await _wait_frames(3)
			await _save_viewport("s7_461_a2_125.png")

			var g1 := GridOverlay1Tile.new()
			g1.z_index = 40
			g1.origin_tile = Vector2i(plant_x - 3, ground_y - 3)
			g1.occ_tile = Vector2i(plant_x, ground_y)
			g1.occ_h_tiles = 1
			main.actors.add_child(g1)
			main.magnify = 4.00
			main.camera = focus_home
			main.refresh()
			await _wait_frames(3)
			await _save_viewport("s7_461_a2_400_grid.png")
			g1.queue_free()
			await _wait_frames(2)

		if pinfo["id"] == "b2":
			main.magnify = 2.00
			main.camera = focus_home
			main.refresh()
			await _wait_frames(3)
			await _save_viewport("s7_461_b2_200.png")

			var g2 := GridOverlay1Tile.new()
			g2.z_index = 40
			g2.origin_tile = Vector2i(plant_x - 3, ground_y - 3)
			g2.occ_tile = Vector2i(plant_x, ground_y)
			g2.occ_h_tiles = 2
			main.actors.add_child(g2)
			main.magnify = 4.00
			main.camera = focus_home
			main.refresh()
			await _wait_frames(3)
			await _save_viewport("s7_461_b2_400_grid.png")
			g2.queue_free()
			await _wait_frames(2)

		sp.queue_free()
		await _wait_frames(2)

	# Sheet 8 — 3 confined cavern pockets on Seed 461 (A1, A3, B1)
	var used461: Array = [Vector2i(plant_x, ground_y)]
	var p461 := _find_confined_pockets(sim, hp, 2, 3, used461)
	var env461_plants := [PLANTS[0], PLANTS[2], PLANTS[3]]
	for i in range(mini(p461.size(), 3)):
		var pt: Vector2i = p461[i]
		var sp_e := _place_plant(proto, env461_plants[i], pt.x, pt.y)
		main.magnify = 2.50 if i != 2 else 3.00
		main.camera = Vector2((float(pt.x) + 0.5) * T, float(pt.y) * T - 6.0)
		main.refresh()
		await _wait_frames(3)
		await _save_viewport("s8_461_env_%d_%s.png" % [i + 1, env461_plants[i]["id"]])
		sp_e.queue_free()
		await _wait_frames(2)

	# =========================================================
	# SEED 1024 — Sheet 7 (Occupied + Unoccupied) & Sheet 8 (3 confined pockets)
	# =========================================================
	main.restart(1024)
	main.speed = 0
	main.hud.visible = false
	await _wait_frames(3)

	var sim2 = main.sim
	var hp2: Vector2i = sim2.home_pos
	var gy2 := _find_ground_y(sim2, hp2.x, hp2.y)
	var lx2 := hp2.x
	while lx2 > 2 and not _is_solid(sim2, Vector2i(lx2 - 1, gy2)) and _is_solid(sim2, Vector2i(lx2 - 1, gy2 + 1)):
		lx2 -= 1
	var rx2 := hp2.x
	while rx2 < Sim.W - 3 and not _is_solid(sim2, Vector2i(rx2 + 1, gy2)) and _is_solid(sim2, Vector2i(rx2 + 1, gy2 + 1)):
		rx2 += 1
	var px2 := clampi(hp2.x + 1, lx2, rx2)
	var focus2 := Vector2((float(px2) + 0.0) * T, float(gy2) * T - 6.0)
	print("s1024 hp=%s ground_y=%d floor=[%d..%d] plant_x=%d" % [str(hp2), gy2, lx2, rx2, px2])

	var proto2 := Node2D.new()
	proto2.z_index = -2
	main.actors.add_child(proto2)

	# Seed 1024 Occupied (A3 1x1 at 3.00x)
	var sp_occ := _place_plant(proto2, PLANTS[2], px2, gy2)
	main.magnify = 3.00
	main.camera = focus2
	main.refresh()
	await _wait_frames(3)
	await _save_viewport("s7_1024_a3_300_occ.png")
	sp_occ.queue_free()
	await _wait_frames(2)

	# Seed 1024 Unoccupied + 3 Sheet 8 confined pockets (A2, B2, B3)
	var used1024: Array = [Vector2i(px2, gy2)]
	var p1024 := _find_confined_pockets(sim2, hp2, 2, 4, used1024)
	if p1024.size() >= 1:
		var u0: Vector2i = p1024[0]
		var sp_u := _place_plant(proto2, PLANTS[5], u0.x, u0.y)
		main.magnify = 3.00
		main.camera = Vector2((float(u0.x) + 0.5) * T, float(u0.y) * T - 10.0)
		main.refresh()
		await _wait_frames(3)
		await _save_viewport("s7_1024_b3_300_unocc.png")
		sp_u.queue_free()
		await _wait_frames(2)

	var env1024_plants := [PLANTS[1], PLANTS[4], PLANTS[5]]
	for i in range(mini(p1024.size() - 1, 3)):
		var pt: Vector2i = p1024[i + 1]
		var sp_e := _place_plant(proto2, env1024_plants[i], pt.x, pt.y)
		main.magnify = 2.50 if i != 2 else 3.00
		main.camera = Vector2((float(pt.x) + 0.5) * T, float(pt.y) * T - 6.0)
		main.refresh()
		await _wait_frames(3)
		await _save_viewport("s8_1024_env_%d_%s.png" % [i + 1, env1024_plants[i]["id"]])
		sp_e.queue_free()
		await _wait_frames(2)

	print("ALL_V51_GODOT_CAPTURES_DONE")
	quit(0)
