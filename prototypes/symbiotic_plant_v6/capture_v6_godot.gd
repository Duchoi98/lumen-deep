extends SceneTree

const MainScene = preload("res://main.tscn")
const Sim = preload("res://colony.gd")

const BASE_DIR := "res://prototypes/symbiotic_plant_v6"
const MASTER_DIR := BASE_DIR + "/masters"
const CAP_DIR := BASE_DIR + "/cavern_captures"
const T := 24.0

const PLANTS := [
	{"id": "A1", "file": "v6_A1_resting.png", "h_tiles": 1},
	{"id": "B1", "file": "v6_B1_resting.png", "h_tiles": 1},
	{"id": "C1", "file": "v6_C1_resting.png", "h_tiles": 1},
	{"id": "D1", "file": "v6_D1_resting.png", "h_tiles": 1},
	{"id": "E1", "file": "v6_E1_resting.png", "h_tiles": 1},
	{"id": "A2", "file": "v6_A2_resting.png", "h_tiles": 2},
	{"id": "B2", "file": "v6_B2_resting.png", "h_tiles": 2},
	{"id": "C2", "file": "v6_C2_resting.png", "h_tiles": 2},
	{"id": "D2", "file": "v6_D2_resting.png", "h_tiles": 2},
	{"id": "E2", "file": "v6_E2_resting.png", "h_tiles": 2},
]

var _tex_cache: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await process_frame


func _load_tex(filename: String) -> ImageTexture:
	if _tex_cache.has(filename):
		return _tex_cache[filename]
	var abs_p: String = ProjectSettings.globalize_path(MASTER_DIR + "/" + filename)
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


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAP_DIR))
	root.size = Vector2i(960, 600)
	var main = MainScene.instantiate()
	root.add_child(main)
	await _wait_frames(4)

	# =========================================================
	# SEED 461 — All 10 plants at IDENTICAL location (2.00x and 4.00x)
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
	var focus_461 := Vector2((float(plant_x) + 0.5) * T, float(ground_y) * T - 6.0)
	print("s461 hp=%s ground_y=%d floor=[%d..%d] plant_x=%d" % [str(hp), ground_y, lx, rx, plant_x])

	var proto := Node2D.new()
	proto.z_index = -2
	main.actors.add_child(proto)

	# Save a clean Glimmer reference shot at 4.00x near home_pos
	main.magnify = 4.00
	main.camera = Vector2((float(hp.x) + 0.5) * T, float(ground_y) * T - 4.0)
	main.refresh()
	await _wait_frames(3)
	await _save_viewport("s461_glimmer_ref_400.png")

	for pinfo in PLANTS:
		var sp := _place_plant(proto, pinfo, plant_x, ground_y)
		# 2.00x default gameplay zoom
		main.magnify = 2.00
		main.camera = focus_461
		main.refresh()
		await _wait_frames(2)
		await _save_viewport("s461_%s_200.png" % pinfo["id"])

		# 4.00x inspection zoom
		main.magnify = 4.00
		main.camera = Vector2((float(plant_x) + 0.5) * T, float(ground_y) * T - (2.0 if pinfo["h_tiles"] == 1 else 10.0))
		main.refresh()
		await _wait_frames(2)
		await _save_viewport("s461_%s_400.png" % pinfo["id"])

		sp.queue_free()
		await _wait_frames(1)

	# =========================================================
	# SEED 1024 — All 10 plants at IDENTICAL location (2.00x and 4.00x)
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
	var focus_1024 := Vector2((float(px2) + 0.5) * T, float(gy2) * T - 6.0)
	print("s1024 hp=%s ground_y=%d floor=[%d..%d] plant_x=%d" % [str(hp2), gy2, lx2, rx2, px2])

	var proto2 := Node2D.new()
	proto2.z_index = -2
	main.actors.add_child(proto2)

	for pinfo in PLANTS:
		var sp2 := _place_plant(proto2, pinfo, px2, gy2)
		# 2.00x default gameplay zoom
		main.magnify = 2.00
		main.camera = focus_1024
		main.refresh()
		await _wait_frames(2)
		await _save_viewport("s1024_%s_200.png" % pinfo["id"])

		# 4.00x inspection zoom
		main.magnify = 4.00
		main.camera = Vector2((float(px2) + 0.5) * T, float(gy2) * T - (2.0 if pinfo["h_tiles"] == 1 else 10.0))
		main.refresh()
		await _wait_frames(2)
		await _save_viewport("s1024_%s_400.png" % pinfo["id"])

		sp2.queue_free()
		await _wait_frames(1)

	print("ALL_V6_GODOT_CAPTURES_DONE")
	quit(0)
