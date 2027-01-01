extends RefCounted
class_name GlowmossHabitat

## Glowmoss V3.4 — Production Habitat Detector & Terrain Modification Validator
## Classifies ONLY Sim.DIRT -> Soil ("D") and Sim.ROCK -> Basalt ("R").
## Explicitly excludes Bedrock, Sun, Core, constructed floors, machines, and water.
## Handles incremental terrain excavation, partial multi-tile support preservation,
## recessed background preservation, and construction/demolition coexistence.

const TILE_PX := 24.0

static func classify_fg_material(sim, cell_type: int) -> String:
	if cell_type == sim.DIRT:
		return "D"
	if cell_type == sim.ROCK:
		return "R"
	return ""

static func classify_bg_material(sim, p: Vector2i) -> String:
	if sim.has_method("is_background_dirt") and sim.is_background_dirt(p):
		return "D"
	return "R"

static func is_tile_blocked_for_growth(sim, air_p: Vector2i) -> bool:
	if sim.cells.has(air_p):
		return true
	if sim.machines.has(air_p):
		return true
	if float(sim.water.get(air_p, 0.0)) > 0.05:
		return true
	return false

static func air_clearance_below(sim, p: Vector2i, max_check: int = 4) -> int:
	var clear := 0
	for dy in range(1, max_check + 1):
		var below := Vector2i(p.x, p.y + dy)
		if below.y >= sim.H or sim.cells.has(below):
			break
		clear += 1
	return clear

static func detect_all_surfaces(sim) -> Dictionary:
	var cells: Dictionary = sim.cells
	var W: int = sim.W
	var H: int = sim.H

	var veilcap_cells: Dictionary = {}
	for vc in sim.veilcaps:
		if vc is Dictionary and vc.has("pos") and vc["pos"] is Vector2i:
			var vp: Vector2i = vc["pos"]
			var fps: Array = sim.veilcap_footprint(vp) if sim.has_method("veilcap_footprint") else [vp, vp + Vector2i(0, -1)]
			for fp in fps:
				veilcap_cells[fp] = true

	var start_cells: Dictionary = {}
	if sim.has_method("nest_footprint"):
		for sp in sim.nest_footprint(sim.home_pos):
			start_cells[sp] = true
	for cr in sim.crew:
		if cr is Dictionary and cr.has("pos") and cr["pos"] is Vector2i:
			start_cells[cr["pos"]] = true

	var machine_cells: Dictionary = {}
	for mp in sim.machines.keys():
		if typeof(mp) == TYPE_VECTOR2I:
			machine_cells[mp] = true

	var ground_cells: Dictionary = {}
	var ceiling_cells: Dictionary = {}
	var wall_left_cells: Dictionary = {}
	var wall_right_cells: Dictionary = {}
	var bg_cells: Dictionary = {}

	for p in cells.keys():
		if typeof(p) != TYPE_VECTOR2I:
			continue
		var sub := classify_fg_material(sim, int(cells[p]))
		if sub == "":
			continue

		var rich: float = float(sim.get_dirt_richness(p)) if (sub == "D" and sim.has_method("get_dirt_richness")) else 0.0
		var moist: float = float(sim.get_dirt_moisture(p)) if (sub == "D" and sim.has_method("get_dirt_moisture")) else 0.0

		var above := Vector2i(p.x, p.y - 1)
		if above.y >= 0 and not cells.has(above):
			var restricted: bool = veilcap_cells.has(above) or start_cells.has(above) or machine_cells.has(above) or float(sim.water.get(above, 0.0)) > 0.05
			ground_cells[p] = {
				"pos": p, "air": above, "sub": sub,
				"richness": rich, "moisture": moist, "restricted": restricted,
			}

		var below := Vector2i(p.x, p.y + 1)
		if below.y < H and not cells.has(below):
			var restricted_c: bool = machine_cells.has(below) or veilcap_cells.has(below) or float(sim.water.get(below, 0.0)) > 0.05
			ceiling_cells[p] = {
				"pos": p, "air": below, "sub": sub,
				"richness": rich, "moisture": moist, "restricted": restricted_c,
			}

		var right_p := Vector2i(p.x + 1, p.y)
		if right_p.x < W and not cells.has(right_p):
			var restricted_wl: bool = machine_cells.has(right_p) or veilcap_cells.has(right_p) or float(sim.water.get(right_p, 0.0)) > 0.05
			wall_left_cells[p] = {
				"pos": p, "air": right_p, "sub": sub, "facing": "left",
				"richness": rich, "moisture": moist, "restricted": restricted_wl,
			}

		var left_p := Vector2i(p.x - 1, p.y)
		if left_p.x >= 0 and not cells.has(left_p):
			var restricted_wr: bool = machine_cells.has(left_p) or veilcap_cells.has(left_p) or float(sim.water.get(left_p, 0.0)) > 0.05
			wall_right_cells[p] = {
				"pos": p, "air": left_p, "sub": sub, "facing": "right",
				"richness": rich, "moisture": moist, "restricted": restricted_wr,
			}

	for y in range(1, H - 1):
		for x in range(1, W - 1):
			var p := Vector2i(x, y)
			if not sim.is_background_exposed(p):
				continue
			if machine_cells.has(p) or veilcap_cells.has(p) or start_cells.has(p):
				continue
			if float(sim.water.get(p, 0.0)) > 0.05:
				continue
			bg_cells[p] = {"pos": p, "sub": classify_bg_material(sim, p)}

	return {
		"ground_cells": ground_cells,
		"ceiling_cells": ceiling_cells,
		"wall_left_cells": wall_left_cells,
		"wall_right_cells": wall_right_cells,
		"bg_cells": bg_cells,
		"ground_spans": _build_horizontal_spans(ground_cells, W, H),
		"ceiling_spans": _build_horizontal_spans(ceiling_cells, W, H),
		"wall_left_spans": _build_vertical_spans(wall_left_cells, W, H),
		"wall_right_spans": _build_vertical_spans(wall_right_cells, W, H),
	}

static func _build_horizontal_spans(cell_map: Dictionary, W: int, H: int) -> Array:
	var spans: Array = []
	for y in range(H):
		var x := 0
		while x < W:
			var p := Vector2i(x, y)
			if not cell_map.has(p):
				x += 1
				continue
			var sub: String = cell_map[p]["sub"]
			var run: Array = []
			while x < W and cell_map.has(Vector2i(x, y)) and cell_map[Vector2i(x, y)]["sub"] == sub:
				run.append(cell_map[Vector2i(x, y)])
				x += 1
			spans.append({"sub": sub, "y": y, "start_x": run[0]["pos"].x, "length": run.size(), "cells": run})
	return spans

static func _build_vertical_spans(cell_map: Dictionary, W: int, H: int) -> Array:
	var spans: Array = []
	for x in range(W):
		var y := 0
		while y < H:
			var p := Vector2i(x, y)
			if not cell_map.has(p):
				y += 1
				continue
			var sub: String = cell_map[p]["sub"]
			var run: Array = []
			while y < H and cell_map.has(Vector2i(x, y)) and cell_map[Vector2i(x, y)]["sub"] == sub:
				run.append(cell_map[Vector2i(x, y)])
				y += 1
			spans.append({"sub": sub, "x": x, "start_y": run[0]["pos"].y, "length": run.size(), "cells": run})
	return spans

# =====================================================================
# Incremental Terrain Modification & Construction Revalidation
# =====================================================================

static func _is_fg_support_valid(sim, hab: String, sup_tile: Vector2i, expected_sub: String) -> bool:
	if not sim.cells.has(sup_tile):
		return false
	if classify_fg_material(sim, int(sim.cells[sup_tile])) != expected_sub:
		return false
	var air_p := sup_tile
	if hab == "ground":
		air_p = sup_tile + Vector2i.UP
	elif hab == "ceiling":
		air_p = sup_tile + Vector2i.DOWN
	elif hab == "left_wall":
		air_p = sup_tile + Vector2i.RIGHT
	elif hab == "right_wall":
		air_p = sup_tile + Vector2i.LEFT
	if sim.cells.has(air_p):
		return false
	if sim.machines.has(air_p):
		return false
	if float(sim.water.get(air_p, 0.0)) > 0.05:
		return false
	return true

static func _is_bg_tile_valid(sim, tile: Vector2i) -> bool:
	if not sim.is_background_exposed(tile):
		return false
	if sim.machines.has(tile):
		return false
	if float(sim.water.get(tile, 0.0)) > 0.05:
		return false
	return true

static func revalidate_near_tiles(sim, colony_data, changed_tiles: Array) -> Dictionary:
	## Revalidates ONLY colonies touching or adjacent to changed_tiles.
	## Preserves unaffected neighbors untouched.
	## Supports partial multi-tile support preservation & clean trimming.
	var summary := {"checked": 0, "removed": 0, "trimmed": 0, "unchanged": 0, "veilcap_removed": 0}
	if colony_data == null or changed_tiles.is_empty():
		return summary

	var affected_ids: Array[int] = colony_data.get_colonies_near_tiles(changed_tiles)
	for cid in affected_ids:
		if not colony_data.colonies.has(cid):
			continue
		summary["checked"] += 1
		var col: Dictionary = colony_data.colonies[cid]
		var hab: String = str(col.get("habitat", ""))
		var sub: String = str(col.get("substrate", ""))
		var sup_tiles: Array = col.get("support_tiles", [])

		if hab == "background_wall":
			var valid_bg := 0
			for bt in sup_tiles:
				if typeof(bt) == TYPE_VECTOR2I and _is_bg_tile_valid(sim, bt):
					valid_bg += 1
			if valid_bg == 0:
				colony_data.remove_colony(cid)
				summary["removed"] += 1
			else:
				summary["unchanged"] += 1
			continue

		# Foreground habitats: ground, ceiling, left_wall, right_wall
		var valid_tiles: Array[Vector2i] = []
		for st in sup_tiles:
			if typeof(st) == TYPE_VECTOR2I and _is_fg_support_valid(sim, hab, st, sub):
				valid_tiles.append(st)

		if valid_tiles.is_empty():
			colony_data.remove_colony(cid)
			summary["removed"] += 1
			continue

		if valid_tiles.size() == sup_tiles.size():
			# Check if ceiling clearance shrank due to new floor/block below
			if hab == "ceiling":
				var clr := air_clearance_below(sim, valid_tiles[0], 4)
				if clr <= 0:
					colony_data.remove_colony(cid)
					summary["removed"] += 1
					continue
			summary["unchanged"] += 1
			continue

		# Partial support remains on a multi-tile ground/ceiling colony:
		# Find longest surviving contiguous horizontal run and cleanly reconstruct/trim.
		valid_tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
		var best_run: Array[Vector2i] = []
		var cur_run: Array[Vector2i] = []
		for vt in valid_tiles:
			if cur_run.is_empty() or vt.x == cur_run[cur_run.size() - 1].x + 1:
				cur_run.append(vt)
			else:
				if cur_run.size() > best_run.size():
					best_run = cur_run.duplicate()
				cur_run = [vt]
		if cur_run.size() > best_run.size():
			best_run = cur_run.duplicate()

		if best_run.is_empty():
			colony_data.remove_colony(cid)
			summary["removed"] += 1
			continue

		var trimmed: Dictionary = col.duplicate(true)
		var new_span: int = best_run.size()
		var new_anchor: Vector2i = best_run[0]
		var min_x: float = float(new_anchor.x) * TILE_PX + 1.5
		var max_x: float = float(new_anchor.x + new_span) * TILE_PX - 1.5
		var new_cx: float = (float(new_anchor.x) + float(new_span) * 0.5) * TILE_PX

		trimmed["anchor_tile"] = new_anchor
		trimmed["span"] = new_span
		trimmed["support_tiles"] = best_run
		var new_air: Array[Vector2i] = []
		for bt in best_run:
			new_air.append(bt + (Vector2i.UP if hab == "ground" else Vector2i.DOWN))
		trimmed["occupied_air_tiles"] = new_air

		var l1: Dictionary = trimmed["l1"]
		var old_span: int = maxi(1, int(col.get("span", 1)))
		var ratio: float = float(new_span) / float(old_span)
		var old_pos: Vector2 = l1["pos"]
		l1["pos"] = Vector2(new_cx, old_pos.y)
		var old_sz: Array = l1["world_px"]
		l1["world_px"] = [maxf(14.0, float(old_sz[0]) * ratio), float(old_sz[1])]
		l1["est_microbial_units"] = maxi(12, int(round(float(l1.get("est_microbial_units", 28)) * ratio)))
		trimmed["l1"] = l1

		# Stage C.2.2: trim overlapping L1 patches so none overhang excavated air
		if trimmed.has("l1_patches"):
			var kept_patches: Array = []
			for p in trimmed.get("l1_patches", []):
				var pp: Vector2 = p["pos"]
				if pp.x >= min_x - 2.0 and pp.x <= max_x + 2.0:
					var p2: Dictionary = p.duplicate(true)
					var psz: Array = p2["world_px"]
					var max_w: float = float(new_span) * TILE_PX
					if float(psz[0]) > max_w:
						var scale_f: float = max_w / maxf(1.0, float(psz[0]))
						p2["world_px"] = [max_w, maxf(2.0, float(psz[1]) * scale_f)]
					kept_patches.append(p2)
			trimmed["l1_patches"] = kept_patches

		var kept_l2: Array = []
		for o2 in trimmed.get("l2_group", []):
			var p2: Vector2 = o2["pos"]
			if p2.x >= min_x and p2.x <= max_x:
				kept_l2.append(o2)
		trimmed["l2_group"] = kept_l2

		var kept_l3: Array = []
		for o3 in trimmed.get("l3_organisms", []):
			var p3: Vector2 = o3["pos"]
			if p3.x >= min_x and p3.x <= max_x:
				kept_l3.append(o3)
		trimmed["l3_organisms"] = kept_l3

		colony_data.update_colony(cid, trimmed)
		summary["trimmed"] += 1

	# Revalidate Veilcap microbial overlays (including Stage C.2.2 root/crevice + L2s)
	if not colony_data.veilcap_microbes.is_empty():
		var kept_vm: Array = []
		var removed_vm := 0
		for vm in colony_data.veilcap_microbes:
			var vp: Vector2i = vm.get("tile", Vector2i(-1, -1))
			var g0 := Vector2i(vp.x, vp.y + 1)
			var g1 := Vector2i(vp.x + 1, vp.y + 1)
			var has_g0: bool = sim.cells.has(g0)
			var has_g1: bool = sim.cells.has(g1)
			if not has_g0 and not has_g1:
				removed_vm += 1
				continue
			if vm.has("support_tiles"):
				var sup_ok := false
				for st in vm.get("support_tiles", []):
					if sim.cells.has(st):
						sup_ok = true
						break
				if not sup_ok:
					removed_vm += 1
					continue
			# Also trim any Veilcap root-adjacent L2s whose support tile was excavated
			if vm.has("l2_group") and (not has_g0 or not has_g1):
				var vm_copy: Dictionary = vm.duplicate(true)
				var kept_vl2: Array = []
				var vx_min: float = float(vp.x if has_g0 else vp.x + 1) * TILE_PX - 6.0
				var vx_max: float = float((vp.x + 2) if has_g1 else (vp.x + 1)) * TILE_PX + 6.0
				for o2 in vm_copy.get("l2_group", []):
					var p2: Vector2 = o2["pos"]
					if p2.x >= vx_min and p2.x <= vx_max:
						kept_vl2.append(o2)
				vm_copy["l2_group"] = kept_vl2
				kept_vm.append(vm_copy)
			else:
				kept_vm.append(vm)
		if removed_vm > 0:
			colony_data.veilcap_microbes = kept_vm
			colony_data.veilcap_microbes_dirty = true
			colony_data.data_revision += 1
			summary["veilcap_removed"] = removed_vm
		elif kept_vm.size() == colony_data.veilcap_microbes.size():
			colony_data.veilcap_microbes = kept_vm
			colony_data.veilcap_microbes_dirty = true

	return summary
