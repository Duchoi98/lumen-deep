extends RefCounted

# One grid cell holds terrain, a machine (if any), and a local air concentration.
const Research = preload("res://research.gd")
const Registry = preload("res://data/registry.gd")
const AppearanceCodec = preload("res://scenes/world/glimmer/glimmer_appearance_codec.gd")
const W = 54
const H = 34
const ROCK = 1
const SUN = 2
const BEDROCK = 3
const CORE = 4
const DIRT = 5
const RELICS = []

# Extensible authoritative background geological materials (stored as 1 byte/cell in PackedByteArray).
enum BackgroundMaterial {
	BASALT = 0,
	DIRT = 1,
}
const BG_MATERIAL_NAMES := {
	BackgroundMaterial.BASALT: "Basalt",
	BackgroundMaterial.DIRT: "Dirt",
}
const DIG = 0
const LADDER = 1
const FLOOR = 2
const DYNAMO = 3
const VENT = 4
const FARM = 5
const CANCEL = 6
const NEST = 7
const BUSH = 8
const HARVEST = 9
const REED = 10
const COLLECT = 11
const LEDGE_STONES = [Vector2i(17,16),Vector2i(35,16)]
# Dry materials use whole kg. Fruit stays in kcal to preserve exact bites.
const FIBER_KG = 2
const KCAL_PER_KG = 1000
const FOOD_UNIT_KCAL = 300
const NEST_FOOD_UNITS = 4
const REEDS = [Vector2i(19,16),Vector2i(23,16),Vector2i(28,16),Vector2i(32,16)]
const NEST_CAP = NEST_FOOD_UNITS * FOOD_UNIT_KCAL
const NEST_MAT_CAP = 40
const CARRY_CAP = 10
const STAMINA_LOW = 0.2
const BEDS = 3
# Integer ticks and kcal keep the lifetime egg guarantee independent of frame rate.
const DAY = int(CYCLE / STEP)
const LIFESPAN = 40 * DAY
const MATURITY = 4 * DAY
const EGG_COST = 26 * DAY
const INCUBATION = 3 * DAY
const MAX_KCAL = 1800
const SATIATED = 1440
const HUNGRY = 360
const STARVE_LIMIT = DAY / 2
const ADULT_KCAL_PER_CYCLE = 1200
const HATCHLING_KCAL_PER_CYCLE = 600
const BUSH_GROW_INTERVAL = 300
const BUSH_GROW_KCAL = 600
const BUSH_MAX_KCAL = 3600
const BUSH_INIT_KCAL = 1200
const FARM_GROW_KCAL = 600
const FARM_MAX_KCAL = 3600
const BUSH_OXYGEN_PER_CELL = 0.014
const CREW_OXYGEN_DRAIN = 0.022
const FOOD_RECHECK_TICKS = 15
const SCHEDULE_BLOCKS = 24
const BLOCK_TICKS = DAY / SCHEDULE_BLOCKS
const SCHED_WORK = 0
const SCHED_EAT = 1
const SCHED_SLEEP = 2
const MEAL_PLANS = ["Hunger only", "Once per cycle", "Twice per cycle"]
const SLEEP_PLANS = ["Tired only", "Once per cycle", "Twice per cycle"]
const SHRUBS = [Vector2i(18,16), Vector2i(29,16), Vector2i(33,16)]
const TOOLS = ["Dig", "Ladder", "Floor", "Dynamo", "Aerator", "Farm", "Clear", "Simple nest", "Sunberry", "Gather", "Reeds", "Collect"]
const ACTION_TOOLS = [HARVEST, DIG, CANCEL]
const BUILD_TOOLS = [LADDER, FLOOR]
const SHORTCUTS = {1:HARVEST, 2:DIG, 4:LADDER, 5:FLOOR, 9:CANCEL}
const DIRECTIONS = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP]
const HOME = Vector2i(26, 16)
const STEP = 0.1
const WALK_PER_TICK = 5.0 * STEP
const CYCLE = 120.0
const SAVE_PATH = "user://outpost.dat"
const WATER_MAX_KG = 1000.0
const DIRT_MIN_PCT: float = 0.0
const DIRT_MAX_PCT: float = 100.0
const DIRT_GEN := {
	"richness_seed": 4109,
	"moisture_seed": 7331,
	"richness_freq": 0.16,
	"moisture_freq": 0.14,
	"richness_base_min": 24.0,
	"richness_base_max": 74.0,
	"moisture_base_min": 18.0,
	"moisture_base_max": 66.0,
	"water_radius": 5.5,
	"water_moisture_boost": 36.0,
	"flora_radius": 5.0,
	"flora_richness_boost": 28.0,
	"depth_moisture_boost": 10.0,
}

var registry = Registry.new()
var cells = {}
var air = {}
var water = {}
var dirt_richness: Dictionary = {}
var dirt_moisture: Dictionary = {}
var background_geology: PackedByteArray = PackedByteArray()
var background_geology_revision: int = 0
var machines = {}
var jobs = {}
var crew = []
var rock = 0
var dirt = 0
# Cell -> {material name: kg}. Nest counters exclude loose, carried and delivered goods.
var drops = {}
var storage = {}
var _reachable = {}
var _access_tick = -1
var _access_revision = -1
var _food_cache = {}
var food_version = 0
var fiber = 0
var rp = 0
var actions = 0
var known = {}
var materials = {}
var built_nest = false
var reeds = {}
var piles = []
var spoiled = 0
var fuel = 0
var food = {}
var eggs = []
var meal_plan = 0
var sleep_plan = 0
var schedule = []
var born = 0
var laid = 0
var deaths = 0
var notices = []
var elapsed = 0.0
var ticks = 0
var mined = 0
var cores = 0
var steady = 0.0
var won = false
var lost = ""
var revision = 0
var capacity = 0
var demand = 0
var active = {}
var events = []
var rejected_digs = {}

const DEFAULT_WORLD_SEED: int = 461
static var _random_seed_nonce: int = 0
var world_seed: int = DEFAULT_WORLD_SEED
var home_pos: Vector2i = HOME
var start_chamber_cells: Dictionary = {}
var start_chamber_air_count: int = 0
var generation_fallbacks: Array[String] = []
var generated_pocket_count: int = 0
const GlowmossColonyData = preload("res://scenes/world/glowmoss/glowmoss_colony_data.gd")
const GlowmossGenerator = preload("res://scenes/world/glowmoss/glowmoss_generator.gd")
const GlowmossHabitat = preload("res://scenes/world/glowmoss/glowmoss_habitat.gd")
var glowmoss_occupancy: Dictionary = {}
var glowmoss_load_revision: int = 0
var glowmoss_data = null
var veilcaps: Array = []

static func generate_random_world_seed() -> int:
	_random_seed_nonce += 1
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var wall_usec: int = int(Time.get_unix_time_from_system() * 1000000.0)
	var raw: int = int(rng.randi()) ^ wall_usec ^ int(Time.get_ticks_usec()) ^ (_random_seed_nonce * 2654435761)
	var s: int = absi(raw) % 999999000 + 1000
	if s == DEFAULT_WORLD_SEED:
		s += 1
	return s

func _init(p_seed: int = DEFAULT_WORLD_SEED):
	world_seed = p_seed
	# 1. Generate solid asteroid foundation and deterministic procedural pocket geometry (no water).
	_generate_procedural_pockets(world_seed)
	# 2. Apply natural geological sediment distribution within existing solid terrain.
	_generate_natural_dirt_distribution(world_seed)
	# 2b. Generate independent persistent background geology correlated with initial foreground geology.
	_generate_background_geology(world_seed)
	# 3. Spawn the 3 starting Glimmers on the 3 guaranteed starting ground tiles.
	var start_tiles := nest_footprint(home_pos)
	for i in 3:
		var app_dict := AppearanceCodec.generate_starting_crew_dict(i, world_seed)
		var c = glimmer(["Pip","Mica","Sol"][i], start_tiles[i], i, app_dict)
		c.age = MATURITY
		c.kcal = 800+i*110
		crew.append(c)
	apply_schedule_preset("auto")
	# 5. Generate continuous richness and moisture across dirt cells.
	init_dirt_properties()
	# 6. Place static Veilcap organisms deterministically using an isolated RNG.
	_generate_veilcaps(world_seed)
	# 7. Generate Glowmoss V3.4 logical colonies deterministically using an isolated RNG.
	_generate_glowmoss_v34(world_seed)

const VEILCAP_V2_VARIANTS := ["V2-A", "V2-B", "V2-C", "V2-D"]

func veilcap_footprint(pos: Vector2i) -> Array[Vector2i]:
	# Veilcap V2 logical footprint: 1 tile wide x 2 tiles high (root tile + canopy tile).
	return [
		pos,
		pos + Vector2i(0, -1),
	]

func is_veilcap_tile(p: Vector2i) -> bool:
	for vc in veilcaps:
		if vc is Dictionary and vc.has("pos") and vc["pos"] is Vector2i:
			for fp in veilcap_footprint(vc["pos"]):
				if fp == p:
					return true
	return false

func get_veilcap_at(p: Vector2i) -> Dictionary:
	for vc in veilcaps:
		if vc is Dictionary and vc.has("pos") and vc["pos"] is Vector2i:
			for fp in veilcap_footprint(vc["pos"]):
				if fp == p:
					return vc
	return {}

func remove_veilcap(vid: int) -> bool:
	var idx: int = -1
	var removed_pos := Vector2i(-1, -1)
	for i in range(veilcaps.size()):
		if int(veilcaps[i].get("id", -1)) == vid:
			idx = i
			removed_pos = veilcaps[i].get("pos", Vector2i(-1, -1))
			break
	if idx < 0:
		return false
	veilcaps.remove_at(idx)
	if glowmoss_data != null and glowmoss_data.has_method("on_veilcap_removed"):
		glowmoss_data.on_veilcap_removed(vid, removed_pos)
	elif glowmoss_data != null and "veilcap_microbes" in glowmoss_data:
		var kept_vm: Array = []
		for vm in glowmoss_data.veilcap_microbes:
			if int(vm.get("veilcap_id", -1)) != vid:
				kept_vm.append(vm)
		glowmoss_data.veilcap_microbes = kept_vm
		glowmoss_data.veilcap_microbes_dirty = true
	revision += 1
	return true

func _veilcap_substrate_at(pos: Vector2i) -> String:
	var g0: int = int(cells.get(Vector2i(pos.x, pos.y + 1), 0))
	if g0 == DIRT:
		return "dirt"
	if g0 == ROCK:
		return "basalt"
	return "mixed"

func _veilcap_can_place(pos: Vector2i, occupied: Dictionary) -> bool:
	if pos.x < 1 or pos.x >= W - 1 or pos.y < 2 or pos.y + 1 >= H - 1:
		return false
	var g0: int = int(cells.get(Vector2i(pos.x, pos.y + 1), 0))
	if not (g0 == DIRT or g0 == ROCK):
		return false
	var start_tiles := nest_footprint(home_pos)
	for p in veilcap_footprint(pos):
		if cells.has(p):
			return false
		if float(water.get(p, 0.0)) > 0.01:
			return false
		if machines.has(p):
			return false
		if occupied.has(p):
			return false
		if start_tiles.has(p):
			return false
	return true

func _choose_veilcap_facing(pos: Vector2i, rng: RandomNumberGenerator) -> int:
	var left_wall: int = 0
	var right_wall: int = 0
	for dy in [0, -1]:
		if cells.has(Vector2i(pos.x - 1, pos.y + dy)):
			left_wall += 1
		if cells.has(Vector2i(pos.x + 1, pos.y + dy)):
			right_wall += 1
	if left_wall > right_wall:
		return 1
	if right_wall > left_wall:
		return -1
	var left_open: int = 0
	var right_open: int = 0
	for step in range(1, 4):
		for dy in [0, -1]:
			var lp := Vector2i(pos.x - step, pos.y + dy)
			if lp.x >= 0 and not cells.has(lp):
				left_open += 1
			var rp := Vector2i(pos.x + step, pos.y + dy)
			if rp.x < W and not cells.has(rp):
				right_open += 1
	if right_open - left_open >= 2:
		return 1 if rng.randf() < 0.80 else -1
	if left_open - right_open >= 2:
		return -1 if rng.randf() < 0.80 else 1
	return 1 if rng.randf() < 0.50 else -1

func _veilcap_shuffle_array(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

func _pick_veilcap_variant(pos: Vector2i, existing_list: Array, var_rng: RandomNumberGenerator) -> String:
	var neighbor_variants: Dictionary = {}
	for vc in existing_list:
		var ep: Vector2i = vc.get("pos", Vector2i(-999, -999))
		if abs(ep.x - pos.x) <= 3 and abs(ep.y - pos.y) <= 2:
			neighbor_variants[str(vc.get("variant", ""))] = true
	var preferred: Array[String] = []
	for v in VEILCAP_V2_VARIANTS:
		if not neighbor_variants.has(v):
			preferred.append(v)
	if not preferred.is_empty():
		return preferred[var_rng.randi_range(0, preferred.size() - 1)]
	return VEILCAP_V2_VARIANTS[var_rng.randi_range(0, VEILCAP_V2_VARIANTS.size() - 1)]

func _generate_veilcaps(p_seed: int) -> void:
	veilcaps = []
	var rng := RandomNumberGenerator.new()
	rng.seed = (p_seed * 2654435761) ^ 0x5645494C
	# Independent deterministic RNG stream for visual variant selection (V2-A..D).
	var var_rng := RandomNumberGenerator.new()
	var_rng.seed = (p_seed * 1140071481) ^ 0x56325641

	# Flood-fill connected air pockets to distribute Veilcaps naturally across caverns.
	var pocket_id_by_cell: Dictionary = {}
	var next_pocket_id: int = 0
	for y in range(1, H - 1):
		for x in range(1, W - 1):
			var start := Vector2i(x, y)
			if cells.has(start) or pocket_id_by_cell.has(start):
				continue
			var q: Array[Vector2i] = [start]
			var qi: int = 0
			pocket_id_by_cell[start] = next_pocket_id
			while qi < q.size():
				var cur: Vector2i = q[qi]
				qi += 1
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var nxt: Vector2i = cur + d
					if nxt.x >= 1 and nxt.x < W - 1 and nxt.y >= 1 and nxt.y < H - 1:
						if not cells.has(nxt) and not pocket_id_by_cell.has(nxt):
							pocket_id_by_cell[nxt] = next_pocket_id
							q.append(nxt)
			next_pocket_id += 1

	var candidates_by_pocket: Dictionary = {}
	for y in range(2, H - 2):
		for x in range(1, W - 1):
			var pos := Vector2i(x, y)
			if not _veilcap_can_place(pos, {}):
				continue
			var pid: int = int(pocket_id_by_cell.get(pos, -1))
			if not candidates_by_pocket.has(pid):
				candidates_by_pocket[pid] = []
			candidates_by_pocket[pid].append(pos)

	if candidates_by_pocket.is_empty():
		return

	var home_pid: int = int(pocket_id_by_cell.get(home_pos, -1))
	var pocket_order: Array = []
	var other_pockets: Array = []
	for pid in candidates_by_pocket.keys():
		if int(pid) == home_pid:
			pocket_order.append(pid)
		else:
			other_pockets.append(pid)
	other_pockets.sort()
	_veilcap_shuffle_array(other_pockets, rng)
	pocket_order.append_array(other_pockets)

	for pid in pocket_order:
		_veilcap_shuffle_array(candidates_by_pocket[pid], rng)

	# Preserve established ecological abundance (6-11 mature Veilcaps per world; never inflate population).
	var target_total: int = clampi(pocket_order.size() + 3, 6, 11)
	var occupied: Dictionary = {}
	var placed_positions: Array[Vector2i] = []
	var pair_count: int = 0
	var per_pocket_count: Dictionary = {}

	for pass_idx in range(2):
		for pid in pocket_order:
			if placed_positions.size() >= target_total:
				break
			var cap_for_pocket: int = 3 if int(pid) == home_pid else 2
			if int(per_pocket_count.get(pid, 0)) >= cap_for_pocket:
				continue
			var cands: Array = candidates_by_pocket[pid]
			var chosen_pos := Vector2i(-1, -1)
			for cand in cands:
				var p: Vector2i = cand
				if not _veilcap_can_place(p, occupied):
					continue
				var too_close: bool = false
				for existing in placed_positions:
					if Vector2(p).distance_to(Vector2(existing)) < 4.5:
						too_close = true
						break
				if not too_close:
					chosen_pos = p
					break
			if chosen_pos.x < 0:
				continue

			for fp in veilcap_footprint(chosen_pos):
				occupied[fp] = true
			placed_positions.append(chosen_pos)
			per_pocket_count[pid] = int(per_pocket_count.get(pid, 0)) + 1
			veilcaps.append({
				"id": veilcaps.size(),
				"version": 2,
				"species": "veilcap",
				"variant": _pick_veilcap_variant(chosen_pos, veilcaps, var_rng),
				"pos": chosen_pos,
				"facing": _choose_veilcap_facing(chosen_pos, rng),
				"substrate": _veilcap_substrate_at(chosen_pos),
			})

			# Occasional natural adjacent/nearby pair (1-2 tiles apart) where a ledge has room.
			if pair_count < 2 and placed_positions.size() < target_total and int(per_pocket_count.get(pid, 0)) < cap_for_pocket and rng.randf() < 0.28:
				var offsets: Array[int] = [1, 2, -1, -2]
				if rng.randf() < 0.5:
					offsets = [-1, -2, 1, 2]
				for dx in offsets:
					var adj := chosen_pos + Vector2i(dx, 0)
					if not _veilcap_can_place(adj, occupied):
						continue
					var clear_others: bool = true
					for existing in placed_positions:
						if existing == chosen_pos:
							continue
						if Vector2(adj).distance_to(Vector2(existing)) < 4.5:
							clear_others = false
							break
					if clear_others:
						for fp in veilcap_footprint(adj):
							occupied[fp] = true
						placed_positions.append(adj)
						per_pocket_count[pid] = int(per_pocket_count.get(pid, 0)) + 1
						pair_count += 1
						veilcaps.append({
							"id": veilcaps.size(),
							"version": 2,
							"species": "veilcap",
							"variant": _pick_veilcap_variant(adj, veilcaps, var_rng),
							"pos": adj,
							"facing": _choose_veilcap_facing(adj, rng),
							"substrate": _veilcap_substrate_at(adj),
						})
						break

	veilcaps.sort_custom(func(a, b):
		var pa: Vector2i = a["pos"]
		var pb: Vector2i = b["pos"]
		if pa.y != pb.y:
			return pa.y < pb.y
		return pa.x < pb.x
	)
	for i in veilcaps.size():
		veilcaps[i]["id"] = i

func _walkable_reachable(origin: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not stands(origin):
		return out
	var vis: Dictionary = {origin: true}
	var q: Array[Vector2i] = [origin]
	var qi: int = 0
	while qi < q.size():
		var cur: Vector2i = q[qi]
		qi += 1
		out.append(cur)
		for dx in [-1, 1]:
			for dy in [-1, 0, 1]:
				var nb := Vector2i(cur.x + dx, cur.y + dy)
				if vis.has(nb) or not stands(nb):
					continue
				if dy == -1 and not air.has(cur + Vector2i.UP):
					continue
				if dy == 1 and not air.has(cur + Vector2i(dx, 0)):
					continue
				vis[nb] = true
				q.append(nb)
	return out

func _generate_procedural_pockets(seed_val: int) -> void:
	generation_fallbacks.clear()
	start_chamber_cells.clear()
	start_chamber_air_count = 0
	generated_pocket_count = 0

	var prng := RandomNumberGenerator.new()
	prng.seed = seed_val * 977 + 31

	# World foundation: outer bedrock boundary, solid basalt interior.
	for x in W:
		for y in H:
			var p := Vector2i(x, y)
			if x == 0 or x == W - 1 or y == 0 or y == H - 1:
				cells[p] = BEDROCK
			else:
				cells[p] = ROCK

	var protected_solid: Dictionary = {}

	# --- A. Compact, Natural Starting Chamber (~40-50% smaller empty volume than prepared ledge) ---
	var cx: int = HOME.x + prng.randi_range(-3, 3)
	var cy: int = HOME.y + prng.randi_range(-2, 1)
	var main_rx: float = prng.randf_range(5.7, 7.1)
	var main_ry: float = prng.randf_range(2.45, 3.15)
	var tilt: float = prng.randf_range(-0.24, 0.24)
	var ct: float = cos(tilt)
	var st: float = sin(tilt)

	# Secondary smaller offset shelf/lobe for asymmetric walls, ledges, and varied floor elevation.
	var side_dir: float = -1.0 if prng.randf() < 0.5 else 1.0
	var sub_c := Vector2(float(cx) + side_dir * prng.randf_range(3.2, 5.0), float(cy) + prng.randf_range(-1.3, 1.3))
	var sub_rx: float = prng.randf_range(2.5, 3.5)
	var sub_ry: float = prng.randf_range(1.7, 2.3)

	var sx_min: int = W
	var sx_max: int = 0
	var sy_min: int = H
	var sy_max: int = 0

	for y in range(maxi(4, cy - 6), mini(H - 5, cy + 6)):
		for x in range(maxi(6, cx - 10), mini(W - 7, cx + 11)):
			var dx: float = float(x) - float(cx)
			var dy: float = float(y) - float(cy)
			var rdx: float = (dx * ct - dy * st) / main_rx
			var rdy: float = (dx * st + dy * ct) / main_ry
			var warp: float = (_dirt_fbm(float(x), float(y), 0.32, seed_val + 601) - 0.5) * 0.56
			var rough: float = (_dirt_vnoise(float(x) * 0.7, float(y) * 0.7, seed_val + 653) - 0.5) * 0.24
			var in_main: bool = Vector2(rdx, rdy).length() + warp + rough < 0.96
			var sdx: float = (float(x) - sub_c.x) / sub_rx
			var sdy: float = (float(y) - sub_c.y) / sub_ry
			var in_sub: bool = Vector2(sdx, sdy).length() + warp * 0.85 < 0.92
			if in_main or in_sub:
				var p := Vector2i(x, y)
				open_cell(p, 0.98)
				start_chamber_cells[p] = true
				sx_min = mini(sx_min, x)
				sx_max = maxi(sx_max, x)
				sy_min = mini(sy_min, y)
				sy_max = maxi(sy_max, y)

	# Keep only the main connected component of the starting chamber (prevent stray detached niches).
	var seed_air := Vector2i(cx, cy)
	if not start_chamber_cells.has(seed_air) and not start_chamber_cells.is_empty():
		seed_air = start_chamber_cells.keys()[0]
	var keep_air: Dictionary = {}
	if start_chamber_cells.has(seed_air):
		var aq: Array[Vector2i] = [seed_air]
		keep_air[seed_air] = true
		var aqi: int = 0
		while aqi < aq.size():
			var cur: Vector2i = aq[aqi]
			aqi += 1
			for o in DIRECTIONS:
				var nb: Vector2i = cur + o
				if start_chamber_cells.has(nb) and not keep_air.has(nb):
					keep_air[nb] = true
					aq.append(nb)
	for p in start_chamber_cells.keys():
		if not keep_air.has(p):
			cells[p] = ROCK
			air.erase(p)
			start_chamber_cells.erase(p)

	# --- B. Variable Nest Placement: Guarantee ONLY 3 Consecutive Level Ground Tiles ---
	# Find natural floor elevation per column inside the starting chamber.
	var col_floor: Dictionary = {}
	for p in start_chamber_cells.keys():
		if cells.has(p + Vector2i.DOWN):
			if not col_floor.has(p.x) or p.y > int(col_floor[p.x]):
				col_floor[p.x] = p.y

	var nest_candidates: Array = []
	for x in range(sx_min + 1, sx_max):
		if not (col_floor.has(x - 1) and col_floor.has(x) and col_floor.has(x + 1)):
			continue
		var y_mid: int = int(col_floor[x])
		var dy_l: int = absi(int(col_floor[x - 1]) - y_mid)
		var dy_r: int = absi(int(col_floor[x + 1]) - y_mid)
		if dy_l <= 1 and dy_r <= 1:
			# Favor natural nearly-level floor spans, with seeded positional variety inside the chamber.
			var jitter: float = prng.randf_range(0.0, 1.35)
			var score: float = float(dy_l + dy_r) * 1.1 + jitter
			nest_candidates.append({"pos": Vector2i(x, y_mid), "score": score})

	if nest_candidates.is_empty():
		home_pos = Vector2i(cx, mini(H - 6, cy + 2))
		generation_fallbacks.append("nest_center_fallback")
	else:
		nest_candidates.sort_custom(func(a, b): return float(a["score"]) < float(b["score"]))
		home_pos = nest_candidates[0]["pos"]

	# Guarantee ONLY the 3 nest tiles have level supported ground and open air + headroom.
	for nq in nest_footprint(home_pos):
		var ground_p := nq + Vector2i.DOWN
		cells[ground_p] = ROCK
		air.erase(ground_p)
		protected_solid[ground_p] = true
		open_cell(nq, 0.98)
		start_chamber_cells[nq] = true
		var head_p := nq + Vector2i.UP
		open_cell(head_p, 0.98)
		start_chamber_cells[head_p] = true

	# --- B2. Natural Floor Relief & Cozy Ceiling Trim (Seed 461 Benchmark) ---
	# Avoid excessive empty space above the starting population using a smooth asymmetric arch (no crenellations).
	var col_floor_post: Dictionary = {}
	for p in start_chamber_cells.keys():
		if cells.has(p + Vector2i.DOWN):
			if not col_floor_post.has(p.x) or p.y > int(col_floor_post[p.x]):
				col_floor_post[p.x] = p.y
	var arch_peak_x: float = float(cx) + prng.randf_range(-2.2, 2.2)
	for p in start_chamber_cells.keys():
		if not col_floor_post.has(p.x):
			continue
		var f_y: int = int(col_floor_post[p.x])
		var dist_peak: float = absf(float(p.x) - arch_peak_x)
		var ceil_cap: int = 4 if dist_peak < 3.6 else 3
		if p.y < f_y - ceil_cap:
			cells[p] = ROCK
			air.erase(p)
			start_chamber_cells.erase(p)

	# Smooth out 1-tile-wide ceiling notches/teeth so the cave roof forms natural asymmetric arches.
	for _cs in range(2):
		var fill_chimneys: Array[Vector2i] = []
		var carve_teeth: Array[Vector2i] = []
		for p in start_chamber_cells.keys():
			var pv: Vector2i = p
			if cells.has(pv + Vector2i.UP) and cells.has(pv + Vector2i.LEFT) and cells.has(pv + Vector2i.RIGHT) and not cells.has(pv + Vector2i.DOWN):
				fill_chimneys.append(pv)
			var up_p: Vector2i = pv + Vector2i.UP
			if cells.has(up_p) and up_p.y > 2 and not cells.has(up_p + Vector2i.LEFT) and not cells.has(up_p + Vector2i.RIGHT):
				carve_teeth.append(up_p)
		for fp in fill_chimneys:
			if not nest_footprint(home_pos).has(fp) and not nest_footprint(home_pos).has(fp + Vector2i.DOWN):
				cells[fp] = ROCK
				air.erase(fp)
				start_chamber_cells.erase(fp)
		for tp in carve_teeth:
			open_cell(tp, 0.98)
			start_chamber_cells[tp] = true

	# Sculpt gentle 1-tile floor relief (depressions or raised shelves) when a long flat run (>= 6 tiles)
	# forms or when fewer than 2 distinct accessible floor elevations exist. Never alter the 3 nest tiles.
	var nest_x_set: Dictionary = {}
	for nq in nest_footprint(home_pos):
		nest_x_set[nq.x] = true

	var reach_relief := _walkable_reachable(home_pos)
	reach_relief.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x)
	var elev_set: Dictionary = {}
	for rp in reach_relief:
		elev_set[rp.y] = true

	# Find longest contiguous flat floor run among reachable cells.
	var best_run_start: int = 0
	var best_run_len: int = 0
	var cur_start: int = 0
	var cur_len: int = 0
	for i in range(reach_relief.size()):
		if i == 0 or (reach_relief[i].x == reach_relief[i - 1].x + 1 and reach_relief[i].y == reach_relief[i - 1].y):
			cur_len += 1
		else:
			if cur_len > best_run_len:
				best_run_len = cur_len
				best_run_start = cur_start
			cur_start = i
			cur_len = 1
	if cur_len > best_run_len:
		best_run_len = cur_len
		best_run_start = cur_start

	var needs_relief: bool = (elev_set.size() < 2) or (best_run_len >= 6 and prng.randf() < 0.88)
	if needs_relief and reach_relief.size() >= 8:
		var sculpted: int = 0
		# Prefer modifying a 1-to-3 tile span outside the nest footprint (either a 1-tile depression or raised shelf).
		var candidate_spans: Array = []
		for i in range(reach_relief.size()):
			var rp: Vector2i = reach_relief[i]
			if nest_x_set.has(rp.x):
				continue
			# Check if left/right neighbors allow a gentle 1-tile step without creating a 2-tile cliff or sawtooth.
			var left_y: int = int(col_floor_post.get(rp.x - 1, rp.y))
			var right_y: int = int(col_floor_post.get(rp.x + 1, rp.y))
			var can_dip: bool = (rp.y + 1 <= H - 4) and absi((rp.y + 1) - left_y) <= 1 and absi((rp.y + 1) - right_y) <= 1
			var can_raise: bool = (rp.y - 1 >= 4) and not cells.has(rp + Vector2i.UP * 2) and absi((rp.y - 1) - left_y) <= 1 and absi((rp.y - 1) - right_y) <= 1
			if can_dip or can_raise:
				var is_edge: bool = (i <= 2 or i >= reach_relief.size() - 3)
				var is_in_flat: bool = (i >= best_run_start and i < best_run_start + best_run_len)
				candidate_spans.append({
					"pos": rp, "can_dip": can_dip, "can_raise": can_raise,
					"score": (2.0 if is_in_flat else 0.5) + (0.8 if is_edge else 0.2) + prng.randf_range(0.0, 1.2)
				})
		candidate_spans.sort_custom(func(a, b) -> bool: return float(a["score"]) > float(b["score"]))
		for cand in candidate_spans:
			if sculpted >= 2:
				break
			var cp: Vector2i = cand["pos"]
			# Avoid modifying immediately adjacent to an already sculpted cell unless forming a 2-tile shelf.
			var do_raise: bool = cand["can_raise"] and (not cand["can_dip"] or prng.randf() < 0.55)
			if do_raise:
				# Raise 1-to-2 tiles into a natural geological shelf/basalt step.
				var span_w: int = 2 if (prng.randf() < 0.6 and not nest_x_set.has(cp.x + 1) and col_floor_post.get(cp.x + 1, -99) == cp.y) else 1
				var ok_raise: bool = true
				for sx in range(span_w):
					var tp := Vector2i(cp.x + sx, cp.y)
					if nest_x_set.has(tp.x) or cells.has(tp + Vector2i.UP * 2):
						ok_raise = false
						break
				if ok_raise:
					for sx in range(span_w):
						var tp := Vector2i(cp.x + sx, cp.y)
						cells[tp] = ROCK
						air.erase(tp)
						start_chamber_cells.erase(tp)
						open_cell(tp + Vector2i.UP, 0.98)
						start_chamber_cells[tp + Vector2i.UP] = true
						col_floor_post[tp.x] = tp.y - 1
					sculpted += 1
			elif cand["can_dip"]:
				# Carve a natural 1-to-2 tile soil depression.
				var span_w: int = 2 if (prng.randf() < 0.45 and not nest_x_set.has(cp.x + 1) and col_floor_post.get(cp.x + 1, -99) == cp.y) else 1
				var ok_dip: bool = true
				for sx in range(span_w):
					var tp := Vector2i(cp.x + sx, cp.y + 1)
					if nest_x_set.has(tp.x) or protected_solid.has(tp) or tp.y >= H - 3:
						ok_dip = false
						break
				if ok_dip:
					for sx in range(span_w):
						var tp := Vector2i(cp.x + sx, cp.y + 1)
						open_cell(tp, 0.98)
						start_chamber_cells[tp] = true
						col_floor_post[tp.x] = tp.y
					sculpted += 1

	# Ensure at least 10 walkable floor tiles are reachable from home_pos via innate movement
	# without flattening the chamber (only nudge a single blocked 2-tile step if isolated).
	var reach_init := _walkable_reachable(home_pos)
	if reach_init.size() < 10:
		generation_fallbacks.append("start_chamber_step_nudge")
		for dx in [-2, 2, -3, 3]:
			var nx: int = home_pos.x + dx
			if col_floor.has(nx):
				var target_y: int = clampi(int(col_floor[nx]), home_pos.y - 1, home_pos.y + 1)
				var gp := Vector2i(nx, target_y + 1)
				cells[gp] = ROCK
				air.erase(gp)
				protected_solid[gp] = true
				open_cell(Vector2i(nx, target_y), 0.98)
				open_cell(Vector2i(nx, target_y - 1), 0.98)
				start_chamber_cells[Vector2i(nx, target_y)] = true
				start_chamber_cells[Vector2i(nx, target_y - 1)] = true

	# Recount actual open air tiles in the starting chamber.
	var actual_start_air: int = 0
	for p in start_chamber_cells.keys():
		if not cells.has(p):
			actual_start_air += 1
	start_chamber_air_count = actual_start_air
	generated_pocket_count += 1

	# --- C. Procedural Asteroid Pockets (No Reserved Water Cavity; 25-35% Air Target) ---
	var pocket_id: Dictionary = {}
	for p in air.keys():
		pocket_id[p] = 1

	var target_air: int = prng.randi_range(470, 555)
	var next_pid: int = 2
	var attempts: int = 0
	var max_attempts: int = 540
	var large_count: int = 0
	var max_large: int = prng.randi_range(1, 2)
	var twin_count: int = 0
	var max_twins: int = prng.randi_range(1, 2)
	var types := ["small_cavity", "medium_chamber", "narrow_fissure", "large_chamber", "connected_twin", "winding_passage"]
	var type_weights := [26, 28, 16, 12, 10, 8]

	while air.size() < target_air and attempts < max_attempts:
		attempts += 1
		var roll: int = prng.randi_range(1, 100)
		var acc: int = 0
		var kind: String = "medium_chamber"
		for ti in types.size():
			acc += type_weights[ti]
			if roll <= acc:
				kind = types[ti]
				break
		if kind == "large_chamber" and large_count >= max_large:
			kind = "medium_chamber"
		if kind == "connected_twin" and twin_count >= max_twins:
			kind = "small_cavity"

		var px: int = prng.randi_range(4, W - 5)
		var py: int = prng.randi_range(4, H - 5)
		# Keep major new pockets outside the immediate core of the starting chamber.
		if px >= sx_min - 1 and px <= sx_max + 1 and py >= sy_min - 1 and py <= sy_max + 1:
			continue

		var carved: Array[Vector2i] = _sample_formation_cells(kind, Vector2i(px, py), prng, seed_val + attempts * 37)
		if carved.size() < 5 or carved.size() > 78:
			continue
		if air.size() + carved.size() > target_air + 35:
			continue

		# Favor geological separation (3-4 tiles), with occasional thin 1-2 tile rock barriers.
		var barrier_roll: float = prng.randf()
		var min_wall: int = 2 if barrier_roll < 0.60 else (3 if barrier_roll < 0.88 else 1)
		var valid: bool = true
		for p in carved:
			if p.x <= 1 or p.x >= W - 2 or p.y <= 1 or p.y >= H - 2:
				valid = false
				break
			if protected_solid.has(p):
				valid = false
				break
			for oy in range(-min_wall, min_wall + 1):
				for ox in range(-min_wall, min_wall + 1):
					var np := p + Vector2i(ox, oy)
					if pocket_id.has(np):
						valid = false
						break
				if not valid:
					break
			if not valid:
				break
		if not valid:
			continue

		for p in carved:
			open_cell(p, 0.08)
			pocket_id[p] = next_pid
		next_pid += 1
		generated_pocket_count += 1
		if kind == "large_chamber":
			large_count += 1
		elif kind == "connected_twin":
			twin_count += 1

	if air.size() < 415:
		generation_fallbacks.append("low_air_budget_relaxed_spacing")
		for fb in range(60):
			if air.size() >= 450:
				break
			var fx: int = prng.randi_range(4, W - 5)
			var fy: int = prng.randi_range(4, H - 5)
			if fx >= sx_min - 1 and fx <= sx_max + 1 and fy >= sy_min - 1 and fy <= sy_max + 1:
				continue
			var fcells := _sample_formation_cells("small_cavity", Vector2i(fx, fy), prng, seed_val + 9001 + fb * 19)
			var ok_fb: bool = fcells.size() >= 5
			for p in fcells:
				if p.x <= 1 or p.x >= W - 2 or p.y <= 1 or p.y >= H - 2 or protected_solid.has(p):
					ok_fb = false
					break
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						if pocket_id.has(p + Vector2i(ox, oy)):
							ok_fb = false
							break
					if not ok_fb:
						break
				if not ok_fb:
					break
			if ok_fb:
				for p in fcells:
					open_cell(p, 0.08)
					pocket_id[p] = next_pid
				next_pid += 1
				generated_pocket_count += 1

	# --- D. Geological Cleanup Pass (No Floating Stone Blocks, No Single-Cell Pinholes) ---
	_cleanup_pocket_geometry(protected_solid)

func _sample_formation_cells(kind: String, center: Vector2i, prng: RandomNumberGenerator, nseed: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var seen: Dictionary = {}
	if kind == "winding_passage":
		var cur := Vector2(float(center.x), float(center.y))
		var angle: float = prng.randf_range(0.0, TAU)
		var steps: int = prng.randi_range(6, 10)
		var thick: int = 1 if prng.randf() < 0.70 else 2
		for s in range(steps):
			var bp := Vector2i(int(round(cur.x)), int(round(cur.y)))
			for dy in range(0, thick):
				for dx in range(0, thick):
					var p := bp + Vector2i(dx, dy)
					if not seen.has(p):
						seen[p] = true
						result.append(p)
			angle += prng.randf_range(-0.52, 0.52)
			cur += Vector2(cos(angle), sin(angle) * 0.68)
		return result

	var lobes: Array = []
	if kind == "small_cavity":
		lobes.append({"c": Vector2(center), "rx": prng.randf_range(1.9, 3.1), "ry": prng.randf_range(1.4, 2.2), "flat_floor": false})
	elif kind == "medium_chamber":
		lobes.append({"c": Vector2(center), "rx": prng.randf_range(3.3, 4.9), "ry": prng.randf_range(2.0, 3.0), "flat_floor": true})
	elif kind == "narrow_fissure":
		lobes.append({"c": Vector2(center), "rx": prng.randf_range(1.4, 2.2), "ry": prng.randf_range(3.6, 5.4), "flat_floor": false})
	elif kind == "large_chamber":
		lobes.append({"c": Vector2(center), "rx": prng.randf_range(4.8, 6.4), "ry": prng.randf_range(2.6, 3.7), "flat_floor": true})
	else: # connected_twin
		var off_x: float = prng.randf_range(2.6, 4.0) * (-1.0 if prng.randf() < 0.5 else 1.0)
		var off_y: float = prng.randf_range(-1.4, 1.4)
		lobes.append({"c": Vector2(center), "rx": prng.randf_range(2.4, 3.6), "ry": prng.randf_range(1.8, 2.6), "flat_floor": true})
		lobes.append({"c": Vector2(center) + Vector2(off_x, off_y), "rx": prng.randf_range(2.2, 3.3), "ry": prng.randf_range(1.7, 2.5), "flat_floor": false})

	var tilt: float = prng.randf_range(-0.28, 0.28)
	var ct: float = cos(tilt)
	var st: float = sin(tilt)

	for lobe in lobes:
		var lc: Vector2 = lobe["c"]
		var rx: float = lobe["rx"]
		var ry: float = lobe["ry"]
		var flat_floor: bool = lobe["flat_floor"]
		var bx0: int = int(floor(lc.x - rx - 2.0))
		var bx1: int = int(ceil(lc.x + rx + 2.0))
		var by0: int = int(floor(lc.y - ry - 2.0))
		var by1: int = int(ceil(lc.y + ry + 2.0))
		for y in range(by0, by1 + 1):
			for x in range(bx0, bx1 + 1):
				var dx: float = float(x) - lc.x
				var dy: float = float(y) - lc.y
				# Slight rotational tilt & noise warp to avoid repetitive symmetric ovals.
				var rdx: float = (dx * ct - dy * st) / rx
				var rdy: float = (dx * st + dy * ct) / ry
				if flat_floor and dy > 0.0:
					rdy *= 1.28
				var warp: float = (_dirt_fbm(float(x), float(y), 0.30, nseed) - 0.5) * 0.62
				var rough: float = (_dirt_vnoise(float(x) * 0.65, float(y) * 0.65, nseed + 53) - 0.5) * 0.24
				if Vector2(rdx, rdy).length() + warp + rough < 0.96:
					var p := Vector2i(x, y)
					if not seen.has(p):
						seen[p] = true
						result.append(p)
	return result

func _cleanup_pocket_geometry(protected_solid: Dictionary) -> void:
	# 1. Fill isolated single-cell air pinholes completely surrounded by 4 solid cardinal walls.
	for p in air.keys():
		if water.has(p):
			continue
		var solid_nbs: int = 0
		for o in DIRECTIONS:
			if cells.has(p + o):
				solid_nbs += 1
		if solid_nbs == 4:
			cells[p] = ROCK
			air.erase(p)

	# 2. Flood-fill solid cells from outer bedrock; remove any floating solid islands.
	var anchored: Dictionary = {}
	var q: Array[Vector2i] = []
	for x in W:
		for y in [0, H - 1]:
			var bp := Vector2i(x, y)
			anchored[bp] = true
			q.append(bp)
	for y in range(1, H - 1):
		for x in [0, W - 1]:
			var bp := Vector2i(x, y)
			anchored[bp] = true
			q.append(bp)
	var qi: int = 0
	while qi < q.size():
		var cur: Vector2i = q[qi]
		qi += 1
		for o in DIRECTIONS:
			var nb: Vector2i = cur + o
			if cells.has(nb) and not anchored.has(nb):
				anchored[nb] = true
				q.append(nb)

	var floating_removed: int = 0
	for p in cells.keys():
		if not anchored.has(p) and not protected_solid.has(p):
			open_cell(p, 0.08)
			floating_removed += 1

	# 3. Guarantee outer bedrock boundary integrity.
	for x in W:
		for y in [0, H - 1]:
			var bp := Vector2i(x, y)
			cells[bp] = BEDROCK
			air.erase(bp)
	for y in range(1, H - 1):
		for x in [0, W - 1]:
			var bp := Vector2i(x, y)
			cells[bp] = BEDROCK
			air.erase(bp)

func _can_place_dirt(p: Vector2i, allow_ceiling: bool = false) -> bool:
	if cells.get(p) != ROCK:
		return false
	if p.x <= 0 or p.x >= W - 1 or p.y <= 0 or p.y >= H - 1:
		return false
	if not allow_ceiling:
		var up_open: bool = not cells.has(p + Vector2i.UP)
		var dn_open: bool = not cells.has(p + Vector2i.DOWN)
		if dn_open and not up_open:
			return false
	return true

func _generate_natural_dirt_distribution(seed_val: int) -> void:
	var drng := RandomNumberGenerator.new()
	drng.seed = seed_val * 131 + 17
	var protected: Dictionary = {}

	# 1. Pocket floor surface deposits & irregular sediment basins across ALL pockets
	#    (including the natural starting chamber — no flat prepared starting ledge or water shoreline).
	var floor_y_at_col: Dictionary = {}
	var floor_cells: Array[Vector2i] = []
	for x in range(1, W - 1):
		for y in range(2, H - 1):
			var p := Vector2i(x, y)
			if cells.get(p) != ROCK:
				continue
			if cells.has(p + Vector2i.UP):
				continue
			floor_cells.append(p)
			if not floor_y_at_col.has(x):
				floor_y_at_col[x] = []
			floor_y_at_col[x].append(y)

	# First pass: score qualifying floor cells so narrow 1-tile pockets never sprout tall vertical columns.
	var floor_qual: Dictionary = {}
	var floor_score: Dictionary = {}
	var thresh: float = 0.54
	for p in floor_cells:
		var wall_l: bool = cells.has(p + Vector2i(-1, -1))
		var wall_r: bool = cells.has(p + Vector2i(1, -1))
		var step_l: bool = cells.has(p + Vector2i(-2, -1))
		var step_r: bool = cells.has(p + Vector2i(2, -1))
		var dep_score: float = 0.0
		if wall_l:
			dep_score += 0.13
		if wall_r:
			dep_score += 0.13
		if step_l:
			dep_score += 0.06
		if step_r:
			dep_score += 0.06
		var elev_bias: float = (float(p.y) / float(H - 1)) * 0.12
		var patch_n: float = _dirt_fbm(float(p.x), float(p.y) * 0.85, 0.14, seed_val + 137)
		var score: float = patch_n + dep_score + elev_bias
		if score > thresh:
			floor_qual[p] = true
			floor_score[p] = score

	for p in floor_cells:
		if not floor_qual.has(p):
			continue
		var score: float = float(floor_score[p])
		# Check lateral floor continuity so isolated 1-tile notches stay shallow (1 tile) instead of forming vertical columns.
		var has_lat_l: bool = floor_qual.has(p + Vector2i.LEFT) or floor_qual.has(p + Vector2i(-1, -1)) or floor_qual.has(p + Vector2i(-1, 1))
		var has_lat_r: bool = floor_qual.has(p + Vector2i.RIGHT) or floor_qual.has(p + Vector2i(1, -1)) or floor_qual.has(p + Vector2i(1, 1))
		var excess: float = clampf((score - thresh) / 0.34, 0.0, 1.0)
		var depth_n: float = _dirt_fbm(float(p.x), float(p.y) * 0.45, 0.22, seed_val + 263)
		var raw_depth: float = 1.0 + excess * (1.35 + depth_n * 2.15)
		var max_d: int = 4 if (has_lat_l and has_lat_r) else (2 if (has_lat_l or has_lat_r) else 1)
		var target_depth: int = clampi(int(round(raw_depth)), 1, max_d)
		for k in range(target_depth):
			var dp := Vector2i(p.x, p.y + k)
			var allow_thin_bridge: bool = (k == 0)
			if _can_place_dirt(dp, allow_thin_bridge):
				cells[dp] = DIRT
			else:
				break

	# 3. Occasional irregular organic buried sediment deposits inside deep basalt (3-5 lenses).
	#    Grown organically from a seed cell with horizontal bias to avoid rectangular blocks or diagonal chains.
	var buried_candidates: Array[Vector2i] = []
	for x in range(4, W - 4):
		for y in range(4, H - 4):
			var c := Vector2i(x, y)
			if cells.get(c) != ROCK:
				continue
			var deep_rock: bool = true
			for oy in range(-1, 3):
				for ox in range(-1, 2):
					var np := c + Vector2i(ox, oy)
					if cells.get(np) != ROCK:
						deep_rock = false
						break
				if not deep_rock:
					break
			if deep_rock:
				buried_candidates.append(c)

	var buried_centers: Array[Vector2i] = []
	var target_buried: int = drng.randi_range(4, 6)
	var attempts: int = 0
	while buried_centers.size() < target_buried and buried_candidates.size() > 0 and attempts < 80:
		attempts += 1
		var cand: Vector2i = buried_candidates[drng.randi_range(0, buried_candidates.size() - 1)]
		var far_enough: bool = true
		for prev in buried_centers:
			if cand.distance_to(prev) < 9.0:
				far_enough = false
				break
		if not far_enough:
			continue
		# Grow an organic horizontal-biased connected blob (8-16 tiles, irregular non-rectangular silhouette).
		var target_size: int = drng.randi_range(8, 15)
		var blob: Array[Vector2i] = [cand]
		var blob_set: Dictionary = {cand: true}
		var grow_tries: int = 0
		while blob.size() < target_size and grow_tries < 60:
			grow_tries += 1
			var base_p: Vector2i = blob[drng.randi_range(0, blob.size() - 1)]
			var dir_roll: float = drng.randf()
			var step_off: Vector2i = Vector2i.LEFT if dir_roll < 0.34 else (Vector2i.RIGHT if dir_roll < 0.68 else (Vector2i.DOWN if dir_roll < 0.86 else Vector2i.UP))
			var np := base_p + step_off
			if blob_set.has(np):
				continue
			if absf(float(np.x - cand.x)) > 4.0 or absf(float(np.y - cand.y)) > 2.0:
				continue
			if _can_place_dirt(np, false):
				blob.append(np)
				blob_set[np] = true
		if blob.size() >= 6:
			buried_centers.append(cand)
			for bp in blob:
				cells[bp] = DIRT

	# 4. Cleanup pass: eliminate ceiling-only hanging dirt, isolated 1-tile dirt, and 1-wide vertical spikes.
	for p in cells.keys():
		if cells[p] != DIRT or protected.has(p):
			continue
		var up_open: bool = not cells.has(p + Vector2i.UP)
		var dn_open: bool = not cells.has(p + Vector2i.DOWN)
		if dn_open and not up_open:
			cells[p] = ROCK
	for _pass in range(2):
		for p in cells.keys():
			if cells[p] != DIRT or protected.has(p):
				continue
			var has_l: bool = cells.get(p + Vector2i.LEFT) == DIRT
			var has_r: bool = cells.get(p + Vector2i.RIGHT) == DIRT
			var has_u: bool = cells.get(p + Vector2i.UP) == DIRT
			var has_d: bool = cells.get(p + Vector2i.DOWN) == DIRT
			var nbs: int = int(has_l) + int(has_r) + int(has_u) + int(has_d)
			# Remove isolated single-cell dirt or narrow 1-wide downward hanging spikes.
			if nbs == 0:
				cells[p] = ROCK
			elif not has_l and not has_r and has_u and not has_d:
				cells[p] = ROCK

func _seed_natural_starting_vegetation(seed_val: int) -> void:
	var vrng := RandomNumberGenerator.new()
	vrng.seed = seed_val * 541 + 89
	var nest_set: Dictionary = {}
	for nq in nest_footprint(home_pos):
		nest_set[nq] = true

	var reachable := _walkable_reachable(home_pos)
	var soil_spots: Array[Vector2i] = []
	var rock_spots: Array[Vector2i] = []
	for p in reachable:
		if nest_set.has(p) or machines.has(p):
			continue
		var ground_t: int = cells.get(p + Vector2i.DOWN, 0)
		if ground_t == DIRT:
			soil_spots.append(p)
		elif ground_t == ROCK:
			rock_spots.append(p)

	# Ensure enough reachable soil surfaces exist for 3 Sunberry bushes + 4 Reeds without flattening terrain.
	# Prefer lower/depression rock floor cells if natural sediment left fewer than 8 soil tiles.
	if soil_spots.size() < 8 and not rock_spots.is_empty():
		var rock_score: Dictionary = {}
		for rp_key in rock_spots:
			rock_score[rp_key] = float(rp_key.y) + vrng.randf_range(-0.3, 0.3)
		rock_spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var sa: float = float(rock_score[a])
			var sb: float = float(rock_score[b])
			if sa != sb:
				return sa > sb
			return a.x < b.x if a.y == b.y else a.y > b.y
		)
		var need: int = mini(8 - soil_spots.size(), rock_spots.size())
		for i in range(need):
			var rp: Vector2i = rock_spots[i]
			var gp := rp + Vector2i.DOWN
			if cells.get(gp) == ROCK:
				cells[gp] = DIRT
				var sub := gp + Vector2i.DOWN
				if _can_place_dirt(sub, false) and vrng.randf() < 0.65:
					cells[sub] = DIRT
				soil_spots.append(rp)

	# Preserve occasional exposed basalt between soil deposits on higher/non-depression floor tiles
	# when plenty of reachable soil exists (keep >= 8 soil tiles for 3 bushes + 4 reeds).
	if soil_spots.size() >= 9 and rock_spots.size() < 2:
		var expose_cands: Array[Vector2i] = []
		for sp in soil_spots:
			if sp.y <= home_pos.y:
				expose_cands.append(sp)
		if not expose_cands.is_empty():
			var expose_n: int = mini(mini(2 - rock_spots.size(), soil_spots.size() - 8), expose_cands.size())
			for _ei in range(expose_n):
				var pick_idx: int = vrng.randi_range(0, expose_cands.size() - 1)
				var ep: Vector2i = expose_cands[pick_idx]
				expose_cands.remove_at(pick_idx)
				var gp: Vector2i = ep + Vector2i.DOWN
				if cells.get(gp) == DIRT:
					cells[gp] = ROCK
					soil_spots.erase(ep)
					rock_spots.append(ep)

	# Shuffle soil spots deterministically and bias toward natural clusters & varied elevations.
	var avail: Array[Vector2i] = soil_spots.duplicate()
	for i in range(avail.size() - 1, 0, -1):
		var j: int = vrng.randi_range(0, i)
		var tmp: Vector2i = avail[i]
		avail[i] = avail[j]
		avail[j] = tmp

	# Place 3 Sunberry bushes (3 x 2,400 = 7,200 kcal/cycle -> feeds 6 normal adult Glimmers).
	# Allow irregular spacing, small clusters, and different elevations.
	var bush_positions: Array[Vector2i] = []
	for _b in range(3):
		if avail.is_empty():
			generation_fallbacks.append("insufficient_soil_for_bush")
			break
		var best_idx: int = 0
		var best_score: float = -999.0
		for idx in avail.size():
			var cand: Vector2i = avail[idx]
			var score: float = vrng.randf_range(0.0, 2.0)
			# Favor varied elevations and organic non-symmetric spread across the chamber.
			if not bush_positions.is_empty():
				var min_d: float = 999.0
				var same_y: bool = false
				for bp in bush_positions:
					min_d = minf(min_d, cand.distance_to(bp))
					if bp.y == cand.y:
						same_y = true
				if not same_y:
					score += 0.95
				if min_d >= 2.0 and min_d <= 6.0:
					score += 1.2
				elif min_d < 1.5:
					score += 0.35
			if score > best_score:
				best_score = score
				best_idx = idx
		var chosen: Vector2i = avail[best_idx]
		avail.remove_at(best_idx)
		machines[chosen] = BUSH
		food[chosen] = BUSH_INIT_KCAL
		food_version += 1
		bush_positions.append(chosen)

	# Place 4 native Reeds naturally across remaining reachable soil surfaces (favoring small clusters).
	var reed_positions: Array[Vector2i] = []
	for _r in range(4):
		if avail.is_empty():
			generation_fallbacks.append("insufficient_soil_for_reed")
			break
		var best_idx: int = 0
		var best_score: float = -999.0
		for idx in avail.size():
			var cand: Vector2i = avail[idx]
			var score: float = vrng.randf_range(0.0, 2.0)
			# Allow natural small clusters near other reeds or bushes.
			for rp in reed_positions:
				if cand.distance_to(rp) <= 2.2:
					score += 1.0
					break
			for bp in bush_positions:
				if cand.distance_to(bp) <= 2.2:
					score += 0.65
					break
			if score > best_score:
				best_score = score
				best_idx = idx
		var chosen: Vector2i = avail[best_idx]
		avail.remove_at(best_idx)
		machines[chosen] = REED
		reeds[chosen] = 0
		reed_positions.append(chosen)

func glimmer(n,p,color,appearance_dict = null):
	var app: Dictionary = appearance_dict if AppearanceCodec.is_valid_dict(appearance_dict) else AppearanceCodec.generate_individual_dict(AppearanceCodec.make_deterministic_seed(world_seed, str(n), born + crew.size()))
	return {"name":n,"pos":p,"from":p,"move":0.0,"face":-1 if color == 2 else 1,
		"job":null,"reserve":1.0,"work":false,"color":color,"age":0,"kcal":900,
		"starving":0,"fed_until":0,"fertility":0,"offspring":0,"seeking":false,"feast":false,
		"eating":0,"source":null,"bed":null,"sleep":0,"rest_due":false,"stamina":1.0,"cargo":{},"equipped_tool":"",
		"appearance_seed":int(app.get("appearance_seed", 0)),"appearance":app}

func seed_reeds():
	for site in REEDS:
		var spot = null
		for p in air:
			if not solid(p+Vector2i.DOWN) or machines.has(p) or jobs.has(p) or jobs.has(p+Vector2i.DOWN):
				continue
			if spot == null or p.distance_squared_to(site) < spot.distance_squared_to(site):
				spot = p
		if spot != null:
			machines[spot] = REED
			reeds[spot] = 0

func success():
	actions += 1
	rp += 1

static func fruit_mass(kcal):
	if kcal == 0:
		return "0 kg"
	if kcal < KCAL_PER_KG:
		return "%d g"%kcal
	return String.num(float(kcal)/KCAL_PER_KG,3)+" kg"

static func food_units(kcal: int) -> int:
	return ceili(float(kcal) / FOOD_UNIT_KCAL) if kcal > 0 else 0

func current_block(t: int = ticks) -> int:
	return int((t % DAY) / BLOCK_TICKS)

func block_mode(idx: int) -> int:
	if schedule.size() != SCHEDULE_BLOCKS:
		return SCHED_WORK
	return int(schedule[clampi(idx, 0, SCHEDULE_BLOCKS - 1)])

func set_schedule_block(idx: int, mode: int) -> void:
	if schedule.size() != SCHEDULE_BLOCKS:
		apply_schedule_preset("auto")
	if idx >= 0 and idx < SCHEDULE_BLOCKS:
		schedule[idx] = clampi(mode, SCHED_WORK, SCHED_SLEEP)

func apply_schedule_preset(preset: String) -> void:
	schedule.clear()
	for i in SCHEDULE_BLOCKS:
		schedule.append(SCHED_WORK)
	if preset == "balanced":
		schedule[6] = SCHED_EAT
		schedule[18] = SCHED_SLEEP
		schedule[19] = SCHED_SLEEP
	elif preset == "feast":
		schedule[6] = SCHED_EAT
		schedule[17] = SCHED_EAT
		schedule[18] = SCHED_SLEEP
		schedule[19] = SCHED_SLEEP

func seed_stones():
	for p in LEDGE_STONES:
		if air.has(p):
			drop(p, "Stone", 1)

func drop(p,material,kg):
	while air.has(p+Vector2i.DOWN):
		p += Vector2i.DOWN
	if not drops.has(p):
		drops[p] = {}
	var heap = drops[p]
	heap[material] = heap.get(material,0)+kg

func settle_drops():
	# A support block may have been dug out under an existing order.
	for p in drops.keys():
		if not air.has(p+Vector2i.DOWN):
			continue
		if jobs.has(p) and jobs[p].kind == COLLECT:
			finish(p)
		var heap = drops[p]
		drops.erase(p)
		for material in heap:
			drop(p,material,heap[material])

func ground_kg(material):
	var total = 0
	for heap in drops.values():
		total += heap.get(material,0)
	return total

# Cores occupy distinct columns and can only fall vertically.
func core_target(origin):
	if cells.get(origin) == CORE:
		return origin
	for p in drops:
		if p.x == origin.x and drops[p].has("Lumen core"):
			return p
	return null

func discover(material):
	if materials.has(material):
		return
	materials[material] = true
	if material not in Research.BASIC:
		rp += Research.DISCOVERY_BONUS
		notices.append("Discovered %s   +%d RP"%[material,Research.DISCOVERY_BONUS])

func unlocked(tool):
	if tool in [HARVEST,DIG,CANCEL]:
		return true
	var building = registry.get_building(tool)
	return building != null and Research.INVENTIONS.has(building.display_name) and known.has(building.display_name)

func toolbar():
	var tools = []
	for tool in SHORTCUTS.values():
		if unlocked(tool):
			tools.append(tool)
	return tools

func toolbar_for(tab: String) -> Array:
	var source = BUILD_TOOLS if tab == "buildings" else ACTION_TOOLS
	var out = []
	for t in source:
		if unlocked(t):
			out.append(t)
	return out

func seed_grove():
	for site in SHRUBS:
		# An older settlement may have built over a new plant site.
		var spot = null
		for p in air:
			if not solid(p+Vector2i.DOWN) or machines.has(p) or jobs.has(p) or jobs.has(p+Vector2i.DOWN):
				continue
			if spot == null or p.distance_squared_to(site) < spot.distance_squared_to(site):
				spot = p
		if spot != null:
			if cells.get(spot + Vector2i.DOWN) == SUN:
				cells[spot + Vector2i.DOWN] = DIRT
			machines[spot] = BUSH
			food[spot] = BUSH_INIT_KCAL
			food_version += 1

func stock():
	var kcal = 0
	for amount in food.values():
		kcal += amount
	for pile in piles:
		kcal += pile.kcal
	return kcal

func food_production_per_cycle() -> int:
	var intervals: int = DAY / BUSH_GROW_INTERVAL
	var total := 0
	for p in food:
		if machines[p] == BUSH:
			total += BUSH_GROW_KCAL * intervals
		elif active.has(p):
			total += FARM_GROW_KCAL * intervals
	return total

func supported():
	return food_production_per_cycle() / ADULT_KCAL_PER_CYCLE

func calorie_burn(c, tick_num: int = ticks) -> int:
	var adult: bool = c.age >= MATURITY
	var fed: bool = well_fed(c)
	if adult:
		return 1 + (1 if fed and tick_num % 4 == 0 else 0)
	if fed:
		var m: int = tick_num % 8
		return 1 if (m == 0 or m == 2 or m == 4 or m == 6 or m == 7) else 0
	return 1 if tick_num % 2 == 0 else 0

func demand_kcal_per_cycle(include_eggs: bool = false) -> int:
	var total := 0
	for c in crew:
		total += ADULT_KCAL_PER_CYCLE if c.age >= MATURITY else HATCHLING_KCAL_PER_CYCLE
	if include_eggs:
		total += eggs.size() * HATCHLING_KCAL_PER_CYCLE
	return total

func mature_demand_kcal_per_cycle() -> int:
	return (crew.size() + eggs.size()) * ADULT_KCAL_PER_CYCLE

func well_fed(c):
	return ticks < c.fed_until

func productivity(c):
	if c.kcal == 0:
		return 0.5
	return 1.25 if well_fed(c) else 1.0

func egg_rate(c):
	if c.age < MATURITY or c.kcal == 0:
		return 0
	return 2 if well_fed(c) else 1

func state_of(c):
	if c.sleep > 0: return "Sleeping"
	if c.get("cargo",{}).has("site"): return "Supplying"
	if carried(c) != null or not c.get("cargo",{}).is_empty(): return "Storing"
	if c.kcal == 0: return "Starving"
	if c.eating > 0: return "Eating"
	if c.seeking: return "Foraging"
	if c.get("stamina",1.0) <= STAMINA_LOW: return "Tired"
	if well_fed(c): return "Well fed"
	if c.age < MATURITY: return "Hatchling"
	return "Fed"

func unassign(c):
	if c.job != null:
		if c.get("cargo",{}).has("site"):
			drop_cargo(c)
		jobs[c.job].worker = -1
		jobs[c.job].erase("supply_source")
		c.work = false
		c.job = null

# A batch keeps its own freshness when split, carried, stored or dropped.
# It spends two units per tick in the open and one under a woven cover.
func pile_at(p):
	var first = null
	for batch in piles:
		if batch.pos == p and batch.carrier == "" and (first == null or batch.life < first.life):
			first = batch
	return first

func loose_at(p):
	for item in piles:
		if item.pos == p and not item.stored and item.carrier == "":
			return item
	return null

func carried(c):
	for batch in piles:
		if batch.carrier == c.name:
			return batch
	return null

func carry_cap(c) -> int:
	return 5 if c.age < MATURITY else CARRY_CAP

func carrying_kg(c) -> int:
	return int(c.get("cargo",{}).get("kg",0))

func stored_kg(p) -> int:
	var total := 0
	var box = storage.get(p,{})
	for mat in box:
		total += int(box[mat])
	return total

func storage_space(p) -> int:
	return maxi(0, NEST_MAT_CAP - stored_kg(p))

func store_in_nest(p, material: String, kg: int) -> void:
	if kg <= 0:
		return
	var box = storage.get(p,{})
	box[material] = int(box.get(material,0)) + kg
	storage[p] = box
	add_stock(material, kg)
	discover(material)

func deduct_from_storage(material: String, kg: int) -> void:
	var left := kg
	for p in storage.keys():
		if left <= 0:
			break
		var box = storage[p]
		var have := int(box.get(material,0))
		if have <= 0:
			continue
		var take := mini(have, left)
		box[material] = have - take
		if box[material] <= 0:
			box.erase(material)
		if box.is_empty():
			storage.erase(p)
		left -= take

func drop_cargo(c):
	var batch = carried(c)
	if batch != null:
		batch.pos = c.pos
		batch.carrier = ""
		batch.ready = ticks+30
	var cargo = c.get("cargo",{})
	if not cargo.is_empty():
		drop(c.pos, cargo.material, int(cargo.kg))
		c.cargo = {}

func stored(p):
	var kcal = 0
	for batch in piles:
		if batch.stored and batch.pos == p:
			kcal += batch.kcal
	return kcal

func stored_food_units(p) -> int:
	return food_units(stored(p))

func loose_food_units() -> int:
	var kcal := 0
	for batch in piles:
		if not batch.stored and batch.carrier == "":
			kcal += int(batch.kcal)
	return food_units(kcal)

func stored_food_units_total() -> int:
	var total := 0
	for p in machines:
		if machines[p] == NEST:
			total += stored_food_units(p)
	return total

func age_supplies():
	for i in range(piles.size()-1,-1,-1):
		var batch = piles[i]
		batch.life -= 1 if batch.stored else 2
		if batch.life <= 0:
			spoiled += batch.kcal
			piles.remove_at(i)
			food_version += 1
			continue
		if not batch.stored and batch.carrier == "":
			while air.has(batch.pos+Vector2i.DOWN):
				batch.pos += Vector2i.DOWN
	for egg in eggs:
		while air.has(egg.pos+Vector2i.DOWN):
			egg.pos += Vector2i.DOWN

func harvest(p,amount = 3600):
	if machines.get(p) == REED:
		if ticks < reeds[p]:
			return false
		drop(p,"Fiber",FIBER_KG)
		reeds[p] = ticks+DAY/2
		discover("Fiber")
	elif food.get(p,0) > 0:
		var picked = mini(amount,food[p])
		food[p] -= picked
		piles.append({"pos":p,"kcal":picked,"life":2*DAY,"stored":false,"carrier":"","ready":ticks+30})
		food_version += 1
		discover("Fruit")
	else:
		return false
	success()
	return true

func has_reachable_food(c) -> bool:
	if c.eating > 0:
		return true
	var key = c.name
	var cached = _food_cache.get(key)
	if cached != null and cached.rev == revision and cached.ver == food_version and cached.pos == c.pos and ticks - cached.tick < FOOD_RECHECK_TICKS:
		return cached.ok
	var sources = []
	for batch in piles:
		if batch.carrier == "":
			sources.append(batch.pos)
	for p in food:
		if food[p] > 0:
			sources.append(p)
	var ok := false
	if not sources.is_empty():
		for src in sources:
			var diff = (c.pos - src).abs()
			if diff.x <= 1 and diff.y <= 1:
				ok = true
				break
		if not ok:
			ok = not route(c.pos, sources, false, true).is_empty()
	_food_cache[key] = {"tick": ticks, "rev": revision, "ver": food_version, "pos": c.pos, "ok": ok}
	return ok

func wants_food(c) -> bool:
	if c.kcal <= HUNGRY:
		c.seeking = true
	if not c.seeking:
		return false
	var target: int = MAX_KCAL if c.get("feast", false) else SATIATED
	if c.kcal >= target:
		c.seeking = false
		c.feast = false
		c.eating = 0
		c.source = null
		return false
	return has_reachable_food(c)

func feed(c):
	if c.kcal <= HUNGRY:
		c.seeking = true
	if not c.seeking:
		return false
	var target: int = MAX_KCAL if c.get("feast",false) else SATIATED
	if c.kcal >= target:
		c.seeking = false
		c.feast = false
		c.eating = 0
		c.source = null
		return false
	if c.eating > 0:
		var p = c.source
		var batch = pile_at(p)
		if batch != null and c.pos.distance_squared_to(p) <= 2:
			c.eating -= 1
			if c.eating == 0:
				var bite = mini(target-c.kcal,batch.kcal)
				batch.kcal -= bite
				if batch.kcal == 0:
					piles.erase(batch)
				food_version += 1
				c.kcal += bite
				c.source = null
				c.seeking = c.kcal < target
				if c.kcal >= target:
					c.feast = false
				if c.kcal == MAX_KCAL:
					c.fed_until = ticks+DAY
				success()
			return true
		c.eating = 0
		c.source = null
	var sources = []
	for batch in piles:
		if batch.carrier == "":
			sources.append(batch.pos)
	var path = route(c.pos,sources,false,true) if not sources.is_empty() else []
	if path.is_empty():
		sources.clear()
		for p in food:
			if food[p] > 0:
				sources.append(p)
		if sources.is_empty():
			return false
		path = route(c.pos,sources,false,true)
	if path.is_empty():
		return false
	unassign(c)
	if path[1] != c.pos:
		walk(c,path[1])
	else:
		var p = path[0]
		if pile_at(p) == null:
			# Pick only what this meal needs. An explicit order strips the plant.
			harvest(p,maxi(10,target-c.kcal+10))
			if jobs.has(p) and jobs[p].kind == HARVEST and food[p] == 0:
				finish(p)
		c.source = p
		c.eating = 10
		if p.x != c.pos.x:
			c.face = signi(p.x-c.pos.x)
	return true

func haul(c):
	if piles.is_empty() or not built_nest:
		return false
	var batch = carried(c)
	var destinations = []
	for p in machines:
		if machines[p] == NEST and stored(p) < NEST_CAP:
			destinations.append(p)
	if destinations.is_empty():
		drop_cargo(c)
		return false
	if batch == null:
		var loose = []
		for item in piles:
			if not item.stored and item.carrier == "" and ticks >= item.ready:
				loose.append(item.pos)
		if loose.is_empty():
			return false
		var fetch = route(c.pos,loose,false,true)
		if fetch.is_empty() or route(fetch[1],destinations,false,true).is_empty():
			return false
		if fetch[1] != c.pos:
			walk(c,fetch[1])
			return true
		batch = loose_at(fetch[0])
		if batch == null:
			return false
		batch.carrier = c.name
	var path = route(c.pos,destinations,false,true)
	if path.is_empty():
		drop_cargo(c)
		return false
	if path[1] != c.pos:
		walk(c,path[1])
		batch.pos = c.pos
	else:
		var space = NEST_CAP-stored(path[0])
		if batch.kcal > space:
			var rest = batch.duplicate()
			rest.kcal -= space
			rest.pos = c.pos
			rest.carrier = ""
			rest.ready = ticks+30
			piles.append(rest)
			batch.kcal = space
		batch.pos = path[0]
		batch.stored = true
		batch.carrier = ""
		success()
	return true

# Avoid moving material out from under a builder heading for a pile.
func storage_candidate(heap):
	for material in heap:
		if heap[material] > reserved_kg(material):
			return material
	return ""

func haul_material(c, requested = null) -> bool:
	var cargo = c.get("cargo",{})
	var destinations = []
	var max_space := 0
	for p in machines:
		if machines[p] == NEST:
			var sp := storage_space(p)
			if sp > 0:
				destinations.append(p)
				max_space = maxi(max_space, sp)
	if destinations.is_empty():
		if not cargo.is_empty():
			drop_cargo(c)
		return false
	if cargo.is_empty():
		if drops.is_empty():
			return false
		var loose = []
		for p in drops:
			if requested != null and p != requested:
				continue
			if storage_candidate(drops[p]) != "" and not (jobs.has(p) and jobs[p].kind == COLLECT):
				loose.append(p)
		if loose.is_empty():
			return false
		var fetch = route(c.pos, loose, false, true)
		if fetch.is_empty() or route(fetch[1], destinations, false, true).is_empty():
			return false
		if fetch[1] != c.pos:
			walk(c, fetch[1])
			return true
		var heap = drops.get(fetch[0], {})
		if heap.is_empty():
			return false
		var mat = storage_candidate(heap)
		var take := mini(int(heap[mat]) - reserved_kg(mat), mini(carry_cap(c), max_space))
		if take <= 0:
			return false
		withdraw(drops,fetch[0],mat,take)
		c.cargo = {"material": mat, "kg": take}
		cargo = c.cargo
	var path = route(c.pos, destinations, false, true)
	if path.is_empty():
		drop_cargo(c)
		return false
	if path[1] != c.pos:
		walk(c, path[1])
	else:
		var put := mini(int(cargo.kg), storage_space(path[0]))
		if put > 0:
			store_in_nest(path[0], str(cargo.material), put)
			cargo.kg = int(cargo.kg) - put
			success()
		if int(cargo.kg) <= 0:
			c.cargo = {}
	return true

func beds_used(p):
	var count = 0
	for c in crew:
		if c.bed == p:
			count += 1
	return count

func rest(c):
	if c.sleep > 0:
		var gain: float = 0.0125 if c.bed != null else 0.006
		c.stamina = minf(1.0, float(c.get("stamina", 1.0)) + gain)
		c.sleep = maxi(0, c.sleep - 1)
		if c.stamina >= 1.0 or c.sleep == 0:
			c.sleep = 0
			c.bed = null
			c.rest_due = false
			c.stamina = 1.0
			success()
		return true
	if not c.rest_due and float(c.get("stamina", 1.0)) > STAMINA_LOW:
		return false
	c.rest_due = true
	unassign(c)
	var beds = []
	for p in machines:
		if machines[p] == NEST and beds_used(p) < BEDS:
			beds.append(p)
	var path = route(c.pos,beds,false,true,true) if not beds.is_empty() else []
	if path.is_empty():
		c.sleep = ceili((1.0 - float(c.get("stamina", 0.0))) / 0.006)
	elif path[1] != c.pos:
		walk(c,path[1])
	else:
		c.bed = path[0]
		c.sleep = ceili((1.0 - float(c.get("stamina", 0.0))) / 0.0125)
	return true

func advance_lives():
	# Remove from the end so surviving job ownership can be reindexed safely.
	for id in range(crew.size()-1,-1,-1):
		var c = crew[id]
		var safe = air.get(c.pos,0.0) >= 0.15
		c.reserve = clampf(c.reserve + (0.012 if safe else -0.003),0.0,1.0)
		c.starving = c.starving+1 if c.kcal == 0 else 0
		c.fertility += egg_rate(c)
		if c.fertility >= EGG_COST:
			c.fertility -= EGG_COST
			c.offspring += 1
			laid += 1
			var site = c.pos
			for p in machines:
				if machines[p] == NEST:
					site = p
					break
			eggs.append({"parent":c.name,"hatch":ticks+INCUBATION,"color":c.color,"pos":site})
			success()
			notices.append(c.name+" laid an egg")
		var cause = ""
		if c.reserve <= 0.0:
			cause = "ran out of oxygen"
		elif c.starving >= STARVE_LIMIT:
			cause = "died of starvation"
		elif c.age >= LIFESPAN:
			cause = "died of old age"
		if cause != "":
			unassign(c)
			drop_cargo(c)
			crew.remove_at(id)
			for task in jobs.values():
				if task.worker > id:
					task.worker -= 1
			deaths += 1
			notices.append(c.name+" "+cause)
			if crew.is_empty() and eggs.is_empty():
				lost = c.name+" "+cause+". No eggs remain."
	while not eggs.is_empty() and eggs[0].hatch <= ticks:
		var egg = eggs.pop_front()
		born += 1
		var hatch_seed := AppearanceCodec.make_deterministic_seed(world_seed, "hatch:" + str(born), ticks)
		var child = glimmer("Bud "+str(born),egg.pos,egg.color,AppearanceCodec.generate_individual_dict(hatch_seed))
		crew.append(child)
		notices.append(child.name+" hatched from "+egg.parent+"'s egg")

func _generate_glowmoss_v34(p_seed: int) -> void:
	glowmoss_data = GlowmossGenerator.generate_for_world(self, p_seed)

func revalidate_glowmoss_near(changed_tiles: Array) -> Dictionary:
	if glowmoss_data == null or changed_tiles.is_empty():
		return {}
	return GlowmossHabitat.revalidate_near_tiles(self, glowmoss_data, changed_tiles)

func get_glowmoss_emitters() -> Array[Dictionary]:
	if glowmoss_data == null:
		return []
	return glowmoss_data.get_biological_emitters()

func open_cell(p, amount):
	cells.erase(p)
	dirt_richness.erase(p)
	dirt_moisture.erase(p)
	air[p] = amount
	# Remove any Veilcap V2 whose root support tile (pos + (0, 1)) was just excavated.
	var unsupported_vids: Array[int] = []
	for vc in veilcaps:
		if vc is Dictionary and vc.has("pos") and vc["pos"] is Vector2i:
			var sup: Vector2i = vc["pos"] + Vector2i(0, 1)
			if sup == p:
				unsupported_vids.append(int(vc.get("id", -1)))
	for vid in unsupported_vids:
		remove_veilcap(vid)
	revalidate_glowmoss_near([p])
	if drops.has(p+Vector2i.UP):
		settle_drops()

# --- Dirt richness & moisture (0..100 continuous per dirt cell) ---

static func _dirt_hash01(x: int, y: int, seed_val: int) -> float:
	var h: int = (x * 374761393) ^ (y * 668265263) ^ (seed_val * 1442695041)
	h = (h ^ (h >> 13)) * 1274126177
	return float(((h ^ (h >> 16)) & 0x7fffffff) % 10000) / 10000.0

static func _dirt_vnoise(x: float, y: float, seed_val: int) -> float:
	var xi: int = int(floor(x))
	var yi: int = int(floor(y))
	var xf: float = x - float(xi)
	var yf: float = y - float(yi)
	var u: float = xf * xf * (3.0 - 2.0 * xf)
	var v: float = yf * yf * (3.0 - 2.0 * yf)
	return lerpf(
		lerpf(_dirt_hash01(xi, yi, seed_val), _dirt_hash01(xi + 1, yi, seed_val), u),
		lerpf(_dirt_hash01(xi, yi + 1, seed_val), _dirt_hash01(xi + 1, yi + 1, seed_val), u),
		v
	)

static func _dirt_fbm(x: float, y: float, freq: float, seed_val: int) -> float:
	var n0: float = _dirt_vnoise(x * freq, y * freq, seed_val)
	var n1: float = _dirt_vnoise(x * freq * 2.15 + 11.3, y * freq * 2.15 + 7.7, seed_val + 97)
	return clampf(n0 * 0.68 + n1 * 0.32, 0.0, 1.0)

func _nearest_dist(p: Vector2i, sites: Array[Vector2i]) -> float:
	if sites.is_empty():
		return 9999.0
	var best_sq: float = 999999.0
	for s in sites:
		var dx: float = float(p.x - s.x)
		var dy: float = float(p.y - s.y)
		var dsq: float = dx * dx + dy * dy
		if dsq < best_sq:
			best_sq = dsq
	return sqrt(best_sq)

func _collect_dirt_context_sites() -> Dictionary:
	var water_sites: Array[Vector2i] = []
	for wp in water:
		if float(water[wp]) > 0.5:
			water_sites.append(wp)
	var flora_sites: Array[Vector2i] = []
	for mp in machines:
		var mk: int = int(machines[mp])
		if mk == BUSH or mk == REED or mk == FARM:
			flora_sites.append(mp)
	return {"water": water_sites, "flora": flora_sites}

func _compute_initial_dirt_richness(p: Vector2i, flora_sites: Array[Vector2i]) -> float:
	var seed_offset: int = (world_seed - DEFAULT_WORLD_SEED) * 7919
	var n: float = _dirt_fbm(float(p.x), float(p.y), float(DIRT_GEN["richness_freq"]), int(DIRT_GEN["richness_seed"]) + seed_offset)
	var base: float = lerpf(float(DIRT_GEN["richness_base_min"]), float(DIRT_GEN["richness_base_max"]), n)
	var f_rad: float = float(DIRT_GEN["flora_radius"])
	var f_dist: float = _nearest_dist(p, flora_sites)
	var f_boost: float = 0.0
	if f_dist < f_rad:
		var t: float = 1.0 - (f_dist / f_rad)
		f_boost = t * t * float(DIRT_GEN["flora_richness_boost"])
	return clampf(base + f_boost, DIRT_MIN_PCT, DIRT_MAX_PCT)

func _compute_initial_dirt_moisture(p: Vector2i, water_sites: Array[Vector2i]) -> float:
	var seed_offset: int = (world_seed - DEFAULT_WORLD_SEED) * 6271
	var n: float = _dirt_fbm(float(p.x), float(p.y), float(DIRT_GEN["moisture_freq"]), int(DIRT_GEN["moisture_seed"]) + seed_offset)
	var base: float = lerpf(float(DIRT_GEN["moisture_base_min"]), float(DIRT_GEN["moisture_base_max"]), n)
	var w_rad: float = float(DIRT_GEN["water_radius"])
	var w_dist: float = _nearest_dist(p, water_sites)
	var w_boost: float = 0.0
	if w_dist < w_rad:
		var t: float = 1.0 - (w_dist / w_rad)
		w_boost = t * t * float(DIRT_GEN["water_moisture_boost"])
	var depth_t: float = clampf(float(p.y) / float(H - 1), 0.0, 1.0)
	var d_boost: float = depth_t * float(DIRT_GEN["depth_moisture_boost"])
	return clampf(base + w_boost + d_boost, DIRT_MIN_PCT, DIRT_MAX_PCT)

func init_dirt_properties(preserve_existing: bool = false) -> void:
	var sites := _collect_dirt_context_sites()
	var water_sites: Array[Vector2i] = sites["water"]
	var flora_sites: Array[Vector2i] = sites["flora"]
	if not preserve_existing:
		dirt_richness.clear()
		dirt_moisture.clear()
	else:
		for p in dirt_richness.keys():
			if cells.get(p) != DIRT:
				dirt_richness.erase(p)
		for p in dirt_moisture.keys():
			if cells.get(p) != DIRT:
				dirt_moisture.erase(p)
	for p in cells:
		if cells[p] != DIRT:
			continue
		if not preserve_existing or not dirt_richness.has(p):
			dirt_richness[p] = _compute_initial_dirt_richness(p, flora_sites)
		else:
			dirt_richness[p] = clampf(float(dirt_richness[p]), DIRT_MIN_PCT, DIRT_MAX_PCT)
		if not preserve_existing or not dirt_moisture.has(p):
			dirt_moisture[p] = _compute_initial_dirt_moisture(p, water_sites)
		else:
			dirt_moisture[p] = clampf(float(dirt_moisture[p]), DIRT_MIN_PCT, DIRT_MAX_PCT)

func get_dirt_richness(p: Vector2i) -> float:
	if cells.get(p) != DIRT:
		return 0.0
	if not dirt_richness.has(p):
		var sites := _collect_dirt_context_sites()
		dirt_richness[p] = _compute_initial_dirt_richness(p, sites["flora"])
	return clampf(float(dirt_richness[p]), DIRT_MIN_PCT, DIRT_MAX_PCT)

func set_dirt_richness(p: Vector2i, value: float) -> void:
	if cells.get(p) != DIRT:
		return
	dirt_richness[p] = clampf(float(value), DIRT_MIN_PCT, DIRT_MAX_PCT)

func get_dirt_moisture(p: Vector2i) -> float:
	if cells.get(p) != DIRT:
		return 0.0
	if not dirt_moisture.has(p):
		var sites := _collect_dirt_context_sites()
		dirt_moisture[p] = _compute_initial_dirt_moisture(p, sites["water"])
	return clampf(float(dirt_moisture[p]), DIRT_MIN_PCT, DIRT_MAX_PCT)

func set_dirt_moisture(p: Vector2i, value: float) -> void:
	if cells.get(p) != DIRT:
		return
	dirt_moisture[p] = clampf(float(value), DIRT_MIN_PCT, DIRT_MAX_PCT)

func get_dirt_properties(p: Vector2i) -> Dictionary:
	return {
		"richness": get_dirt_richness(p),
		"moisture": get_dirt_moisture(p),
	}

func set_dirt_properties(p: Vector2i, richness: float, moisture: float) -> void:
	set_dirt_richness(p, richness)
	set_dirt_moisture(p, moisture)

# --- Persistent Background Geology (1 byte per valid world cell, independent of foreground) ---

static func is_valid_cell(p: Vector2i) -> bool:
	return p.x >= 0 and p.x < W and p.y >= 0 and p.y < H

static func _bg_index(x: int, y: int) -> int:
	return y * W + x

func get_background_material(p: Vector2i) -> int:
	if not is_valid_cell(p) or background_geology.size() != W * H:
		return BackgroundMaterial.BASALT
	return int(background_geology[_bg_index(p.x, p.y)])

func get_background_material_name(p: Vector2i) -> String:
	var mat: int = get_background_material(p)
	return str(BG_MATERIAL_NAMES.get(mat, "Basalt"))

func is_background_dirt(p: Vector2i) -> bool:
	return get_background_material(p) == BackgroundMaterial.DIRT

func is_background_basalt(p: Vector2i) -> bool:
	return get_background_material(p) == BackgroundMaterial.BASALT

func is_background_exposed(p: Vector2i) -> bool:
	return is_valid_cell(p) and not cells.has(p)

func set_background_material(p: Vector2i, material: int) -> void:
	if not is_valid_cell(p):
		return
	if background_geology.size() != W * H:
		background_geology.resize(W * H)
		background_geology.fill(BackgroundMaterial.BASALT)
	var idx := _bg_index(p.x, p.y)
	if background_geology[idx] != material:
		background_geology[idx] = material
		background_geology_revision += 1

static func _bg_derive_seed(base_seed: int, salt: int) -> int:
	var h: int = (base_seed * 1103515245 + salt * 2654435761) & 0x7FFFFFFF
	h = ((h ^ (h >> 15)) * 2246822519) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 3266489917) & 0x7FFFFFFF
	return (h ^ (h >> 16)) & 0x7FFFFFFF

static func _bg_hash01(x: int, y: int, seed_val: int) -> float:
	var h: int = (x * 374761393) ^ (y * 668265263) ^ (seed_val * 1442695041)
	h = (h ^ (h >> 13)) * 1274126177
	return float(((h ^ (h >> 16)) & 0x7FFFFFFF) % 100000) / 100000.0

static func _bg_vnoise(x: float, y: float, seed_val: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var xf := x - float(xi)
	var yf := y - float(yi)
	var u := xf * xf * (3.0 - 2.0 * xf)
	var v := yf * yf * (3.0 - 2.0 * yf)
	var a := _bg_hash01(xi, yi, seed_val)
	var b := _bg_hash01(xi + 1, yi, seed_val)
	var c := _bg_hash01(xi, yi + 1, seed_val)
	var d := _bg_hash01(xi + 1, yi + 1, seed_val)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)

static func _bg_smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _generate_background_geology(p_seed: int) -> void:
	# Deterministic geological generation using independent noise seeds derived from p_seed.
	# Correlates naturally with initial foreground geology without altering foreground terrain
	# or touching foreground RNG state.
	var s_warp_x := _bg_derive_seed(p_seed, 1019)
	var s_warp_y := _bg_derive_seed(p_seed, 2027)
	var s_macro  := _bg_derive_seed(p_seed, 3037)
	var s_detail := _bg_derive_seed(p_seed, 4051)
	var s_buried := _bg_derive_seed(p_seed, 5059)
	var s_angle  := _bg_derive_seed(p_seed, 6067)

	# Seed-specific slight geological dip angle (prevents repetitive horizontal bands across seeds)
	var dip_angle: float = lerpf(-0.42, 0.42, _bg_hash01(1, 1, s_angle))
	var cos_a: float = cos(dip_angle)
	var sin_a: float = sin(dip_angle)

	# Precompute foreground dirt mask and natural pocket-floor mask on the W x H grid.
	var fg_dirt := PackedByteArray()
	fg_dirt.resize(W * H)
	var pocket_floor := PackedByteArray()
	pocket_floor.resize(W * H)
	for y in H:
		for x in W:
			var p := Vector2i(x, y)
			var idx := _bg_index(x, y)
			if cells.get(p, -1) == DIRT:
				fg_dirt[idx] = 1
			# Pocket floor: open air directly resting on solid terrain, or solid ground right below open air
			if not cells.has(p) and y + 1 < H and cells.has(Vector2i(x, y + 1)):
				pocket_floor[idx] = 1
			elif cells.has(p) and y > 0 and not cells.has(Vector2i(x, y - 1)):
				pocket_floor[idx] = 1

	var raw := PackedByteArray()
	raw.resize(W * H)
	raw.fill(BackgroundMaterial.BASALT)

	for y in H:
		for x in W:
			var idx := _bg_index(x, y)
			# 1. Local foreground sediment thickness (radius-3 weighted kernel).
			# Thick/deep foreground dirt deposits score high; thin dirt veneers over stone stay low.
			var dirt_w_sum: float = 0.0
			var total_w: float = 0.0
			var floor_sed_w: float = 0.0
			for dy in range(-3, 4):
				var ny: int = y + dy
				if ny < 0 or ny >= H:
					continue
				for dx in range(-3, 4):
					var nx: int = x + dx
					if nx < 0 or nx >= W:
						continue
					var d2: float = float(dx * dx + dy * dy)
					if d2 > 10.0:
						continue
					var w: float = 1.0 / (1.0 + d2 * 0.42)
					total_w += w
					var nidx := _bg_index(nx, ny)
					if fg_dirt[nidx] == 1:
						dirt_w_sum += w
					if pocket_floor[nidx] == 1 and dy >= -2 and dy <= 2:
						floor_sed_w += w

			var fg_dirt_density: float = dirt_w_sum / maxf(0.0001, total_w)
			var floor_proximity: float = clampf(floor_sed_w * 0.24, 0.0, 1.0)

			# 2. Domain-warped organic geological field (rotated by seed-specific dip angle).
			var rx: float = float(x) * cos_a - float(y) * sin_a
			var ry: float = float(x) * sin_a + float(y) * cos_a
			var wx: float = (_bg_vnoise(rx * 0.085, ry * 0.085, s_warp_x) - 0.5) * 6.5
			var wy: float = (_bg_vnoise(rx * 0.085 + 13.7, ry * 0.085 - 8.3, s_warp_y) - 0.5) * 6.5
			var sx: float = rx + wx
			var sy: float = ry + wy

			var macro_n: float = _bg_vnoise(sx * 0.105, sy * 0.135, s_macro)
			var detail_n: float = _bg_vnoise(sx * 0.23 + 5.1, sy * 0.25 + 9.4, s_detail)
			var geo_field: float = macro_n * 0.72 + detail_n * 0.28

			# 3. Irregular buried sediment lenses (extends behind solid rock & cavities naturally).
			var buried_n: float = _bg_vnoise(sx * 0.12 - 11.3, sy * 0.14 + 4.7, s_buried)
			var buried_lens: float = _bg_smoothstep(0.64, 0.84, buried_n) * 0.34

			# 4. Combine signals: continuous basalt baseline + deep sediment correlation +
			#    pocket-floor sediment accumulation + irregular buried lenses.
			#    Thin foreground dirt veneers (fg_dirt_density < 0.34) stay over basalt unless
			#    supported by macro geology or pocket-floor accumulation.
			var deep_sed_boost: float = _bg_smoothstep(0.28, 0.70, fg_dirt_density) * 0.38
			var floor_boost: float = floor_proximity * (0.08 + 0.16 * _bg_smoothstep(0.10, 0.48, fg_dirt_density))
			var dirt_score: float = geo_field * 0.62 + deep_sed_boost + floor_boost + buried_lens

			# Slight basalt preference near the outer bedrock rim
			if x <= 1 or x >= W - 2 or y <= 1 or y >= H - 2:
				dirt_score -= 0.14

			raw[idx] = BackgroundMaterial.DIRT if dirt_score > 0.56 else BackgroundMaterial.BASALT

	# 5. Two coherence smoothing passes: removes isolated 1-tile speckles & pinholes
	#    so formations read as continuous, natural geological bodies.
	var cur := raw
	for pass_idx in 2:
		var nxt := cur.duplicate()
		var flip_thresh: int = 6 if pass_idx == 0 else 5
		for y in H:
			for x in W:
				var idx := _bg_index(x, y)
				var self_mat: int = cur[idx]
				var opp_count: int = 0
				var valid_n: int = 0
				for oy in [-1, 0, 1]:
					var ny: int = y + oy
					if ny < 0 or ny >= H:
						continue
					for ox in [-1, 0, 1]:
						if ox == 0 and oy == 0:
							continue
						var nx: int = x + ox
						if nx < 0 or nx >= W:
							continue
						valid_n += 1
						if cur[_bg_index(nx, ny)] != self_mat:
							opp_count += 1
				if valid_n >= 5 and opp_count >= flip_thresh:
					nxt[idx] = BackgroundMaterial.BASALT if self_mat == BackgroundMaterial.DIRT else BackgroundMaterial.DIRT
		cur = nxt

	background_geology = cur
	background_geology_revision += 1

func _compute_legacy_bg_seed() -> int:
	var h: int = _bg_derive_seed(world_seed, 9103)
	for y in H:
		for x in W:
			var k: int = int(cells.get(Vector2i(x, y), 0))
			h = ((h * 33) ^ (k + x * 7 + y * 13)) & 0x7FFFFFFF
	return h

func solid(p):
	return cells.has(p) or machines.get(p) == FLOOR

func stands(p):
	return air.has(p) and (solid(p+Vector2i.DOWN) or machines.get(p) == LADDER or machines.get(p+Vector2i.DOWN) == LADDER)

func cost_amount(tool) -> int:
	var def = registry.get_building(tool)
	return def.cost_amount if def != null else 0

func cost_material(tool) -> String:
	var def = registry.get_building(tool)
	return def.cost_material if def != null else "Stone"

func block_yield(kind) -> Array:
	var mdef = registry.materials_by_block.get(kind, null)
	if mdef == null:
		return []
	return [mdef.id, mdef.yield_kg]

func nest_stock(material: String) -> int:
	match material:
		"Fiber": return fiber
		"Stone": return rock
		"Dirt": return dirt
		"Sunstone": return fuel
		"Lumen core": return cores
	return 0

# Use the same traversal and one-cell reach as a worker picking up an item.
func can_collect(p) -> bool:
	if _access_tick != ticks or _access_revision != revision:
		_access_tick = ticks
		_access_revision = revision
		_reachable.clear()
		var queue = []
		var seen = {}
		for c in crew:
			queue.append(c.pos)
			seen[c.pos] = c.pos
		var i = 0
		while i < queue.size():
			var cell = queue[i]
			i += 1
			for dx in [-1,0,1]:
				for dy in [-1,0,1]:
					_reachable[cell + Vector2i(dx,dy)] = true
			expand_route(cell,queue,seen,null)
	return _reachable.has(p)

# Only reserve the portion still at a source. Cargo has already left it.
func reserved_kg(material) -> int:
	var total := 0
	for task in jobs.values():
		if task.get("material") == material:
			total += task.required - task.delivered
	for c in crew:
		var cargo = c.get("cargo",{})
		if cargo.has("site") and cargo.material == material:
			total -= cargo.kg
	return total

func stock_of(material: String) -> int:
	var total := 0
	for bins in [drops,storage]:
		for p in bins:
			if bins[p].has(material) and can_collect(p):
				total += bins[p][material]
	return maxi(0, total - reserved_kg(material))

func withdraw(bins, p, material, kg):
	var box = bins[p]
	box[material] -= kg
	if box[material] == 0:
		box.erase(material)
	if box.is_empty():
		bins.erase(p)
	if is_same(bins,storage):
		add_stock(material,-kg)
	elif not drops.has(p) and jobs.has(p) and jobs[p].kind == COLLECT:
		finish(p)

func consume_available(material, kg):
	if stock_of(material) < kg:
		return false
	for bins in [storage,drops]:
		for p in bins.keys():
			if bins[p].has(material) and can_collect(p):
				var take := mini(kg,bins[p][material])
				withdraw(bins,p,material,take)
				kg -= take
				if kg == 0:
					return true
	return false

func add_stock(material: String, delta: int) -> void:
	match material:
		"Fiber": fiber += delta
		"Stone": rock += delta
		"Dirt": dirt += delta
		"Sunstone": fuel += delta
		"Lumen core": cores += delta

func equip_tool(c, tool_id: String) -> void:
	c["equipped_tool"] = tool_id

func unlocked_tool_ids() -> Array:
	var out = []
	for tool in registry.tools.values():
		if known.has(tool.required_research):
			out.append(tool.id)
	out.sort()
	return out

func active_tool_for(c, action_kind: int) -> String:
	var equipped = c.get("equipped_tool","")
	if equipped == "none":
		return ""
	if equipped != "":
		var tool = registry.get_tool(equipped)
		return equipped if tool != null and tool.action_kind == action_kind else ""
	# Unassigned equipment uses the best shared invention available.
	var best = null
	for tool in registry.tools.values():
		if tool.action_kind != action_kind or not known.has(tool.required_research):
			continue
		if best == null or tool.dig_level > best.dig_level:
			best = tool
	return best.id if best != null else ""

func tool_label(c) -> String:
	var tid := active_tool_for(c, DIG)
	if tid == "":
		return "None"
	var tdef = registry.get_tool(tid)
	return tdef.display_name if tdef != null else tid

func cycle_tool(id: int) -> void:
	if id < 0 or id >= crew.size():
		return
	var c = crew[id]
	var options = unlocked_tool_ids()
	if options.is_empty():
		c["equipped_tool"] = ""
		return
	options.append("none")
	var current = c.get("equipped_tool","")
	if current == "":
		current = active_tool_for(c, DIG)
	var idx = options.find(current)
	c["equipped_tool"] = options[(idx + 1) % options.size()]

func dig_level(c) -> int:
	var tool = registry.get_tool(active_tool_for(c,DIG))
	return tool.dig_level if tool != null else 0

func required_level(p) -> int:
	var mat = registry.materials_by_block.get(cells.get(p))
	return mat.required_dig_level if mat != null else -1

func can_dig(c,p) -> bool:
	var level = required_level(p)
	return level >= 0 and dig_level(c) >= level

func dig_error(p) -> String:
	var level = required_level(p)
	if level < 0:
		return "This material cannot be dug"
	for c in crew:
		if dig_level(c) >= level:
			return ""
	return "No Glimmer can dig here   /   Requires level %d"%level

func price(tool):
	var amt := cost_amount(tool)
	if amt == 0:
		return ""
	return "%d kg %s"%[amt,cost_material(tool).to_lower()]

func nest_footprint(p: Vector2i) -> Array[Vector2i]:
	return [p + Vector2i.LEFT, p, p + Vector2i.RIGHT]

func nest_at(p: Vector2i):
	for dx in [-1, 0, 1]:
		var q := Vector2i(p.x + dx, p.y)
		if machines.get(q) == NEST:
			return q
	return null

func nest_reserved(p: Vector2i) -> bool:
	for center in nest_footprint(p):
		if jobs.has(center) and jobs[center].kind == NEST:
			return true
	return false

func check(p, tool):
	if not unlocked(tool):
		return "Open Research (R) to learn this invention"
	if tool == CANCEL:
		if jobs.has(p) or nest_at(p) != null or (machines.has(p) and machines[p] not in [BUSH,REED]):
			return ""
		return "Nothing to clear"
	if jobs.has(p):
		return "Order already placed"
	if tool == HARVEST:
		if drops.has(p):
			return ""
		if reeds.has(p):
			return "" if ticks >= reeds[p] else "Wait for these reeds to regrow"
		if food.has(p):
			return "" if food[p] > 0 else "Wait for ripe fruit"
		return "Choose a material pile, golden reeds or red fruit"
	if tool == DIG:
		if not cells.has(p):
			return "Select a material block"
		if cells[p] == BEDROCK or machines.get(p+Vector2i.UP) in [BUSH,REED,NEST] or nest_at(p+Vector2i.UP) != null or nest_reserved(p+Vector2i.UP):
			return "Protected foundation"
		if machines.get(p+Vector2i.UP,0) in [DYNAMO,VENT,FARM]:
			return "Clear the machine above first"
		return dig_error(p)
	if tool == NEST:
		for q in nest_footprint(p):
			if not air.has(q) or machines.has(q) or nest_at(q) != null or nest_reserved(q) or jobs.has(q):
				return "Simple nest needs 3 open tiles"
			if not solid(q+Vector2i.DOWN) or jobs.has(q+Vector2i.DOWN):
				return "Simple nest needs 3 tiles of solid ground"
		if cost_amount(tool) > 0 and stock_of(cost_material(tool)) < cost_amount(tool):
			return "Need "+price(tool)
		return ""
	if not air.has(p) or machines.has(p) or nest_at(p) != null or nest_reserved(p):
		return "Select an empty space"
	if tool == FLOOR:
		if drops.has(p): return "Gather the materials here first"
		for egg in eggs:
			if egg.pos == p: return "An egg is resting here"
		if pile_at(p) != null: return "Food is lying here"
	if tool >= DYNAMO and (not solid(p+Vector2i.DOWN) or jobs.has(p+Vector2i.DOWN)):
		return "Build on solid ground"
	if cost_amount(tool) > 0 and stock_of(cost_material(tool)) < cost_amount(tool):
		return "Need "+price(tool)
	return ""

func cancel_job(p):
	var task = jobs[p]
	if task.worker >= 0:
		unassign(crew[task.worker])
	if task.get("delivered",0) > 0:
		drop(p,task.material,task.delivered)
	finish(p)

func needs_supply(task) -> bool:
	return task.get("stage","") == "supply" or task.get("delivered",0) < task.get("required",0)

func init_delivery(task, prepaid = false):
	var amount = cost_amount(task.kind)
	if amount > 0:
		task.material = cost_material(task.kind)
		task.required = amount
		task.delivered = amount if prepaid else 0
		task.stage = "build" if prepaid else "supply"

func order(p, tool):
	var err = check(p,tool)
	if err != "":
		if tool == DIG and cells.has(p) and not jobs.has(p):
			rejected_digs[p] = true
		return err
	rejected_digs.erase(p)
	if tool == CANCEL:
		if jobs.has(p):
			cancel_job(p)
		else:
			var na = nest_at(p)
			if na != null and not machines.has(p):
				p = na
			if machines[p] == FLOOR and (nest_reserved(p+Vector2i.UP) or nest_at(p+Vector2i.UP) != null):
				return "Protected foundation"
			if machines[p] == FLOOR and machines.get(p+Vector2i.UP,0) in [DYNAMO,VENT,FARM,BUSH,NEST,REED]:
				return "Clear the structure above first"
			if machines[p] == NEST:
				for batch in piles:
					if batch.pos == p:
						batch.stored = false
				var box = storage.get(p,{})
				for mat in box:
					var kg := int(box[mat])
					if kg > 0:
						add_stock(mat, -kg)
						drop(p, mat, kg)
				storage.erase(p)
				for c in crew:
					if c.bed == p:
						c.bed = null
						c.sleep = 0
			if machines[p] == FLOOR:
				open_cell(p,0.0)
			if food.get(p,0) > 0:
				harvest(p)
			drop(p,cost_material(machines[p]),cost_amount(machines[p]))
			food.erase(p)
			machines.erase(p)
			revision += 1
			power()
	else:
		if tool == HARVEST and drops.has(p):
			tool = COLLECT
		jobs[p] = {"kind":tool,"done":0.0,"worker":-1}
		init_delivery(jobs[p])
	return ""

func finish(p):
	var id = jobs[p].worker
	if id >= 0:
		crew[id].job = null
		crew[id].work = false
	jobs.erase(p)

func available(p):
	var kind = jobs[p].kind
	if kind == NEST:
		for q in nest_footprint(p):
			if not air.has(q) or machines.has(q) or nest_at(q) != null or not solid(q+Vector2i.DOWN):
				return false
		return true
	if kind in [DYNAMO,VENT,FARM]:
		return solid(p+Vector2i.DOWN)
	if kind == DIG:
		return nest_at(p+Vector2i.UP) == null and not machines.get(p+Vector2i.UP,0) in [DYNAMO,VENT,FARM,NEST,REED,BUSH]
	return true

# Breadth-first search returns the first step toward the nearest workable order.
# A worker can step over one block or travel vertically along a ladder.
func route(start, targets, seek_air = false, forage = false, exact = false):
	var queue = [start]
	var first = {start:start}
	var head = 0
	while head < queue.size():
		var p = queue[head]
		head += 1
		if seek_air and air[p] > 0.38:
			return [p,first[p]]
		for target in targets:
			var diff = (p-target).abs()
			if diff.x <= 1 and diff.y <= 1 and (not exact or p == target):
				if not forage and p == target and jobs[target].kind == FLOOR:
					continue
				return [target,first[p]]
		expand_route(p,queue,first,start)
	return []

func expand_route(p,queue,first,start):
	# Stay on the ladder when stepping sideways is equally fast.
	for d in [Vector2i.UP,Vector2i.DOWN]:
		var q = p+d
		if machines.get(p if d.y < 0 else q) == LADDER and stands(q) and not first.has(q):
			first[q] = q if p == start else first[p]
			queue.append(q)
	for d in [Vector2i.LEFT,Vector2i.RIGHT]:
		var q = p+d
		if solid(q):
			if solid(p+Vector2i.UP):
				continue
			q += Vector2i.UP
		elif not stands(q):
			q += Vector2i.DOWN
		if not first.has(q) and stands(q):
			first[q] = q if p == start else first[p]
			queue.append(q)


# The simulation reserves the destination immediately. Draw the remaining
# distance continuously using the fraction of the current tick already elapsed.
static func worker_position(c, fraction: float) -> Vector2:
	if c.move <= 0.0:
		return Vector2(c.pos)
	var rate = 1.0 if c.get("falling",false) else WALK_PER_TICK
	var progress = clampf(1.0 - c.move + rate * fraction, 0.0, 1.0)
	var pos = Vector2(c.from).lerp(Vector2(c.pos),progress)
	if c.from.x != c.pos.x and c.from.y != c.pos.y:
		# Rise early going up a ledge and drop late going down.
		pos.y -= progress * (1.0-progress)
	return pos

func walk(c,next,falling = false):
	c.from = c.pos
	c.pos = next
	c.move = 1.0
	c.falling = falling
	if not falling:
		var step_drain: float = 0.0025 if (carried(c) != null or not c.get("cargo",{}).is_empty()) else 0.0015
		c.stamina = maxf(0.0, float(c.get("stamina",1.0)) - step_drain)
	if c.from.x != next.x:
		c.face = signi(next.x-c.from.x)

func idle(c,id):
	var occupied = {}
	var overlap = false
	for i in crew.size():
		if i != id:
			occupied[crew[i].pos] = true
			if i < id and crew[i].pos == c.pos:
				overlap = true
	if not overlap and machines.get(c.pos,0) not in [VENT,DYNAMO,FARM,NEST,BUSH]:
		return
	var sides = [Vector2i.LEFT,Vector2i.RIGHT]
	if c.pos.x > HOME.x or (c.pos.x == HOME.x and id%2):
		sides.reverse()
	for d in sides:
		var q = c.pos+d
		var leaving_nest = machines.get(q) == NEST and absi(q.x-HOME.x) > absi(c.pos.x-HOME.x)
		if not occupied.has(q) and stands(q) and (not machines.has(q) or leaving_nest) and air[q] >= 0.2:
			walk(c,q)
			return

# The builder follows the scheduler-selected material source, recalculating if invalidated.
func supply_site(c, p, task, path) -> bool:
	var cargo = c.get("cargo",{})
	if cargo.is_empty():
		var chosen = task.get("supply_source", null)
		var fetch = []
		if chosen != null and (drops.get(chosen,{}).get(task.material,0) > 0 or storage.get(chosen,{}).get(task.material,0) > 0):
			fetch = route(c.pos,[chosen],false,true)
			if not fetch.is_empty() and route(chosen,[p]).is_empty():
				fetch = []
		if fetch.is_empty():
			var info = supply_trip_best(walk_distances(c.pos),p,task.material,task.kind == FLOOR,{})
			if info.steps < 0 or info.source == null:
				task.erase("supply_source")
				return false
			chosen = info.source
			task["supply_source"] = chosen
			fetch = route(c.pos,[chosen],false,true)
			if fetch.is_empty():
				task.erase("supply_source")
				return false
		if fetch[1] != c.pos:
			walk(c,fetch[1])
			return true
		var src = fetch[0]
		var source = drops if drops.get(src,{}).has(task.material) else storage
		var take := mini(carry_cap(c),task.required - task.delivered)
		take = mini(take,source[src][task.material])
		withdraw(source,src,task.material,take)
		discover(task.material)
		task.erase("supply_source")
		c.cargo = {"site":p,"material":task.material,"kg":take}
		return true
	if path[1] != c.pos:
		walk(c,path[1])
	else:
		task.delivered += cargo.kg
		c.cargo = {}
		success()
		if task.delivered >= task.required:
			task.stage = "build"
			task.erase("supply_source")
			unassign(c)
	return true

func step_worker(id):
	var c = crew[id]
	c.work = false
	if c.move > 0.0:
		var rate = 1.0 if c.get("falling",false) else WALK_PER_TICK
		c.move = maxf(0.0,c.move-rate)
		if c.move > 0.0:
			return
		# Start the next step on arrival, without an idle tick between tiles.
	if not stands(c.pos):
		if air.has(c.pos+Vector2i.DOWN):
			walk(c,c.pos+Vector2i.DOWN,true)
		unassign(c)
		return
	if air[c.pos] < 0.15 and ((jobs.is_empty() and drops.is_empty() and c.get("cargo",{}).is_empty()) or c.reserve < 0.45):
		var refuge = route(c.pos,[],true)
		if not refuge.is_empty():
			unassign(c)
			walk(c,refuge[1])
			return
	var need_food: bool = wants_food(c)
	var need_rest: bool = bool(c.rest_due) or float(c.get("stamina",1.0)) <= STAMINA_LOW
	if need_food or need_rest:
		drop_cargo(c)
	if (need_food and feed(c)) or rest(c):
		return
	if carried(c) != null and haul(c):
		return
	if not c.get("cargo",{}).is_empty() and not c.cargo.has("site") and haul_material(c):
		return
	var p = c.job
	if p == null:
		if not haul(c) and not haul_material(c):
			idle(c,id)
		return
	var task = jobs[p]
	var path = route(c.pos,[p]) if available(p) else []
	if path.is_empty() or (task.kind == DIG and not can_dig(c,p)):
		unassign(c)
		return
	if needs_supply(task):
		if not supply_site(c,p,task,path):
			unassign(c)
		return
	if path[1] != c.pos:
		walk(c,path[1])
		return
	if p.x != c.pos.x:
		c.face = signi(p.x-c.pos.x)
	c.work = true
	var duration = 1.4 if task.kind in [FLOOR,LADDER,HARVEST] else 2.4
	if task.kind == COLLECT:
		duration = 0.6
	var tool_id := active_tool_for(c, task.kind)
	var tdef = registry.get_tool(tool_id) if tool_id != "" else null
	if tdef != null:
		duration = tdef.work_duration
	elif task.kind == DIG:
		duration = 12.0
	var drain: float = 0.0045 if (task.kind == DIG and tdef == null) else 0.0022
	c.stamina = maxf(0.0, float(c.get("stamina",1.0)) - drain)
	task.done += STEP * productivity(c) / duration
	if task.done < 1.0:
		return
	if task.kind == HARVEST:
		harvest(p)
	elif task.kind == COLLECT:
		finish(p)
		haul_material(c, p)
		return
	elif task.kind == DIG:
		var output = block_yield(cells[p])
		if cells[p] == SUN:
			mined += 1
		open_cell(p,0.0)
		if not output.is_empty():
			drop(p,output[0],output[1])
			discover(output[0])
	else:
		if task.kind == NEST:
			built_nest = true
		if task.kind == FLOOR:
			if drops.has(p) or pile_at(p) != null or eggs.any(func(egg): return egg.pos == p):
				cancel_job(p)
				return
			for other in crew:
				if other.pos == p:
					# Move a worker clear before filling their cell.
					for d in DIRECTIONS:
						if stands(p+d) or (d == Vector2i.UP and air.has(p+d)):
							other.pos = p+d
							other.from = other.pos
							other.move = 0.0
							break
					if other.pos == p:
						return
			air.erase(p)
		machines[p] = task.kind
		if task.kind == FARM:
			food[p] = 0
	if task.kind != HARVEST:
		success()
	events.append([p,task.kind])
	revision += 1
	finish(p)
	power()

func power():
	capacity = cores
	demand = 0
	active.clear()
	for p in machines:
		var bdef = registry.get_building(machines[p])
		if bdef != null and bdef.power_delta > 0 and fuel > 0:
			capacity += bdef.power_delta
			active[p] = true
	for kind in [VENT,FARM]:
		var bdef = registry.get_building(kind)
		var draw: int = -bdef.power_delta if (bdef != null and bdef.power_delta < 0) else 1
		for p in machines:
			if machines[p] == kind:
				demand += draw
				if demand <= capacity:
					active[p] = true

func online(kind):
	for p in active:
		if machines[p] == kind:
			return true
	return false

func diffuse():
	var next = air.duplicate()
	for p in air:
		for d in [Vector2i.RIGHT,Vector2i.DOWN]:
			var q = p+d
			if air.has(q):
				var flow = (air[p]-air[q])*0.19
				next[q] += flow
				next[p] -= flow
	air = next
	for p in active:
		if machines[p] == VENT:
			# Local circulation fans push oxygen into nearby open cells.
			var front = [p]
			var seen = {p:true}
			for i in 4:
				var more = []
				for v in front:
					air[v] = minf(1.0,air[v]+0.027)
					for d in DIRECTIONS:
						if air.has(v+d) and not seen.has(v+d):
							seen[v+d] = true
							more.append(v+d)
				front = more
	# Native foliage keeps the nest breathable for up to six Glimmers.
	for p in food:
		if machines[p] == BUSH:
			for d in [Vector2i.ZERO,Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT]:
				if air.has(p+d):
					air[p+d] = minf(1.0,air[p+d]+BUSH_OXYGEN_PER_CELL)
	for c in crew:
		air[c.pos] = maxf(0.0,air[c.pos]-CREW_OXYGEN_DRAIN)

func oxygen():
	var total = 0.0
	for c in crew:
		total += air.get(c.pos,0.0)
	return total/crew.size() if not crew.is_empty() else air.get(HOME,0.0)

# Calculate walking distance once per candidate, including ladders and
# changes of elevation. Work can be performed from an adjacent cell.
func walk_distances(start):
	var queue = [start]
	var distances = {start:0}
	var i = 0
	while i < queue.size():
		var cell = queue[i]
		i += 1
		var n = queue.size()
		expand_route(cell,queue,distances,start)
		for j in range(n,queue.size()):
			distances[queue[j]] = distances[cell]+1
	return distances

func reach_distance(distances, target, floor_job = false) -> int:
	var best = -1
	for dx in [-1,0,1]:
		for dy in [-1,0,1]:
			if floor_job and dx == 0 and dy == 0:
				continue
			var d = distances.get(target+Vector2i(dx,dy),-1)
			if d >= 0 and (best < 0 or d < best):
				best = d
	return best

func job_reachable(p) -> bool:
	var task = jobs[p]
	for c in crew:
		if task.kind == DIG and not can_dig(c,p):
			continue
		if not route(c.pos,[p]).is_empty():
			return true
	return false

func supply_trip_best(worker_distances, site, material, floor_job, source_distances) -> Dictionary:
	var best := -1
	var best_pick := -1
	var best_src = null
	for bins in [drops,storage]:
		for src in bins:
			if not bins[src].has(material) or int(bins[src][material]) <= 0:
				continue
			var d_pick := -1
			var pick_cell = null
			for dx in [-1,0,1]:
				for dy in [-1,0,1]:
					var q = src + Vector2i(dx,dy)
					var d = worker_distances.get(q,-1)
					if d >= 0 and (d_pick < 0 or d < d_pick):
						d_pick = d
						pick_cell = q
			if d_pick < 0 or pick_cell == null:
				continue
			if not source_distances.has(pick_cell):
				source_distances[pick_cell] = walk_distances(pick_cell)
			var d_deliver = reach_distance(source_distances[pick_cell],site,floor_job)
			if d_deliver < 0:
				continue
			var total = d_pick + d_deliver
			if best < 0 or total < best or (total == best and d_pick < best_pick):
				best = total
				best_pick = d_pick
				best_src = src
	return {"steps": best, "source": best_src}

func supply_trip_distance(worker_distances, site, material, floor_job, source_distances) -> int:
	return int(supply_trip_best(worker_distances,site,material,floor_job,source_distances).steps)

func assign_jobs():
	if jobs.is_empty():
		return
	# Missing equipment invalidates an order. Missing paths only defer it.
	for p in jobs.keys():
		if jobs[p].kind == DIG and dig_error(p) != "":
			rejected_digs[p] = true
			cancel_job(p)
	var candidates = []
	var previous = {}
	for i in crew.size():
		var c = crew[i]
		if c.job != null:
			var p = c.job
			var task = jobs[p]
			var committed = task.done > 0 or (needs_supply(task) and c.get("cargo",{}).has("site"))
			if committed and available(p) and (task.kind != DIG or can_dig(c,p)) and not route(c.pos,[p]).is_empty():
				continue
			previous[i] = p
			unassign(c)
		if c.sleep > 0 or c.rest_due or wants_food(c):
			continue
		if not stands(c.pos) or carried(c) != null or not c.get("cargo",{}).is_empty():
			continue
		candidates.append(i)
	var open = []
	for p in jobs:
		if jobs[p].worker < 0 and available(p):
			open.append(p)
	if open.is_empty():
		return
	var source_distances = {}
	var pairs = []
	for i in candidates:
		var c = crew[i]
		var distances = walk_distances(c.pos)
		for p in open:
			var task = jobs[p]
			if task.kind == DIG and not can_dig(c,p):
				continue
			var steps = reach_distance(distances,p,task.kind == FLOOR)
			if steps < 0:
				continue
			# Supply jobs score by full worker -> source -> site trip; build jobs score by distance to site.
			var supply_src = null
			if needs_supply(task):
				var info = supply_trip_best(distances,p,task.material,task.kind == FLOOR,source_distances)
				steps = int(info.steps)
				if steps < 0:
					continue
				supply_src = info.source
			var score = steps*2 + (0 if previous.get(i) == p else 1)
			pairs.append([score,i,p,supply_src])
	# Stable tie breaking avoids swapping equally close workers each tick.
	pairs.sort_custom(func(a,b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for pair in pairs:
		var id = pair[1]
		var p = pair[2]
		if crew[id].job == null and jobs[p].worker < 0:
			crew[id].job = p
			jobs[p].worker = id
			if pair[3] != null:
				jobs[p]["supply_source"] = pair[3]
			else:
				jobs[p].erase("supply_source")

func tick():
	if lost != "":
		return
	ticks += 1
	elapsed = ticks*STEP
	age_supplies()
	if ticks % BUSH_GROW_INTERVAL == 0:
		for p in food:
			if machines[p] == BUSH:
				var prev: int = food[p]
				food[p] = mini(BUSH_MAX_KCAL,food[p]+BUSH_GROW_KCAL)
				if food[p] != prev:
					food_version += 1
			elif active.has(p):
				var prev_f: int = food[p]
				food[p] = mini(FARM_MAX_KCAL,food[p]+FARM_GROW_KCAL)
				if food[p] != prev_f:
					food_version += 1
	for c in crew:
		var slot := block_mode(current_block())
		if c.sleep == 0:
			c.stamina = maxf(0.0, float(c.get("stamina", 1.0)) - 0.0008)
			if c.stamina <= STAMINA_LOW:
				c.rest_due = true
			if slot == SCHED_SLEEP and not c.rest_due and c.stamina < 0.92:
				c.rest_due = true
		c.age += 1
		var burn: int = calorie_burn(c, ticks)
		c.kcal = maxi(0,c.kcal-burn)
		if slot == SCHED_EAT and not c.seeking and c.kcal < MAX_KCAL - 100:
			c.seeking = true
			c.feast = true
	assign_jobs()
	for i in crew.size():
		step_worker(i)
	if ticks % 2 == 0:
		diffuse()
	if ticks % 300 == 0:
		power()
	advance_lives()
	if not won and known.has("Stone pick"):
		won = settlement_goals().count(true) == 3

func settlement_goals():
	var built = machines.values()
	return [built.count(NEST) >= 2, built.has(LADDER), built.has(FLOOR)]

const BASE_STATE = ["cells","air","machines","jobs","crew","rock","fuel","ticks","mined","cores","steady","won"]
const LIFE_STATE = BASE_STATE + ["food","eggs","meal_plan","born","laid","deaths"]
const RESEARCH_STATE = LIFE_STATE + ["fiber","rp","actions","known","materials","built_nest","reeds","piles","spoiled"]
const DROP_STATE = RESEARCH_STATE + ["dirt","drops"]
const STATE = DROP_STATE + ["storage"]

func current_cycle() -> int:
	return 1 + int(elapsed / CYCLE)

func serialize_state() -> Dictionary:
	var data := {}
	for key in STATE:
		data[key] = get(key)
	data["world_seed"] = world_seed
	data["home_pos"] = home_pos
	data["sleep_plan"] = sleep_plan
	data["schedule"] = schedule.duplicate()
	data["water"] = water.duplicate()
	data["dirt_richness"] = dirt_richness.duplicate()
	data["dirt_moisture"] = dirt_moisture.duplicate()
	data["background_geology"] = background_geology.duplicate()
	if not glowmoss_occupancy.is_empty():
		data["glowmoss_occupancy"] = glowmoss_occupancy.duplicate()
	if glowmoss_data != null:
		data["glowmoss_v34"] = glowmoss_data.serialize()
	var serialized_veilcaps: Array = []
	for vc in veilcaps:
		if vc is Dictionary and vc.has("pos"):
			serialized_veilcaps.append({
				"id": int(vc.get("id", serialized_veilcaps.size())),
				"version": int(vc.get("version", 2)),
				"species": str(vc.get("species", "veilcap")),
				"variant": str(vc.get("variant", "V2-A")),
				"pos": vc["pos"],
				"facing": -1 if int(vc.get("facing", 1)) < 0 else 1,
				"substrate": str(vc.get("substrate", _veilcap_substrate_at(vc["pos"]))),
			})
	data["veilcaps"] = serialized_veilcaps
	return data

func save_game(path = SAVE_PATH):
	var mgr = load("res://save_manager.gd")
	return mgr.save_colony(self, path)

func load_game(path = SAVE_PATH):
	var mgr = load("res://save_manager.gd")
	var res: Dictionary = mgr.load_colony(self, path)
	return bool(res.ok)

func deserialize_state(data) -> bool:
	if not data is Dictionary or not data.has_all(BASE_STATE):
		return false
	var legacy = data.has("meals")
	if not legacy and not data.has_all(LIFE_STATE):
		return false
	var modern = data.has("known")
	var with_drops = data.has("drops")
	var with_storage = data.has("storage")
	var req = STATE if with_storage else (DROP_STATE if with_drops else RESEARCH_STATE)
	if modern and not data.has_all(req):
		return false
	var fields = BASE_STATE if legacy else LIFE_STATE
	if modern:
		fields = req
	for key in fields:
		set(key,data[key])
	world_seed = int(data.get("world_seed", DEFAULT_WORLD_SEED))
	if data.has("home_pos") and data["home_pos"] is Vector2i:
		home_pos = data["home_pos"]
	else:
		home_pos = HOME
		for mp in machines:
			if int(machines[mp]) == NEST:
				home_pos = mp
				break
	if data.has("water") and data["water"] is Dictionary:
		water = data["water"].duplicate()
	else:
		water = {}
	var has_dirt_props: bool = data.has("dirt_richness") and data["dirt_richness"] is Dictionary and data.has("dirt_moisture") and data["dirt_moisture"] is Dictionary
	if has_dirt_props:
		dirt_richness = data["dirt_richness"].duplicate()
		dirt_moisture = data["dirt_moisture"].duplicate()
		init_dirt_properties(true)
	else:
		init_dirt_properties(false)
	var loaded_bg = data.get("background_geology", null)
	if loaded_bg is PackedByteArray and loaded_bg.size() == W * H:
		background_geology = loaded_bg.duplicate()
		background_geology_revision += 1
	else:
		# Deterministic one-time migration for legacy saves without background geology.
		var legacy_seed: int = world_seed if data.has("world_seed") else _compute_legacy_bg_seed()
		_generate_background_geology(legacy_seed)
	if data.has("glowmoss_occupancy") and data["glowmoss_occupancy"] is Dictionary:
		glowmoss_occupancy = data["glowmoss_occupancy"].duplicate()
	else:
		glowmoss_occupancy = {}
	if data.has("glowmoss_v34") and data["glowmoss_v34"] is Dictionary:
		var loaded_gm := GlowmossColonyData.new()
		if loaded_gm.deserialize(data["glowmoss_v34"]):
			glowmoss_data = loaded_gm
		else:
			_generate_glowmoss_v34(world_seed)
	else:
		# Deterministic one-time migration for legacy saves without V3.4 Glowmoss state.
		_generate_glowmoss_v34(world_seed)
	glowmoss_load_revision += 1
	if data.has("veilcaps") and data["veilcaps"] is Array:
		veilcaps = []
		var mig_rng := RandomNumberGenerator.new()
		mig_rng.seed = (world_seed * 1140071481) ^ 0x56324D49
		var used_roots: Dictionary = {}
		for vc in data["veilcaps"]:
			if vc is Dictionary and vc.has("pos") and vc["pos"] is Vector2i:
				var ver: int = int(vc.get("version", 1))
				var raw_pos: Vector2i = vc["pos"]
				var facing: int = -1 if int(vc.get("facing", 1)) < 0 else 1
				var final_pos: Vector2i = raw_pos
				if ver < 2:
					# Safe V1 (2x2) -> V2 (1x2) migration: preserve plant identity, anchor root on supported cell within old 2x2 footprint, release obsolete horizontal tile.
					var cand_a: Vector2i = raw_pos
					var cand_b: Vector2i = raw_pos + Vector2i(1, 0)
					var a_ok: bool = _veilcap_can_place(cand_a, used_roots)
					var b_ok: bool = _veilcap_can_place(cand_b, used_roots)
					if facing < 0 and b_ok:
						final_pos = cand_b
					elif a_ok:
						final_pos = cand_a
					elif b_ok:
						final_pos = cand_b
				for fp in veilcap_footprint(final_pos):
					used_roots[fp] = true
				var var_id: String = str(vc.get("variant", ""))
				if not VEILCAP_V2_VARIANTS.has(var_id):
					var_id = _pick_veilcap_variant(final_pos, veilcaps, mig_rng)
				veilcaps.append({
					"id": int(vc.get("id", veilcaps.size())),
					"version": 2,
					"species": str(vc.get("species", "veilcap")),
					"variant": var_id,
					"pos": final_pos,
					"facing": facing,
					"substrate": _veilcap_substrate_at(final_pos),
					"migrated_from_v1": (ver < 2),
				})
	else:
		# Deterministic one-time migration for legacy saves without Veilcap data.
		_generate_veilcaps(world_seed)
	sleep_plan = int(data.get("sleep_plan", 0))
	if data.has("schedule") and data["schedule"] is Array and data["schedule"].size() == SCHEDULE_BLOCKS:
		schedule = data["schedule"].duplicate()
	else:
		apply_schedule_preset("auto")
		if legacy or meal_plan == 1:
			schedule[6] = SCHED_EAT
		elif meal_plan == 2:
			schedule[6] = SCHED_EAT
			schedule[18] = SCHED_EAT
		if sleep_plan == 1:
			schedule[18] = SCHED_SLEEP
		elif sleep_plan == 2:
			schedule[6] = SCHED_SLEEP
			schedule[18] = SCHED_SLEEP
	if not with_storage:
		storage = {}
	if not with_drops:
		dirt = 0
		drops = {}
		if not known.has("Stone pick") and rock == 0:
			seed_stones()
	if legacy:
		food = {}
		eggs = []
		born = 0
		laid = 0
		deaths = 0
		meal_plan = 1
		for i in crew.size():
			var c = crew[i]
			c.merge(glimmer(c.name,c.pos,i))
			c.age = MATURITY
			c.erase("hunger")
		for p in machines:
			if machines[p] == FARM:
				food[p] = 0
	if not modern:
		# Older colonies keep the inventions they already used.
		known = {}
		for key in Research.THEORIES.keys()+Research.INVENTIONS.keys():
			known[key] = true
		materials = {"Fiber":true,"Stone":true}
		rp = 0
		actions = 0
		spoiled = 0
		fiber = 0
		piles = []
		built_nest = false
		for egg in eggs:
			egg.pos = HOME
		for c in crew:
			c.merge(glimmer(c.name,c.pos,c.color))
		reeds = {}
	# Older orders paid in full on placement.
	for task in jobs.values():
		if not task.has("required"):
			init_delivery(task,true)
		elif not task.has("stage"):
			task.stage = "supply" if task.delivered < task.required else "build"
	# Migrate any removed fantasy blocks in legacy saves to realistic rock.
	for p in cells.keys():
		if cells[p] == SUN or cells[p] == CORE:
			cells[p] = ROCK
	# Legacy unlocated stock gets a physical source once.
	for material in ["Stone","Fiber","Dirt"]:
		var extra = nest_stock(material)
		for box in storage.values():
			extra -= box.get(material,0)
		if extra > 0:
			add_stock(material,-extra)
			var origin = HOME if air.has(HOME) or crew.is_empty() else crew[0].pos
			drop(origin,material,extra)
		elif extra < 0:
			# Older dynamos could burn fuel without clearing its storage slot.
			deduct_from_storage(material,-extra)
			if nest_stock(material) < 0:
				add_stock(material,-nest_stock(material))
	# Strip removed legacy vegetation (Sunberry, Reeds) and Simple Nest from loaded saves.
	for p in machines.keys():
		if machines[p] in [NEST, BUSH, REED]:
			machines.erase(p)
	food.clear()
	reeds.clear()
	piles.clear()
	built_nest = false
	# Retain existing machines, but retire legacy/removed queued construction and unlocks.
	for p in jobs.keys():
		if jobs[p].kind in [NEST,DYNAMO,VENT,FARM]:
			cancel_job(p)
	for key in ["Simple nest","Dynamo","Aerator","Farm","Heat transfer","Cultivation"]:
		known.erase(key)
	# Ensure every loaded Glimmer has a stable persistent V3 appearance (legacy-save safe).
	for i in range(crew.size()):
		var c = crew[i]
		if not AppearanceCodec.is_valid_dict(c.get("appearance", null)):
			var legacy_app := AppearanceCodec.generate_legacy_dict(world_seed, str(c.get("name", "Glimmer")), i)
			c["appearance"] = legacy_app
			c["appearance_seed"] = int(legacy_app.get("appearance_seed", 0))
		elif not c.has("appearance_seed"):
			c["appearance_seed"] = int(c["appearance"].get("appearance_seed", 0))
	rejected_digs.clear()
	_food_cache.clear()
	food_version += 1
	notices.clear()
	lost = ""
	elapsed = ticks*STEP
	events.clear()
	revision += 1
	power()
	return true
