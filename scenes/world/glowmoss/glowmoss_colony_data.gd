extends RefCounted
class_name GlowmossColonyData

## Glowmoss V3.4 — Logical Colony Architecture & Persistence Store
## Strictly decoupled from visual rendering (Node2D / Sprite2D).
## Represents:
##   - L1 microbial foundations as collective colony structures
##   - L2 supporting organisms as grouped colony components
##   - L3 distinct luminous organisms as individually identifiable records
##   - Sparse independent Veilcap microbial colonization overlays
##   - Lightweight Stage D environmental lighting metadata query interface (NO lux simulation)

const SCHEMA_VERSION := 1

var world_seed: int = 0
var next_colony_id: int = 1
var colonies: Dictionary = {} # int id -> Dictionary
var veilcap_microbes: Array = [] # Array[Dictionary]

# Spatial lookup: Vector2i tile -> Array[int] colony_ids (covers both support_tiles and occupied_air_tiles)
var _tile_index: Dictionary = {}

# Incremental rendering change queues (cleared by renderer after syncing)
var dirty_colony_ids: Dictionary = {} # int id -> true
var removed_colony_ids: Dictionary = {} # int id -> true
var veilcap_microbes_dirty: bool = false
var data_revision: int = 0

func clear() -> void:
	colonies.clear()
	veilcap_microbes.clear()
	_tile_index.clear()
	dirty_colony_ids.clear()
	removed_colony_ids.clear()
	veilcap_microbes_dirty = true
	next_colony_id = 1
	data_revision += 1

func add_colony(col: Dictionary) -> int:
	var cid: int = int(col.get("id", 0))
	if cid <= 0:
		cid = next_colony_id
		next_colony_id += 1
		col["id"] = cid
	else:
		next_colony_id = maxi(next_colony_id, cid + 1)
	colonies[cid] = col
	_index_colony(cid, col)
	dirty_colony_ids[cid] = true
	removed_colony_ids.erase(cid)
	data_revision += 1
	return cid

func update_colony(cid: int, col: Dictionary) -> void:
	if colonies.has(cid):
		_unindex_colony(cid, colonies[cid])
	col["id"] = cid
	colonies[cid] = col
	_index_colony(cid, col)
	dirty_colony_ids[cid] = true
	removed_colony_ids.erase(cid)
	data_revision += 1

func remove_colony(cid: int) -> void:
	if not colonies.has(cid):
		return
	_unindex_colony(cid, colonies[cid])
	colonies.erase(cid)
	dirty_colony_ids.erase(cid)
	removed_colony_ids[cid] = true
	data_revision += 1

func get_colonies_at_tile(tile: Vector2i) -> Array[int]:
	var out: Array[int] = []
	if _tile_index.has(tile):
		for cid in _tile_index[tile]:
			out.append(int(cid))
	return out

func get_colonies_near_tiles(tiles: Array) -> Array[int]:
	var seen: Dictionary = {}
	var out: Array[int] = []
	for t in tiles:
		if typeof(t) != TYPE_VECTOR2I:
			continue
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var np := Vector2i(t.x + dx, t.y + dy)
				if _tile_index.has(np):
					for cid in _tile_index[np]:
						var icid := int(cid)
						if not seen.has(icid):
							seen[icid] = true
							out.append(icid)
	return out

func _index_colony(cid: int, col: Dictionary) -> void:
	var touched: Dictionary = {}
	for t in col.get("support_tiles", []):
		if typeof(t) == TYPE_VECTOR2I:
			touched[t] = true
	for t in col.get("occupied_air_tiles", []):
		if typeof(t) == TYPE_VECTOR2I:
			touched[t] = true
	for t in touched.keys():
		if not _tile_index.has(t):
			_tile_index[t] = []
		var arr: Array = _tile_index[t]
		if not arr.has(cid):
			arr.append(cid)

func _unindex_colony(cid: int, col: Dictionary) -> void:
	var touched: Dictionary = {}
	for t in col.get("support_tiles", []):
		if typeof(t) == TYPE_VECTOR2I:
			touched[t] = true
	for t in col.get("occupied_air_tiles", []):
		if typeof(t) == TYPE_VECTOR2I:
			touched[t] = true
	for t in touched.keys():
		if _tile_index.has(t):
			var arr: Array = _tile_index[t]
			arr.erase(cid)
			if arr.is_empty():
				_tile_index.erase(t)

func rebuild_index() -> void:
	_tile_index.clear()
	for cid in colonies.keys():
		_index_colony(int(cid), colonies[cid])

func consume_render_changes() -> Dictionary:
	var out := {
		"dirty": dirty_colony_ids.keys(),
		"removed": removed_colony_ids.keys(),
		"veilcap_dirty": veilcap_microbes_dirty,
	}
	dirty_colony_ids.clear()
	removed_colony_ids.clear()
	veilcap_microbes_dirty = false
	return out

func on_veilcap_removed(vid: int, _root_pos: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	## Stage C.2.3 Plant Removal Handler:
	## - Removes plant-specific root/stem microbial overlays for this Veilcap.
	## - Removes obsolete plant anchor references from surrounding colonies.
	## - Preserves independent microbial foundations and surviving neighboring plant associations.
	var anchor_key := "veilcap_%d" % vid
	var removed_vm: int = 0
	var kept_vm: Array = []
	for vm in veilcap_microbes:
		if int(vm.get("veilcap_id", -1)) == vid:
			removed_vm += 1
		else:
			kept_vm.append(vm)
	veilcap_microbes = kept_vm
	if removed_vm > 0:
		veilcap_microbes_dirty = true

	var updated_colonies: int = 0
	var orphaned_colonies: int = 0
	for cid in colonies.keys():
		var col: Dictionary = colonies[cid]
		var srcs: Array = col.get("eco_sources", [])
		if srcs.has(anchor_key):
			var new_srcs: Array = []
			for s in srcs:
				if str(s) != anchor_key:
					new_srcs.append(s)
			col["eco_sources"] = new_srcs
			col["eco_overlap_count"] = new_srcs.size()
			updated_colonies += 1
			if new_srcs.is_empty():
				col["anchor_removed"] = true
				col["surviving_undergrowth"] = true
				orphaned_colonies += 1
			dirty_colony_ids[cid] = true
	data_revision += 1
	return {
		"removed_veilcap_microbes": removed_vm,
		"updated_colonies": updated_colonies,
		"orphaned_colonies": orphaned_colonies,
	}

# =====================================================================
# Stage D Preparation: Lightweight Biological Emitter Metadata Interface
# (NO lux propagation, attenuation, occlusion, or PointLight2D simulation)
# =====================================================================

func get_biological_emitters() -> Array[Dictionary]:
	var emitters: Array[Dictionary] = []
	for cid in colonies.keys():
		var col: Dictionary = colonies[cid]
		var hab: String = str(col.get("habitat", ""))
		var sub: String = str(col.get("substrate", ""))
		var tiles: Array = col.get("occupied_air_tiles", [])
		var comm_type: String = str(col.get("community_type", "independent_microbial"))
		var eco_zone: String = str(col.get("eco_zone", "R4"))
		var l1: Dictionary = col.get("l1", {})
		if not l1.is_empty():
			emitters.append({
				"emitter_id": "L1_%d" % int(cid),
				"colony_id": int(cid),
				"category": "L1_plant_associated_microbial" if comm_type == "plant_associated" else "L1_independent_microbial",
				"community_type": comm_type,
				"eco_zone": eco_zone,
				"species_or_type": str(l1.get("fid", l1.get("bg_structure_type", "L1"))),
				"world_pos": l1.get("pos", Vector2.ZERO),
				"tiles": tiles,
				"color_family": str(l1.get("color_family", "P2")),
				"active": true,
				"habitat": hab,
				"substrate": sub,
			})
		for o3 in col.get("l3_organisms", []):
			if o3 is Dictionary:
				emitters.append({
					"emitter_id": str(o3.get("uid", "L3_%d" % int(cid))),
					"colony_id": int(cid),
					"category": "L3_distinct_organism",
					"community_type": comm_type,
					"eco_zone": eco_zone,
					"species_or_type": str(o3.get("species_id", "")),
					"world_pos": o3.get("pos", Vector2.ZERO),
					"tiles": tiles,
					"color_family": str(o3.get("color_family", "P2")),
					"active": true,
					"habitat": hab,
					"substrate": sub,
				})
	for vm in veilcap_microbes:
		if vm is Dictionary:
			emitters.append({
				"emitter_id": str(vm.get("uid", "VM_0")),
				"colony_id": -1,
				"veilcap_id": int(vm.get("veilcap_id", -1)),
				"category": "L1_veilcap_root_microbial",
				"community_type": "veilcap_root_microbial",
				"eco_zone": "R0",
				"species_or_type": str(vm.get("variant", "veilcap_root_v2")),
				"world_pos": vm.get("pos", Vector2.ZERO),
				"tiles": [vm.get("tile", Vector2i.ZERO)],
				"color_family": str(vm.get("color_family", "P1")),
				"active": true,
				"habitat": "veilcap_surface",
				"substrate": "V",
			})
	return emitters

func get_emitters_in_rect(tile_rect: Rect2i) -> Array[Dictionary]:
	var emitters: Array[Dictionary] = []
	for em in get_biological_emitters():
		var matched := false
		for t in em.get("tiles", []):
			if typeof(t) == TYPE_VECTOR2I and tile_rect.has_point(t):
				matched = true
				break
		if matched:
			emitters.append(em)
	return emitters

func get_summary_stats() -> Dictionary:
	var by_hab := {"ground": 0, "ceiling": 0, "left_wall": 0, "right_wall": 0, "background_wall": 0}
	var by_sub := {"D": 0, "R": 0}
	var by_arch := {"EC1": 0, "EC2": 0, "EC3": 0, "EC4": 0, "EC5": 0, "EC6": 0}
	var by_exp := {"X1": 0, "X2": 0, "X3": 0}
	var by_bg := {"BG1_branching": 0, "BG2_asymmetric": 0, "BG3_fragmented": 0, "BG4_cascade": 0}
	var by_band := {
		"0-1": {"colonies": 0, "l1_est_microbial_units": 0, "l2_count": 0, "l3_count": 0},
		"1-2": {"colonies": 0, "l1_est_microbial_units": 0, "l2_count": 0, "l3_count": 0},
		"2-3": {"colonies": 0, "l1_est_microbial_units": 0, "l2_count": 0, "l3_count": 0},
		">3":  {"colonies": 0, "l1_est_microbial_units": 0, "l2_count": 0, "l3_count": 0},
	}
	var by_zone := {
		"R0": {"colonies": 0, "l1_est_microbial_units": 0, "l2_count": 0, "l3_count": 0},
		"R1": {"colonies": 0, "l1_est_microbial_units": 0, "l2_count": 0, "l3_count": 0},
		"R2": {"colonies": 0, "l1_est_microbial_units": 0, "l2_count": 0, "l3_count": 0},
		"R3": {"colonies": 0, "l1_est_microbial_units": 0, "l2_count": 0, "l3_count": 0},
		"R4": {"colonies": 0, "l1_est_microbial_units": 0, "l2_count": 0, "l3_count": 0},
	}
	var by_comm_type := {"plant_associated": 0, "independent_microbial": 0}
	var multi_plant_overlap_colonies := 0
	var r4_l3_violations := 0
	var by_md := {"MD0": 0, "MD1": 0, "MD2": 0, "MD3": 0, "MD4": 0}
	var by_mf := {"MF1": 0, "MF2": 0, "MF3": 0, "MF4": 0, "MF5": 0, "MF6": 0, "legacy": 0}
	var by_thick := {"T1": 0, "T2": 0, "T3": 0, "T4": 0}
	var by_bg_variant := {}
	var by_color := {}
	var l2_total := 0
	var l3_total := 0
	var l1_units := 0
	for cid in colonies.keys():
		var col: Dictionary = colonies[cid]
		var hab := str(col.get("habitat", ""))
		var sub := str(col.get("substrate", ""))
		var arch := str(col.get("archetype", ""))
		var exp_m := str(col.get("exposure_mode", "X2"))
		var band := str(col.get("distance_band", ">3"))
		var ezone := str(col.get("eco_zone", "R4"))
		var ctype := str(col.get("community_type", "independent_microbial"))
		var md_s := str(col.get("microbial_dev", "MD2"))
		var mf_s := str(col.get("morphology", "legacy"))
		var tk_s := str(col.get("thickness_tier", "T2"))
		if not by_band.has(band):
			band = ">3"
		if not by_zone.has(ezone):
			ezone = "R4"
		if by_hab.has(hab): by_hab[hab] = int(by_hab[hab]) + 1
		if by_sub.has(sub): by_sub[sub] = int(by_sub[sub]) + 1
		if by_arch.has(arch): by_arch[arch] = int(by_arch[arch]) + 1
		if by_exp.has(exp_m): by_exp[exp_m] = int(by_exp[exp_m]) + 1
		if by_comm_type.has(ctype): by_comm_type[ctype] = int(by_comm_type[ctype]) + 1
		if int(col.get("eco_overlap_count", 0)) >= 2:
			multi_plant_overlap_colonies += 1
		if by_md.has(md_s): by_md[md_s] = int(by_md[md_s]) + 1
		if by_mf.has(mf_s): by_mf[mf_s] = int(by_mf[mf_s]) + 1
		if by_thick.has(tk_s): by_thick[tk_s] = int(by_thick[tk_s]) + 1
		var l1: Dictionary = col.get("l1", {})
		var col_l1_u := int(l1.get("est_microbial_units", 0))
		var col_l2_n: int = col.get("l2_group", []).size()
		var col_l3_n: int = col.get("l3_organisms", []).size()
		if (ezone == "R4" or band == ">3") and col_l3_n > 0:
			r4_l3_violations += col_l3_n
		l1_units += col_l1_u
		var bd: Dictionary = by_band[band]
		bd["colonies"] = int(bd["colonies"]) + 1
		bd["l1_est_microbial_units"] = int(bd["l1_est_microbial_units"]) + col_l1_u
		bd["l2_count"] = int(bd["l2_count"]) + col_l2_n
		bd["l3_count"] = int(bd["l3_count"]) + col_l3_n
		var zd: Dictionary = by_zone[ezone]
		zd["colonies"] = int(zd["colonies"]) + 1
		zd["l1_est_microbial_units"] = int(zd["l1_est_microbial_units"]) + col_l1_u
		zd["l2_count"] = int(zd["l2_count"]) + col_l2_n
		zd["l3_count"] = int(zd["l3_count"]) + col_l3_n
		var bgt := str(l1.get("bg_structure_type", ""))
		if bgt != "":
			var bgv := str(l1.get("fid", bgt))
			by_bg_variant[bgv] = int(by_bg_variant.get(bgv, 0)) + 1
		if by_bg.has(bgt):
			by_bg[bgt] = int(by_bg[bgt]) + 1
		var c1 := str(l1.get("color_family", ""))
		if c1 != "":
			by_color[c1] = int(by_color.get(c1, 0)) + 1
		l2_total += col_l2_n
		for o3 in col.get("l3_organisms", []):
			l3_total += 1
			var c3 := str(o3.get("color_family", ""))
			if c3 != "":
				by_color[c3] = int(by_color.get(c3, 0)) + 1
	return {
		"colony_count": colonies.size(),
		"l1_est_microbial_units": l1_units,
		"l2_count": l2_total,
		"l3_count": l3_total,
		"veilcap_microbe_count": veilcap_microbes.size(),
		"r4_l3_violations": r4_l3_violations,
		"multi_plant_overlap_colonies": multi_plant_overlap_colonies,
		"by_habitat": by_hab,
		"by_substrate": by_sub,
		"by_archetype": by_arch,
		"by_exposure": by_exp,
		"by_bg_structure": by_bg,
		"by_bg_variant": by_bg_variant,
		"by_distance_band": by_band,
		"by_zone": by_zone,
		"by_community_type": by_comm_type,
		"by_microbial_dev": by_md,
		"by_morphology": by_mf,
		"by_thickness": by_thick,
		"by_color_family": by_color,
	}

# =====================================================================
# Save / Load Serialization (preserves colonies + excavation removals)
# =====================================================================

func serialize() -> Dictionary:
	var col_list: Array = []
	var ids: Array = colonies.keys()
	ids.sort()
	for cid in ids:
		col_list.append(colonies[cid].duplicate(true))
	var vm_list: Array = []
	for vm in veilcap_microbes:
		vm_list.append(vm.duplicate(true))
	return {
		"schema": SCHEMA_VERSION,
		"world_seed": world_seed,
		"next_colony_id": next_colony_id,
		"colonies": col_list,
		"veilcap_microbes": vm_list,
	}

func deserialize(data: Dictionary) -> bool:
	if not (data is Dictionary) or int(data.get("schema", 0)) != SCHEMA_VERSION:
		return false
	clear()
	world_seed = int(data.get("world_seed", 0))
	next_colony_id = int(data.get("next_colony_id", 1))
	var col_list = data.get("colonies", [])
	if col_list is Array:
		for c in col_list:
			if c is Dictionary and c.has("id"):
				var cid := int(c["id"])
				colonies[cid] = c.duplicate(true)
				next_colony_id = maxi(next_colony_id, cid + 1)
	var vm_list = data.get("veilcap_microbes", [])
	if vm_list is Array:
		for vm in vm_list:
			if vm is Dictionary:
				veilcap_microbes.append(vm.duplicate(true))
	rebuild_index()
	veilcap_microbes_dirty = true
	data_revision += 1
	return true
