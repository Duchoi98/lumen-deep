extends RefCounted
class_name GlowmossGenerator

## Glowmoss V3.4 Stage C.2.2 — Production Visual Refinement & Environmental Integration
## Preserves:
##   - Isolated deterministic RandomNumberGenerator (zero world-gen drift across all seeds)
##   - Approved Stage C.2.1 plant-centered ecological distribution (0-1, 1-2, 2-3, >3; 0 L3 in >3)
##   - Locked rendering F3, proportions P2 (L1 ~2.4px, L2 ~6px, L3 ~12px), emission 0.85 / 1.08
##
## Refinements in Stage C.2.2:
##   - Aspect-preserved L1 microbial rendering eliminating 2.5x-5.7x vertical/horizontal squashing
##   - T1-T4 collective thickness tiers built from overlapping illustrated MF1-MF6 microbial patches
##   - Regional MD0-MD4 microbial development states independent of stationary plant influence
##   - Strengthened Soil (D) vs. Basalt (R) morphological & palette adaptation
##   - Dedicated Veilcap root integration system (V0-V4) + future 1x1 flora root attachment support
##   - 3 structurally distinct illustrated silhouettes per BG1-BG4 family + satellite patches

const Assets = preload("res://scenes/world/glowmoss/glowmoss_assets.gd")
const ColonyData = preload("res://scenes/world/glowmoss/glowmoss_colony_data.gd")
const Ecology = preload("res://scenes/world/glowmoss/glowmoss_ecology.gd")
const Habitat = preload("res://scenes/world/glowmoss/glowmoss_habitat.gd")

const TILE_PX := 24.0
const L2_GROUND_POOL := ["L2_G_A1", "L2_G_A2", "L2_G_B1", "L2_G_B2", "L2_G_C1", "L2_G_C2", "L2_G_E2", "L2_G_F1"]
const GROUND_L3_SOIL := ["G1_lumen_stalk_soil", "G2_underside_gillcup_soil", "G3_cilia_fan_soil"]
const GROUND_L3_BASALT := ["G2_underside_gillcup_basalt", "G1_lumen_stalk_soil", "G3_cilia_fan_soil"]
const BG_SOIL_L3 := ["WS01_front_bg_soil", "WS02_front_bg_soil", "WS03_front_bg_soil"]
const BG_BASALT_L3 := ["WS01_front_bg_basalt", "WS02_front_bg_basalt", "WS03_front_bg_basalt"]

static func _pick_regional_community(tile: Vector2i, seed_val: int, sub: String = "D") -> String:
	var zone: int = int(floor(float(tile.x) / 10.0)) * 11 + int(floor(float(tile.y) / 8.0)) * 17 + seed_val
	var h: int = absi(zone * 2654435761) % 100
	# Strengthened Soil (jade/emerald) vs Basalt (blue/indigo) affinity while keeping all 7 families
	if sub == "D":
		if h < 52: return "Community_A" # P1 jade/emerald dominant
		elif h < 74: return "Community_E" # P2/P1/P6
		elif h < 88: return "Community_B" # P2/P3
		elif h < 95: return "Community_D" # P1/P2/P5/P7
		return "Community_C"
	else:
		if h < 44: return "Community_B" # P2/P3/P4 aqua-blue
		elif h < 74: return "Community_C" # P3/P4/P5 blue-indigo
		elif h < 88: return "Community_A"
		elif h < 95: return "Community_D"
		return "Community_E"

static func _pick_l3_color(comm_key: String, rng: RandomNumberGenerator) -> String:
	var c: Dictionary = Assets.REGIONAL_COMMUNITIES.get(comm_key, Assets.REGIONAL_COMMUNITIES["Community_A"])
	var r: float = rng.randf()
	if r < 0.62:
		return str(c["l3_primary"])
	elif r < 0.90:
		return str(c["l3_secondary"])
	return str(c["accent"])

static func _pick_exposure_mode(band: String, rng: RandomNumberGenerator) -> String:
	var r: float = rng.randf()
	if band == "0-1":
		return "X1" if r < 0.62 else "X2"
	elif band == "1-2":
		if r < 0.72: return "X2"
		elif r < 0.88: return "X1"
		return "X3"
	return "X2" if r < 0.56 else "X3"

static func _norm_l3_size(raw_sz: Array, target_h: float, is_ceiling_long: bool = false) -> Array:
	var rw: float = maxf(1.0, float(raw_sz[0]))
	var rh: float = maxf(1.0, float(raw_sz[1]))
	var h_goal: float = target_h * (1.45 if is_ceiling_long else 1.0)
	var sc: float = h_goal / rh
	return [rw * sc, rh * sc]

static func _norm_l2_size(raw_sz: Array, target_h: float, jitter: float) -> Array:
	var rw: float = maxf(1.0, float(raw_sz[0]))
	var rh: float = maxf(1.0, float(raw_sz[1]))
	var sc: float = (target_h * jitter) / rh
	return [rw * sc, rh * sc]

## Computes aspect-preserved world dimensions given a texture's natural aspect ratio
## and a target thickness (height for ground/ceiling, width for side-wall).
## Clamps distortion strictly to <= 1.25x so textures are NEVER crushed into thin strips.
static func _aspect_fit_horizontal(ar: float, target_h: float, max_w: float) -> Array:
	var nat_w := target_h * maxf(0.5, ar)
	if nat_w > max_w * 1.18:
		var sc := (max_w * 1.18) / nat_w
		return [nat_w * sc, maxf(2.2, target_h * lerpf(sc, 1.0, 0.25))]
	return [nat_w, target_h]

## Chooses collective thickness tier (T1..T4) from distance band, MD state, and substrate.
static func _pick_thickness_tier(band: String, md: String, sub: String, rng: RandomNumberGenerator, forced_t: String = "") -> String:
	if forced_t != "":
		return forced_t
	if md == "MD4":
		return "T4" if rng.randf() < 0.72 else "T3"
	if band == "0-1":
		if md == "MD3" and rng.randf() < 0.42:
			return "T4"
		return "T3" if rng.randf() < (0.72 if sub == "D" else 0.56) else "T2"
	elif band == "1-2":
		if md == "MD3" and rng.randf() < 0.48:
			return "T3"
		return "T2" if rng.randf() < 0.76 else "T1"
	elif band == "2-3":
		if md == "MD3":
			return "T3" if rng.randf() < 0.35 else "T2"
		return "T2" if rng.randf() < 0.52 else "T1"
	else:
		match md:
			"MD0": return "T1"
			"MD1": return "T1"
			"MD2": return "T2" if rng.randf() < 0.72 else "T1"
			"MD3": return "T3" if rng.randf() < 0.60 else "T2"
			_: return "T4" if rng.randf() < 0.65 else "T3"

## Target collective height in world pixels for T1..T4 (ground/ceiling thickness).
static func _tier_target_height(tier: String, sub: String, rng: RandomNumberGenerator) -> float:
	var sub_mul := 1.06 if sub == "D" else 0.94
	match tier:
		"T1": return rng.randf_range(2.2, 3.2) * sub_mul
		"T2": return rng.randf_range(3.6, 5.2) * sub_mul
		"T3": return rng.randf_range(5.4, 7.0) * sub_mul
		"T4": return rng.randf_range(7.2, 8.9) * sub_mul
		_: return rng.randf_range(3.6, 5.0) * sub_mul

## Picks MF1..MF6 morphology based on substrate, thickness tier, and MD state.
static func _pick_ground_morphology(sub: String, tier: String, md: String, rng: RandomNumberGenerator, forced_mf: String = "") -> String:
	if forced_mf != "":
		return forced_mf
	if tier == "T4" or md == "MD4":
		return "MF6" if rng.randf() < 0.68 else ("MF2" if sub == "D" else "MF4")
	var r := rng.randf()
	if sub == "D":
		# Soil: softer cushions, fibrous mats, spreading films, blooms
		if tier == "T1":
			return "MF5" if r < 0.58 else "MF1"
		elif tier == "T2":
			if r < 0.36: return "MF2"
			elif r < 0.68: return "MF3"
			elif r < 0.88: return "MF5"
			return "MF1"
		else:
			if r < 0.42: return "MF2"
			elif r < 0.76: return "MF3"
			return "MF6"
	else:
		# Basalt: fissure colonies, branching veins, fragmented films, localized cushions
		if tier == "T1":
			return "MF4" if r < 0.54 else "MF1"
		elif tier == "T2":
			if r < 0.40: return "MF4"
			elif r < 0.72: return "MF1"
			elif r < 0.88: return "MF5"
			return "MF3"
		else:
			if r < 0.38: return "MF4"
			elif r < 0.68: return "MF6"
			elif r < 0.86: return "MF3"
			return "MF2"

static func _pick_weighted_bg_type(sub: String, band: String, last_bg: String, md: String, rng: RandomNumberGenerator) -> String:
	var candidates: Array
	if band == ">3":
		if md == "MD4" or md == "MD3":
			candidates = [["BG2_asymmetric", 0.34], ["BG4_cascade", 0.28], ["BG1_branching", 0.24], ["BG3_fragmented", 0.14]]
		elif sub == "D":
			candidates = [["BG2_asymmetric", 0.38], ["BG1_branching", 0.30], ["BG3_fragmented", 0.20], ["BG4_cascade", 0.12]]
		else:
			candidates = [["BG3_fragmented", 0.40], ["BG1_branching", 0.32], ["BG2_asymmetric", 0.18], ["BG4_cascade", 0.10]]
	else:
		candidates = (
			[["BG2_asymmetric", 0.34], ["BG4_cascade", 0.28], ["BG1_branching", 0.22], ["BG3_fragmented", 0.16]]
			if sub == "D" else
			[["BG1_branching", 0.34], ["BG3_fragmented", 0.30], ["BG4_cascade", 0.20], ["BG2_asymmetric", 0.16]]
		)
	for _attempt in range(4):
		var r: float = rng.randf()
		var acc := 0.0
		var picked := str(candidates[0][0])
		for item in candidates:
			acc += float(item[1])
			if r <= acc:
				picked = str(item[0])
				break
		if picked != last_bg:
			return picked
	return str(candidates[0][0])

static func _apply_exposure_clustering(col: Dictionary, rng: RandomNumberGenerator) -> void:
	var exp_m: String = str(col.get("exposure_mode", "X2"))
	var emode: Dictionary = Assets.EXPOSURE_MODES.get(exp_m, Assets.EXPOSURE_MODES["X2"])
	var cl_str: float = float(emode["l2_cluster_strength"])
	var hab: String = str(col.get("habitat", "ground"))
	var l1: Dictionary = col["l1"]

	# Note: Stage C.2.2 preserves natural L1 aspect ratio instead of stretching L1 width here.
	var l2_group: Array = col.get("l2_group", [])
	if cl_str > 0.001 and l2_group.size() >= 2:
		var anchors: Array = []
		for o3 in col.get("l3_organisms", []):
			anchors.append(o3["pos"])
		if anchors.is_empty():
			var lp: Vector2 = l1["pos"]
			var off_dir: float = 1.0 if (int(col.get("id", 0)) % 2 == 0) else -1.0
			if hab == "ground" or hab == "ceiling":
				anchors.append(lp + Vector2(off_dir * 6.5, 0.0))
			else:
				anchors.append(lp + Vector2(0.0, off_dir * 6.5))
		for j in range(l2_group.size()):
			var o2: Dictionary = l2_group[j]
			var p2: Vector2 = o2["pos"]
			var best_a: Vector2 = anchors[0]
			var best_d: float = p2.distance_to(best_a)
			for a in anchors:
				var d: float = p2.distance_to(a)
				if d < best_d:
					best_d = d
					best_a = a
			var jitter: float = rng.randf_range(-2.2, 2.2)
			if hab == "ground" or hab == "ceiling":
				o2["pos"] = Vector2(lerpf(p2.x, best_a.x + jitter, cl_str), p2.y)
			elif hab == "left_wall" or hab == "right_wall":
				o2["pos"] = Vector2(p2.x, lerpf(p2.y, best_a.y + jitter, cl_str))
			else:
				o2["pos"] = p2.lerp(best_a + Vector2(jitter, jitter * 0.5), cl_str * 0.85)
			l2_group[j] = o2
		col["l2_group"] = l2_group

static func _sample_span_ecology(field: Dictionary, air_tiles: Array, sub: String, moisture: float = 0.0, richness: float = 0.0, forced_md: String = "") -> Dictionary:
	var best: Dictionary = {}
	var zone_rank := {"R0": 0, "R1": 1, "R2": 2, "R3": 3, "R4": 4}
	for at in air_tiles:
		if typeof(at) != TYPE_VECTOR2I:
			continue
		var s: Dictionary = Ecology.sample_air_tile(field, at, sub, moisture, richness, forced_md)
		if best.is_empty():
			best = s
		else:
			if float(s["raw_dist"]) < float(best["raw_dist"]):
				best["raw_dist"] = float(s["raw_dist"])
			if float(s.get("eff_dist", 99.0)) < float(best.get("eff_dist", 99.0)):
				best["eff_dist"] = float(s.get("eff_dist", 99.0))
				best["distance_band"] = str(s["distance_band"])
			var sz: String = str(s.get("eco_zone", "R4"))
			var bz: String = str(best.get("eco_zone", "R4"))
			if int(zone_rank.get(sz, 4)) < int(zone_rank.get(bz, 4)):
				best["eco_zone"] = sz
			if float(s["influence"]) > float(best["influence"]):
				best["influence"] = float(s["influence"])
				best["raw_influence"] = float(s["raw_influence"])
			for sid in s["sources"]:
				if not best["sources"].has(sid):
					best["sources"].append(sid)
			best["overlap_count"] = best["sources"].size()
			if float(s["microbial_field"]) > float(best["microbial_field"]):
				best["microbial_field"] = float(s["microbial_field"])
				best["microbial_dev"] = str(s["microbial_dev"])
	if not best.is_empty():
		var is_pa: bool = (str(best.get("eco_zone", "R4")) != "R4" and not best["sources"].is_empty())
		best["community_type"] = "plant_associated" if is_pa else "independent_microbial"
	return best

static func generate_for_world(sim, seed_val: int, opts: Dictionary = {}) -> ColonyData:
	Assets.ensure_ready()
	var data := ColonyData.new()
	data.world_seed = seed_val

	var forced_md: String = str(opts.get("force_md", ""))
	var forced_t: String = str(opts.get("force_thickness", ""))
	var forced_mf: String = str(opts.get("force_mf", ""))
	var forced_vc_tier: String = str(opts.get("force_veilcap_tier", ""))

	var surfaces: Dictionary = Habitat.detect_all_surfaces(sim)
	var eco_field: Dictionary = Ecology.compute_influence_field(sim, seed_val)
	var rng := RandomNumberGenerator.new()
	rng.seed = (seed_val * 5179 + 211) ^ 0x474D3334
	var l3_uid_counter := 1

	# 1. GROUND COLONIES (Aspect-preserved MF1-MF6 + T1-T4 + MD0-MD4 + Plant-Centered)
	for sp in surfaces["ground_spans"]:
		var sub: String = str(sp["sub"])
		var cells: Array = sp["cells"]
		var i := 0
		var last_species := ""
		while i < cells.size():
			var c: Dictionary = cells[i]
			if bool(c["restricted"]):
				i += 1
				continue
			var eco_c: Dictionary = Ecology.sample_air_tile(
				eco_field, c["air"], sub,
				float(c.get("moisture", 0.0)), float(c.get("richness", 0.0)), forced_md
			)
			var band_c: String = str(eco_c["distance_band"])
			var md_c: String = str(eco_c["microbial_dev"])

			var place_prob := 0.44
			match band_c:
				"0-1": place_prob = 0.94
				"1-2": place_prob = 0.80
				"2-3": place_prob = 0.64
				_:
					match md_c:
						"MD0": place_prob = 0.11
						"MD1": place_prob = 0.28
						"MD2": place_prob = 0.48
						"MD3": place_prob = 0.68
						"MD4": place_prob = 0.84
						_: place_prob = 0.42
			if rng.randf() > place_prob:
				i += 1
				continue

			var avail := 0
			while i + avail < cells.size() and avail < 3 and not bool(cells[i + avail]["restricted"]):
				var tp_chk: Vector2i = cells[i + avail]["pos"]
				if not sim.cells.has(tp_chk) or sim.cells.has(Vector2i(tp_chk.x, tp_chk.y - 1)):
					break
				avail += 1
			if avail == 0:
				i += 1
				continue

			var p: Vector2i = c["pos"]
			var span := 1
			var r: float = rng.randf()
			if band_c == "0-1" or band_c == "1-2":
				if avail >= 3 and r < (0.34 if band_c == "0-1" else 0.16):
					span = 3
				elif avail >= 2 and r < 0.76:
					span = 2
			elif band_c == "2-3":
				if avail >= 2 and r < 0.48:
					span = 2
			else:
				if avail >= 3 and md_c == "MD4" and r < 0.35:
					span = 3
				elif avail >= 2 and (md_c == "MD3" or md_c == "MD4") and r < 0.54:
					span = 2

			var sup_tiles: Array[Vector2i] = []
			var air_tiles: Array[Vector2i] = []
			for dx in range(span):
				var st := Vector2i(p.x + dx, p.y)
				sup_tiles.append(st)
				air_tiles.append(st + Vector2i.UP)

			var eco: Dictionary = _sample_span_ecology(
				eco_field, air_tiles, sub,
				float(c.get("moisture", 0.0)), float(c.get("richness", 0.0)), forced_md
			)
			var band: String = str(eco["distance_band"])
			var inf: float = float(eco["influence"])
			var md: String = str(eco["microbial_dev"])
			var overlap_bonus: float = 1.0 + 0.14 * minf(2.0, float(maxi(0, int(eco["overlap_count"]) - 1)))

			var tier := _pick_thickness_tier(band, md, sub, rng, forced_t)
			var mf_id := _pick_ground_morphology(sub, tier, md, rng, forced_mf)
			var mf_def: Dictionary = Assets.get_mf_def(mf_id)

			var arch := "EC1"
			var mc := "MC1"
			var l2_cnt := 0
			var l3_cnt := 0

			match band:
				"0-1":
					mc = "MC3" if (tier == "T3" or tier == "T4" or span >= 2) else "MC2"
					arch = "EC6" if span >= 3 else ("EC5" if mc == "MC3" else "EC4")
					l2_cnt = rng.randi_range(6, 9) if span == 1 else (rng.randi_range(9, 13) if span == 2 else rng.randi_range(12, 16))
					l3_cnt = rng.randi_range(1, 2) if span == 1 else rng.randi_range(2, 3)
				"1-2":
					mc = "MC3" if (inf > 0.52 and rng.randf() < 0.30) else "MC2"
					arch = "EC4" if (span >= 2 and rng.randf() < 0.45) else "EC3"
					l2_cnt = rng.randi_range(3, 5) if span == 1 else rng.randi_range(5, 8)
					l3_cnt = 1 if rng.randf() < (0.58 * overlap_bonus) else 0
					if span >= 2 and rng.randf() < 0.22:
						l3_cnt = mini(2, l3_cnt + 1)
				"2-3":
					mc = "MC2" if rng.randf() < 0.62 else "MC1"
					arch = "EC2" if rng.randf() < 0.55 else "EC1"
					l2_cnt = rng.randi_range(1, 2) if rng.randf() < 0.65 else 0
					if rng.randf() < 0.16:
						l3_cnt = 1
						arch = "EC3"
				_:
					mc = "MC3" if (md == "MD4" or (md == "MD3" and rng.randf() < 0.35)) else ("MC2" if (md == "MD2" or md == "MD3") else "MC1")
					l2_cnt = 1 if (md != "MD0" and rng.randf() < (0.24 if md == "MD4" else 0.15)) else 0
					arch = "EC2" if l2_cnt > 0 else "EC1"
					l3_cnt = 0

			if str(eco.get("eco_zone", "R4")) == "R4" or band == ">3":
				l3_cnt = 0
			if sub == "R":
				l2_cnt = maxi(0, int(round(float(l2_cnt) * 0.82)))
			if band == "0-1" or band == "1-2":
				l2_cnt = int(round(float(l2_cnt) * overlap_bonus))

			# Primary L1 asset: use MF1-MF6 illustrated library (fallback to legacy L1_G if needed)
			var use_mf := not mf_def.is_empty()
			var fid := "L1_%s" % mf_id if use_mf else "L1_G_%s_%s" % [sub, mc]
			var fdef: Dictionary = mf_def if use_mf else Assets.get_foundation_def(fid)
			if fdef.is_empty():
				i += 1
				continue

			var comm := _pick_regional_community(p, seed_val, sub)
			var l1_pal := str(Assets.REGIONAL_COMMUNITIES[comm]["l1"])
			var exp_mode := _pick_exposure_mode(band, rng)
			var center_x: float = (float(p.x) + float(span) * 0.5) * TILE_PX
			var base_y: float = float(p.y) * TILE_PX
			var span_px: float = float(span) * TILE_PX

			var ar: float = float(fdef.get("aspect_ratio", 3.5))
			var target_h := _tier_target_height(tier, sub, rng)
			var fitted := _aspect_fit_horizontal(ar, target_h, span_px * 0.96)
			var mat_w: float = float(fitted[0])
			var mat_h: float = float(fitted[1])
			# Allow organic slight extension onto upper geological edge (+1.4..+2.2px)
			var y_sink: float = 1.8 if (mf_id == "MF1" or mf_id == "MF4") else 1.5
			var est_units: int = (26 if tier == "T1" else (48 if tier == "T2" else (74 if tier == "T3" else 104))) * span

			# Build overlapping illustrated sub-patches for multi-tile spans & thicker T3/T4 communities
			var l1_patches: Array = []
			var patch_count := 0
			if span >= 2:
				patch_count = span
			elif tier == "T3" or tier == "T4":
				patch_count = 1 if tier == "T3" else 2

			var sec_pool := ["MF2", "MF3", "MF5", "MF1"] if sub == "D" else ["MF4", "MF1", "MF5", "MF3"]
			for pi in range(patch_count):
				var smf: String = str(sec_pool[rng.randi() % sec_pool.size()])
				var sdef: Dictionary = Assets.get_mf_def(smf)
				if sdef.is_empty():
					continue
				var sar: float = float(sdef.get("aspect_ratio", 3.5))
				var sh := target_h * rng.randf_range(0.68, 0.94)
				var sfit := _aspect_fit_horizontal(sar, sh, TILE_PX * 1.15)
				var px_off := rng.randf_range(-span_px * 0.34, span_px * 0.34)
				if span >= 2:
					var slot_t := (float(pi) + 0.5) / float(patch_count) - 0.5
					px_off = slot_t * span_px * 0.72 + rng.randf_range(-3.5, 3.5)
				l1_patches.append({
					"fid": "L1_%s" % smf,
					"nat_path": str(sdef["nat_path"]),
					"em_path": str(sdef["em_path"]),
					"pos": Vector2(center_x + px_off, base_y + rng.randf_range(1.2, 2.3)),
					"world_px": sfit,
					"anchor": sdef.get("anchor_norm", [0.5, 0.86]),
					"color_family": l1_pal,
					"flip_h": rng.randf() < 0.5,
				})

			var col := {
				"layer_group": "fg",
				"habitat": "ground",
				"substrate": sub,
				"archetype": arch,
				"exposure_mode": exp_mode,
				"mc_state": mc,
				"microbial_dev": md,
				"morphology": mf_id,
				"thickness_tier": tier,
				"community": comm,
				"distance_band": band,
				"eco_zone": str(eco.get("eco_zone", "R4")),
				"community_type": str(eco.get("community_type", "independent_microbial")),
				"nearest_plant_dist": snappedf(float(eco["raw_dist"]), 0.01),
				"plant_influence": snappedf(inf, 0.001),
				"influence_sources": eco["sources"].duplicate(),
				"eco_sources": eco["sources"].duplicate(),
				"eco_overlap_count": int(eco.get("overlap_count", 0)),
				"anchor_tile": p,
				"span": span,
				"support_tiles": sup_tiles,
				"occupied_air_tiles": air_tiles,
				"l1": {
					"fid": fid,
					"nat_path": str(fdef["nat_path"]),
					"em_path": str(fdef["em_path"]),
					"pos": Vector2(center_x, base_y + y_sink),
					"world_px": [mat_w, mat_h],
					"anchor": fdef.get("anchor_norm", [0.5, 0.88]),
					"color_family": l1_pal,
					"flip_h": rng.randf() < 0.5,
					"est_microbial_units": est_units,
				},
				"l1_patches": l1_patches,
				"l2_group": [],
				"l3_organisms": [],
			}

			var local_l2: Array = []
			for _si in range(rng.randi_range(2, 4)):
				local_l2.append(L2_GROUND_POOL[rng.randi() % L2_GROUND_POOL.size()])
			var half_w: float = maxf(mat_w, span_px * 0.86) * 0.44
			for k2 in range(l2_cnt):
				var lid: String = str(local_l2[k2 % local_l2.size()])
				var l2d: Dictionary = Assets.get_l2_def(lid)
				if l2d.is_empty():
					continue
				var t_norm: float = (float(k2) + 0.5) / maxf(1.0, float(l2_cnt))
				var px: float = clampf((center_x - half_w) + t_norm * (2.0 * half_w) + rng.randf_range(-2.2, 2.2), center_x - half_w, center_x + half_w)
				col["l2_group"].append({
					"id": lid,
					"nat_path": str(l2d["nat_path"]),
					"pos": Vector2(px, base_y + rng.randf_range(-0.4, 0.8)),
					"world_px": _norm_l2_size(l2d["world_px"], 6.0, rng.randf_range(0.86, 1.12)),
					"anchor": l2d["anchor"],
					"flip_h": rng.randf() < 0.5,
				})

			var pool: Array = GROUND_L3_SOIL if sub == "D" else GROUND_L3_BASALT
			var used_x: Array = []
			for _k3 in range(l3_cnt):
				var aid: String = str(pool[rng.randi() % pool.size()])
				if aid == last_species and pool.size() > 1:
					aid = str(pool[(pool.find(aid) + 1) % pool.size()])
				last_species = aid
				var a_def: Dictionary = Assets.get_l3_def(aid)
				if a_def.is_empty():
					continue
				var px: float = center_x + rng.randf_range(-half_w * 0.82, half_w * 0.82)
				for ux in used_x:
					if absf(px - float(ux)) < 7.5:
						px += 8.5 if px >= float(ux) else -8.5
				px = clampf(px, center_x - half_w * 0.9, center_x + half_w * 0.9)
				used_x.append(px)
				var pal3 := _pick_l3_color(comm, rng)
				var bsz3 := _norm_l3_size(a_def["target_world_scale_px"], 12.0 * rng.randf_range(0.90, 1.08), false)
				col["l3_organisms"].append({
					"uid": "L3_G_%d" % l3_uid_counter,
					"species_id": aid,
					"nat_path": str(a_def["nat_path"]),
					"em_path": str(a_def["em_path"]),
					"pos": Vector2(px, base_y + 0.6),
					"world_px": bsz3,
					"anchor": a_def["anchor_norm"],
					"color_family": pal3,
					"flip_h": rng.randf() < 0.5,
					"emission_strength": 1.08,
				})
				l3_uid_counter += 1

			_apply_exposure_clustering(col, rng)
			data.add_colony(col)
			i += span + (1 if (band == "0-1" or md == "MD4" or rng.randf() < 0.68) else 2)

	# 2. CEILING COLONIES (Aspect-preserved downward cushions & hanging filaments)
	for sp in surfaces["ceiling_spans"]:
		var sub: String = str(sp["sub"])
		var cells: Array = sp["cells"]
		var i := 0
		while i < cells.size():
			var c: Dictionary = cells[i]
			if bool(c["restricted"]):
				i += 1
				continue
			var eco_c: Dictionary = Ecology.sample_air_tile(
				eco_field, c["air"], sub,
				float(c.get("moisture", 0.0)), float(c.get("richness", 0.0)), forced_md
			)
			var band_c: String = str(eco_c["distance_band"])
			var md_c: String = str(eco_c["microbial_dev"])

			var place_prob := 0.36
			match band_c:
				"0-1": place_prob = 0.82
				"1-2": place_prob = 0.68
				"2-3": place_prob = 0.52
				_:
					match md_c:
						"MD0": place_prob = 0.09
						"MD1": place_prob = 0.24
						"MD2": place_prob = 0.42
						"MD3": place_prob = 0.58
						"MD4": place_prob = 0.76
						_: place_prob = 0.34
			if rng.randf() > place_prob:
				i += 1
				continue

			var avail := 0
			while i + avail < cells.size() and avail < 2 and not bool(cells[i + avail]["restricted"]):
				var tp_chk: Vector2i = cells[i + avail]["pos"]
				if not sim.cells.has(tp_chk) or sim.cells.has(Vector2i(tp_chk.x, tp_chk.y + 1)):
					break
				avail += 1
			if avail == 0:
				i += 1
				continue
			var p: Vector2i = c["pos"]
			var clr: int = Habitat.air_clearance_below(sim, p, 4)
			if clr <= 0:
				i += 1
				continue

			var span := 2 if (avail >= 2 and (band_c == "0-1" or band_c == "1-2" or md_c == "MD3" or md_c == "MD4")) else 1
			var sup_tiles: Array[Vector2i] = []
			var air_tiles: Array[Vector2i] = []
			for dx in range(span):
				var st := Vector2i(p.x + dx, p.y)
				sup_tiles.append(st)
				air_tiles.append(st + Vector2i.DOWN)

			var eco: Dictionary = _sample_span_ecology(
				eco_field, air_tiles, sub,
				float(c.get("moisture", 0.0)), float(c.get("richness", 0.0)), forced_md
			)
			var band: String = str(eco["distance_band"])
			var inf: float = float(eco["influence"])
			var md: String = str(eco["microbial_dev"])
			var tier := _pick_thickness_tier(band, md, sub, rng, forced_t)

			var mc := "MC1"
			var arch := "EC1"
			var l2_n := 0
			var n3 := 0
			match band:
				"0-1":
					mc = "MC3" if clr >= 3 else "MC2"
					arch = "EC4" if span == 2 else "EC3"
					l2_n = rng.randi_range(4, 6) if span == 2 else rng.randi_range(3, 4)
					n3 = 2 if (span == 2 and rng.randf() < 0.65) else 1
				"1-2":
					mc = "MC2" if span == 2 else "MC1"
					arch = "EC3"
					l2_n = rng.randi_range(2, 4) if span == 2 else rng.randi_range(1, 2)
					n3 = 1 if rng.randf() < 0.55 else 0
				"2-3":
					mc = "MC2" if rng.randf() < 0.5 else "MC1"
					arch = "EC2" if rng.randf() < 0.5 else "EC1"
					l2_n = 1 if rng.randf() < 0.55 else 0
					n3 = 1 if rng.randf() < 0.16 else 0
				_:
					mc = "MC3" if (md == "MD4" and clr >= 2) else ("MC2" if (md == "MD2" or md == "MD3") else "MC1")
					l2_n = 1 if (md != "MD0" and rng.randf() < 0.16) else 0
					arch = "EC2" if l2_n > 0 else "EC1"
					n3 = 0
			if str(eco.get("eco_zone", "R4")) == "R4" or band == ">3":
				n3 = 0

			# Ceiling foundations: preserve natural hanging aspect ratio (no 4.6x vertical crushing!)
			var fid := "L1_C_%s_%s" % [sub, mc]
			var fdef: Dictionary = Assets.get_foundation_def(fid)
			if fdef.is_empty():
				i += 1
				continue
			var rsz: Array = fdef.get("runtime_size", [512, 256])
			var c_ar: float = float(rsz[0]) / maxf(1.0, float(rsz[1]))

			var comm := _pick_regional_community(p, seed_val, sub)
			var l1_pal := str(Assets.REGIONAL_COMMUNITIES[comm]["l1"])
			var exp_mode := _pick_exposure_mode(band, rng)
			var center_x: float = (float(p.x) + float(span) * 0.5) * TILE_PX
			var ceil_y: float = float(p.y + 1) * TILE_PX
			var span_px: float = float(span) * TILE_PX

			# Natural hanging drop height (6.5..12.5px depending on tier & clearance), aspect-fitted
			var drop_h: float = clampf(_tier_target_height(tier, sub, rng) * 1.45, 5.2, minf(13.0, float(clr) * TILE_PX * 0.45))
			var mat_w: float = clampf(drop_h * c_ar * rng.randf_range(0.95, 1.15), 11.0, span_px * 0.96)
			var mat_h: float = drop_h

			# Add inverted MF3/MF2/MF5 cushion shoulder patches along ceiling for uneven hanging profile
			var l1_patches: Array = []
			var c_mf := "MF3" if sub == "D" else "MF4"
			var cmf_def: Dictionary = Assets.get_mf_def(c_mf)
			if not cmf_def.is_empty() and (span >= 2 or tier == "T3" or tier == "T4"):
				var car: float = float(cmf_def.get("aspect_ratio", 4.0))
				var ch: float = clampf(drop_h * 0.58, 3.2, 6.8)
				var cw: float = clampf(ch * car, 12.0, span_px * 0.92)
				l1_patches.append({
					"fid": "L1_%s" % c_mf,
					"nat_path": str(cmf_def["nat_path"]),
					"em_path": str(cmf_def["em_path"]),
					"pos": Vector2(center_x + rng.randf_range(-4.0, 4.0), ceil_y - 1.4),
					"world_px": [cw, ch],
					"anchor": [0.5, 0.14],
					"color_family": l1_pal,
					"flip_h": rng.randf() < 0.5,
					"flip_v": true,
				})

			var col := {
				"layer_group": "fg",
				"habitat": "ceiling",
				"substrate": sub,
				"archetype": arch,
				"exposure_mode": exp_mode,
				"mc_state": mc,
				"microbial_dev": md,
				"morphology": c_mf,
				"thickness_tier": tier,
				"community": comm,
				"distance_band": band,
				"eco_zone": str(eco.get("eco_zone", "R4")),
				"community_type": str(eco.get("community_type", "independent_microbial")),
				"nearest_plant_dist": snappedf(float(eco["raw_dist"]), 0.01),
				"plant_influence": snappedf(inf, 0.001),
				"influence_sources": eco["sources"].duplicate(),
				"eco_sources": eco["sources"].duplicate(),
				"eco_overlap_count": int(eco.get("overlap_count", 0)),
				"anchor_tile": p,
				"span": span,
				"support_tiles": sup_tiles,
				"occupied_air_tiles": air_tiles,
				"l1": {
					"fid": fid,
					"nat_path": str(fdef["nat_path"]),
					"em_path": str(fdef["em_path"]),
					"pos": Vector2(center_x, ceil_y - 1.4),
					"world_px": [mat_w, mat_h],
					"anchor": fdef.get("anchor_norm", [0.5, 0.06]),
					"color_family": l1_pal,
					"flip_h": rng.randf() < 0.5,
					"est_microbial_units": (28 if mc == "MC1" else (44 if mc == "MC2" else 64)) * span,
				},
				"l1_patches": l1_patches,
				"l2_group": [],
				"l3_organisms": [],
			}

			var l2d: Dictionary = Assets.get_l2_def("L2_C_DF")
			if not l2d.is_empty():
				for _k2 in range(l2_n):
					col["l2_group"].append({
						"id": "L2_C_DF",
						"nat_path": str(l2d["nat_path"]),
						"pos": Vector2(center_x + rng.randf_range(-span_px * 0.38, span_px * 0.38), ceil_y - 0.4),
						"world_px": _norm_l2_size(l2d["world_px"], 6.0, rng.randf_range(0.85, 1.10)),
						"anchor": l2d["anchor"],
						"flip_h": rng.randf() < 0.5,
					})

			if n3 > 0:
				var l3_cands: Array = (
					["MAT_CE02_M1_establishment", "MAT_CE02_M2_early_growth", "MAT_CE02_M3_developing"]
					if clr <= 2 else
					["CE01_hanging_veil_soil" if sub == "D" else "CE01_hanging_veil_basalt", "CE02_pendant_bloom_soil", "MAT_CE02_M3_developing", "MAT_CE02_M5_mature", "CE03_suspended_tendril_soil"]
				)
				for k3 in range(n3):
					var aid: String = str(l3_cands[rng.randi() % l3_cands.size()])
					var a_def: Dictionary = Assets.get_l3_def(aid)
					if a_def.is_empty():
						continue
					var is_ext: bool = (clr >= 3 and (aid.begins_with("CE03") or aid.begins_with("MAT_CE02_M5")))
					var bsz3 := _norm_l3_size(a_def["target_world_scale_px"], 12.0, is_ext)
					var max_allowed: float = maxf(10.0, float(clr) * TILE_PX - 12.0)
					if float(bsz3[1]) > max_allowed:
						var sf: float = max_allowed / float(bsz3[1])
						bsz3 = [float(bsz3[0]) * sf, float(bsz3[1]) * sf]
					var px: float = center_x + (float(k3) * 14.0 - 7.0 if n3 == 2 else rng.randf_range(-4.0, 4.0))
					col["l3_organisms"].append({
						"uid": "L3_C_%d" % l3_uid_counter,
						"species_id": aid,
						"nat_path": str(a_def["nat_path"]),
						"em_path": str(a_def["em_path"]),
						"pos": Vector2(px, ceil_y - 0.5),
						"world_px": bsz3,
						"anchor": a_def["anchor_norm"],
						"color_family": _pick_l3_color(comm, rng),
						"flip_h": rng.randf() < 0.5,
						"emission_strength": 1.08,
					})
					l3_uid_counter += 1

			_apply_exposure_clustering(col, rng)
			data.add_colony(col)
			i += span + rng.randi_range(1, 2)

	# 3. SIDE-WALL COLONIES (Aspect-preserved irregular vertical communities)
	for pair in [["left", "WL", surfaces["wall_left_spans"]], ["right", "WR", surfaces["wall_right_spans"]]]:
		var side: String = str(pair[0])
		var wcode: String = str(pair[1])
		for sp in pair[2]:
			var sub: String = str(sp["sub"])
			var cells: Array = sp["cells"]
			var i := 0
			while i < cells.size():
				if bool(cells[i]["restricted"]):
					i += 1
					continue
				var p: Vector2i = cells[i]["pos"]
				var air_p: Vector2i = p + (Vector2i.RIGHT if side == "left" else Vector2i.LEFT)
				var eco: Dictionary = Ecology.sample_air_tile(
					eco_field, air_p, sub,
					float(cells[i].get("moisture", 0.0)), float(cells[i].get("richness", 0.0)), forced_md
				)
				var band: String = str(eco["distance_band"])
				var inf: float = float(eco["influence"])
				var md: String = str(eco["microbial_dev"])

				var place_prob := 0.34
				match band:
					"0-1": place_prob = 0.80
					"1-2": place_prob = 0.64
					"2-3": place_prob = 0.48
					_:
						match md:
							"MD0": place_prob = 0.09
							"MD1": place_prob = 0.24
							"MD2": place_prob = 0.40
							"MD3": place_prob = 0.58
							"MD4": place_prob = 0.72
							_: place_prob = 0.32
				if rng.randf() > place_prob:
					i += 1
					continue

				var tier := _pick_thickness_tier(band, md, sub, rng, forced_t)
				var mc := "MC2"
				var arch := "EC1"
				var l2_n := 0
				var n3 := 0
				match band:
					"0-1":
						mc = "MC3"
						arch = "EC4"
						l2_n = rng.randi_range(3, 5)
						n3 = 1
					"1-2":
						mc = "MC3" if rng.randf() < 0.35 else "MC2"
						arch = "EC3"
						l2_n = rng.randi_range(2, 3)
						n3 = 1 if rng.randf() < 0.50 else 0
					"2-3":
						mc = "MC2" if rng.randf() < 0.6 else "MC1"
						arch = "EC2" if rng.randf() < 0.45 else "EC1"
						l2_n = 1 if rng.randf() < 0.48 else 0
						n3 = 1 if rng.randf() < 0.14 else 0
					_:
						mc = "MC3" if md == "MD4" else ("MC2" if (md == "MD2" or md == "MD3") else "MC1")
						l2_n = 1 if (md != "MD0" and rng.randf() < 0.14) else 0
						arch = "EC2" if l2_n > 0 else "EC1"
						n3 = 0
				if str(eco.get("eco_zone", "R4")) == "R4" or band == ">3":
					n3 = 0

				var fid := "L1_%s_%s_%s" % [wcode, sub, mc]
				var fdef: Dictionary = Assets.get_foundation_def(fid)
				if fdef.is_empty():
					fid = "L1_%s_%s_MC2" % [wcode, sub]
					fdef = Assets.get_foundation_def(fid)
					if fdef.is_empty():
						i += 1
						continue

				var comm := _pick_regional_community(p, seed_val, sub)
				var l1_pal := str(Assets.REGIONAL_COMMUNITIES[comm]["l1"])
				var exp_mode := _pick_exposure_mode(band, rng)
				var wx: float = float(p.x + 1) * TILE_PX if side == "left" else float(p.x) * TILE_PX
				var wy: float = (float(p.y) + 0.5) * TILE_PX

				# Preserve natural side-wall aspect ratio (no 3.5x horizontal squashing!)
				var rsz: Array = fdef.get("runtime_size", [300, 512])
				var w_ar: float = float(rsz[0]) / maxf(1.0, float(rsz[1]))
				var mat_h: float = rng.randf_range(13.0, 17.0) if tier == "T1" else (rng.randf_range(16.0, 21.0) if tier == "T2" else rng.randf_range(19.0, 24.0))
				var mat_w: float = clampf(mat_h * w_ar * rng.randf_range(0.76, 0.92), 5.2, 11.5)
				var x_sink: float = -1.6 if side == "left" else 1.6

				# Optional rotated MF1/MF4 crevice patch extending along vertical wall face
				var l1_patches: Array = []
				var w_mf := "MF4" if sub == "R" else "MF2"
				var wmf_def: Dictionary = Assets.get_mf_def(w_mf)
				if not wmf_def.is_empty() and (tier == "T3" or tier == "T4" or rng.randf() < 0.45):
					var p_h := clampf(_tier_target_height(tier, sub, rng) * 0.92, 3.2, 7.6)
					var p_w := clampf(p_h * float(wmf_def.get("aspect_ratio", 2.5)), 11.0, 22.0)
					l1_patches.append({
						"fid": "L1_%s" % w_mf,
						"nat_path": str(wmf_def["nat_path"]),
						"em_path": str(wmf_def["em_path"]),
						"pos": Vector2(wx + x_sink, wy + rng.randf_range(-4.0, 4.0)),
						"world_px": [p_w, p_h],
						"anchor": [0.5, 0.85],
						"color_family": l1_pal,
						"flip_h": rng.randf() < 0.5,
						"rot_deg": 90.0 if side == "left" else -90.0,
					})

				var col := {
					"layer_group": "fg",
					"habitat": side + "_wall",
					"substrate": sub,
					"archetype": arch,
					"exposure_mode": exp_mode,
					"mc_state": mc,
					"microbial_dev": md,
					"morphology": w_mf,
					"thickness_tier": tier,
					"community": comm,
					"distance_band": band,
					"eco_zone": str(eco.get("eco_zone", "R4")),
					"community_type": str(eco.get("community_type", "independent_microbial")),
					"nearest_plant_dist": snappedf(float(eco["raw_dist"]), 0.01),
					"plant_influence": snappedf(inf, 0.001),
					"influence_sources": eco["sources"].duplicate(),
					"eco_sources": eco["sources"].duplicate(),
					"eco_overlap_count": int(eco.get("overlap_count", 0)),
					"anchor_tile": p,
					"span": 1,
					"support_tiles": [p],
					"occupied_air_tiles": [air_p],
					"l1": {
						"fid": fid,
						"nat_path": str(fdef["nat_path"]),
						"em_path": str(fdef["em_path"]),
						"pos": Vector2(wx + x_sink, wy),
						"world_px": [mat_w, mat_h],
						"anchor": [0.12 if side == "left" else 0.88, 0.5],
						"color_family": l1_pal,
						"flip_h": false,
						"est_microbial_units": 28 if tier == "T1" else (42 if tier == "T2" else 60),
					},
					"l1_patches": l1_patches,
					"l2_group": [],
					"l3_organisms": [],
				}

				var l2d: Dictionary = Assets.get_l2_def("L2_W_CT")
				if not l2d.is_empty():
					for _k2 in range(l2_n):
						col["l2_group"].append({
							"id": "L2_W_CT",
							"nat_path": str(l2d["nat_path"]),
							"pos": Vector2(wx, wy + rng.randf_range(-7.5, 7.5)),
							"world_px": _norm_l2_size(l2d["world_px"], 6.0, rng.randf_range(0.85, 1.08)),
							"anchor": [0.08 if side == "left" else 0.92, 0.5],
							"flip_h": side == "right",
						})

				if n3 > 0:
					var w_pool: Array = (
						["WS01_left_wall_soil" if sub == "D" else "WS01_left_wall_basalt", "WS02_left_wall_soil", "WS03_left_wall_soil"]
						if side == "left" else
						["WS01_right_wall_soil", "WS02_right_wall_soil", "WS03_right_wall_soil"]
					)
					var aid: String = str(w_pool[rng.randi() % w_pool.size()])
					var a_def: Dictionary = Assets.get_l3_def(aid)
					if not a_def.is_empty():
						col["l3_organisms"].append({
							"uid": "L3_W_%d" % l3_uid_counter,
							"species_id": aid,
							"nat_path": str(a_def["nat_path"]),
							"em_path": str(a_def["em_path"]),
							"pos": Vector2(wx, wy),
							"world_px": _norm_l3_size(a_def["target_world_scale_px"], 12.0, false),
							"anchor": a_def["anchor_norm"],
							"color_family": _pick_l3_color(comm, rng),
							"flip_h": false,
							"emission_strength": 1.08,
						})
						l3_uid_counter += 1

				_apply_exposure_clustering(col, rng)
				data.add_colony(col)
				i += rng.randi_range(2, 3)

	# 4. BACKGROUND-WALL COLONIES (3 structurally distinct illustrated silhouettes per BG1-BG4 + satellites)
	var bg_map: Dictionary = surfaces["bg_cells"]
	var used_bg: Dictionary = {}
	var bg_keys: Array = bg_map.keys()
	bg_keys.sort()
	var last_bg_type := ""
	var last_bg_variant := ""
	for p in bg_keys:
		if used_bg.has(p):
			continue
		var bg_tiles_chk: Array[Vector2i] = [p, p + Vector2i(1, 0), p + Vector2i(0, 1), p + Vector2i(1, 1)]
		var ok := true
		for np in bg_tiles_chk:
			if not bg_map.has(np) or used_bg.has(np):
				ok = false
				break
		if not ok:
			continue

		var sub: String = str(bg_map[p]["sub"])
		var eco: Dictionary = _sample_span_ecology(eco_field, bg_tiles_chk, sub, 0.0, 0.0, forced_md)
		var band: String = str(eco["distance_band"])
		var inf: float = float(eco["influence"])
		var md: String = str(eco["microbial_dev"])

		var place_prob := 0.16
		match band:
			"0-1": place_prob = 0.56
			"1-2": place_prob = 0.40
			"2-3": place_prob = 0.28
			_:
				match md:
					"MD0": place_prob = 0.04
					"MD1": place_prob = 0.12
					"MD2": place_prob = 0.22
					"MD3": place_prob = 0.34
					"MD4": place_prob = 0.46
					_: place_prob = 0.16
		if rng.randf() > place_prob:
			continue

		for dy in range(-1, 3):
			for dx in range(-1, 3):
				used_bg[Vector2i(p.x + dx, p.y + dy)] = true

		var comm := _pick_regional_community(p, seed_val, sub)
		var l1_pal := str(Assets.REGIONAL_COMMUNITIES[comm]["l1"])
		var exp_mode := _pick_exposure_mode(band, rng)
		var bg_t := _pick_weighted_bg_type(sub, band, last_bg_type, md, rng)
		last_bg_type = bg_t
		var bg_prefix := bg_t.split("_")[0] # BG1..BG4
		var variants: Array = Assets.get_bg_family_variants(bg_prefix, sub)
		if variants.is_empty():
			continue
		# Favor new non-repetitive v2/v3 silhouettes strongly (75%) while keeping v1 in rotation
		var bg_def: Dictionary = variants[0]
		if variants.size() >= 3:
			var r_v := rng.randf()
			var v_idx := 1 if r_v < 0.38 else (2 if r_v < 0.76 else 0)
			if str(variants[v_idx].get("id", "")) == last_bg_variant:
				v_idx = (v_idx + 1) % variants.size()
			bg_def = variants[v_idx]
		last_bg_variant = str(bg_def.get("id", bg_prefix))

		var wp := Vector2((float(p.x) + 1.0) * TILE_PX + rng.randf_range(-4.0, 4.0), (float(p.y) + 1.0) * TILE_PX + rng.randf_range(-4.0, 4.0))
		var tier := _pick_thickness_tier(band, md, sub, rng, forced_t)
		var mc := "MC1"
		var l2_n := 0
		var has_l3 := false
		match band:
			"0-1":
				mc = "MC3" if rng.randf() < 0.65 else "MC2"
				l2_n = rng.randi_range(2, 4)
				has_l3 = true
			"1-2":
				mc = "MC2" if rng.randf() < 0.72 else "MC1"
				l2_n = rng.randi_range(1, 2)
				has_l3 = rng.randf() < 0.50
			"2-3":
				mc = "MC1" if rng.randf() < 0.60 else "MC2"
				l2_n = 1 if rng.randf() < 0.35 else 0
				has_l3 = rng.randf() < 0.14
			_:
				mc = "MC3" if md == "MD4" else ("MC2" if (md == "MD2" or md == "MD3") else "MC1")
				l2_n = 1 if (md != "MD0" and rng.randf() < 0.12) else 0
				has_l3 = false
		if str(eco.get("eco_zone", "R4")) == "R4" or band == ">3":
			has_l3 = false

		# Aspect-preserved BG sizing scaled by MD state & organic variation
		var bg_ar: float = float(bg_def.get("aspect_ratio", 1.0))
		var md_scale := 0.78 if md == "MD1" else (1.0 if md == "MD2" else (1.16 if md == "MD3" else (1.30 if md == "MD4" else 0.70)))
		var max_dim: float = rng.randf_range(30.0, 42.0) * md_scale
		var w_base: float = max_dim if bg_ar >= 1.0 else max_dim * bg_ar
		var h_base: float = max_dim / bg_ar if bg_ar >= 1.0 else max_dim

		# Optional satellite microbial patch for asymmetric organic breakup
		var l1_patches: Array = []
		if (md == "MD3" or md == "MD4" or rng.randf() < 0.38):
			var sat_mf := "MF1" if sub == "D" else "MF4"
			var sat_def: Dictionary = Assets.get_mf_def(sat_mf)
			if not sat_def.is_empty():
				var sang := rng.randf_range(0.0, TAU)
				var sdist := rng.randf_range(12.0, 20.0)
				var sar := float(sat_def.get("aspect_ratio", 1.9))
				var sw := rng.randf_range(12.0, 18.0)
				l1_patches.append({
					"fid": "L1_%s_sat" % sat_mf,
					"nat_path": str(sat_def["nat_path"]),
					"em_path": str(sat_def["em_path"]),
					"pos": wp + Vector2(cos(sang) * sdist, sin(sang) * sdist),
					"world_px": [sw, sw / maxf(0.6, sar)],
					"anchor": [0.5, 0.5],
					"color_family": l1_pal,
					"flip_h": rng.randf() < 0.5,
					"rot_deg": rng.randf_range(-28.0, 28.0),
				})

		var col := {
			"layer_group": "bg",
			"habitat": "background_wall",
			"substrate": sub,
			"archetype": "EC3" if has_l3 else ("EC2" if l2_n > 0 else "EC1"),
			"exposure_mode": exp_mode,
			"mc_state": mc,
			"microbial_dev": md,
			"morphology": "MF1" if bg_prefix == "BG1" else ("MF5" if bg_prefix == "BG2" else ("MF4" if bg_prefix == "BG3" else "MF3")),
			"thickness_tier": tier,
			"community": comm,
			"distance_band": band,
			"eco_zone": str(eco.get("eco_zone", "R4")),
			"community_type": str(eco.get("community_type", "independent_microbial")),
			"nearest_plant_dist": snappedf(float(eco["raw_dist"]), 0.01),
			"plant_influence": snappedf(inf, 0.001),
			"influence_sources": eco["sources"].duplicate(),
			"eco_sources": eco["sources"].duplicate(),
			"eco_overlap_count": int(eco.get("overlap_count", 0)),
			"anchor_tile": p,
			"span": 2,
			"support_tiles": bg_tiles_chk,
			"occupied_air_tiles": bg_tiles_chk,
			"l1": {
				"fid": str(bg_def.get("id", bg_prefix)),
				"bg_structure_type": bg_t,
				"nat_path": str(bg_def["nat_path"]),
				"em_path": str(bg_def["em_path"]),
				"pos": wp,
				"world_px": [w_base, h_base],
				"anchor": [0.5, 0.5],
				"color_family": l1_pal,
				"flip_h": rng.randf() < 0.5,
				"est_microbial_units": 36 if mc == "MC1" else (52 if mc == "MC2" else 72),
			},
			"l1_patches": l1_patches,
			"l2_group": [],
			"l3_organisms": [],
		}

		if l2_n > 0:
			var l2d: Dictionary = Assets.get_l2_def("L2_W_CT")
			if not l2d.is_empty():
				for _k2 in range(l2_n):
					var ang: float = rng.randf_range(0.0, TAU)
					var rad: float = rng.randf_range(5.0, 11.0)
					col["l2_group"].append({
						"id": "L2_W_CT",
						"nat_path": str(l2d["nat_path"]),
						"pos": wp + Vector2(cos(ang) * rad, sin(ang) * rad),
						"world_px": [6.0, 6.0],
						"anchor": [0.5, 0.5],
						"flip_h": rng.randf() < 0.5,
					})

		if has_l3:
			var pal3 := _pick_l3_color(comm, rng)
			var l3_off := Vector2(rng.randf_range(-5.5, 5.5), rng.randf_range(-4.5, 4.5))
			if sub == "D":
				var aid: String = str(BG_SOIL_L3[rng.randi() % BG_SOIL_L3.size()])
				var a_def: Dictionary = Assets.get_l3_def(aid)
				if not a_def.is_empty():
					col["l3_organisms"].append({
						"uid": "L3_BG_%d" % l3_uid_counter,
						"species_id": aid,
						"nat_path": str(a_def["nat_path"]),
						"em_path": str(a_def["em_path"]),
						"pos": wp + l3_off,
						"world_px": _norm_l3_size(a_def["target_world_scale_px"], 12.0, false),
						"anchor": a_def["anchor_norm"],
						"color_family": pal3,
						"flip_h": false,
						"emission_strength": 1.08,
					})
					l3_uid_counter += 1
			else:
				var aid: String = str(BG_BASALT_L3[rng.randi() % BG_BASALT_L3.size()])
				var b_def: Dictionary = Assets.get_l3_def(aid)
				if not b_def.is_empty():
					col["l3_organisms"].append({
						"uid": "L3_BG_%d" % l3_uid_counter,
						"species_id": aid,
						"nat_path": str(b_def["nat_path"]),
						"em_path": str(b_def["em_path"]),
						"pos": wp + l3_off,
						"world_px": [12.0, 12.0],
						"anchor": b_def["anchor_norm"],
						"color_family": pal3,
						"flip_h": false,
						"emission_strength": 1.08,
					})
					l3_uid_counter += 1

		_apply_exposure_clustering(col, rng)
		data.add_colony(col)

	# 5. DEDICATED VEILCAP V2 (1x2) ROOT MICROBIAL INTEGRATION SYSTEM (R0 Root Contact, V0-V4)
	# Veilcap V2 source artwork remains 100% untouched & strictly non-emissive.
	# Independent L1 microbial communities establish around V2's compact 1x2 geological roots,
	# root-web crevices, adjacent substrate, and sheltered lower-stem grooves (never covering whole stem
	# and never enlarging the root into a biological bed).
	const V2_ROOT_X_OFFSET := {
		"V2-A": -4.2,
		"V2-B": -5.4,
		"V2-C": -2.8,
		"V2-D": -4.4,
	}
	var vm_uid := 1
	for vc in sim.veilcaps:
		if not (vc is Dictionary) or not vc.has("pos"):
			continue
		var vp: Vector2i = vc["pos"]
		var sup_tile := vp + Vector2i(0, 1)
		var sub := "D"
		if sim.cells.has(sup_tile):
			var s_cls := Habitat.classify_fg_material(sim, int(sim.cells[sup_tile]))
			if s_cls != "":
				sub = s_cls

		var eco_v: Dictionary = Ecology.sample_air_tile(eco_field, vp, sub, 0.0, 0.0, forced_md)
		var md_v: String = str(eco_v["microbial_dev"])
		var vc_tier := forced_vc_tier
		if vc_tier == "":
			var rv := rng.randf()
			if md_v == "MD0" and rv < 0.35:
				vc_tier = "V0"
			elif rv < 0.22:
				vc_tier = "V1"
			elif rv < 0.58:
				vc_tier = "V2"
			elif rv < 0.85:
				vc_tier = "V3"
			else:
				vc_tier = "V4"

		if vc_tier == "V0":
			continue

		var vid: int = int(vc.get("id", vm_uid))
		var variant_id: String = str(vc.get("variant", "V2-A"))
		var facing: int = -1 if int(vc.get("facing", 1)) < 0 else 1
		var comm := _pick_regional_community(vp, seed_val, sub)
		var pal := str(Assets.REGIONAL_COMMUNITIES[comm]["l1"])
		var root_off_x: float = float(V2_ROOT_X_OFFSET.get(variant_id, -4.2)) * float(facing)
		var base_x: float = (float(vp.x) + 0.5) * TILE_PX + root_off_x
		var base_y: float = float(vp.y + 1) * TILE_PX
		var sup_list := [sup_tile]

		var root_v2: Dictionary = Assets.get_veilcap_microbe_def("veilcap_root_v2")
		var mf2_def: Dictionary = Assets.get_mf_def("MF2")
		var mf3_def: Dictionary = Assets.get_mf_def("MF3")
		var mf5_def: Dictionary = Assets.get_mf_def("MF5")
		var crev_v2: Dictionary = Assets.get_veilcap_microbe_def("veilcap_crevice_v2")

		# V1: Localized root microbial growth beneath one compact V2 root crevice
		if vc_tier == "V1":
			var d1: Dictionary = mf2_def if not mf2_def.is_empty() else root_v2
			if not d1.is_empty():
				var ar1 := float(d1.get("aspect_ratio", 4.3))
				var h1 := rng.randf_range(3.2, 4.4)
				var w1 := clampf(h1 * ar1, 12.0, 18.0)
				data.veilcap_microbes.append({
					"uid": "VM_%d" % vm_uid, "veilcap_id": vid, "tile": vp, "support_tiles": sup_list,
					"tier": vc_tier, "layer": "L1", "variant": "root_v2_localized", "z_index": 1,
					"nat_path": str(d1["nat_path"]), "em_path": str(d1["em_path"]),
					"pos": Vector2(base_x + float(facing) * rng.randf_range(-1.5, 2.5), base_y + 1.2),
					"world_px": [w1, h1], "anchor": [0.5, 0.85], "color_family": pal, "flip_h": facing < 0,
				})
				vm_uid += 1

		# V2, V3, V4: Compact root-wrapping microbial attachment around 1x2 V2 roots (never a biological bed)
		if vc_tier == "V2" or vc_tier == "V3" or vc_tier == "V4":
			var r_def: Dictionary = root_v2 if not root_v2.is_empty() else mf3_def
			if not r_def.is_empty():
				var ar_r := float(r_def.get("aspect_ratio", 4.38))
				var h_r := rng.randf_range(4.4, 5.6) if vc_tier == "V2" else (rng.randf_range(5.0, 6.2) if vc_tier == "V3" else rng.randf_range(5.6, 6.8))
				var w_r := clampf(h_r * ar_r, 16.0, 24.0)
				data.veilcap_microbes.append({
					"uid": "VM_%d" % vm_uid, "veilcap_id": vid, "tile": vp, "support_tiles": sup_list,
					"tier": vc_tier, "layer": "L1", "variant": "veilcap_v2_root_mat", "z_index": 1,
					"nat_path": str(r_def["nat_path"]), "em_path": str(r_def["em_path"]),
					"pos": Vector2(base_x + rng.randf_range(-1.2, 1.2), base_y + 1.3),
					"world_px": [w_r, h_r], "anchor": [0.5, 0.82], "color_family": pal, "flip_h": rng.randf() < 0.5,
				})
				vm_uid += 1

			# Secondary outer root webbing patch (V3/V4)
			if (vc_tier == "V3" or vc_tier == "V4") and not mf5_def.is_empty():
				var side_s := float(facing)
				var h_s := rng.randf_range(3.4, 4.6)
				var w_s := clampf(h_s * float(mf5_def.get("aspect_ratio", 3.7)), 12.0, 17.0)
				data.veilcap_microbes.append({
					"uid": "VM_%d" % vm_uid, "veilcap_id": vid, "tile": vp, "support_tiles": sup_list,
					"tier": vc_tier, "layer": "L1", "variant": "root_v2_outer_webbing", "z_index": 1,
					"nat_path": str(mf5_def["nat_path"]), "em_path": str(mf5_def["em_path"]),
					"pos": Vector2(base_x + side_s * rng.randf_range(5.5, 8.5), base_y + 1.4),
					"world_px": [w_s, h_s], "anchor": [0.5, 0.82], "color_family": pal, "flip_h": side_s < 0,
				})
				vm_uid += 1

			# Sheltered lower-stem groove sparse microbial colonization (V3/V4; never covers whole slender stem)
			if (vc_tier == "V3" or vc_tier == "V4") and not crev_v2.is_empty():
				var h_c := rng.randf_range(6.8, 8.8)
				var w_c := h_c * float(crev_v2.get("aspect_ratio", 0.41))
				data.veilcap_microbes.append({
					"uid": "VM_%d" % vm_uid, "veilcap_id": vid, "tile": vp, "support_tiles": sup_list,
					"tier": vc_tier, "layer": "L1", "variant": "veilcap_v2_stem_groove", "z_index": 2,
					"nat_path": str(crev_v2["nat_path"]), "em_path": str(crev_v2["em_path"]),
					"pos": Vector2(base_x + float(facing) * 0.6, base_y - 6.8),
					"world_px": [w_c, h_c], "anchor": [0.5, 0.5], "color_family": pal, "flip_h": facing < 0,
				})
				vm_uid += 1

			# Compact flanking L2 supporting organisms near V2 root branches
			var l2_root_n := 1 if vc_tier == "V2" else (2 if vc_tier == "V3" else 3)
			var flank_xs := [-8.5, 9.0, -5.5, 11.5]
			for rk in range(l2_root_n):
				var lid: String = str(L2_GROUND_POOL[rng.randi() % L2_GROUND_POOL.size()])
				var l2d: Dictionary = Assets.get_l2_def(lid)
				if l2d.is_empty():
					continue
				var fx_off: float = float(flank_xs[rk % flank_xs.size()]) + rng.randf_range(-1.2, 1.2)
				data.veilcap_microbes.append({
					"uid": "VM_L2_%d" % vm_uid, "veilcap_id": vid, "tile": vp, "support_tiles": sup_list,
					"tier": vc_tier, "layer": "L2", "variant": lid, "z_index": 2,
					"nat_path": str(l2d["nat_path"]),
					"pos": Vector2(base_x + fx_off, base_y + rng.randf_range(-0.3, 0.6)),
					"world_px": _norm_l2_size(l2d["world_px"], 5.6, rng.randf_range(0.82, 1.04)),
					"anchor": l2d["anchor"], "flip_h": rng.randf() < 0.5,
				})
				vm_uid += 1

	# 6. FUTURE 1x1 STATIONARY FLORA ROOT INTEGRATION HOOK (inactive in normal production unless sim.stationary_flora populated)
	if "stationary_flora" in sim and sim.stationary_flora is Array:
		var mf2_1x1: Dictionary = Assets.get_mf_def("MF2")
		for fl in sim.stationary_flora:
			if not (fl is Dictionary) or not fl.has("pos"):
				continue
			var fp: Vector2i = fl["pos"]
			var f_cx := (float(fp.x) + 0.5) * TILE_PX
			var f_by := float(fp.y + 1) * TILE_PX
			var comm := _pick_regional_community(fp, seed_val, "D")
			var pal := str(Assets.REGIONAL_COMMUNITIES[comm]["l1"])
			if not mf2_1x1.is_empty():
				var h1 := 5.4
				var w1 := clampf(h1 * float(mf2_1x1.get("aspect_ratio", 4.7)), 18.0, 24.0)
				data.veilcap_microbes.append({
					"uid": "VM_1X1_%d" % vm_uid, "veilcap_id": -1, "tile": fp, "support_tiles": [fp + Vector2i(0, 1)],
					"tier": "V2", "layer": "L1", "variant": "flora_1x1_root", "z_index": 1,
					"nat_path": str(mf2_1x1["nat_path"]), "em_path": str(mf2_1x1["em_path"]),
					"pos": Vector2(f_cx, f_by + 1.4),
					"world_px": [w1, h1], "anchor": [0.5, 0.86], "color_family": pal, "flip_h": rng.randf() < 0.5,
				})
				vm_uid += 1

	data.veilcap_microbes_dirty = true
	return data
