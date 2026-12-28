extends SceneTree

const MainScene = preload("res://main.tscn")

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
		# Large solid dark slate backdrop covering entire viewport
		draw_rect(Rect2(-20.0 * T, -20.0 * T, 60.0 * T, 45.0 * T), Color(0.086, 0.114, 0.153, 1.0), true)

		for c in range(cell_cols):
			var ox := float(c * (cell_w_tiles + gap_tiles)) * T
			var oy := 0.0
			var box := Rect2(ox, oy, float(cell_w_tiles) * T, float(cell_h_tiles) * T)
			draw_rect(box, Color(0.115, 0.150, 0.200, 1.0), true)

			# Crisp 24x24 world-pixel tile grid
			for gx in range(cell_w_tiles + 1):
				var x := ox + float(gx) * T
				draw_line(Vector2(x, oy), Vector2(x, oy + float(cell_h_tiles) * T), Color(0.32, 0.42, 0.54, 0.48), 1.0)
			for gy in range(cell_h_tiles + 1):
				var y := oy + float(gy) * T
				draw_line(Vector2(ox, y), Vector2(ox + float(cell_w_tiles) * T, y), Color(0.32, 0.42, 0.54, 0.48), 1.0)

			# Ground strip at floor baseline
			draw_rect(Rect2(ox, oy + float(cell_h_tiles) * T, float(cell_w_tiles) * T, 5.0), Color(0.42, 0.30, 0.22, 0.95), true)
			# Basalt wall strip on left of occupied footprint for 1x2 vertical mode
			if wall_mode:
				draw_rect(Rect2(ox + T - 5.0, oy, 5.0, float(cell_h_tiles) * T), Color(0.28, 0.35, 0.44, 0.95), true)

			# Cyan occupied footprint box (1x1, 1x2, 2x1, or 2x2)
			var occ_x := ox + T
			var occ_y := oy + float(cell_h_tiles - occ_h) * T
			var occ_rect := Rect2(occ_x, occ_y, float(occ_w) * T, float(occ_h) * T)
			draw_rect(occ_rect, Color(0.32, 0.80, 0.92, 0.18), true)
			draw_rect(occ_rect, Color(0.45, 0.88, 0.98, 0.92), false, 1.5)

			# Soft gold adjacent Glimmer tile
			var glim_x := occ_x + float(occ_w) * T + 0.5 * T
			var glim_rect := Rect2(glim_x, oy + float(cell_h_tiles - 1) * T, T, T)
			draw_rect(glim_rect, Color(0.95, 0.82, 0.45, 0.14), true)
			draw_rect(glim_rect, Color(0.95, 0.82, 0.45, 0.72), false, 1.2)

			draw_rect(box, Color(0.34, 0.45, 0.58, 0.95), false, 1.5)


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


func _place_in_footprint(parent: Node2D, filename: String, tile_x: float, tile_y: float, w_tiles: int, h_tiles: int, anchor: String) -> Sprite2D:
	var tex: ImageTexture = _load_tex(filename)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := minf((float(w_tiles) * T * 0.98) / tw, (float(h_tiles) * T * 0.98) / th)
	sp.scale = Vector2(sc, sc)
	var draw_w := tw * sc
	var draw_h := th * sc
	var box_x := tile_x * T
	var box_y := tile_y * T
	var px := box_x + (float(w_tiles) * T - draw_w) * 0.5
	var py := box_y + float(h_tiles) * T - draw_h
	if anchor == "left":
		px = box_x
		py = box_y + (float(h_tiles) * T - draw_h) * 0.5
	sp.position = Vector2(px, py)
	parent.add_child(sp)
	return sp


func _run() -> void:
	root.size = Vector2i(1440, 900)
	var main = MainScene.instantiate()
	root.add_child(main)
	await _wait_frames(4)

	main.restart(461)
	main.speed = 0
	main.hud.visible = false
	await _wait_frames(3)

	# Freeze main._process so sync_entities does not overwrite our staged Glimmer positions
	main.set_process(false)

	var g_root: Node2D = main.actors.get_node("Glimmers")
	g_root.z_index = 220
	var glimmers: Array = []
	for ch in g_root.get_children():
		if ch.visible:
			glimmers.append(ch)
	print("LIVE GLIMMERS:", glimmers.size())

	# Anchor stage right around home_pos in the center of the world so camera never clamps!
	var hp: Vector2i = main.sim.home_pos
	var stage_origin := Vector2(float(hp.x - 10) * T, float(hp.y - 2) * T)

	var rows := [
		{"name": "sheet1_row_1x1.png", "w": 1, "h": 1, "wall": false, "files": ["v4_1x1_d1_lobed.png", "v4_1x1_d2_membrane.png", "v4_1x1_d3_colonial.png"]},
		{"name": "sheet1_row_1x2.png", "w": 1, "h": 2, "wall": true,  "files": ["v4_1x2_d1_lobed.png", "v4_1x2_d2_membrane.png", "v4_1x2_d3_colonial.png"]},
		{"name": "sheet1_row_2x1.png", "w": 2, "h": 1, "wall": false, "files": ["v4_2x1_d1_lobed.png", "v4_2x1_d2_membrane.png", "v4_2x1_d3_colonial.png"]},
		{"name": "sheet1_row_2x2.png", "w": 2, "h": 2, "wall": false, "files": ["v4_2x2_d1_lobed.png", "v4_2x2_d2_membrane.png", "v4_2x2_d3_colonial.png"]},
	]

	for r in rows:
		var stage := GridStageNode.new()
		stage.position = stage_origin
		stage.z_index = 200
		stage.occ_w = r["w"]
		stage.occ_h = r["h"]
		stage.wall_mode = r["wall"]
		main.actors.add_child(stage)

		for c in range(3):
			var ox_tiles := float(c * (stage.cell_w_tiles + stage.gap_tiles))
			var occ_tx := ox_tiles + 1.0
			var occ_ty := float(stage.cell_h_tiles - int(r["h"]))
			_place_in_footprint(stage, r["files"][c], occ_tx, occ_ty, r["w"], r["h"], "left" if r["wall"] else "bottom")

		var total_w_tiles := float(3 * stage.cell_w_tiles + 2 * stage.gap_tiles)
		main.magnify = 2.85
		main.camera = stage_origin + Vector2(total_w_tiles * 0.5 * T, float(stage.cell_h_tiles) * 0.5 * T)
		main.refresh()
		await _wait_frames(1)

		# Position live approved V4 Glimmers standing on the adjacent gold tile
		for c in range(mini(3, glimmers.size())):
			var ox_tiles := float(c * (stage.cell_w_tiles + stage.gap_tiles))
			var occ_tx := ox_tiles + 1.0
			var gx := stage_origin.x + (occ_tx + float(r["w"]) + 1.0) * T
			var gy := stage_origin.y + float(stage.cell_h_tiles) * T
			glimmers[c].position = Vector2(gx, gy)
			glimmers[c].z_index = 230

		await _wait_frames(3)
		await _save_viewport(r["name"])
		stage.queue_free()
		await _wait_frames(2)

	print("SHEET1_ROWS_FIXED_DONE")
	quit(0)
