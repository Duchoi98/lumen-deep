extends Node2D

const Sim = preload("res://colony.gd")
const ProcArt = preload("res://scenes/world/procedural_art.gd")
const BiomeArt = preload("res://scenes/world/biome_art.gd")
const WaterLayerScript = preload("res://scenes/world/water_layer.gd")
const GlowmossLayerScript = preload("res://scenes/world/glowmoss_layer.gd")
const StoneTerrainShader = preload("res://scenes/world/stone_terrain.gdshader")
const DirtTerrainShader = preload("res://scenes/world/dirt_terrain.gdshader")
const STONE_TEX_PATH := "res://assets/textures/stone_basalt_seamless.png"
const DIRT_POOR_TEX_PATH := "res://assets/textures/dirt_poor_dry_seamless.png"
const DIRT_RICH_TEX_PATH := "res://assets/textures/dirt_rich_seamless.png"

const T: int = 24

@export var custom_tileset: TileSet
@export var terrain_source_id: int = 0
@export var structure_source_id: int = 0

@onready var backdrop: Node2D = $Backdrop
@onready var terrain_layer: TileMapLayer = $TerrainLayer
@onready var structure_layer: TileMapLayer = $StructureLayer

var _tileset_ready: bool = false
var _stone_sprite: Sprite2D
var _stone_mask_img: Image
var _stone_mask_tex: ImageTexture
var _stone_albedo_tex: Texture2D
var _dirt_sprite: Sprite2D
var _dirt_mask_img: Image
var _dirt_mask_tex: ImageTexture
var _dirt_poor_tex: Texture2D
var _dirt_rich_tex: Texture2D
var _terrain_sprite: Sprite2D
var _terrain_img: Image
var _terrain_tex: ImageTexture
var _glowmoss_layer: Node2D
var _water_layer: Node2D

var _baked_sim_id: int = -1
var _baked_world_seed: int = -1
var _baked_load_rev: int = -1
var _prev_cells: Dictionary = {}
var _prev_water_keys: Dictionary = {}
var _prev_floor_keys: Dictionary = {}
var _prev_dirt_richness: Dictionary = {}
var _prev_dirt_moisture: Dictionary = {}
var _moss_density: Dictionary = {} # Vector2i -> int (1..3), computed once per new map
var _deco_map: Dictionary = {}     # Vector2i -> String ("lichen", "sporebells", etc.)

# Reversible environmental art preview visibility flags (presentation-only; simulation state is untouched).
var show_legacy_mushrooms: bool = true
var show_procedural_vegetation: bool = true
var show_glowmoss: bool = true
var show_legacy_glowmoss: bool = true
var _prev_vis_sig: int = -1

func _ready() -> void:
	_ensure_tileset()
	_ensure_biome_nodes()

func _ensure_tileset() -> void:
	if _tileset_ready or terrain_layer == null or structure_layer == null:
		return
	var ts := custom_tileset if custom_tileset != null else ProcArt.make_fallback_tileset()
	terrain_layer.tile_set = ts
	structure_layer.tile_set = ts
	var s: float = 24.0 / maxf(1.0, float(ts.tile_size.x))
	terrain_layer.scale = Vector2(s, s)
	structure_layer.scale = Vector2(s, s)
	terrain_layer.visible = false
	structure_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tileset_ready = true

func _load_terrain_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	var img := Image.new()
	var abs_path := ProjectSettings.globalize_path(path)
	if img.load(abs_path) == OK:
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	return null

func _ensure_biome_nodes() -> void:
	if _terrain_sprite != null:
		return
	BiomeArt.ensure_ready()

	# High-resolution (72 px/tile decoupled from 24-unit grid) cached stone terrain layer
	_stone_mask_img = Image.create(Sim.W, Sim.H, false, Image.FORMAT_RG8)
	_stone_mask_img.fill(Color(0, 0, 0, 1))
	_stone_mask_tex = ImageTexture.create_from_image(_stone_mask_img)
	_stone_albedo_tex = _load_terrain_tex(STONE_TEX_PATH)

	var white_img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	white_img.set_pixel(0, 0, Color(1, 1, 1, 1))
	var white_tex := ImageTexture.create_from_image(white_img)

	_stone_sprite = Sprite2D.new()
	_stone_sprite.name = "StoneTerrainSprite"
	_stone_sprite.centered = false
	_stone_sprite.texture = white_tex
	_stone_sprite.scale = Vector2(float(Sim.W * T), float(Sim.H * T))
	_stone_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var smat := ShaderMaterial.new()
	smat.shader = StoneTerrainShader
	smat.set_shader_parameter("stone_tex", _stone_albedo_tex)
	smat.set_shader_parameter("mask_tex", _stone_mask_tex)
	smat.set_shader_parameter("map_size", Vector2(float(Sim.W), float(Sim.H)))
	smat.set_shader_parameter("tex_tiles", 10.0)
	_stone_sprite.material = smat
	add_child(_stone_sprite)

	# High-resolution (72 px/tile decoupled from 24-unit grid) dynamic dirt terrain layer
	_dirt_mask_img = Image.create(Sim.W, Sim.H, false, Image.FORMAT_RGBA8)
	_dirt_mask_img.fill(Color(0, 0, 0.5, 0.5))
	_dirt_mask_tex = ImageTexture.create_from_image(_dirt_mask_img)
	_dirt_poor_tex = _load_terrain_tex(DIRT_POOR_TEX_PATH)
	_dirt_rich_tex = _load_terrain_tex(DIRT_RICH_TEX_PATH)

	_dirt_sprite = Sprite2D.new()
	_dirt_sprite.name = "DirtTerrainSprite"
	_dirt_sprite.centered = false
	_dirt_sprite.texture = white_tex
	_dirt_sprite.scale = Vector2(float(Sim.W * T), float(Sim.H * T))
	_dirt_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var dmat := ShaderMaterial.new()
	dmat.shader = DirtTerrainShader
	dmat.set_shader_parameter("dirt_poor_tex", _dirt_poor_tex)
	dmat.set_shader_parameter("dirt_rich_tex", _dirt_rich_tex)
	dmat.set_shader_parameter("mask_tex", _dirt_mask_tex)
	dmat.set_shader_parameter("map_size", Vector2(float(Sim.W), float(Sim.H)))
	dmat.set_shader_parameter("tex_tiles", 10.0)
	_dirt_sprite.material = dmat
	add_child(_dirt_sprite)

	_terrain_img = Image.create(Sim.W * T, Sim.H * T, false, Image.FORMAT_RGBA8)
	_terrain_img.fill(Color(0, 0, 0, 0))
	_terrain_tex = ImageTexture.create_from_image(_terrain_img)

	_terrain_sprite = Sprite2D.new()
	_terrain_sprite.name = "BiomeTerrainSprite"
	_terrain_sprite.centered = false
	_terrain_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_terrain_sprite.texture = _terrain_tex
	add_child(_terrain_sprite)

	_glowmoss_layer = GlowmossLayerScript.new()
	_glowmoss_layer.name = "GlowmossLayer"
	add_child(_glowmoss_layer)

	if structure_layer != null:
		move_child(_stone_sprite, structure_layer.get_index())
		move_child(_dirt_sprite, structure_layer.get_index())
		move_child(_terrain_sprite, structure_layer.get_index())
		move_child(_glowmoss_layer, structure_layer.get_index())

	_water_layer = WaterLayerScript.new()
	_water_layer.name = "WaterLayer"
	_water_layer.z_index = 1
	add_child(_water_layer)

func sync(sim, registry) -> void:
	_ensure_tileset()
	_ensure_biome_nodes()
	if sim == null:
		return
	if backdrop != null and backdrop.has_method("sync_world"):
		backdrop.sync_world(sim)

	var sim_id: int = sim.get_instance_id()
	var world_seed_val: int = int(sim.world_seed) if "world_seed" in sim else Sim.DEFAULT_WORLD_SEED
	var load_rev_val: int = int(sim.glowmoss_load_revision) if "glowmoss_load_revision" in sim else 0
	var current_water_keys: Dictionary = _collect_water_keys(sim)
	var current_floor_keys: Dictionary = _collect_floor_keys(sim)

	if _glowmoss_layer != null:
		_glowmoss_layer.visible = show_glowmoss and show_legacy_glowmoss

	var vis_sig: int = _vis_signature()
	if _baked_sim_id != sim_id or _baked_world_seed != world_seed_val or _baked_load_rev != load_rev_val:
		_baked_sim_id = sim_id
		_baked_world_seed = world_seed_val
		_baked_load_rev = load_rev_val
		_prev_vis_sig = vis_sig
		_init_biome_ecology(sim, current_water_keys)
		if "glowmoss_occupancy" in sim:
			if not sim.glowmoss_occupancy.is_empty():
				_moss_density = sim.glowmoss_occupancy.duplicate()
			else:
				sim.glowmoss_occupancy = _moss_density.duplicate()
		_full_bake_terrain(sim, current_water_keys)
		if _glowmoss_layer != null:
			_glowmoss_layer.rebuild_all(sim, _moss_density)
	elif _prev_vis_sig != vis_sig:
		_prev_vis_sig = vis_sig
		_full_bake_terrain(sim, current_water_keys)
	else:
		var dirty: Dictionary = {}
		var moss_dirty_rows: Dictionary = {}
		# Detect added/removed/changed solid terrain cells
		for p in sim.cells:
			if not _prev_cells.has(p) or _prev_cells[p] != sim.cells[p]:
				_mark_dirty_neighborhood(dirty, p)
				_erase_moss_cell(sim, p)
				_deco_map.erase(p)
				_mark_moss_dirty_rows(moss_dirty_rows, p.y)
		for p in _prev_cells:
			if not sim.cells.has(p):
				_mark_dirty_neighborhood(dirty, p)
				# Freshly excavated surface & anything supported on it stays bare
				_erase_moss_cell(sim, p)
				_erase_moss_cell(sim, p + Vector2i.UP)
				_deco_map.erase(p)
				_deco_map.erase(p + Vector2i.UP)
				_mark_moss_dirty_rows(moss_dirty_rows, p.y)
		# Detect water shoreline changes (moist soil tinting)
		for p in current_water_keys:
			if not _prev_water_keys.has(p):
				_mark_dirty_neighborhood(dirty, p, 2)
		for p in _prev_water_keys:
			if not current_water_keys.has(p):
				_mark_dirty_neighborhood(dirty, p, 2)
		# Detect built/removed stone floors (suppresses moss under constructed floors)
		for p in current_floor_keys:
			if not _prev_floor_keys.has(p):
				_mark_dirty_neighborhood(dirty, p, 1)
				moss_dirty_rows[p.y] = true
		for p in _prev_floor_keys:
			if not current_floor_keys.has(p):
				_mark_dirty_neighborhood(dirty, p, 1)
				moss_dirty_rows[p.y] = true
		# Detect dynamic richness/moisture changes on dirt cells (update affected mask cells only)
		var dirt_prop_dirty: Dictionary = {}
		for p in sim.dirt_richness:
			if not _prev_dirt_richness.has(p) or absf(float(sim.dirt_richness[p]) - float(_prev_dirt_richness[p])) > 0.05:
				dirt_prop_dirty[p] = true
		for p in sim.dirt_moisture:
			if not _prev_dirt_moisture.has(p) or absf(float(sim.dirt_moisture[p]) - float(_prev_dirt_moisture[p])) > 0.05:
				dirt_prop_dirty[p] = true

		if not dirty.is_empty():
			_rebake_dirty_tiles(dirty, sim, current_water_keys)
		if not moss_dirty_rows.is_empty() and _glowmoss_layer != null:
			_glowmoss_layer.rebuild_rows(moss_dirty_rows.keys(), sim, _moss_density)
		if not dirt_prop_dirty.is_empty():
			_update_dirt_mask_dirty(dirt_prop_dirty, sim)

	_prev_cells = sim.cells.duplicate()
	_prev_water_keys = current_water_keys
	_prev_floor_keys = current_floor_keys
	_prev_dirt_richness = sim.dirt_richness.duplicate()
	_prev_dirt_moisture = sim.dirt_moisture.duplicate()

	if _water_layer != null and _water_layer.has_method("sync_water"):
		_water_layer.sync_water(sim)

	if structure_layer != null:
		structure_layer.clear()
		for p in sim.machines:
			var mkind: int = sim.machines[p]
			var def = registry.get_building(mkind) if registry != null else null
			if def != null and def.is_tile_structure:
				structure_layer.set_cell(p, structure_source_id, def.tile_atlas_coords)
			elif mkind == Sim.LADDER:
				structure_layer.set_cell(p, structure_source_id, Vector2i(0, 1))
			elif mkind == Sim.FLOOR:
				structure_layer.set_cell(p, structure_source_id, Vector2i(1, 1))

func _collect_water_keys(sim) -> Dictionary:
	var out: Dictionary = {}
	if "water" in sim:
		for p in sim.water:
			if float(sim.water[p]) > 0.5:
				out[p] = true
	return out

func _collect_floor_keys(sim) -> Dictionary:
	var out: Dictionary = {}
	for p in sim.machines:
		if sim.machines[p] == Sim.FLOOR:
			out[p] = true
	return out

func _erase_moss_cell(sim, p: Vector2i) -> void:
	_moss_density.erase(p)
	if "glowmoss_occupancy" in sim:
		sim.glowmoss_occupancy.erase(p)

func _mark_moss_dirty_rows(rows: Dictionary, center_y: int) -> void:
	for ry: int in range(center_y - 2, center_y + 1):
		if ry >= 0 and ry < Sim.H:
			rows[ry] = true

func _mark_dirty_neighborhood(dirty: Dictionary, center: Vector2i, radius: int = 1) -> void:
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var np := Vector2i(center.x + dx, center.y + dy)
			if np.x >= 0 and np.x < Sim.W and np.y >= 0 and np.y < Sim.H:
				dirty[np] = true

func _is_near_water(p: Vector2i, water_keys: Dictionary, radius: int = 2) -> bool:
	if water_keys.is_empty():
		return false
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			if water_keys.has(Vector2i(p.x + dx, p.y + dy)):
				return true
	return false

func _init_biome_ecology(sim, water_keys: Dictionary) -> void:
	_moss_density.clear()
	_deco_map.clear()

	# Collect native flora locations for proximity ecology
	var flora_sites: Array[Vector2i] = []
	for p in sim.machines:
		var mkind: int = sim.machines[p]
		if mkind == Sim.BUSH or mkind == Sim.REED:
			flora_sites.append(p)

	for y in Sim.H:
		for x in Sim.W:
			var p := Vector2i(x, y)
			if sim.cells.has(p):
				# Embedded veinroots inside exposed/near-surface organic soil
				if sim.cells[p] == Sim.DIRT:
					var exposed_near: bool = not sim.cells.has(p + Vector2i.UP) or not sim.cells.has(p + Vector2i.LEFT) or not sim.cells.has(p + Vector2i.RIGHT)
					if exposed_near and BiomeArt.h01(x, y, 2207) > 0.72:
						_deco_map[p] = "veinroots"
				continue

			# Open cavern cell: check floor support below
			var below: Vector2i = p + Vector2i.DOWN
			var has_floor: bool = sim.cells.has(below)
			var floor_kind: int = sim.cells.get(below, 0)
			var is_nest_area: bool = (y == Sim.HOME.y and abs(x - Sim.HOME.x) <= 1)
			var has_machine: bool = sim.machines.has(p)

			# Submerged pond floor: Aquatic Microbial Colonies
			if water_keys.has(p):
				if has_floor and BiomeArt.h01(x, y, 2311) > 0.32:
					_deco_map[p] = "aquatic"
				continue

			if has_floor:
				var near_water: bool = _is_near_water(p, water_keys, 2)
				var near_flora: bool = false
				for fp in flora_sites:
					if absi(fp.x - x) <= 2 and absi(fp.y - y) <= 1:
						near_flora = true
						break

				# Glowmoss density rules (dense on moist soil, moderate near flora, sparse on thin soil, bare on stone)
				if floor_kind == Sim.DIRT:
					if near_water:
						_moss_density[p] = 3
					elif near_flora:
						_moss_density[p] = 2 if not is_nest_area else 1
					elif BiomeArt.h01(x, y, 2027) > 0.25:
						_moss_density[p] = 2 if not is_nest_area else 1
					else:
						_moss_density[p] = 1
				elif floor_kind == Sim.ROCK and near_water and BiomeArt.h01(x, y, 2053) > 0.45:
					_moss_density[p] = 1

				# Surface decorative biodiversity (never on nest or existing flora/structures)
				if not has_machine and not is_nest_area:
					var roll: float = BiomeArt.h01(x, y, 2417)
					if floor_kind == Sim.DIRT and near_water and roll > 0.56:
						_deco_map[p] = "sporebells"
					elif floor_kind == Sim.DIRT and near_flora and roll > 0.72:
						_deco_map[p] = "immature"
					elif floor_kind == Sim.DIRT and roll > 0.88:
						_deco_map[p] = "sporebells"
					elif floor_kind == Sim.ROCK and roll > 0.82:
						_deco_map[p] = "polyps"
			else:
				# Mineral Lichen on exposed rock walls / ceiling overhangs
				var adj_rock: bool = (
					sim.cells.get(p + Vector2i.LEFT, 0) == Sim.ROCK
					or sim.cells.get(p + Vector2i.RIGHT, 0) == Sim.ROCK
					or sim.cells.get(p + Vector2i.UP, 0) == Sim.ROCK
				)
				if adj_rock and not has_machine and BiomeArt.h01(x, y, 2539) > 0.89:
					_deco_map[p] = "lichen"

func _update_stone_mask_full(sim) -> void:
	if _stone_mask_img == null:
		return
	for y in Sim.H:
		for x in Sim.W:
			var p := Vector2i(x, y)
			var solid: bool = sim.cells.has(p)
			var is_rock: bool = solid and int(sim.cells[p]) == Sim.ROCK
			_stone_mask_img.set_pixel(x, y, Color(1.0 if is_rock else 0.0, 1.0 if solid else 0.0, 0.0, 1.0))
	_stone_mask_tex.update(_stone_mask_img)

func _update_stone_mask_dirty(dirty: Dictionary, sim) -> void:
	if _stone_mask_img == null:
		return
	for p: Vector2i in dirty:
		var solid: bool = sim.cells.has(p)
		var is_rock: bool = solid and int(sim.cells[p]) == Sim.ROCK
		_stone_mask_img.set_pixel(p.x, p.y, Color(1.0 if is_rock else 0.0, 1.0 if solid else 0.0, 0.0, 1.0))
	_stone_mask_tex.update(_stone_mask_img)

func _update_dirt_mask_full(sim) -> void:
	if _dirt_mask_img == null:
		return
	for y in Sim.H:
		for x in Sim.W:
			var p := Vector2i(x, y)
			var solid: bool = sim.cells.has(p)
			var is_dirt: bool = solid and int(sim.cells[p]) == Sim.DIRT
			var rich_n: float = clampf(sim.get_dirt_richness(p) / 100.0, 0.0, 1.0) if is_dirt else 0.5
			var moist_n: float = clampf(sim.get_dirt_moisture(p) / 100.0, 0.0, 1.0) if is_dirt else 0.5
			_dirt_mask_img.set_pixel(x, y, Color(1.0 if is_dirt else 0.0, 1.0 if solid else 0.0, rich_n, moist_n))
	_dirt_mask_tex.update(_dirt_mask_img)

func _update_dirt_mask_dirty(dirty: Dictionary, sim) -> void:
	if _dirt_mask_img == null:
		return
	for p: Vector2i in dirty:
		var solid: bool = sim.cells.has(p)
		var is_dirt: bool = solid and int(sim.cells[p]) == Sim.DIRT
		var rich_n: float = clampf(sim.get_dirt_richness(p) / 100.0, 0.0, 1.0) if is_dirt else 0.5
		var moist_n: float = clampf(sim.get_dirt_moisture(p) / 100.0, 0.0, 1.0) if is_dirt else 0.5
		_dirt_mask_img.set_pixel(p.x, p.y, Color(1.0 if is_dirt else 0.0, 1.0 if solid else 0.0, rich_n, moist_n))
	_dirt_mask_tex.update(_dirt_mask_img)

func _full_bake_terrain(sim, water_keys: Dictionary) -> void:
	_update_stone_mask_full(sim)
	_update_dirt_mask_full(sim)
	_terrain_img.fill(Color(0, 0, 0, 0))
	# Pass 1: remaining solid terrain tiles (stone & dirt render via high-res GPU layers)
	for y in Sim.H:
		for x in Sim.W:
			var p := Vector2i(x, y)
			if sim.cells.has(p):
				_render_solid_tile(x, y, sim, water_keys)
	# Pass 2: open-cell Glowmoss & decorative biodiversity (1-2px root overlap layers cleanly over solid floor tops)
	for y in Sim.H:
		for x in Sim.W:
			var p := Vector2i(x, y)
			if not sim.cells.has(p):
				_render_open_tile_ecology(x, y, sim)
	_terrain_tex.update(_terrain_img)

func _rebake_dirty_tiles(dirty: Dictionary, sim, water_keys: Dictionary) -> void:
	_update_stone_mask_dirty(dirty, sim)
	_update_dirt_mask_dirty(dirty, sim)
	# Clear dirty tiles first
	for p: Vector2i in dirty:
		_clear_tile_rect(p.x, p.y)
	# Pass 1: solid non-rock terrain tiles in dirty region
	for p: Vector2i in dirty:
		if sim.cells.has(p):
			_render_solid_tile(p.x, p.y, sim, water_keys)
	# Pass 2: open-cell ecology in dirty region (plus open tile directly above any dirty solid tile
	# so its 1-2px Glowmoss root overlap is preserved when the solid tile below redraws)
	var eco_cells: Dictionary = dirty.duplicate()
	for p: Vector2i in dirty:
		var above := p + Vector2i.UP
		if above.y >= 0 and not sim.cells.has(above):
			eco_cells[above] = true
	for p: Vector2i in eco_cells:
		if not sim.cells.has(p):
			if not dirty.has(p):
				# Re-stamp only the 1-2px overlap by redrawing the open tile cleanly
				_clear_tile_rect(p.x, p.y)
			_render_open_tile_ecology(p.x, p.y, sim)
	_terrain_tex.update(_terrain_img)

func _clear_tile_rect(tx: int, ty: int) -> void:
	var ox: int = tx * T
	var oy: int = ty * T
	var clear_col := Color(0, 0, 0, 0)
	for py in T:
		for px in T:
			_terrain_img.set_pixel(ox + px, oy + py, clear_col)

func _render_solid_tile(tx: int, ty: int, sim, water_keys: Dictionary) -> void:
	var p := Vector2i(tx, ty)
	var kind: int = sim.cells[p]
	if kind == Sim.ROCK or kind == Sim.DIRT:
		return
	var ox: int = tx * T
	var oy: int = ty * T

	var up_p := Vector2i(tx, ty - 1)
	var dn_p := Vector2i(tx, ty + 1)
	var lt_p := Vector2i(tx - 1, ty)
	var rt_p := Vector2i(tx + 1, ty)

	var up_solid: bool = sim.cells.has(up_p)
	var dn_solid: bool = sim.cells.has(dn_p)
	var lt_solid: bool = sim.cells.has(lt_p)
	var rt_solid: bool = sim.cells.has(rt_p)

	var up_air: bool = not up_solid
	var dn_air: bool = not dn_solid
	var lt_air: bool = not lt_solid
	var rt_air: bool = not rt_solid

	var up_kind: int = sim.cells.get(up_p, 0)
	var dn_kind: int = sim.cells.get(dn_p, 0)
	var lt_kind: int = sim.cells.get(lt_p, 0)
	var rt_kind: int = sim.cells.get(rt_p, 0)

	var near_water: bool = _is_near_water(p, water_keys, 2 if kind == Sim.DIRT else 1)
	var src: Image
	var alt_src: Image
	var edge_hi: Color
	var edge_lo: Color

	if kind == Sim.BEDROCK:
		src = BiomeArt.bedrock_macro
		alt_src = BiomeArt.stone_macro
		edge_hi = BiomeArt.STONE_DARK
		edge_lo = Color("#090c12")
	elif kind == Sim.DIRT:
		src = BiomeArt.soil_moist_macro if near_water else BiomeArt.soil_macro
		alt_src = BiomeArt.stone_wet_macro if near_water else BiomeArt.stone_macro
		edge_hi = BiomeArt.SOIL_ORG if near_water else BiomeArt.SOIL_HIGH
		edge_lo = BiomeArt.SOIL_DEEP
	else:
		src = BiomeArt.stone_wet_macro if near_water else BiomeArt.stone_macro
		alt_src = BiomeArt.soil_moist_macro if near_water else BiomeArt.soil_macro
		edge_hi = BiomeArt.STONE_SEC if near_water else BiomeArt.STONE_HIGH
		edge_lo = BiomeArt.STONE_DEEP

	var ul_air: bool = up_solid and lt_solid and not sim.cells.has(Vector2i(tx - 1, ty - 1))
	var ur_air: bool = up_solid and rt_solid and not sim.cells.has(Vector2i(tx + 1, ty - 1))
	var dl_air: bool = dn_solid and lt_solid and not sim.cells.has(Vector2i(tx - 1, ty + 1))
	var dr_air: bool = dn_solid and rt_solid and not sim.cells.has(Vector2i(tx + 1, ty + 1))

	for py in T:
		var wy: int = oy + py
		var my: int = posmod(wy, BiomeArt.MACRO_PX)
		for px in T:
			var wx: int = ox + px
			# Organic 1px chamfer on exposed outer corners so blocks feel naturally fractured
			if up_air and lt_air and px == 0 and py == 0:
				continue
			if up_air and rt_air and px == T - 1 and py == 0:
				continue
			if dn_air and lt_air and px == 0 and py == T - 1:
				continue
			if dn_air and rt_air and px == T - 1 and py == T - 1:
				continue

			var mx: int = posmod(wx, BiomeArt.MACRO_PX)
			var col: Color = src.get_pixel(mx, my)

			# Natural stone-to-soil transition feathering (no harsh straight tile seams)
			if kind == Sim.DIRT or kind == Sim.ROCK:
				var other: int = Sim.ROCK if kind == Sim.DIRT else Sim.DIRT
				var blend: float = 0.0
				var n_edge: float = BiomeArt.h01(wx, wy, 1777)
				if up_kind == other and py < 4:
					blend = maxf(blend, clampf((4.0 - float(py)) * 0.22 + (n_edge - 0.5) * 0.35, 0.0, 0.72))
				if dn_kind == other and py >= T - 4:
					blend = maxf(blend, clampf((float(py - (T - 4)) + 1.0) * 0.22 + (n_edge - 0.5) * 0.35, 0.0, 0.72))
				if lt_kind == other and px < 4:
					blend = maxf(blend, clampf((4.0 - float(px)) * 0.22 + (n_edge - 0.5) * 0.35, 0.0, 0.72))
				if rt_kind == other and px >= T - 4:
					blend = maxf(blend, clampf((float(px - (T - 4)) + 1.0) * 0.22 + (n_edge - 0.5) * 0.35, 0.0, 0.72))
				if blend > 0.16:
					col = col.lerp(alt_src.get_pixel(mx, my), blend)

			# Exposed top surface bevel & silhouette highlight
			if up_air:
				if py == 0:
					col = col.lerp(edge_lo, 0.52) if (px + tx) % 5 == 0 else col.lerp(edge_hi, 0.42)
				elif py == 1:
					col = col.lerp(edge_hi, 0.26)
				elif py == 2 and (wx % 3 != 0):
					col = col.lerp(edge_hi, 0.12)

			# Exposed bottom ceiling overhang shadow
			if dn_air:
				if py == T - 1:
					col = col.lerp(edge_lo, 0.74)
				elif py == T - 2:
					col = col.lerp(edge_lo, 0.44)
				elif py == T - 3:
					col = col.lerp(edge_lo, 0.18)

			# Exposed left/right vertical faces
			if lt_air:
				if px == 0:
					col = col.lerp(edge_lo, 0.58)
				elif px == 1:
					col = col.lerp(edge_hi, 0.18)
			if rt_air:
				if px == T - 1:
					col = col.lerp(edge_lo, 0.68)
				elif px == T - 2:
					col = col.lerp(edge_lo, 0.30)

			# Subtle inner-corner ambient occlusion notches
			if ul_air and px <= 1 and py <= 1:
				col = col.lerp(edge_lo, 0.42)
			if ur_air and px >= T - 2 and py <= 1:
				col = col.lerp(edge_lo, 0.42)
			if dl_air and px <= 1 and py >= T - 2:
				col = col.lerp(edge_lo, 0.42)
			if dr_air and px >= T - 2 and py >= T - 2:
				col = col.lerp(edge_lo, 0.42)

			_terrain_img.set_pixel(wx, wy, col)

	# Embedded Veinroots inside organic soil
	if show_procedural_vegetation and kind == Sim.DIRT and _deco_map.get(p, "") == "veinroots":
		_stamp_sprite(ox, oy, BiomeArt.deco_sprites["veinroots"])

func _vis_signature() -> int:
	return (1 if show_legacy_mushrooms else 0) | (2 if show_procedural_vegetation else 0)

func _render_open_tile_ecology(tx: int, ty: int, sim) -> void:
	var p := Vector2i(tx, ty)
	var ox: int = tx * T
	var oy: int = ty * T
	var has_floor_struct: bool = sim.machines.get(p, -1) == Sim.FLOOR

	# Decorative biodiversity sprite (only if support still exists and category is visible)
	var deco: String = _deco_map.get(p, "")
	var deco_visible: bool = true
	if deco == "sporebells" or deco == "immature":
		deco_visible = show_legacy_mushrooms
	elif deco != "":
		deco_visible = show_procedural_vegetation
	if deco_visible and deco != "" and deco != "veinroots" and not has_floor_struct:
		var valid: bool = false
		if deco == "lichen":
			valid = (
				sim.cells.get(p + Vector2i.LEFT, 0) == Sim.ROCK
				or sim.cells.get(p + Vector2i.RIGHT, 0) == Sim.ROCK
				or sim.cells.get(p + Vector2i.UP, 0) == Sim.ROCK
			)
		elif deco == "aquatic":
			valid = sim.cells.has(p + Vector2i.DOWN) and ("water" in sim and float(sim.water.get(p, 0.0)) > 0.5)
		else:
			valid = sim.cells.has(p + Vector2i.DOWN) and not sim.machines.has(p)
		if valid and BiomeArt.deco_sprites.has(deco):
			_stamp_sprite(ox, oy, BiomeArt.deco_sprites[deco])

func _stamp_sprite(ox: int, oy: int, spr: Image) -> void:
	var sw: int = spr.get_width()
	var sh: int = spr.get_height()
	for py in sh:
		var wy: int = oy + py
		if wy < 0 or wy >= _terrain_img.get_height():
			continue
		for px in sw:
			var wx: int = ox + px
			if wx < 0 or wx >= _terrain_img.get_width():
				continue
			var c: Color = spr.get_pixel(px, py)
			if c.a > 0.05:
				var dst: Color = _terrain_img.get_pixel(wx, wy)
				_terrain_img.set_pixel(wx, wy, dst.blend(c) if dst.a > 0.01 else c)
