extends SceneTree

const MainScene = preload("res://main.tscn")
const Sim = preload("res://colony.gd")

const BASE_DIR := "res://prototypes/nutrient_exchange_organism_v2"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0

const CONCEPTS := [
	{
		"id": "a",
		"file": "concept_a_hanging_filament.png",
		"label": "CONCEPT A — HANGING FILAMENT",
		"cap_tiles": Vector2(3.5, 3.6),
		"attach": "ground",
	},
	{
		"id": "b",
		"file": "concept_b_responsive_tendril.png",
		"label": "CONCEPT B — RESPONSIVE TENDRIL",
		"cap_tiles": Vector2(2.7, 2.1),
		"attach": "ground",
	},
	{
		"id": "c",
		"file": "concept_c_unfolding_exchange.png",
		"label": "CONCEPT C — UNFOLDING EXCHANGE",
		"cap_tiles": Vector2(2.9, 2.2),
		"attach": "ground",
	},
	{
		"id": "d",
		"file": "concept_d_living_canopy.png",
		"label": "CONCEPT D — LIVING CANOPY",
		"cap_tiles": Vector2(5.4, 4.3),
		"attach": "ground",
	},
	{
		"id": "e",
		"file": "concept_e_ceiling_wall_colony.png",
		"label": "CONCEPT E — CEILING & WALL COLONY",
		"cap_tiles": Vector2(4.4, 3.1),
		"attach": "ceiling",
	},
]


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


func _find_ceiling_y(sim, x: int, start_y: int) -> int:
	var y := start_y
	while y > 1 and not sim.cells.has(Vector2i(x, y - 1)):
		y -= 1
	return y


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAP_DIR))
	root.size = Vector2i(1440, 900)

	var main = MainScene.instantiate()
	root.add_child(main)
	await _wait_frames(4)

	main.restart()
	main.speed = 0
	main.hud.visible = false
	await _wait_frames(3)

	var sim = main.sim
	var hp: Vector2i = sim.home_pos
	# Anchor point in the starting cavern with Glowmoss & live V4 Glimmers visible nearby
	var ground_anchor := hp + Vector2i(1, 0)
	# Ensure ground_anchor sits on solid floor
	while not sim.cells.has(ground_anchor + Vector2i.DOWN) and ground_anchor.y < Sim.H - 2:
		ground_anchor.y += 1
	var ceil_y: int = _find_ceiling_y(sim, ground_anchor.x, ground_anchor.y)
	var ceil_anchor := Vector2i(ground_anchor.x, ceil_y)

	print("ANCHORS home=%s ground=%s ceiling=%s" % [str(hp), str(ground_anchor), str(ceil_anchor)])

	# Dedicated overlay container inside board behind Glimmers (z_index = -2) so Glimmers stand naturally in front of/underneath the organism
	var proto_root := Node2D.new()
	proto_root.name = "ProtoOrganismV2"
	proto_root.z_index = -2
	main.actors.add_child(proto_root)

	for cfg in CONCEPTS:
		for ch in proto_root.get_children():
			ch.queue_free()
		await _wait_frames(1)

		var tex: ImageTexture = _load_tex(cfg["file"])
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sp.centered = false
		var caps: Vector2 = cfg["cap_tiles"]
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		var sc := minf((caps.x * T) / tw, (caps.y * T) / th)
		sp.scale = Vector2(sc, sc)
		var draw_w := tw * sc
		var draw_h := th * sc

		var focus_world := Vector2.ZERO
		if cfg["attach"] == "ceiling":
			sp.position = Vector2(
				float(ceil_anchor.x) * T + T * 0.5 - draw_w * 0.5,
				float(ceil_anchor.y) * T - 4.0
			)
			focus_world = sp.position + Vector2(draw_w * 0.5, draw_h * 0.58)
		else:
			# Seat root holdfast naturally into ground/Glowmoss surface (+3px)
			var gx := ground_anchor.x if cfg["id"] != "d" else hp.x
			var gy := ground_anchor.y
			sp.position = Vector2(
				float(gx) * T + T * 0.5 - draw_w * 0.5,
				float(gy + 1) * T - draw_h + 3.0
			)
			focus_world = sp.position + Vector2(draw_w * 0.5, draw_h * 0.55)

		proto_root.add_child(sp)

		# 1. 2x zoom capture
		main.magnify = 2.0
		main.camera = focus_world
		main.refresh()
		await _wait_frames(4)
		await _save_viewport("zoom2x_%s.png" % cfg["id"])

		# 2. 4x zoom capture
		main.magnify = 4.0
		main.camera = focus_world
		main.refresh()
		await _wait_frames(4)
		await _save_viewport("zoom4x_%s.png" % cfg["id"])

		# 3. Wide ecosystem composition (1.65x zoom showing Glowmoss, Glimmers & surrounding caverns)
		main.magnify = 1.65
		main.camera = (Vector2(hp) + Vector2(0.5, -0.5)) * T
		main.refresh()
		await _wait_frames(4)
		await _save_viewport("wide_%s.png" % cfg["id"])

	print("ALL_CAVERN_CAPTURES_DONE")
	quit(0)
