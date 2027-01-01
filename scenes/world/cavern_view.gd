extends Node2D

const Sim = preload("res://colony.gd")
const ProcArt = preload("res://scenes/world/procedural_art.gd")
const BiomeArt = preload("res://scenes/world/biome_art.gd")
const WaterLayerScript = preload("res://scenes/world/water_layer.gd")
const GlowmossLayerScript = preload("res://scenes/world/glowmoss/glowmoss_layer_v34.gd")
const FgTerrainShader = preload("res://scenes/world/fg_terrain.gdshader")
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
var _fg_sprite: Sprite2D
var _fg_mask_img: Image
var _fg_mask_tex: ImageTexture
var _stone_albedo_tex: Texture2D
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
var _prev_machine_keys: Dictionary = {}
var _prev_dirt_richness: Dictionary = {}
var _prev_dirt_moisture: Dictionary = {}
var _moss_density: Dictionary = {} # Legacy V2.2 density map (retained for rollback compatibility)
var show_glowmoss: bool = true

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

	# Unified high-resolution (72 px/tile decoupled from 24-unit grid) foreground basalt + dirt layer
	_fg_mask_img = Image.create(Sim.W, Sim.H, false, Image.FORMAT_RGBA8)
	_fg_mask_img.fill(Color(0.0, 0.0, 0.5, 0.5))
	_fg_mask_tex = ImageTexture.create_from_image(_fg_mask_img)
	_stone_albedo_tex = _load_terrain_tex(STONE_TEX_PATH)
	_dirt_poor_tex = _load_terrain_tex(DIRT_POOR_TEX_PATH)
	_dirt_rich_tex = _load_terrain_tex(DIRT_RICH_TEX_PATH)

	var white_img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	white_img.set_pixel(0, 0, Color(1, 1, 1, 1))
	var white_tex := ImageTexture.create_from_image(white_img)

	_fg_sprite = Sprite2D.new()
	_fg_sprite.name = "ForegroundTerrainSprite"
	_fg_sprite.centered = false
	_fg_sprite.texture = white_tex
	_fg_sprite.scale = Vector2(float(Sim.W * T), float(Sim.H * T))
	_fg_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var fmat := ShaderMaterial.new()
	fmat.shader = FgTerrainShader
	fmat.set_shader_parameter("stone_tex", _stone_albedo_tex)
	fmat.set_shader_parameter("dirt_poor_tex", _dirt_poor_tex)
	fmat.set_shader_parameter("dirt_rich_tex", _dirt_rich_tex)
	fmat.set_shader_parameter("mask_tex", _fg_mask_tex)
	fmat.set_shader_parameter("map_size", Vector2(float(Sim.W), float(Sim.H)))
	fmat.set_shader_parameter("tex_tiles", 10.0)
	_fg_sprite.material = fmat
	add_child(_fg_sprite)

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
		move_child(_fg_sprite, structure_layer.get_index())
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
		_glowmoss_layer.visible = show_glowmoss

	var current_machine_keys: Dictionary = {}
	for mp in sim.machines:
		current_machine_keys[mp] = int(sim.machines[mp])

	if _baked_sim_id != sim_id or _baked_world_seed != world_seed_val or _baked_load_rev != load_rev_val:
		_baked_sim_id = sim_id
		_baked_world_seed = world_seed_val
		_baked_load_rev = load_rev_val
		_init_biome_ecology(sim, current_water_keys)
		if "glowmoss_occupancy" in sim:
			if not sim.glowmoss_occupancy.is_empty():
				_moss_density = sim.glowmoss_occupancy.duplicate()
			else:
				sim.glowmoss_occupancy = _moss_density.duplicate()
		_full_bake_terrain(sim, current_water_keys)
		if _glowmoss_layer != null:
			if _glowmoss_layer.has_method("rebuild_from_sim"):
				_glowmoss_layer.rebuild_from_sim(sim)
			else:
				_glowmoss_layer.rebuild_all(sim, _moss_density)
	else:
		var dirty: Dictionary = {}
		var glowmoss_changed_tiles: Array = []
		# Detect added/removed/changed solid terrain cells
		for p in sim.cells:
			if not _prev_cells.has(p) or _prev_cells[p] != sim.cells[p]:
				_mark_dirty_neighborhood(dirty, p)
				_erase_moss_cell(sim, p)
				glowmoss_changed_tiles.append(p)
		for p in _prev_cells:
			if not sim.cells.has(p):
				_mark_dirty_neighborhood(dirty, p)
				_erase_moss_cell(sim, p)
				_erase_moss_cell(sim, p + Vector2i.UP)
				glowmoss_changed_tiles.append(p)
		# Detect water shoreline changes (moist soil tinting + submerged colony removal)
		for p in current_water_keys:
			if not _prev_water_keys.has(p):
				_mark_dirty_neighborhood(dirty, p, 2)
				glowmoss_changed_tiles.append(p)
		for p in _prev_water_keys:
			if not current_water_keys.has(p):
				_mark_dirty_neighborhood(dirty, p, 2)
		# Detect built/removed stone floors and machines
		for p in current_floor_keys:
			if not _prev_floor_keys.has(p):
				_mark_dirty_neighborhood(dirty, p, 1)
				glowmoss_changed_tiles.append(p)
		for p in _prev_floor_keys:
			if not current_floor_keys.has(p):
				_mark_dirty_neighborhood(dirty, p, 1)
				glowmoss_changed_tiles.append(p)
		for p in current_machine_keys:
			if not _prev_machine_keys.has(p) or _prev_machine_keys[p] != current_machine_keys[p]:
				glowmoss_changed_tiles.append(p)
		for p in _prev_machine_keys:
			if not current_machine_keys.has(p):
				glowmoss_changed_tiles.append(p)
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
		if not glowmoss_changed_tiles.is_empty() and sim.has_method("revalidate_glowmoss_near"):
			sim.revalidate_glowmoss_near(glowmoss_changed_tiles)
		if _glowmoss_layer != null:
			if _glowmoss_layer.has_method("sync_from_sim"):
				_glowmoss_layer.sync_from_sim(sim)
		if not dirt_prop_dirty.is_empty():
			_update_fg_mask_dirty(dirt_prop_dirty, sim)

	_prev_cells = sim.cells.duplicate()
	_prev_water_keys = current_water_keys
	_prev_floor_keys = current_floor_keys
	_prev_machine_keys = current_machine_keys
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
	for ry: int in range(center_y - 2, center_y + 2):
		if ry >= 0 and ry < Sim.H:
			rows[ry] = true


func set_glowmoss_dist_mode(mode: int, sim = null) -> void:
	if _glowmoss_layer == null:
		return
	_glowmoss_layer.dist_mode = clampi(mode, 0, 2)
	if sim != null:
		_glowmoss_layer.rebuild_all(sim, _moss_density)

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

	for y in Sim.H:
		for x in Sim.W:
			var p := Vector2i(x, y)
			if sim.cells.has(p) or water_keys.has(p):
				continue

			var below: Vector2i = p + Vector2i.DOWN
			if not sim.cells.has(below):
				continue
			var floor_kind: int = sim.cells.get(below, 0)
			var near_water: bool = _is_near_water(p, water_keys, 2)

			# Base Glowmoss occupancy (further modulated by GlowmossLayer Configuration C)
			if floor_kind == Sim.DIRT:
				if near_water:
					_moss_density[p] = 3
				elif BiomeArt.h01(x, y, 2027) > 0.25:
					_moss_density[p] = 2
				else:
					_moss_density[p] = 1
			elif floor_kind == Sim.ROCK and near_water and BiomeArt.h01(x, y, 2053) > 0.45:
				_moss_density[p] = 1

func _fg_mask_color(sim, p: Vector2i) -> Color:
	if not sim.cells.has(p):
		return Color(0.0, 0.0, 0.5, 0.5)
	var kind: int = int(sim.cells[p])
	if kind == Sim.DIRT:
		var rich_n: float = clampf(sim.get_dirt_richness(p) / 100.0, 0.0, 1.0)
		var moist_n: float = clampf(sim.get_dirt_moisture(p) / 100.0, 0.0, 1.0)
		return Color(0.333, 1.0, rich_n, moist_n)
	if kind == Sim.ROCK:
		return Color(0.667, 1.0, 0.5, 0.5)
	return Color(1.0, 1.0, 0.5, 0.5)

func _update_fg_mask_full(sim) -> void:
	if _fg_mask_img == null:
		return
	for y in Sim.H:
		for x in Sim.W:
			_fg_mask_img.set_pixel(x, y, _fg_mask_color(sim, Vector2i(x, y)))
	_fg_mask_tex.update(_fg_mask_img)

func _update_fg_mask_dirty(dirty: Dictionary, sim) -> void:
	if _fg_mask_img == null:
		return
	for p: Vector2i in dirty:
		if p.x >= 0 and p.x < Sim.W and p.y >= 0 and p.y < Sim.H:
			_fg_mask_img.set_pixel(p.x, p.y, _fg_mask_color(sim, p))
	_fg_mask_tex.update(_fg_mask_img)

func _full_bake_terrain(sim, water_keys: Dictionary) -> void:
	_update_fg_mask_full(sim)
	_terrain_img.fill(Color(0, 0, 0, 0))
	# Pass 1: remaining solid terrain tiles (stone & dirt render via unified high-res GPU layer)
	for y in Sim.H:
		for x in Sim.W:
			var p := Vector2i(x, y)
			if sim.cells.has(p):
				_render_solid_tile(x, y, sim, water_keys)
	_terrain_tex.update(_terrain_img)

func _rebake_dirty_tiles(dirty: Dictionary, sim, water_keys: Dictionary) -> void:
	_update_fg_mask_dirty(dirty, sim)
	# Clear dirty tiles first
	for p: Vector2i in dirty:
		_clear_tile_rect(p.x, p.y)
	# Re-render solid non-rock terrain tiles in dirty region
	for p: Vector2i in dirty:
		if sim.cells.has(p):
			_render_solid_tile(p.x, p.y, sim, water_keys)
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
