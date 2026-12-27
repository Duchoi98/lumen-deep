extends Node2D
## Production Glowmoss V2.1 (Mode D — Combined Living Colony) renderer.
##
## Presentation-only layer owned by CavernView (renders above foreground terrain,
## behind StructureLayer, WaterLayer, and Actors/Glimmers).
##
## Key guarantees:
## - Preserves exact approved Mode D artwork, proportions, and pale-cyan pigmentation.
## - Deterministic variation keyed to (world_x, world_y, world_seed).
## - Fixed world-coordinate membrane spans & locally-determined cluster slots so
##   excavating a tile removes unsupported visuals and updates exposed boundaries
##   without stretching, shifting, or redistributing unaffected nearby colonies.
## - Per-row cached draw commands rebuilt only for dirty rows on terrain edits.

const Sim = preload("res://colony.gd")

const TILE_PX: float = 24.0
const ASSET_DIR := "res://assets/textures/glowmoss/"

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

var _row_cmds: Array = [] # Array[Array[Dictionary]] indexed by ty (0..Sim.H-1)
var _total_draw_cmds: int = 0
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


static func _hash_int(x: int, y: int, world_seed: int, salt: int) -> int:
	var h: int = (x * 73856093) ^ (y * 19349663) ^ (world_seed * 83492791) ^ (salt * 19349669)
	h = ((h >> 16) ^ h) * 0x45d9f3b
	h = (h >> 16) ^ h
	return absi(h)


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
	var total := 0
	for ty in range(Sim.H):
		var cmds: Array = _build_row_cmds(ty, sim, moss_map)
		_row_cmds[ty] = cmds
		total += cmds.size()
	_total_draw_cmds = total
	_last_rebuild_usec = Time.get_ticks_usec() - t0
	queue_redraw()


func rebuild_rows(rows: Array, sim, moss_map: Dictionary) -> void:
	ensure_textures()
	_ensure_row_storage()
	if sim == null or _tex_strip == null:
		return
	var t0: int = Time.get_ticks_usec()
	for ty_var in rows:
		var ty: int = int(ty_var)
		if ty < 0 or ty >= Sim.H:
			continue
		var old_cnt: int = (_row_cmds[ty] as Array).size()
		var cmds: Array = _build_row_cmds(ty, sim, moss_map)
		_row_cmds[ty] = cmds
		_total_draw_cmds += cmds.size() - old_cnt
	_last_rebuild_usec = Time.get_ticks_usec() - t0
	queue_redraw()


func clear_all() -> void:
	_ensure_row_storage()
	for ty in range(Sim.H):
		_row_cmds[ty] = []
	_total_draw_cmds = 0
	queue_redraw()


func get_stats() -> Dictionary:
	return {
		"draw_cmds": _total_draw_cmds,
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


func _build_row_cmds(ty: int, sim, moss_map: Dictionary) -> Array:
	var cmds: Array = []
	var world_seed: int = int(sim.world_seed) if "world_seed" in sim else Sim.DEFAULT_WORLD_SEED
	var base_y: float = float(ty + 1) * TILE_PX

	# Collect valid occupied x coordinates on this row
	var valid_x: Dictionary = {}
	var has_any := false
	for tx in range(Sim.W):
		var p := Vector2i(tx, ty)
		if _is_valid_moss_cell(p, sim, moss_map):
			valid_x[tx] = int(moss_map[p])
			has_any = true
	if not has_any:
		return cmds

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

		# Exposed corner wrapping membranes
		if left_drop and _tex_corner_l != null:
			var c_h: float = 8.4 * strength
			var c_sc: float = c_h / float(_tex_corner_l.get_height())
			var c_w: float = float(_tex_corner_l.get_width()) * c_sc
			_add_cmd(
				cmds, _tex_corner_l,
				Rect2(float(tx) * TILE_PX - 1.3, base_y - 1.5, c_w, c_h),
				Rect2(0.0, 0.0, float(_tex_corner_l.get_width()), float(_tex_corner_l.get_height())),
				false, Color(1.0, 1.0, 1.0, 0.90)
			)

		if right_drop and _tex_corner_r != null:
			var c_h: float = 8.4 * strength
			var c_sc: float = c_h / float(_tex_corner_r.get_height())
			var c_w: float = float(_tex_corner_r.get_width()) * c_sc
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
				var lh_h: float = 4.0 * strength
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
	var span_x0: int = 0
	var span_idx: int = 0
	while span_x0 < Sim.W:
		var span_len: int = 3 + (_hash_int(span_x0, ty, world_seed, 101) % 3) # 3..5 tiles
		var span_x1: int = mini(Sim.W - 1, span_x0 + span_len - 1)
		var shash: int = _hash_int(span_x0, ty, world_seed, 202) % 100
		var flip_h: bool = ((shash + span_idx) % 2 == 1)

		# Full world-span pixel frame (including 5px seam overlap on both sides)
		var span_px0: float = float(span_x0) * TILE_PX - 5.0
		var span_px1: float = float(span_x1 + 1) * TILE_PX + 5.0
		var span_full_w: float = maxf(8.0, span_px1 - span_px0)

		# Walk occupied contiguous sub-intervals inside [span_x0 .. span_x1]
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

			# Seamless 5px overlap only when continuing into an adjacent occupied span;
			# clean edge (and 0.6px drop-off inset) at actual empty gaps.
			var cont_left: bool = (sub_x0 == span_x0) and valid_x.has(sub_x0 - 1)
			var cont_right: bool = (sub_x1 == span_x1) and valid_x.has(sub_x1 + 1)
			var sub_left_drop: bool = (not cont_left) and (not valid_x.has(sub_x0 - 1)) and (not sim.cells.has(Vector2i(sub_x0 - 1, ty + 1)))
			var sub_right_drop: bool = (not cont_right) and (not valid_x.has(sub_x1 + 1)) and (not sim.cells.has(Vector2i(sub_x1 + 1, ty + 1)))

			var px0: float = float(sub_x0) * TILE_PX - (5.0 if cont_left else (-0.6 if sub_left_drop else 0.0))
			var px1: float = float(sub_x1 + 1) * TILE_PX + (5.0 if cont_right else (-0.6 if sub_right_drop else 0.0))
			var run_w: float = maxf(6.0, px1 - px0)

			# Crop the fixed world-span UV range to [px0 .. px1] so surviving tiles keep exact UV & scale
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

				# Flanking shoulder cushion bridging the mature cluster into the base membrane
				# (never placed over an exposed drop-off so nothing floats)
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

				# Main mature sculpted cluster rooted into the continuous membrane
				_add_cmd(
					cmds, c_tex,
					Rect2(cx - c_w * 0.5, base_y - target_h + 2.4, c_w, target_h),
					Rect2(0.0, 0.0, float(c_tex.get_width()), float(c_tex.get_height())),
					(cell_hash % 2 == 1), Color.WHITE
				)

	return cmds


func _draw() -> void:
	for row_var in _row_cmds:
		var cmds: Array = row_var
		for cmd in cmds:
			draw_texture_rect_region(cmd.tex, cmd.dst, cmd.src, cmd.mod)
