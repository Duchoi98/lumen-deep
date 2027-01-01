extends RefCounted
class_name GlowmossEcology

## Glowmoss V3.4 Stage C.2.3 — Root-Centered Ecological Distribution & Independent Microbial Fields
##   - TYPE A (Plant-Associated Communities): Originates strictly from actual stationary plant
##     ROOT attachment tiles (Veilcap V2 1x2 root tile `vp` & future 1x1 flora roots — never canopy center).
##   - Bounded Surface-Connected Spread: Follows plausible geological connections (exposed ground,
##     small steps, connected side walls, corners, adjacent exposed background geology).
##     NEVER passes through solid terrain into unrelated chambers, and NEVER jumps across open
##     mid-air to disconnected ceilings or ledges.
##   - Ecological Zones R0–R4 (natural irregular tendencies, zero symmetrical rings/halos):
##       R0: Root Contact
##       R1: Immediate Undergrowth (0–1 tile)
##       R2: Developing Outer Community (1–2 tiles)
##       R3: Microbial Fringe (2–3 tiles)
##       R4: Independent Environment (beyond plant influence; ZERO mature L3)
##   - TYPE B (Independent Microbial Fields): Patch-cluster organized MD0–MD4 communities
##     (central concentrations, irregular secondary pockets, branching growth, exposed gaps).
##   - Overlapping multi-plant communities combine via saturating noisy-OR (zero unbounded stacking).
##   - L1/L2/L3 Glowmoss organisms NEVER become recursive ecological anchors.

const TILE_PX := 24.0
const SQRT2 := 1.41421356

const FLORA_INFLUENCE_CONFIG := {
	"veilcap": {
		"influence_radius": 3.0,
		"base_strength": 0.96,
		"falloff_power": 1.25,
	},
	"small_flora_1x1": {
		"influence_radius": 2.0,
		"base_strength": 0.80,
		"falloff_power": 1.35,
	},
}

const BAND_0_1 := "0-1"
const BAND_1_2 := "1-2"
const BAND_2_3 := "2-3"
const BAND_OUTER := ">3"
const ALL_BANDS := ["0-1", "1-2", "2-3", ">3"]

const ZONE_R0 := "R0"
const ZONE_R1 := "R1"
const ZONE_R2 := "R2"
const ZONE_R3 := "R3"
const ZONE_R4 := "R4"
const ALL_ZONES := ["R0", "R1", "R2", "R3", "R4"]

const MD_STATES := ["MD0", "MD1", "MD2", "MD3", "MD4"]

static func collect_plant_anchors(sim) -> Array[Dictionary]:
	var anchors: Array[Dictionary] = []

	if "veilcaps" in sim:
		for vc in sim.veilcaps:
			if not (vc is Dictionary) or not vc.has("pos"):
				continue
			var vp: Vector2i = vc["pos"]
			var vid: int = int(vc.get("id", anchors.size()))
			var species := str(vc.get("species", "veilcap"))
			var cfg: Dictionary = FLORA_INFLUENCE_CONFIG.get(species, FLORA_INFLUENCE_CONFIG["veilcap"])
			# Veilcap V2 logical footprint: 1x2 (root tile `vp` + canopy tile `vp + (0, -1)`).
			# Stage C.2.3 ecological origin is STRICTLY the root attachment tile `[vp]`.
			var footprint: Array[Vector2i] = [vp, vp + Vector2i(0, -1)]
			var root_tiles: Array[Vector2i] = [vp]
			anchors.append({
				"id": "veilcap_%d" % vid,
				"veilcap_id": vid,
				"species": species,
				"variant": str(vc.get("variant", "V2-A")),
				"facing": -1 if int(vc.get("facing", 1)) < 0 else 1,
				"footprint": footprint,
				"root_tiles": root_tiles,
				"radius": float(cfg.get("influence_radius", 3.0)),
				"strength": float(cfg.get("base_strength", 0.96)),
				"falloff": float(cfg.get("falloff_power", 1.25)),
			})

	# Future 1x1 stationary flora hook (inactive unless sim.stationary_flora is populated).
	if "stationary_flora" in sim and sim.stationary_flora is Array:
		for fl in sim.stationary_flora:
			if not (fl is Dictionary) or not fl.has("pos"):
				continue
			var fp: Vector2i = fl["pos"]
			var species: String = str(fl.get("species", "small_flora_1x1"))
			var cfg: Dictionary = FLORA_INFLUENCE_CONFIG.get(species, FLORA_INFLUENCE_CONFIG["small_flora_1x1"])
			var rad: float = float(fl.get("influence_radius", cfg.get("influence_radius", 2.0)))
			var f_tiles: Array[Vector2i] = [fp]
			anchors.append({
				"id": "%s_%d" % [species, int(fl.get("id", anchors.size()))],
				"species": species,
				"footprint": f_tiles,
				"root_tiles": f_tiles,
				"radius": rad,
				"strength": float(cfg.get("base_strength", 0.80)),
				"falloff": float(cfg.get("falloff_power", 1.35)),
			})

	return anchors

static func distance_to_band(dist: float) -> String:
	if dist < 0.0 or dist > 3.0:
		return BAND_OUTER
	if dist <= 1.0:
		return BAND_0_1
	if dist <= 2.0:
		return BAND_1_2
	return BAND_2_3

static func distance_to_zone(raw_dist: float, eff_dist: float) -> String:
	if raw_dist <= 0.05:
		return ZONE_R0
	if eff_dist < 0.0 or eff_dist > 3.0:
		return ZONE_R4
	if eff_dist <= 1.0:
		return ZONE_R1
	if eff_dist <= 2.0:
		return ZONE_R2
	return ZONE_R3

static func organic_noise(tile: Vector2i, seed_val: int) -> float:
	var fx := float(tile.x)
	var fy := float(tile.y)
	var s1 := float(seed_val % 997) * 0.137
	var s2 := float((seed_val / 7) % 991) * 0.193
	# Irregular branching warp so plant-associated colonies vary naturally between ~1 and ~3 tiles (no uniform rings).
	var n1 := sin(fx * 0.67 + fy * 0.41 + s1) * cos(fy * 0.73 - fx * 0.31 + s2)
	var n2 := sin(fx * 1.43 - fy * 1.19 + s2 * 1.7) * 0.48
	var n3 := cos(fx * 0.39 + fy * 0.87 - s1 * 1.3) * 0.28
	var raw := (n1 * 0.56 + n2 * 0.28 + n3 * 0.16)
	return clampf(raw * 0.55 + 0.04, -0.46, 0.58)

## Stage C.2.3 Independent Microbial Field Organization:
## Produces irregular patch clusters (central concentration, secondary pockets, branching ridges,
## thin transitional films, and natural exposed geological gaps) across MD0–MD4.
static func microbial_field_noise(tile: Vector2i, seed_val: int) -> float:
	var fx := float(tile.x)
	var fy := float(tile.y)
	var s1 := float((seed_val + 17) % 1009) * 0.211
	var s2 := float((seed_val * 3 + 53) % 1013) * 0.173
	# Domain-warped coordinates break regular tile-interval repetition
	var wx := fx + sin(fy * 0.34 + s1) * 1.85
	var wy := fy + cos(fx * 0.31 + s2) * 1.85
	# Broad cavern-scale microbial vitality (~14-20 tiles)
	var regional := sin(wx * 0.20 + s1) * cos(wy * 0.24 + s2) * 0.5 + 0.5
	# Irregular patch-cluster centers (~5-8 tiles)
	var cluster := sin(wx * 0.56 - wy * 0.42 + s2 * 1.3) * cos(wy * 0.61 + wx * 0.29 - s1) * 0.5 + 0.5
	# Branching ridge / satellite pockets (~2-4 tiles)
	var branch := 1.0 - absf(sin((wx * 0.85 - wy * 1.05) + s1 * 1.7))
	return clampf(regional * 0.44 + cluster * 0.36 + branch * 0.20, 0.0, 1.0)

static func classify_microbial_dev(mf_score: float, sub: String, moisture: float = 0.0, richness: float = 0.0, forced_md: String = "") -> String:
	if forced_md != "" and MD_STATES.has(forced_md):
		return forced_md
	var adj := mf_score
	if sub == "D":
		adj += 0.04 + clampf(moisture, 0.0, 1.0) * 0.07 + clampf(richness, 0.0, 1.0) * 0.05
	else:
		# Basalt has wider contrast: more bare/fissure pockets, still capable of rich blooms
		adj += (mf_score - 0.52) * 0.18
	adj = clampf(adj, 0.0, 1.0)
	if adj < 0.24:
		return "MD0"
	elif adj < 0.46:
		return "MD1"
	elif adj < 0.68:
		return "MD2"
	elif adj < 0.84:
		return "MD3"
	return "MD4"

## Returns true if an air tile has a plausible geological surface connection
## (adjacent to solid DIRT/ROCK foreground contour or exposed background geology).
static func _is_surface_connected_air(sim, cells: Dictionary, p: Vector2i) -> bool:
	for off: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		var nb: Vector2i = p + off
		if cells.has(nb):
			var ct := int(cells[nb])
			if ct == sim.DIRT or ct == sim.ROCK:
				return true
	if sim.has_method("is_background_exposed") and sim.is_background_exposed(p):
		return true
	return false

static func compute_influence_field(sim, seed_val: int) -> Dictionary:
	var anchors: Array[Dictionary] = collect_plant_anchors(sim)
	var cells: Dictionary = sim.cells
	var W: int = sim.W
	var H: int = sim.H

	var global_air_dist: Dictionary = {}
	var global_eff_dist: Dictionary = {}
	var one_minus_prod: Dictionary = {}
	var sources_map: Dictionary = {}

	const GLOBAL_SEARCH_PAD := 0.85

	var dirs := [
		[Vector2i(1, 0), 1.0, false],
		[Vector2i(-1, 0), 1.0, false],
		[Vector2i(0, 1), 1.0, false],
		[Vector2i(0, -1), 1.0, false],
		[Vector2i(1, 1), SQRT2, true],
		[Vector2i(-1, 1), SQRT2, true],
		[Vector2i(1, -1), SQRT2, true],
		[Vector2i(-1, -1), SQRT2, true],
	]

	for a in anchors:
		var aid: String = str(a["id"])
		var rad: float = float(a["radius"])
		var strength: float = float(a["strength"])
		var falloff: float = float(a["falloff"])
		var max_search: float = rad + GLOBAL_SEARCH_PAD

		var local_dist: Dictionary = {}
		var queue: Array = []
		# Stage C.2.3: Propagate STRICTLY from actual root attachment tiles (never canopy center).
		for rp in a["root_tiles"]:
			if rp.x < 0 or rp.x >= W or rp.y < 0 or rp.y >= H:
				continue
			local_dist[rp] = 0.0
			queue.append([0.0, rp])

		while not queue.is_empty():
			var best_idx := 0
			var best_d: float = float(queue[0][0])
			for qi in range(1, queue.size()):
				var qd: float = float(queue[qi][0])
				if qd < best_d:
					best_d = qd
					best_idx = qi
			var cur = queue[best_idx]
			queue.remove_at(best_idx)
			var cur_d: float = float(cur[0])
			var cur_p: Vector2i = cur[1]
			if cur_d > float(local_dist.get(cur_p, 999.0)) + 0.0001:
				continue

			for d_item in dirs:
				var off: Vector2i = d_item[0]
				var step_cost: float = float(d_item[1])
				var is_diag: bool = bool(d_item[2])
				var np := cur_p + off
				if np.x < 0 or np.x >= W or np.y < 0 or np.y >= H:
					continue
				# Solid terrain strictly blocks ecological propagation.
				if cells.has(np):
					continue
				if is_diag:
					var c1 := Vector2i(cur_p.x + off.x, cur_p.y)
					var c2 := Vector2i(cur_p.x, cur_p.y + off.y)
					if cells.has(c1) and cells.has(c2):
						continue
				# Surface-connected spread: require plausible geological contact (ground/step/wall/corner/exposed bg).
				if not _is_surface_connected_air(sim, cells, np):
					continue
				# Slight extra cost for climbing vertical walls/ceilings vs spreading along connected floors/steps.
				var vert_pen: float = 0.25 if off.y < 0 else 0.0
				var nd: float = cur_d + step_cost + vert_pen
				if nd > max_search:
					continue
				if nd < float(local_dist.get(np, 999.0)):
					local_dist[np] = nd
					queue.append([nd, np])

		for tp in local_dist.keys():
			var d_val: float = float(local_dist[tp])
			if d_val < float(global_air_dist.get(tp, 999.0)):
				global_air_dist[tp] = d_val

			var eff_d: float = maxf(0.0, d_val + organic_noise(tp, seed_val))
			if eff_d < float(global_eff_dist.get(tp, 999.0)):
				global_eff_dist[tp] = eff_d

			if eff_d <= rad:
				var ratio: float = clampf(1.0 - eff_d / rad, 0.0, 1.0)
				var contrib: float = clampf(strength * pow(ratio, falloff), 0.0, 0.96)
				if contrib > 0.01:
					var prev: float = float(one_minus_prod.get(tp, 1.0))
					one_minus_prod[tp] = prev * (1.0 - contrib)
					if not sources_map.has(tp):
						sources_map[tp] = []
					var sl: Array = sources_map[tp]
					if not sl.has(aid):
						sl.append(aid)

	var influence_map: Dictionary = {}
	for tp in one_minus_prod.keys():
		influence_map[tp] = clampf(1.0 - float(one_minus_prod[tp]), 0.0, 1.0)

	return {
		"anchors": anchors,
		"air_dist": global_air_dist,
		"eff_dist": global_eff_dist,
		"influence": influence_map,
		"sources": sources_map,
		"seed": seed_val,
	}

static func sample_air_tile(field: Dictionary, air_tile: Vector2i, sub: String = "R", moisture: float = 0.0, richness: float = 0.0, forced_md: String = "") -> Dictionary:
	var dist_map: Dictionary = field.get("air_dist", {})
	var eff_map: Dictionary = field.get("eff_dist", {})
	var inf_map: Dictionary = field.get("influence", {})
	var src_map: Dictionary = field.get("sources", {})
	var seed_val: int = int(field.get("seed", 0))

	var has_dist: bool = dist_map.has(air_tile)
	var raw_dist: float = float(dist_map[air_tile]) if has_dist else 99.0
	var eff_dist: float = float(eff_map[air_tile]) if eff_map.has(air_tile) else 99.0
	var band: String = distance_to_band(eff_dist) if has_dist else BAND_OUTER
	var zone: String = distance_to_zone(raw_dist, eff_dist) if has_dist else ZONE_R4
	var inf: float = float(inf_map.get(air_tile, 0.0))
	var srcs: Array = src_map.get(air_tile, [])
	var is_plant_assoc: bool = (zone != ZONE_R4 and not srcs.is_empty())

	var sub_bias: float = 0.06 if sub == "D" else -0.04
	var eff_inf: float = clampf(inf + (sub_bias if inf > 0.02 else 0.0), 0.0, 1.0)
	var mf: float = microbial_field_noise(air_tile, seed_val)
	var md_state: String = classify_microbial_dev(mf, sub, moisture, richness, forced_md)

	return {
		"raw_dist": raw_dist,
		"eff_dist": eff_dist,
		"distance_band": band,
		"eco_zone": zone,
		"community_type": "plant_associated" if is_plant_assoc else "independent_microbial",
		"influence": eff_inf,
		"raw_influence": inf,
		"sources": srcs.duplicate(),
		"overlap_count": srcs.size(),
		"microbial_field": mf,
		"microbial_dev": md_state,
	}
