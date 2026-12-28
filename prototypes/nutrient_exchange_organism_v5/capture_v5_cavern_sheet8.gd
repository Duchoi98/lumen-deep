extends SceneTree

const MainScene = preload("res://main.tscn")
const Sim = preload("res://colony.gd")

const BASE_DIR := "res://prototypes/nutrient_exchange_organism_v5"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0


class GridOverlayNode extends Node2D:
	var origin_tile: Vector2i = Vector2i.ZERO
	var span_x: int = 8
	var span_y: int = 5
	var occ_tile: Vector2i = Vector2i.ZERO  # Left tile of the 2x1 organism

	func _draw() -> void:
		var x0 := float(origin_tile.x) * T
		var y0 := float(origin_tile.y) * T
		var w := float(span_x) * T
		var h := float(span_y) * T
		# Subtle 24x24 world tile grid
		for gx in range(span_x + 1):
			var x := x0 + float(gx) * T
			draw_line(Vector2(x, y0), Vector2(x, y0 + h), Color(0.55, 0.72, 0.88, 0.30), 1.0)
		for gy in range(span_y + 1):
			var y := y0 + float(gy) * T
			draw_line(Vector2(x0, y), Vector2(x0 + w, y), Color(0.55, 0.72, 0.88, 0.30), 1.0)

		# Fixed 2x1 occupied footprint (48 x 24 px) in cyan
		var ox := float(occ_tile.x) * T
		var oy := float(occ_tile.y) * T
		var occ_rect := Rect2(ox, oy, 2.0 * T, T)
		draw_rect(occ_rect, Color(0.32, 0.82, 0.94, 0.16), true)
		draw_rect(occ_rect, Color(0.45, 0.90, 1.0, 0.92), false, 1.5)

		# Left & right adjacent sleeping space (1.0 tile each side highlighted in gold)
		var left_rect := Rect2(ox - T, oy, T, T)
		var right_rect := Rect2(ox + 2.0 * T, oy, T, T)
		draw_rect(left_rect, Color(0.96, 0.84, 0.48, 0.12), true)
		draw_rect(left_rect, Color(0.96, 0.84, 0.48, 0.72), false, 1.2)
		draw_rect(right_rect, Color(0.96, 0.84, 0.48, 0.12), true)
		draw_rect(right_rect, Color(0.96, 0.84, 0.48, 0.72), false, 1.2)

		# Connector Base L & R markers + 1.45T comfortable reach arcs in lavender
		var floor_y := oy + T
		var mid_x := ox + T
		var bl := Vector2(mid_x - 18.2, floor_y - 4.9)
		var br := Vector2(mid_x + 18.2, floor_y - 4.9)
		draw_circle(bl, 2.2, Color(0.98, 0.86, 0.45, 0.95))
		draw_circle(br, 2.2, Color(0.98, 0.86, 0.45, 0.95))
		draw_arc(bl, 34.8, deg_to_rad(180.0), deg_to_rad(265.0), 24, Color(0.84, 0.70, 0.95, 0.82), 1.3)
		draw_arc(br, 34.8, deg_to_rad(275.0), deg_to_rad(360.0), 24, Color(0.84, 0.70, 0.95, 0.82), 1.3)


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


func _place_v5_organism(parent: Node2D, left_tile_x: int, floor_tile_y: int) -> Sprite2D:
	# Strictly fit inside 2x1 tile envelope (48 x 24 px) at 96% width = 46.08 x 11.76 px, flush on floor!
	var tex: ImageTexture = _load_tex("v5_organism_retracted.png")
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := minf((48.0 * 0.96) / tw, (24.0 * 0.96) / th)
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
	var px := float(left_tile_x) * T + (48.0 - draw_w) * 0.5
	var py := float(floor_tile_y + 1) * T - draw_h + 1.0
	sp.position = Vector2(px, py)
	parent.add_child(sp)
	return sp


func _find_unoccupied_floor(sim, hp: Vector2i) -> Vector2i:
	# Find a clean 4-tile-wide flat walkable floor pocket away from starting cavern
	for dist_ring in range(8, 26):
		for dx in range(-dist_ring, dist_ring + 1):
			for dy in range(-12, 13):
				var p := Vector2i(hp.x + dx, hp.y + dy)
				if p.x < 5 or p.x > Sim.W - 6 or p.y < 5 or p.y > Sim.H - 6:
					continue
				if Vector2(p - hp).length() < 8.0:
					continue
				var ok := true
				for k in range(-1, 3):
					if _is_solid(sim, Vector2i(p.x + k, p.y)) or _is_solid(sim, Vector2i(p.x + k, p.y - 1)) or not _is_solid(sim, Vector2i(p.x + k, p.y + 1)):
						ok = false
						break
				if ok:
					return p
	return Vector2i(hp.x + 8, hp.y)


func _capture_seed(main, seed_val: int, tag: String) -> void:
	main.restart(seed_val)
	main.speed = 0
	main.hud.visible = false
	await _wait_frames(3)

	var sim = main.sim
	var hp: Vector2i = sim.home_pos
	var ground_y := _find_ground_y(sim, hp.x, hp.y)

	# Find walkable floor range around home
	var lx := hp.x
	while lx > 2 and not _is_solid(sim, Vector2i(lx - 1, ground_y)) and _is_solid(sim, Vector2i(lx - 1, ground_y + 1)):
		lx -= 1
	var rx := hp.x
	while rx < Sim.W - 3 and not _is_solid(sim, Vector2i(rx + 1, ground_y)) and _is_solid(sim, Vector2i(rx + 1, ground_y + 1)):
		rx += 1

	var org_x := clampi(hp.x + 1, lx, rx - 1)
	print("%s hp=%s ground_y=%d floor=[%d..%d] org_x=%d" % [tag, str(hp), ground_y, lx, rx, org_x])

	var proto := Node2D.new()
	proto.z_index = -2
	main.actors.add_child(proto)
	_place_v5_organism(proto, org_x, ground_y)

	# Also place one unoccupied organism in a separate cavern pocket
	var unocc_p := _find_unoccupied_floor(sim, hp)
	_place_v5_organism(proto, unocc_p.x, unocc_p.y)

	var focus_home := Vector2((float(org_x) + 0.5) * T, float(ground_y) * T)

	if tag == "s461":
		for z in [
			{"zoom": 1.25, "file": "s461_125_clean.png"},
			{"zoom": 2.00, "file": "s461_200_clean.png"},
			{"zoom": 3.00, "file": "s461_300_clean.png"},
			{"zoom": 4.00, "file": "s461_400_clean.png"},
		]:
			main.magnify = z["zoom"]
			main.camera = focus_home
			main.refresh()
			await _wait_frames(4)
			await _save_viewport(z["file"])

		# Grid-enabled 4.00x inspection on Seed 461
		var grid := GridOverlayNode.new()
		grid.z_index = 40
		grid.origin_tile = Vector2i(org_x - 3, ground_y - 3)
		grid.span_x = 8
		grid.span_y = 5
		grid.occ_tile = Vector2i(org_x, ground_y)
		main.actors.add_child(grid)
		main.magnify = 4.00
		main.camera = focus_home
		main.refresh()
		await _wait_frames(4)
		await _save_viewport("s461_400_grid.png")
		grid.queue_free()
		await _wait_frames(2)

		# Unoccupied cavern 3.00x clean on Seed 461
		main.magnify = 3.00
		main.camera = Vector2((float(unocc_p.x) + 1.0) * T, float(unocc_p.y) * T)
		main.refresh()
		await _wait_frames(4)
		await _save_viewport("s461_unocc_300.png")
	else:
		# Seed 1024: 2.00x clean, 4.00x grid-enabled, 3.00x unoccupied clean
		main.magnify = 2.00
		main.camera = focus_home
		main.refresh()
		await _wait_frames(4)
		await _save_viewport("s1024_200_clean.png")

		var grid2 := GridOverlayNode.new()
		grid2.z_index = 40
		grid2.origin_tile = Vector2i(org_x - 3, ground_y - 3)
		grid2.span_x = 8
		grid2.span_y = 5
		grid2.occ_tile = Vector2i(org_x, ground_y)
		main.actors.add_child(grid2)
		main.magnify = 4.00
		main.camera = focus_home
		main.refresh()
		await _wait_frames(4)
		await _save_viewport("s1024_400_grid.png")
		grid2.queue_free()
		await _wait_frames(2)

		main.magnify = 3.00
		main.camera = Vector2((float(unocc_p.x) + 1.0) * T, float(unocc_p.y) * T)
		main.refresh()
		await _wait_frames(4)
		await _save_viewport("s1024_unocc_300.png")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAP_DIR))
	root.size = Vector2i(1440, 900)
	var main = MainScene.instantiate()
	root.add_child(main)
	await _wait_frames(4)

	await _capture_seed(main, 461, "s461")
	await _capture_seed(main, 1024, "s1024")

	print("ALL_V5_GODOT_CAPTURES_DONE")
	quit(0)
