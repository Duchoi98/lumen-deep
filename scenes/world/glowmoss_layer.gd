extends Node2D
## Production Glowmoss V2.2 (Configuration C — Natural Cavern Colonization) renderer.
##
## Presentation-only layer owned by CavernView (renders above foreground terrain,
## behind StructureLayer, WaterLayer, and Actors/Glimmers).
##
## Production default:
## - DIST_MODE_C (2, Production Default): Natural Cavern Colonization — approved Mode D
##   colony morphology combined with moisture-driven dirt density & dry bare soil,
##   gradual dirt-to-basalt transitions, short basalt-gap connecting membranes,
##   independent sparse basalt colonization, varied ledge wrapping, vertical rock-face
##   creeping membranes, geological crack filaments, and restrained overhang undersides.
## - DIST_MODE_A (0) and DIST_MODE_B (1) are retained as read-only reference modes.
##
## Simulation vs. Cosmetic Separation (for future Ecology & Bioluminescence):
## - Simulation-backed occupancy (`sim.glowmoss_occupancy`, mirrored in CavernView._moss_density):
##   Authoritative, save-persisted cell occupancy (Vector2i -> density 1..3) used by Passes 1-3.
##   Cosmetic passes NEVER write into `sim.glowmoss_occupancy`, keeping save schemas stable
##   and ensuring future biological growth / nutrient simulation can evolve occupancy cleanly.
## - Cosmetic colonization & attachment layer (Passes 4 & 5):
##   Deterministic, read-only presentation derived purely from `(tx, ty, world_seed)`,
##   `sim.cells`, `sim.dirt_moisture` / `Sim.DIRT_GEN` + `Sim._dirt_fbm`, and `moss_map`.
##   Includes dirt-to-basalt tapers, short basalt bridges, independent basalt patches,
##   vertical wall creeps, crack filaments, and overhang undersides.
##   Future bioluminescence passes can query `moss_map` for primary light emitters and
##   optionally weight cosmetic surfaces separately without coupling to draw state.
##
## Performance & Integrity Guarantees:
## - Shared static texture cache across reloads/instances; zero per-tile scene nodes.
## - Per-row cached draw commands (`_row_cmds`) rebuilt incrementally for dirty rows only
##   (`center_y - 2 .. center_y + 1`) on terrain excavation/modification.

const Sim = preload("res://colony.gd")

const TILE_PX: float = 24.0
const ASSET_DIR := "res://assets/textures/glowmoss/"

const DIST_MODE_A: int = 0 # Legacy Mode D reference
const DIST_MODE_B: int = 1 # Natural Substrate Transition reference
const DIST_MODE_C: int = 2 # Natural Cavern Colonization (Production Default)

static var _textures_loaded: bool = false
static var _tex_strip: Texture2D
static var _tex_c1: Texture2D
static var _tex_c2: Texture2D
static var _tex_c3: Texture2D
static var _tex_c4: Texture2D
static var _tex_corner_l: Texture2D
static var _tex_corner_r: Texture2D
static var _tex_lip_hang: Texture2D
static var _tex_filaments: Texture2D
# Dedicated V2.2 surface attachment & transition artwork (never rotated horizontal sprites)
static var _tex_taper_r: Texture2D
static var _tex_basalt_patch: Texture2D
static var _tex_wall_creep_l: Texture2D
static var _tex_wall_patch: Texture2D
static var _tex_crack_branch: Texture2D
static var _tex_overhang_lobe: Texture2D

var dist_mode: int = DIST_MODE_C
var _row_cmds: Array = [] # Array[Array[Dictionary]] indexed by ty (0..Sim.H-1)
var _row_cosmetic_cnt: PackedInt32Array = PackedInt32Array()
var _total_draw_cmds: int = 0
var _total_cosmetic_cmds: int = 0
var _last_rebuild_usec: int = 0


static func _load_tex(filename: String) -> Texture2D:
	var path: String = ASSET_DIR + filename
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img != null:
		return ImageTexture.create_from_image(img)
	push_warning("GlowmossLayer: failed to load texture " + path)
	return null


static func ensure_textures() -> void:
	if _textures_loaded:
		return
	_tex_strip = _load_tex("glowmoss_strip_rgba.png")
	_tex_c1 = _load_tex("cluster_1_established.png")
	_tex_c2 = _load_tex("cluster_2_mature_a.png")
	_tex_c3 = _load_tex("cluster_3_mature_b.png")
	_tex_c4 = _load_tex("cluster_4_exceptional.png")
	_tex_corner_l = _load_tex("attach_corner_left.png")
	_tex_corner_r = _load_tex("attach_corner_right.png")
	_tex_lip_hang = _load_tex("attach_lip_hang.png")
	_tex_filaments = _load_tex("attach_filaments.png")
	_tex_taper_r = _load_tex("transition_taper_right.png")
	_tex_basalt_patch = _load_tex("basalt_patch_thin.png")
	_tex_wall_creep_l = _load_tex("wall_creep_left.png")
	_tex_wall_patch = _load_tex("wall_patch_vertical.png")
	_tex_crack_branch = _load_tex("crack_filament_branch.png")
	_tex_overhang_lobe = _load_tex("overhang_underside_lobe.png")
	_textures_loaded = true


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	ensure_textures()
	_ensure_row_storage()


func _ensure_row_storage() -> void:
	if _row_cmds.size() != Sim.H:
		_row_cmds.resize(Sim.H)
		for y in range(Sim.H):
			_row_cmds[y] = []
	if _row_cosmetic_cnt.size() != Sim.H:
		_row_cosmetic_cnt.resize(Sim.H)
		_row_cosmetic_cnt.fill(0)


static func _hash_int(x: int, y: int, world_seed: int, salt: int) -> int:
	var h: int = (x * 73856093) ^ (y * 19349663) ^ (world_seed * 83492791) ^ (salt * 19349669)
	h = ((h >> 16) ^ h) * 0x45d9f3b
	h = (h >> 16) ^ h
	return absi(h)


static func _hash01(x: int, y: int, world_seed: int, salt: int) -> float:
	return float(_hash_int(x, y, world_seed, salt) % 10000) / 10000.0


static func _spatial_noise(x: int, y: int, world_seed: int, salt: int, freq: float = 0.24) -> float:
	# Smooth deterministic world-coordinate field (avoids checkerboard tile artifacts)
	return Sim._dirt_fbm(float(x), float(y), freq, salt + (world_seed - Sim.DEFAULT_WORLD_SEED) * 3571)


static func _collect_water_sites(sim) -> Array[Vector2i]:
	var sites: Array[Vector2i] = []
	if sim != null and "water" in sim:
		for wp in sim.water:
			if float(sim.water[wp]) > 0.5:
				sites.append(wp)
	return sites


static func _get_surface_moisture(solid_cell: Vector2i, sim, water_sites: Array[Vector2i], world_seed: int) -> float:
	# Always read existing authoritative dirt_moisture when available.
	if sim.cells.get(solid_cell, 0) == Sim.DIRT and "dirt_moisture" in sim and sim.dirt_moisture.has(solid_cell):
		return clampf(float(sim.dirt_moisture[solid_cell]), 0.0, 100.0)
	# For basalt/rock surfaces, evaluate the exact existing deterministic moisture field
	# defined in Sim.DIRT_GEN + Sim._dirt_fbm (no invented simulated values).
	var seed_offset: int = (world_seed - Sim.DEFAULT_WORLD_SEED) * 6271
	var n: float = Sim._dirt_fbm(
		float(solid_cell.x), float(solid_cell.y),
		float(Sim.DIRT_GEN["moisture_freq"]),
		int(Sim.DIRT_GEN["moisture_seed"]) + seed_offset
	)
	var base: float = lerpf(float(Sim.DIRT_GEN["moisture_base_min"]), float(Sim.DIRT_GEN["moisture_base_max"]), n)
	var w_boost: float = 0.0
	if not water_sites.is_empty():
		var w_rad: float = float(Sim.DIRT_GEN["water_radius"])
		var best_sq: float = 999999.0
		for ws in water_sites:
			var dx: float = float(solid_cell.x - ws.x)
			var dy: float = float(solid_cell.y - ws.y)
			var dsq: float = dx * dx + dy * dy
			if dsq < best_sq:
				best_sq = dsq
		var w_dist: float = sqrt(best_sq)
		if w_dist < w_rad:
			var t: float = 1.0 - (w_dist / w_rad)
			w_boost = t * t * float(Sim.DIRT_GEN["water_moisture_boost"])
	var depth_t: float = clampf(float(solid_cell.y) / float(Sim.H - 1), 0.0, 1.0)
	var d_boost: float = depth_t * float(Sim.DIRT_GEN["depth_moisture_boost"])
	return clampf(base + w_boost + d_boost, 0.0, 100.0)


static func _is_valid_moss_cell(p: Vector2i, sim, moss_map: Dictionary) -> bool:
	if int(moss_map.get(p, 0)) <= 0:
		return false
	if sim.cells.has(p):
		return false
	if not sim.cells.has(p + Vector2i.DOWN):
		return false
	if sim.machines.get(p, -1) == Sim.FLOOR:
		return false
	return true


static func _is_exposed_basalt_floor(p: Vector2i, sim) -> bool:
	if p.x < 0 or p.x >= Sim.W or p.y < 0 or p.y >= Sim.H - 1:
		return false
	if sim.cells.has(p):
		return false
	if sim.cells.get(p + Vector2i.DOWN, 0) != Sim.ROCK:
		return false
	if sim.machines.get(p, -1) == Sim.FLOOR:
		return false
	if "water" in sim and float(sim.water.get(p, 0.0)) > 0.5:
		return false
	return true


static func _is_mature_slot(tx: int, ty: int, world_seed: int) -> bool:
	# Purely local 1D peak test on world coordinates: guarantees spacing >= 2 tiles
	# and never shifts or pops neighbors when an adjacent tile is excavated.
	var p_mid: int = _hash_int(tx, ty, world_seed, 505)
	var p_left: int = _hash_int(tx - 1, ty, world_seed, 505)
	var p_right: int = _hash_int(tx + 1, ty, world_seed, 505)
	return p_mid > p_left and p_mid >= p_right


func rebuild_all(sim, moss_map: Dictionary) -> void:
	ensure_textures()
	_ensure_row_storage()
	if sim == null or _tex_strip == null:
		clear_all()
		return
	var t0: int = Time.get_ticks_usec()
	var water_sites: Array[Vector2i] = _collect_water_sites(sim)
	var total := 0
	var total_cos := 0
	for ty in range(Sim.H):
		var res: Dictionary = _build_row_cmds(ty, sim, moss_map, water_sites)
		var cmds: Array = res["cmds"]
		var cos_cnt: int = int(res["cosmetic"])
		_row_cmds[ty] = cmds
		_row_cosmetic_cnt[ty] = cos_cnt
		total += cmds.size()
		total_cos += cos_cnt
	_total_draw_cmds = total
	_total_cosmetic_cmds = total_cos
	_last_rebuild_usec = Time.get_ticks_usec() - t0
	queue_redraw()


func rebuild_rows(rows: Array, sim, moss_map: Dictionary) -> void:
	ensure_textures()
	_ensure_row_storage()
	if sim == null or _tex_strip == null:
		return
	var t0: int = Time.get_ticks_usec()
	var water_sites: Array[Vector2i] = _collect_water_sites(sim)
	for ty_var in rows:
		var ty: int = int(ty_var)
		if ty < 0 or ty >= Sim.H:
			continue
		var old_cnt: int = (_row_cmds[ty] as Array).size()
		var old_cos: int = _row_cosmetic_cnt[ty]
		var res: Dictionary = _build_row_cmds(ty, sim, moss_map, water_sites)
		var cmds: Array = res["cmds"]
		var cos_cnt: int = int(res["cosmetic"])
		_row_cmds[ty] = cmds
		_row_cosmetic_cnt[ty] = cos_cnt
		_total_draw_cmds += cmds.size() - old_cnt
		_total_cosmetic_cmds += cos_cnt - old_cos
	_last_rebuild_usec = Time.get_ticks_usec() - t0
	queue_redraw()


func clear_all() -> void:
	_ensure_row_storage()
	for ty in range(Sim.H):
		_row_cmds[ty] = []
	_row_cosmetic_cnt.fill(0)
	_total_draw_cmds = 0
	_total_cosmetic_cmds = 0
	queue_redraw()


func get_stats() -> Dictionary:
	return {
		"dist_mode": dist_mode,
		"draw_cmds": _total_draw_cmds,
		"cosmetic_cmds": _total_cosmetic_cmds,
		"last_rebuild_usec": _last_rebuild_usec,
	}


func _add_cmd(cmds: Array, tex: Texture2D, dst_rect: Rect2, src_rect: Rect2, flip_h: bool = false, modulate: Color = Color.WHITE) -> void:
	if tex == null or dst_rect.size.x <= 0.05 or dst_rect.size.y <= 0.05 or src_rect.size.x <= 0.05 or src_rect.size.y <= 0.05:
		return
	var final_dst := dst_rect
	if flip_h:
		# In Godot 4 draw_texture_rect_region, negative size.x flips horizontally in-place at position.x.
		final_dst = Rect2(dst_rect.position.x, dst_rect.position.y, -dst_rect.size.x, dst_rect.size.y)
	cmds.append({
		"tex": tex,
		"dst": final_dst,
		"src": src_rect,
		"mod": modulate,
	})


func _build_row_cmds(ty: int, sim, moss_map: Dictionary, water_sites: Array[Vector2i]) -> Dictionary:
	var cmds: Array = []
	var cosmetic_cmds: int = 0
	var world_seed: int = int(sim.world_seed) if "world_seed" in sim else Sim.DEFAULT_WORLD_SEED
	var home_pos: Vector2i = sim.home_pos if "home_pos" in sim else Sim.HOME
	var base_y: float = float(ty + 1) * TILE_PX

	# Collect simulation-backed occupied cells on this row.
	# In Mode C, existing dirt_moisture modulates density and allows natural exposed dry soil patches
	# without modifying sim.glowmoss_occupancy.
	var valid_x: Dictionary = {}
	for tx in range(Sim.W):
		var p := Vector2i(tx, ty)
		if not _is_valid_moss_cell(p, sim, moss_map):
			continue
		var d: int = int(moss_map[p])
		if dist_mode == DIST_MODE_C:
			var below := Vector2i(tx, ty + 1)
			if sim.cells.get(below, 0) == Sim.DIRT:
				var m: float = _get_surface_moisture(below, sim, water_sites, world_seed)
				var near_home: bool = (ty == home_pos.y and absi(tx - home_pos.x) <= 2)
				if m >= 52.0:
					# Moist dirt: dense established colonies + occasional mature clusters (up to 0.50 tile)
					d = 3
				elif m >= 38.0:
					# Normal dirt: existing Mode D flowing membranes & established growth
					d = maxi(2, d) if not near_home else clampi(d, 1, 2)
				else:
					# Dry dirt: thinner membranes, sparse developing colonies, occasional exposed soil
					var dry_bare_n: float = _spatial_noise(tx, ty, world_seed, 701, 0.28)
					if not near_home and dry_bare_n < 0.36:
						continue
					d = 1
		valid_x[tx] = d

	var tw: float = float(_tex_strip.get_width())
	var th: float = float(_tex_strip.get_height())

	# ------------------------------------------------------------------
	# PASS 1: RESTRAINED GEOLOGICAL ATTACHMENTS (under/into rock edge)
	# ------------------------------------------------------------------
	for tx_var in valid_x.keys():
		var tx: int = int(tx_var)
		var td: int = int(valid_x[tx])
		var cell_hash: int = _hash_int(tx, ty, world_seed, 303) % 100
		var cx: float = (float(tx) + 0.5) * TILE_PX
		var below_mat: int = int(sim.cells.get(Vector2i(tx, ty + 1), Sim.ROCK))
		var left_occ: bool = valid_x.has(tx - 1)
		var right_occ: bool = valid_x.has(tx + 1)
		var left_drop: bool = (not left_occ) and (not sim.cells.has(Vector2i(tx - 1, ty + 1)))
		var right_drop: bool = (not right_occ) and (not sim.cells.has(Vector2i(tx + 1, ty + 1)))
		var is_overhang_ledge: bool = not sim.cells.has(Vector2i(tx, ty + 2))
		var is_dep: bool = sim.cells.has(Vector2i(tx - 1, ty)) and sim.cells.has(Vector2i(tx + 1, ty))
		var strength: float = 1.12

		# Exposed corner wrapping membranes (Mode B/C vary taper lengths naturally per corner)
		if left_drop and _tex_corner_l != null:
			var l_len_mul: float = 1.0
			if dist_mode >= DIST_MODE_B:
				var l_m: float = _get_surface_moisture(Vector2i(tx, ty + 1), sim, water_sites, world_seed)
				var l_var: float = _hash01(tx, ty, world_seed, 611)
				l_len_mul = lerpf(0.62, 1.38, l_var) * lerpf(0.82, 1.14, clampf((l_m - 25.0) / 45.0, 0.0, 1.0))
			var c_h: float = 8.4 * strength * l_len_mul
			var c_sc: float = c_h / float(_tex_corner_l.get_height())
			var c_w: float = float(_tex_corner_l.get_width()) * c_sc * (0.92 if dist_mode >= DIST_MODE_B else 1.0)
			_add_cmd(
				cmds, _tex_corner_l,
				Rect2(float(tx) * TILE_PX - 1.3, base_y - 1.5, c_w, c_h),
				Rect2(0.0, 0.0, float(_tex_corner_l.get_width()), float(_tex_corner_l.get_height())),
				false, Color(1.0, 1.0, 1.0, 0.90)
			)

		if right_drop and _tex_corner_r != null:
			var r_len_mul: float = 1.0
			if dist_mode >= DIST_MODE_B:
				var r_m: float = _get_surface_moisture(Vector2i(tx, ty + 1), sim, water_sites, world_seed)
				var r_var: float = _hash01(tx, ty, world_seed, 617)
				r_len_mul = lerpf(0.62, 1.38, r_var) * lerpf(0.82, 1.14, clampf((r_m - 25.0) / 45.0, 0.0, 1.0))
			var c_h: float = 8.4 * strength * r_len_mul
			var c_sc: float = c_h / float(_tex_corner_r.get_height())
			var c_w: float = float(_tex_corner_r.get_width()) * c_sc * (0.92 if dist_mode >= DIST_MODE_B else 1.0)
			_add_cmd(
				cmds, _tex_corner_r,
				Rect2(float(tx + 1) * TILE_PX - c_w + 1.3, base_y - 1.5, c_w, c_h),
				Rect2(0.0, 0.0, float(_tex_corner_r.get_width()), float(_tex_corner_r.get_height())),
				false, Color(1.0, 1.0, 1.0, 0.90)
			)

		# Occasional short hanging membrane edges on overhanging ledges or cliff lips
		var has_neighbor_moss: bool = left_occ or right_occ
		if _tex_lip_hang != null and (is_overhang_ledge or (left_drop and has_neighbor_moss) or (right_drop and has_neighbor_moss)):
			if is_overhang_ledge or (cell_hash % 3 == 0):
				var lh_mul: float = lerpf(0.75, 1.25, _hash01(tx, ty, world_seed, 623)) if dist_mode >= DIST_MODE_B else 1.0
				var lh_h: float = 4.0 * strength * lh_mul
				var lh_sc: float = lh_h / float(_tex_lip_hang.get_height())
				var lh_w: float = float(_tex_lip_hang.get_width()) * lh_sc
				_add_cmd(
					cmds, _tex_lip_hang,
					Rect2(cx - lh_w * 0.5, base_y - 0.6, lh_w, lh_h),
					Rect2(0.0, 0.0, float(_tex_lip_hang.get_width()), float(_tex_lip_hang.get_height())),
					(cell_hash % 2 == 1), Color(1.0, 1.0, 1.0, 0.84)
				)

		# Fine attachment filaments following rock/dirt cracks below occupied surfaces
		if _tex_filaments != null and ((below_mat == Sim.ROCK and (td >= 2 or cell_hash % 4 == 0)) or (below_mat == Sim.DIRT and td >= 3)):
			var fil_h: float = (6.6 if below_mat == Sim.ROCK else 5.0) * strength
			var fil_sc: float = fil_h / float(_tex_filaments.get_height())
			var fil_w: float = float(_tex_filaments.get_width()) * fil_sc
			_add_cmd(
				cmds, _tex_filaments,
				Rect2(cx - fil_w * 0.5, base_y - 0.5, fil_w, fil_h),
				Rect2(0.0, 0.0, float(_tex_filaments.get_width()), float(_tex_filaments.get_height())),
				(cell_hash % 2 == 0), Color(0.92, 0.98, 0.96, 0.72 if below_mat == Sim.ROCK else 0.56)
			)

		# Natural accumulation in shallow depressions
		if is_dep and _tex_c1 != null:
			var dep_h: float = 4.8 * strength
			var dep_sc: float = dep_h / float(_tex_c1.get_height())
			var dep_w: float = float(_tex_c1.get_width()) * dep_sc
			_add_cmd(
				cmds, _tex_c1,
				Rect2(cx - dep_w * 0.5, base_y - dep_h + 1.8, dep_w, dep_h),
				Rect2(0.0, 0.0, float(_tex_c1.get_width()), float(_tex_c1.get_height())),
				false, Color.WHITE
			)

	# ------------------------------------------------------------------
	# PASS 2: BROAD FLOWING ORGANIC MEMBRANE (world-coordinate spans)
	# Fixed 3-5 tile world spans cropped to occupied sub-intervals so
	# excavating a tile NEVER stretches or redistributes surviving tiles.
	# ------------------------------------------------------------------
	if not valid_x.is_empty():
		var span_x0: int = 0
		var span_idx: int = 0
		while span_x0 < Sim.W:
			var span_len: int = 3 + (_hash_int(span_x0, ty, world_seed, 101) % 3) # 3..5 tiles
			var span_x1: int = mini(Sim.W - 1, span_x0 + span_len - 1)
			var shash: int = _hash_int(span_x0, ty, world_seed, 202) % 100
			var flip_h: bool = ((shash + span_idx) % 2 == 1)

			var span_px0: float = float(span_x0) * TILE_PX - 5.0
			var span_px1: float = float(span_x1 + 1) * TILE_PX + 5.0
			var span_full_w: float = maxf(8.0, span_px1 - span_px0)

			var sx: int = span_x0
			while sx <= span_x1:
				if not valid_x.has(sx):
					sx += 1
					continue
				var sub_x0: int = sx
				var sub_max_d: int = int(valid_x[sx])
				var sub_sum_d: int = sub_max_d
				var sub_cnt: int = 1
				while sx + 1 <= span_x1 and valid_x.has(sx + 1):
					sx += 1
					var sd: int = int(valid_x[sx])
					sub_max_d = maxi(sub_max_d, sd)
					sub_sum_d += sd
					sub_cnt += 1
				var sub_x1: int = sx
				sx += 1

				var sub_avg_d: float = float(sub_sum_d) / float(sub_cnt)
				var u0 := 0.0
				var u1 := 1.0
				var peak_h := 5.6
				if sub_max_d >= 3:
					u0 = 0.14 if (shash % 2 == 0) else 0.28
					u1 = 1.00
					peak_h = 6.4 + float(shash % 10) * 0.09
				elif sub_avg_d >= 1.5:
					u0 = 0.04
					u1 = 0.72
					peak_h = 5.0 + float(shash % 10) * 0.08
				else:
					u0 = 0.00
					u1 = 0.52
					peak_h = 3.5 + float(shash % 10) * 0.09

				var cont_left: bool = (sub_x0 == span_x0) and valid_x.has(sub_x0 - 1)
				var cont_right: bool = (sub_x1 == span_x1) and valid_x.has(sub_x1 + 1)
				var sub_left_drop: bool = (not cont_left) and (not valid_x.has(sub_x0 - 1)) and (not sim.cells.has(Vector2i(sub_x0 - 1, ty + 1)))
				var sub_right_drop: bool = (not cont_right) and (not valid_x.has(sub_x1 + 1)) and (not sim.cells.has(Vector2i(sub_x1 + 1, ty + 1)))

				var px0: float = float(sub_x0) * TILE_PX - (5.0 if cont_left else (-0.6 if sub_left_drop else 0.0))
				var px1: float = float(sub_x1 + 1) * TILE_PX + (5.0 if cont_right else (-0.6 if sub_right_drop else 0.0))
				var run_w: float = maxf(6.0, px1 - px0)

				var frac0: float = clampf((px0 - span_px0) / span_full_w, 0.0, 1.0)
				var frac1: float = clampf((px1 - span_px0) / span_full_w, 0.0, 1.0)
				var full_reg_x: float = u0 * tw
				var full_reg_w: float = maxf(24.0, (u1 - u0) * tw)
				var sub_reg_x: float
				var sub_reg_w: float = maxf(4.0, (frac1 - frac0) * full_reg_w)
				if flip_h:
					sub_reg_x = full_reg_x + (1.0 - frac1) * full_reg_w
				else:
					sub_reg_x = full_reg_x + frac0 * full_reg_w

				_add_cmd(
					cmds, _tex_strip,
					Rect2(px0, base_y - peak_h, run_w, peak_h + 1.9),
					Rect2(sub_reg_x, 0.0, sub_reg_w, th),
					flip_h, Color.WHITE
				)

			span_x0 = span_x1 + 1
			span_idx += 1

	# ------------------------------------------------------------------
	# PASS 3: CONNECTED ESTABLISHED SWELLS & MATURE SCULPTED CLUSTERS
	# ------------------------------------------------------------------
	for tx_var in valid_x.keys():
		var tx: int = int(tx_var)
		var td: int = int(valid_x[tx])
		var cell_hash: int = _hash_int(tx, ty, world_seed, 404) % 100
		var left_occ: bool = valid_x.has(tx - 1)
		var right_occ: bool = valid_x.has(tx + 1)
		var left_drop: bool = (not left_occ) and (not sim.cells.has(Vector2i(tx - 1, ty + 1)))
		var right_drop: bool = (not right_occ) and (not sim.cells.has(Vector2i(tx + 1, ty + 1)))
		var jitter: float = 0.0 if (left_drop and right_drop) else float((cell_hash % 7) - 3) * 0.6
		var cx: float = (float(tx) + 0.5) * TILE_PX + jitter

		if td == 2 and (cell_hash % 3 != 0):
			var e_tex: Texture2D = _tex_c1 if (cell_hash % 2 == 0) else _tex_c2
			if e_tex != null:
				var e_h: float = 5.4 if e_tex == _tex_c1 else 6.4
				var e_sc: float = e_h / float(e_tex.get_height())
				var e_w: float = float(e_tex.get_width()) * e_sc
				_add_cmd(
					cmds, e_tex,
					Rect2(cx - e_w * 0.5, base_y - e_h + 2.1, e_w, e_h),
					Rect2(0.0, 0.0, float(e_tex.get_width()), float(e_tex.get_height())),
					(cell_hash % 2 == 1), Color(1.0, 1.0, 1.0, 0.96)
				)
		elif td >= 3 and _is_mature_slot(tx, ty, world_seed):
			var is_exceptional: bool = (cell_hash % 3 == 0)
			var c_tex: Texture2D = _tex_c4 if is_exceptional else (_tex_c3 if (cell_hash % 2 == 0) else _tex_c2)
			if c_tex != null:
				var target_h: float = (11.6 + float(cell_hash % 5) * 0.1) if is_exceptional else (8.6 + float(cell_hash % 6) * 0.25)
				var c_sc: float = target_h / float(c_tex.get_height())
				var c_w: float = float(c_tex.get_width()) * c_sc

				if _tex_c1 != null and not (left_drop and right_drop):
					var sh_dir: float = -1.0 if (cell_hash % 2 == 0) else 1.0
					if left_drop:
						sh_dir = 1.0
					elif right_drop:
						sh_dir = -1.0
					var sh_h: float = target_h * 0.52
					var sh_sc: float = sh_h / float(_tex_c1.get_height())
					var sh_w: float = float(_tex_c1.get_width()) * sh_sc
					_add_cmd(
						cmds, _tex_c1,
						Rect2(cx + sh_dir * (c_w * 0.34) - sh_w * 0.5, base_y - sh_h + 2.2, sh_w, sh_h),
						Rect2(0.0, 0.0, float(_tex_c1.get_width()), float(_tex_c1.get_height())),
						(cell_hash % 2 == 0), Color(0.98, 1.0, 0.99, 0.92)
					)

				_add_cmd(
					cmds, c_tex,
					Rect2(cx - c_w * 0.5, base_y - target_h + 2.4, c_w, target_h),
					Rect2(0.0, 0.0, float(c_tex.get_width()), float(c_tex.get_height())),
					(cell_hash % 2 == 1), Color.WHITE
				)

	# ------------------------------------------------------------------
	# PASS 4 (MODE B & C): COSMETIC DIRT-TO-BASALT TRANSITIONS & BRIDGES
	# Strictly cosmetic (never written to sim.glowmoss_occupancy).
	# Never bridges empty air; walks contiguous solid exposed basalt only.
	# ------------------------------------------------------------------
	var bridged_basalt_x: Dictionary = {}
	var transitioned_basalt_x: Dictionary = {}
	if dist_mode >= DIST_MODE_B:
		var before_cnt: int = cmds.size()
		_append_dirt_to_basalt_transitions(ty, sim, valid_x, water_sites, world_seed, base_y, cmds, bridged_basalt_x, transitioned_basalt_x)
		cosmetic_cmds += cmds.size() - before_cnt

	# ------------------------------------------------------------------
	# PASS 5 (MODE C ONLY): INDEPENDENT BASALT COLONIZATION &
	# RESTRAINED MULTIDIRECTIONAL GEOLOGICAL SURFACE ATTACHMENT
	# ------------------------------------------------------------------
	if dist_mode == DIST_MODE_C:
		var before_c: int = cmds.size()
		_append_independent_basalt_colonization(ty, sim, valid_x, bridged_basalt_x, transitioned_basalt_x, water_sites, world_seed, base_y, cmds)
		_append_multidirectional_attachments(ty, sim, valid_x, moss_map, water_sites, world_seed, cmds)
		cosmetic_cmds += cmds.size() - before_c

	return {"cmds": cmds, "cosmetic": cosmetic_cmds}


func _append_dirt_to_basalt_transitions(
	ty: int,
	sim,
	valid_x: Dictionary,
	water_sites: Array[Vector2i],
	world_seed: int,
	base_y: float,
	cmds: Array,
	bridged_basalt_x: Dictionary,
	transitioned_basalt_x: Dictionary
) -> void:
	if _tex_taper_r == null:
		return
	var taper_w: float = float(_tex_taper_r.get_width())
	var taper_h: float = float(_tex_taper_r.get_height())
	var strip_w: float = float(_tex_strip.get_width())
	var strip_h: float = float(_tex_strip.get_height())

	# 4A. Short basalt interruptions (1..3 tiles) flanked by two dirt colonies -> continuous thin connecting membrane
	var x: int = 0
	while x < Sim.W:
		if valid_x.has(x) or not _is_exposed_basalt_floor(Vector2i(x, ty), sim):
			x += 1
			continue
		var gap_x0: int = x
		while x < Sim.W and (not valid_x.has(x)) and _is_exposed_basalt_floor(Vector2i(x, ty), sim):
			x += 1
		var gap_x1: int = x - 1
		var gap_len: int = gap_x1 - gap_x0 + 1

		var left_has_dirt: bool = valid_x.has(gap_x0 - 1)
		var right_has_dirt: bool = valid_x.has(gap_x1 + 1)
		if left_has_dirt and right_has_dirt and gap_len <= 3:
			var mid_x: int = (gap_x0 + gap_x1) / 2
			var gap_m: float = _get_surface_moisture(Vector2i(mid_x, ty + 1), sim, water_sites, world_seed)
			var can_bridge: bool = (gap_len == 1) or (gap_len == 2 and gap_m >= 34.0) or (gap_len == 3 and gap_m >= 50.0)
			if can_bridge:
				var bhash: int = _hash_int(gap_x0, ty, world_seed, 711) % 100
				var px0: float = float(gap_x0) * TILE_PX - 4.0
				var px1: float = float(gap_x1 + 1) * TILE_PX + 4.0
				var bridge_w: float = px1 - px0
				var bridge_h: float = lerpf(3.0, 4.4, clampf((gap_m - 26.0) / 40.0, 0.0, 1.0)) * (0.95 if gap_len == 1 else 0.80)
				var u0: float = 0.02 + float(bhash % 20) * 0.01
				var u1: float = minf(0.68, u0 + 0.36 + float(gap_len) * 0.08)
				_add_cmd(
					cmds, _tex_strip,
					Rect2(px0, base_y - bridge_h, bridge_w, bridge_h + 1.5),
					Rect2(u0 * strip_w, 0.0, (u1 - u0) * strip_w, strip_h),
					(bhash % 2 == 1), Color(0.95, 0.99, 0.98, 0.84 if gap_len == 1 else 0.76)
				)
				for bx in range(gap_x0, gap_x1 + 1):
					bridged_basalt_x[bx] = true
				continue

	# 4B. One-sided gradual dirt-to-basalt tapered extensions (0.20..2.0 tiles)
	for tx_var in valid_x.keys():
		var tx: int = int(tx_var)
		var td: int = int(valid_x[tx])
		for dir in [-1, 1]:
			var start_x: int = tx + dir
			if valid_x.has(start_x) or bridged_basalt_x.has(start_x):
				continue
			if not _is_exposed_basalt_floor(Vector2i(start_x, ty), sim):
				continue

			# Count contiguous available exposed basalt floor tiles (strictly never bridge empty air!)
			var avail_tiles: int = 0
			var probe: int = start_x
			while avail_tiles < 3 and probe >= 0 and probe < Sim.W and (not valid_x.has(probe)) and (not bridged_basalt_x.has(probe)) and _is_exposed_basalt_floor(Vector2i(probe, ty), sim):
				avail_tiles += 1
				probe += dir
			if avail_tiles <= 0:
				continue

			var m: float = _get_surface_moisture(Vector2i(start_x, ty + 1), sim, water_sites, world_seed)
			var r_var: float = _hash01(tx, ty, world_seed, 733 if dir > 0 else 739)
			var ext_tiles: float
			if m >= 52.0:
				# Exceptional favorable / moist conditions: 0.95 .. 1.95 tiles
				ext_tiles = lerpf(0.95, 1.95, r_var)
			elif m >= 38.0:
				# Typical conditions: 0.52 .. 1.42 tiles
				ext_tiles = lerpf(0.52, 1.42, r_var)
			else:
				# Minimal / dry conditions: 0.24 .. 0.56 tiles
				ext_tiles = lerpf(0.24, 0.56, r_var)

			# Slight density coupling (established dirt colonies push slightly farther)
			if td >= 3:
				ext_tiles = minf(2.0, ext_tiles * 1.12)
			elif td <= 1:
				ext_tiles *= 0.82

			# Clamp strictly to contiguous solid basalt support (leave 1px margin before any drop-off)
			var max_supported_tiles: float = float(avail_tiles) - 0.05
			var final_tiles: float = minf(ext_tiles, max_supported_tiles)
			if final_tiles < 0.18:
				continue

			var ext_px: float = final_tiles * TILE_PX
			var overlap_px: float = 5.0 # Seamless root overlap into the adjacent dirt membrane
			var draw_w: float = ext_px + overlap_px
			var draw_h: float = lerpf(6.2, 9.6, clampf((final_tiles - 0.25) / 1.5, 0.0, 1.0))
			var seam_x: float = float(tx + 1) * TILE_PX if dir > 0 else float(tx) * TILE_PX
			var dst_x: float = (seam_x - overlap_px) if dir > 0 else (seam_x - ext_px)
			# Baseline in transition_taper_right.png is at 76/96 = 0.792
			var dst_y: float = base_y - draw_h * 0.79
			var alpha: float = lerpf(0.88, 0.98, clampf((m - 24.0) / 42.0, 0.0, 1.0))

			_add_cmd(
				cmds, _tex_taper_r,
				Rect2(dst_x, dst_y, draw_w, draw_h),
				Rect2(0.0, 0.0, taper_w, taper_h),
				(dir < 0), Color(1.0, 1.0, 1.0, alpha)
			)

			var covered_count: int = int(ceil(final_tiles))
			for k in range(covered_count):
				transitioned_basalt_x[start_x + dir * k] = true

			# Occasional small satellite patch slightly beyond the tapered margin on solid basalt
			var sat_tile_offset: float = final_tiles + lerpf(0.18, 0.42, _hash01(tx, ty, world_seed, 751 + dir))
			var sat_cell_x: int = start_x + dir * int(floor(sat_tile_offset))
			if _tex_basalt_patch != null and sat_tile_offset < float(avail_tiles) - 0.22 and _hash01(tx, ty, world_seed, 761 + dir) < (0.42 if m >= 42.0 else 0.18):
				if _is_exposed_basalt_floor(Vector2i(sat_cell_x, ty), sim) and not valid_x.has(sat_cell_x):
					var sat_cx: float = seam_x + float(dir) * sat_tile_offset * TILE_PX
					var sat_w: float = lerpf(7.5, 12.5, _hash01(sat_cell_x, ty, world_seed, 769))
					var sat_h: float = sat_w * (float(_tex_basalt_patch.get_height()) / float(_tex_basalt_patch.get_width())) * 1.15
					_add_cmd(
						cmds, _tex_basalt_patch,
						Rect2(sat_cx - sat_w * 0.5, base_y - sat_h * 0.76, sat_w, sat_h),
						Rect2(0.0, 0.0, float(_tex_basalt_patch.get_width()), float(_tex_basalt_patch.get_height())),
						(_hash_int(sat_cell_x, ty, world_seed, 773) % 2 == 1),
						Color(0.94, 0.99, 0.98, 0.72)
					)


func _append_independent_basalt_colonization(
	ty: int,
	sim,
	valid_x: Dictionary,
	bridged_basalt_x: Dictionary,
	transitioned_basalt_x: Dictionary,
	water_sites: Array[Vector2i],
	world_seed: int,
	base_y: float,
	cmds: Array
) -> void:
	if _tex_basalt_patch == null:
		return
	var pw: float = float(_tex_basalt_patch.get_width())
	var ph: float = float(_tex_basalt_patch.get_height())

	for tx in range(Sim.W):
		if valid_x.has(tx) or bridged_basalt_x.has(tx) or transitioned_basalt_x.has(tx):
			continue
		var p := Vector2i(tx, ty)
		if not _is_exposed_basalt_floor(p, sim):
			continue

		var m: float = _get_surface_moisture(Vector2i(tx, ty + 1), sim, water_sites, world_seed)
		# Smooth regional patchiness so colonized vs barren rock zones read organically
		var col_n: float = _spatial_noise(tx, ty, world_seed, 809, 0.22)
		var local_r: float = _hash01(tx, ty, world_seed, 821)
		var left_drop: bool = not sim.cells.has(Vector2i(tx - 1, ty + 1))
		var right_drop: bool = not sim.cells.has(Vector2i(tx + 1, ty + 1))
		var jitter_x: float = 0.0 if (left_drop or right_drop) else (local_r - 0.5) * 5.0
		var cx: float = (float(tx) + 0.5) * TILE_PX + jitter_x

		if m >= 50.0:
			# MOIST BASALT: thin irregular membranes, small developing colonies, occasional established patch
			# (~38-45% coverage -> leaves >55% exposed basalt, lower density than moist dirt)
			if col_n > 0.46:
				var span_w: float = lerpf(17.0, 27.0, local_r)
				if left_drop or right_drop:
					span_w = minf(span_w, 21.0)
				var span_h: float = lerpf(5.0, 7.6, clampf((col_n - 0.46) / 0.35, 0.0, 1.0))
				_add_cmd(
					cmds, _tex_basalt_patch,
					Rect2(cx - span_w * 0.5, base_y - span_h * 0.76, span_w, span_h),
					Rect2(0.0, 0.0, pw, ph),
					(_hash_int(tx, ty, world_seed, 823) % 2 == 1),
					Color(0.98, 1.0, 0.99, 0.92)
				)
				# Occasional small established patch (never large mature clusters)
				if col_n > 0.62 and _tex_c1 != null and _is_mature_slot(tx, ty, world_seed):
					var c_h: float = lerpf(4.4, 5.8, local_r)
					var c_sc: float = c_h / float(_tex_c1.get_height())
					var c_w: float = float(_tex_c1.get_width()) * c_sc
					_add_cmd(
						cmds, _tex_c1,
						Rect2(cx - c_w * 0.5, base_y - c_h + 1.8, c_w, c_h),
						Rect2(0.0, 0.0, float(_tex_c1.get_width()), float(_tex_c1.get_height())),
						(_hash_int(tx, ty, world_seed, 827) % 2 == 1),
						Color(0.96, 1.0, 0.99, 0.92)
					)
		elif m >= 38.0:
			# NORMAL BASALT: sparse thin irregular patches (~16-20% coverage, >80% bare rock)
			if col_n > 0.64:
				var span_w: float = lerpf(13.0, 21.0, local_r)
				if left_drop or right_drop:
					span_w = minf(span_w, 18.0)
				var span_h: float = lerpf(3.8, 5.4, local_r)
				_add_cmd(
					cmds, _tex_basalt_patch,
					Rect2(cx - span_w * 0.5, base_y - span_h * 0.76, span_w, span_h),
					Rect2(0.0, 0.0, pw, ph),
					(_hash_int(tx, ty, world_seed, 829) % 2 == 1),
					Color(0.95, 0.99, 0.98, 0.84)
				)
		else:
			# DRY BASALT: mostly exposed barren rock (>92% bare), rare isolated micro-patches, NO mature clusters
			if col_n > 0.84 and local_r > 0.45:
				var span_w: float = lerpf(9.0, 15.0, local_r)
				var span_h: float = lerpf(2.6, 3.6, local_r)
				_add_cmd(
					cmds, _tex_basalt_patch,
					Rect2(cx - span_w * 0.5, base_y - span_h * 0.76, span_w, span_h),
					Rect2(0.0, 0.0, pw, ph),
					(_hash_int(tx, ty, world_seed, 839) % 2 == 1),
					Color(0.90, 0.97, 0.96, 0.66)
				)


func _append_multidirectional_attachments(
	ty: int,
	sim,
	valid_x: Dictionary,
	moss_map: Dictionary,
	water_sites: Array[Vector2i],
	world_seed: int,
	cmds: Array
) -> void:
	for tx in range(Sim.W):
		var p := Vector2i(tx, ty)
		if sim.cells.has(p):
			continue
		if "water" in sim and float(sim.water.get(p, 0.0)) > 0.5:
			continue

		var left_solid: bool = sim.cells.has(Vector2i(tx - 1, ty))
		var right_solid: bool = sim.cells.has(Vector2i(tx + 1, ty))
		var up_solid: bool = sim.cells.has(Vector2i(tx, ty - 1))
		var down_solid: bool = sim.cells.has(Vector2i(tx, ty + 1))

		# 5B. VERTICAL ROCK FACES (thin creeping membranes & small irregular patches)
		if (left_solid or right_solid) and _tex_wall_creep_l != null:
			for side in [-1, 1]:
				var wall_x: int = tx + side
				var wall_p := Vector2i(wall_x, ty)
				if not sim.cells.has(wall_p):
					continue
				var wall_mat: int = int(sim.cells[wall_p])
				if wall_mat != Sim.ROCK and wall_mat != Sim.DIRT:
					continue

				var wm: float = _get_surface_moisture(wall_p, sim, water_sites, world_seed)
				# Prefer moist locations and boundaries connected to floor colonies above/below
				var connected_above: bool = _is_valid_moss_cell(Vector2i(wall_x, ty - 1), sim, moss_map)
				var connected_floor: bool = valid_x.has(tx)
				var w_noise: float = _spatial_noise(tx, ty, world_seed, 907 if side < 0 else 911, 0.28)
				var w_roll: float = _hash01(tx, ty, world_seed, 919 if side < 0 else 929)

				var thresh: float = 0.72
				if wm >= 50.0:
					thresh = 0.48
				elif wm >= 38.0:
					thresh = 0.60
				if connected_above or connected_floor:
					thresh -= 0.16

				if w_noise > thresh and w_roll < 0.72:
					var use_creep: bool = connected_above or (w_roll < 0.48)
					var w_tex: Texture2D = _tex_wall_creep_l if (use_creep or _tex_wall_patch == null) else _tex_wall_patch
					var draw_h: float = lerpf(15.0, 24.5, _hash01(tx, ty, world_seed, 937 + side))
					var draw_w: float = draw_h * (float(w_tex.get_width()) / float(w_tex.get_height())) * 0.96
					var y_off: float = -1.0 if connected_above else (TILE_PX - draw_h) * 0.5
					var wx_px: float
					if side < 0:
						# Left solid wall -> anchored flush to left edge of open cell
						wx_px = float(tx) * TILE_PX - 1.6
					else:
						# Right solid wall -> anchored flush to right edge of open cell (flipped)
						wx_px = float(tx + 1) * TILE_PX - draw_w + 1.6
					var alpha: float = lerpf(0.72, 0.90, clampf((wm - 26.0) / 42.0, 0.0, 1.0))
					_add_cmd(
						cmds, w_tex,
						Rect2(wx_px, float(ty) * TILE_PX + y_off, draw_w, draw_h),
						Rect2(0.0, 0.0, float(w_tex.get_width()), float(w_tex.get_height())),
						(side > 0), Color(0.96, 1.0, 0.99, alpha)
					)

		# 5C. GEOLOGICAL CRACKS (fine branching filaments following rock fractures into basalt)
		if down_solid and sim.cells.get(Vector2i(tx, ty + 1), 0) == Sim.ROCK and _tex_crack_branch != null:
			var bm: float = _get_surface_moisture(Vector2i(tx, ty + 1), sim, water_sites, world_seed)
			var crack_roll: float = _hash01(tx, ty, world_seed, 941)
			var crack_chance: float = 0.24 if bm >= 46.0 else 0.14
			if crack_roll < crack_chance:
				var cr_sz: float = lerpf(11.5, 17.5, _hash01(tx, ty, world_seed, 947))
				var cr_x: float = (float(tx) + 0.5) * TILE_PX - cr_sz * 0.5 + (crack_roll - 0.08) * 16.0
				var cr_y: float = float(ty + 1) * TILE_PX - 1.2
				_add_cmd(
					cmds, _tex_crack_branch,
					Rect2(cr_x, cr_y, cr_sz, cr_sz),
					Rect2(0.0, 0.0, float(_tex_crack_branch.get_width()), float(_tex_crack_branch.get_height())),
					(_hash_int(tx, ty, world_seed, 953) % 2 == 1),
					Color(0.94, 0.99, 0.98, 0.68 if bm >= 46.0 else 0.56)
				)

		# 5D. RARE OVERHANGS / RESTRAINED UNDERSIDE GROWTH
		if up_solid and (not down_solid) and _tex_overhang_lobe != null:
			var ceil_p := Vector2i(tx, ty - 1)
			var ceil_mat: int = int(sim.cells[ceil_p])
			if ceil_mat == Sim.ROCK or ceil_mat == Sim.DIRT:
				var cm: float = _get_surface_moisture(ceil_p, sim, water_sites, world_seed)
				var ov_n: float = _spatial_noise(tx, ty, world_seed, 967, 0.26)
				var ov_roll: float = _hash01(tx, ty, world_seed, 971)
				var ov_ok: bool = (cm >= 42.0 and ov_n > 0.50 and ov_roll < 0.56) or (cm >= 32.0 and ov_n > 0.68 and ov_roll < 0.26)
				if ov_ok:
					var ov_w: float = lerpf(15.0, 24.0, _hash01(tx, ty, world_seed, 977))
					var ov_h: float = lerpf(5.0, 8.2, _hash01(tx, ty, world_seed, 983))
					var ov_cx: float = (float(tx) + 0.5) * TILE_PX
					# Ceiling baseline in overhang_underside_lobe.png is at 14/96 = 0.146
					_add_cmd(
						cmds, _tex_overhang_lobe,
						Rect2(ov_cx - ov_w * 0.5, float(ty) * TILE_PX - ov_h * 0.15, ov_w, ov_h),
						Rect2(0.0, 0.0, float(_tex_overhang_lobe.get_width()), float(_tex_overhang_lobe.get_height())),
						(_hash_int(tx, ty, world_seed, 991) % 2 == 1),
						Color(0.92, 0.98, 0.97, 0.80 if cm >= 52.0 else 0.70)
					)


func _draw() -> void:
	for row_var in _row_cmds:
		var cmds: Array = row_var
		for cmd in cmds:
			draw_texture_rect_region(cmd.tex, cmd.dst, cmd.src, cmd.mod)
