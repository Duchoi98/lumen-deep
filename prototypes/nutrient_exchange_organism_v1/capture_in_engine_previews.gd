extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

const BASE_DIR := "E:/App/lumen-deep/prototypes/nutrient_exchange_organism_v1"
const SPRITE_DIR := BASE_DIR + "/sprites"
const CAP_DIR := BASE_DIR + "/captures"
const T := 24.0

const CONCEPTS := ["a", "b", "c", "d", "e"]
const CONCEPT_NAMES := {
	"a": "CONCEPT A — LIVING CUSHION",
	"b": "CONCEPT B — SYMBIOTIC ANEMONE",
	"c": "CONCEPT C — COLONIAL ORGANISM",
	"d": "CONCEPT D — NUTRIENT SECRETOR",
	"e": "CONCEPT E — MUTUALISTIC HYBRID COLONY",
}
# Natural mature world width/height caps in tiles (24px = 1 tile), preserving each anatomy's aspect ratio
const MATURE_CAPS := {
	"a": Vector2(3.4, 1.35),
	"b": Vector2(2.6, 1.95),
	"c": Vector2(3.1, 2.15),
	"d": Vector2(2.6, 2.05),
	"e": Vector2(3.2, 1.90),
}
const EST_CAPS := {
	"a": Vector2(2.2, 0.95),
	"b": Vector2(1.7, 1.30),
	"c": Vector2(2.0, 1.45),
	"d": Vector2(1.7, 1.35),
	"e": Vector2(2.1, 1.25),
}
const JUV_CAPS := {
	"a": Vector2(1.2, 0.58),
	"b": Vector2(1.0, 0.72),
	"c": Vector2(1.2, 0.78),
	"d": Vector2(1.0, 0.74),
	"e": Vector2(1.1, 0.70),
}

var _tex_cache: Dictionary = {}

func _init() -> void:
	call_deferred("_run")

func _wait_frames(n: int = 3) -> void:
	for _i in n:
		await process_frame

func _capture_viewport() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _load_png_tex(path: String) -> ImageTexture:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var img := Image.new()
	var err := img.load(path)
	assert(err == OK, "Failed to load sprite: " + path)
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex

func _make_organism_sprite(concept: String, stage: String, tile_pos: Vector2i, flip_x: bool = false, height_cap_tiles: float = -1.0) -> Sprite2D:
	var path := "%s/concept_%s_%s.png" % [SPRITE_DIR, concept, stage]
	var tex := _load_png_tex(path)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.centered = false
	var caps: Vector2 = MATURE_CAPS[concept] if stage == "mature" else (EST_CAPS[concept] if stage == "established" else JUV_CAPS[concept])
	var max_w := caps.x * T
	var max_h := (height_cap_tiles * T) if height_cap_tiles > 0.0 else (caps.y * T)
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var sc := minf(max_w / tw, max_h / th)
	sp.scale = Vector2(sc, sc)
	sp.flip_h = flip_x
	var draw_w := tw * sc
	var draw_h := th * sc
	# Root bottom slightly into geological surface (+2.5px) so attachment blends naturally with Glowmoss & soil
	sp.position = Vector2(float(tile_pos.x) * T + T * 0.5 - draw_w * 0.5, float(tile_pos.y + 1) * T - draw_h + 2.5)
	return sp

func _find_cavern_locations(sim) -> Dictionary:
	var hp: Vector2i = sim.home_pos
	var locs := {
		"starting": hp + Vector2i(2, 0),
		"unoccupied": hp,
		"dirt_rich": hp,
		"mixed": hp,
		"restricted": hp,
	}

	# Scan all open air tiles well inside camera clamp bounds (12..W-12, 8..H-8) with solid floor directly below
	var candidates: Array = []
	for y in range(8, Sim.H - 8):
		for x in range(12, Sim.W - 12):
			var p := Vector2i(x, y)
			if sim.cells.has(p) or not sim.cells.has(p + Vector2i.DOWN):
				continue
			# Require at least 3-tile wide floor support (x-1, x, x+1)
			var floor_ok: bool = sim.cells.has(p + Vector2i(-1, 1)) and sim.cells.has(p + Vector2i(1, 1))
			if not floor_ok:
				continue
			# Measure ceiling clearance
			var clearance: int = 0
			while clearance < 8 and not sim.cells.has(p + Vector2i(0, -clearance)):
				clearance += 1
			# Count dirt vs rock in nearby floor tiles
			var dirt_cnt: int = 0
			var rock_cnt: int = 0
			for dx in range(-2, 3):
				var fk: int = sim.cells.get(p + Vector2i(dx, 1), -1)
				if fk == Sim.DIRT:
					dirt_cnt += 1
				elif fk == Sim.ROCK:
					rock_cnt += 1
			var dist_home: float = Vector2(p - hp).length()
			candidates.append({
				"p": p,
				"clearance": clearance,
				"dirt": dirt_cnt,
				"rock": rock_cnt,
				"dist": dist_home,
			})

	# 1. Starting habitat: right beside starting Glimmers on level floor
	var best_start := hp
	var best_start_score := -999.0
	for c in candidates:
		if c.dist >= 1.5 and c.dist <= 5.0 and c.clearance >= 3:
			var sc := float(c.dirt) * 2.0 - absf(c.dist - 2.5)
			if sc > best_start_score:
				best_start_score = sc
				best_start = c.p
	locs["starting"] = best_start

	# 2. Natural unoccupied cavern: away from starting Glimmers, good clearance >= 3
	var best_unocc := hp
	var best_unocc_score := -999.0
	for c in candidates:
		if c.dist >= 10.0 and c.clearance >= 3:
			var sc := float(c.clearance) + (2.0 if c.rock >= 2 else 0.0) - absf(c.dist - 16.0) * 0.2
			if sc > best_unocc_score:
				best_unocc_score = sc
				best_unocc = c.p
	locs["unoccupied"] = best_unocc

	# 3. Dirt-rich cavern: max dirt floor tiles, distinct from starting & unoccupied
	var best_dirt := hp
	var best_dirt_score := -999.0
	for c in candidates:
		if c.dirt >= 4 and c.clearance >= 3 and Vector2(c.p - locs["starting"]).length() >= 5.0 and Vector2(c.p - locs["unoccupied"]).length() >= 5.0:
			var sc := float(c.dirt) * 4.0 + float(c.clearance)
			if sc > best_dirt_score:
				best_dirt_score = sc
				best_dirt = c.p
	locs["dirt_rich"] = best_dirt

	# 4. Mixed basalt and dirt cavern: both dirt >= 2 and rock >= 2 in 5-tile span
	var best_mix := hp
	var best_mix_score := -999.0
	for c in candidates:
		if c.dirt >= 2 and c.rock >= 2 and c.clearance >= 3 and Vector2(c.p - locs["starting"]).length() >= 4.0 and Vector2(c.p - locs["dirt_rich"]).length() >= 4.0 and Vector2(c.p - locs["unoccupied"]).length() >= 4.0:
			var sc := float(mini(c.dirt, c.rock)) * 5.0 + float(c.clearance)
			if sc > best_mix_score:
				best_mix_score = sc
				best_mix = c.p
	locs["mixed"] = best_mix

	# 5. Restricted-height cavern: ceiling clearance == 2 or 3
	var best_rest := hp
	var best_rest_score := -999.0
	for c in candidates:
		if c.clearance == 2 or c.clearance == 3:
			var sc := (10.0 if c.clearance == 2 else 6.0) + float(c.dirt) - absf(c.dist - 12.0) * 0.15
			if Vector2(c.p - locs["starting"]).length() >= 4.0 and sc > best_rest_score:
				best_rest_score = sc
				best_rest = c.p
	locs["restricted"] = best_rest

	print("CAVERN_LOCS=", locs)
	return locs

func _clear_overlay(container: Node2D) -> void:
	for ch in container.get_children():
		ch.queue_free()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(CAP_DIR)
	root.size = Vector2i(1440, 900)

	SaveMgr.set_pending_launch("new", "", 461)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _wait_frames(5)

	main.speed = 0
	# Hide HUD & selection outlines for clean in-engine environmental renders
	main.set_env_art_preview_mode(true, true)

	# Dedicated isolated overlay node rendered behind V4 Glimmers (actors._glimmers_root has z_index = -1)
	var org_root := Node2D.new()
	org_root.name = "OrganismConceptPreviewRoot"
	org_root.z_index = -2
	main.actors.add_child(org_root)

	var locs := _find_cavern_locations(main.sim)
	var loc_order := ["starting", "unoccupied", "dirt_rich", "mixed", "restricted"]

	# ----------------------------------------------------------
	# SHEET 8 — ACTUAL CAVERN ENVIRONMENT (5 concepts x 5 locations)
	# ----------------------------------------------------------
	# Capture cropped 480x320 center viewport for each (concept, location) at 2.25x zoom
	var s8_crops: Dictionary = {}
	for cid in CONCEPTS:
		for lk in loc_order:
			_clear_overlay(org_root)
			var lp: Vector2i = locs[lk]
			var h_cap := 1.45 if lk == "restricted" else -1.0
			var stage := "established" if lk == "restricted" else "mature"
			var sp := _make_organism_sprite(cid, stage, lp, false, h_cap)
			org_root.add_child(sp)
			main.magnify = 2.25
			main.camera = Vector2(lp) * T + Vector2(12, 0)
			main.refresh()
			await _wait_frames(3)
			var full := await _capture_viewport()
			var crop := full.get_region(Rect2i(480, 290, 480, 320))
			s8_crops[cid + "_" + lk] = crop
	# Save Sheet 8 raw grid (5 rows x 5 cols = 2400 x 1600)
	var s8_raw := Image.create(2400, 1600, false, Image.FORMAT_RGBA8)
	for r in range(5):
		for c in range(5):
			var img: Image = s8_crops[CONCEPTS[r] + "_" + loc_order[c]]
			s8_raw.blit_rect(img, Rect2i(0, 0, 480, 320), Vector2i(c * 480, r * 320))
	s8_raw.save_png(CAP_DIR + "/sheet_08_raw_grid.png")
	print("CAPTURED_SHEET_08=true")

	# ----------------------------------------------------------
	# SHEET 9 — GAMEPLAY READABILITY (5 concepts x 4 zooms: 1.25x, 2.00x, 3.00x, 4.00x)
	# ----------------------------------------------------------
	var zooms := [1.25, 2.00, 3.00, 4.00]
	var s9_raw := Image.create(2400, 1600, false, Image.FORMAT_RGBA8)
	var start_p: Vector2i = locs["starting"]
	for r in range(5):
		var cid: String = CONCEPTS[r]
		_clear_overlay(org_root)
		org_root.add_child(_make_organism_sprite(cid, "mature", start_p, false))
		for c in range(4):
			main.magnify = zooms[c]
			main.camera = Vector2(start_p) * T + Vector2(0, 0)
			main.refresh()
			await _wait_frames(3)
			var full := await _capture_viewport()
			# Crop 600x320 centered on the organism & starting Glimmers
			var crop := full.get_region(Rect2i(420, 290, 600, 320))
			s9_raw.blit_rect(crop, Rect2i(0, 0, 600, 320), Vector2i(c * 600, r * 320))
	s9_raw.save_png(CAP_DIR + "/sheet_09_raw_grid.png")
	print("CAPTURED_SHEET_09=true")

	# ----------------------------------------------------------
	# SHEET 10 — ECOSYSTEM COMPOSITION (5 separate full-res cavern scenes, 1 species per scene)
	# ----------------------------------------------------------
	# Find 3 natural floor ledges visible within a single 1.85x view around home_pos
	var hp: Vector2i = main.sim.home_pos
	var eco_spots: Array[Vector2i] = [start_p]
	for y in range(maxi(3, hp.y - 6), mini(Sim.H - 3, hp.y + 7)):
		for x in range(maxi(3, hp.x - 12), mini(Sim.W - 3, hp.x + 13)):
			var p := Vector2i(x, y)
			if main.sim.cells.has(p) or not main.sim.cells.has(p + Vector2i.DOWN):
				continue
			if not (main.sim.cells.has(p + Vector2i(-1, 1)) and main.sim.cells.has(p + Vector2i(1, 1))):
				continue
			if main.sim.cells.has(p + Vector2i.UP) or main.sim.cells.has(p + Vector2i(0, -2)):
				continue
			var far_enough := true
			for ep in eco_spots:
				if Vector2(p - ep).length() < 4.5:
					far_enough = false
					break
			if far_enough:
				eco_spots.append(p)
				if eco_spots.size() >= 4:
					break
		if eco_spots.size() >= 4:
			break

	var eco_stages := ["mature", "established", "juvenile", "established"]
	for cid in CONCEPTS:
		_clear_overlay(org_root)
		for i in range(eco_spots.size()):
			var st: String = eco_stages[i % eco_stages.size()]
			org_root.add_child(_make_organism_sprite(cid, st, eco_spots[i], (i % 2 == 1)))
		main.magnify = 1.90
		main.camera = Vector2(hp) * T + Vector2(12, 0)
		main.refresh()
		await _wait_frames(4)
		var full := await _capture_viewport()
		full.save_png("%s/sheet_10_ecosystem_concept_%s.png" % [CAP_DIR, cid])
	print("CAPTURED_SHEET_10=true")

	print("IN_ENGINE_PREVIEWS_DONE=true")
	quit(0)
