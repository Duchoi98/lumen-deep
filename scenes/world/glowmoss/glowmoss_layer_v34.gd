extends Node2D
class_name GlowmossLayerV34

## Glowmoss V3.4 Stage C.2.2 — Presentation-Only Production Renderer
## Reconstructs Sprite2D visual nodes strictly from sim.glowmoss_data (GlowmossColonyData).
## Supports:
##   - Incremental dirty/removed colony updates on excavation/construction
##   - Locked F3 biological rendering (mipmaps + fix_alpha_edges + premult + M-C emission)
##   - Multi-patch illustrated L1 collective thickness (l1 + l1_patches) without vertical stretching
##   - Dedicated Veilcap root integration (root mats, stem crevices, outer root L2)
##   - Diagnostic modes: emission ON/OFF/ONLY, simulated low-light, L1/L2/L3 isolation, influence overlay

const Assets = preload("res://scenes/world/glowmoss/glowmoss_assets.gd")
const Ecology = preload("res://scenes/world/glowmoss/glowmoss_ecology.gd")

const L1_EMISSION_STRENGTH := 0.85
const L3_EMISSION_STRENGTH := 1.08
const L1_MIP_BIAS := -0.85
const L3_MIP_BIAS := -0.51

var _bg_root: Node2D
var _fg_root: Node2D
var _vm_root: Node2D
var _debug_root: Node2D
var _colony_nodes: Dictionary = {} # int colony_id -> Node2D
var _rendered_sim_id: int = -1
var _rendered_seed: int = -1
var _rendered_load_rev: int = -1

# Diagnostic inspection toggles (production defaults: all true/normal, debug false)
var emission_enabled: bool = true
var emission_only: bool = false
var low_light_diagnostic: bool = false
var show_bg_colonies: bool = true
var show_fg_colonies: bool = true
var show_veilcap_microbes: bool = true
var show_l1: bool = true
var show_l2: bool = true
var show_l3: bool = true
var show_influence_debug: bool = false

func _ready() -> void:
	_ensure_containers()

func _ensure_containers() -> void:
	if _bg_root != null:
		return
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bg_root = Node2D.new()
	_bg_root.name = "BackgroundColonies"
	_bg_root.z_index = 0
	_bg_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_bg_root)

	_fg_root = Node2D.new()
	_fg_root.name = "ForegroundColonies"
	_fg_root.z_index = 0
	_fg_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_fg_root)

	_vm_root = Node2D.new()
	_vm_root.name = "VeilcapMicrobes"
	_vm_root.z_index = 0
	_vm_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_vm_root)

	_debug_root = Node2D.new()
	_debug_root.name = "InfluenceDebugOverlay"
	_debug_root.z_index = 10
	add_child(_debug_root)

func clear_all() -> void:
	_ensure_containers()
	for cid in _colony_nodes.keys():
		var n: Node = _colony_nodes[cid]
		if is_instance_valid(n):
			n.queue_free()
	_colony_nodes.clear()
	for c in _bg_root.get_children():
		c.queue_free()
	for c in _fg_root.get_children():
		c.queue_free()
	for c in _vm_root.get_children():
		c.queue_free()
	for c in _debug_root.get_children():
		c.queue_free()

func set_diagnostic_modes(p_em_on: bool, p_em_only: bool = false, sim = null, p_low_light: bool = false) -> void:
	emission_enabled = p_em_on
	emission_only = p_em_only
	low_light_diagnostic = p_low_light
	if sim != null:
		rebuild_from_sim(sim)

func set_layer_visibility(p_l1: bool, p_l2: bool, p_l3: bool, sim = null) -> void:
	show_l1 = p_l1
	show_l2 = p_l2
	show_l3 = p_l3
	if sim != null:
		rebuild_from_sim(sim)

func set_influence_debug(enabled: bool, sim = null) -> void:
	_ensure_containers()
	show_influence_debug = enabled
	for c in _debug_root.get_children():
		c.queue_free()
	if not enabled or sim == null:
		return
	var field: Dictionary = Ecology.compute_influence_field(sim, int(sim.world_seed))
	var dist_map: Dictionary = field.get("air_dist", {})
	var eff_map: Dictionary = field.get("eff_dist", {})
	var inf_map: Dictionary = field.get("influence", {})
	var src_map: Dictionary = field.get("sources", {})
	const TILE_PX := 24.0
	for tp in dist_map.keys():
		if typeof(tp) != TYPE_VECTOR2I:
			continue
		var raw_d: float = float(dist_map[tp])
		var eff_d: float = float(eff_map.get(tp, raw_d))
		var zone: String = Ecology.distance_to_zone(raw_d, eff_d)
		var inf: float = float(inf_map.get(tp, 0.0))
		var srcs: Array = src_map.get(tp, [])
		if zone == "R4" and inf <= 0.01:
			continue
		var col := Color(0.25, 0.65, 1.0, 0.24)
		if srcs.size() >= 2:
			# Overlapping plant influence highlight (magenta-gold tint)
			col = Color(0.96, 0.32, 0.86, 0.42)
		elif zone == "R0":
			col = Color(1.0, 0.45, 0.14, 0.48)
		elif zone == "R1":
			col = Color(1.0, 0.80, 0.18, 0.36)
		elif zone == "R2":
			col = Color(0.18, 0.92, 0.78, 0.28)
		elif zone == "R3":
			col = Color(0.32, 0.60, 1.0, 0.20)
		var rect := ColorRect.new()
		rect.position = Vector2(float(tp.x) * TILE_PX + 1.0, float(tp.y) * TILE_PX + 1.0)
		rect.size = Vector2(TILE_PX - 2.0, TILE_PX - 2.0)
		rect.color = col
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_debug_root.add_child(rect)
	for a in field.get("anchors", []):
		var rtiles: Array = a.get("root_tiles", [])
		for fp in a.get("footprint", []):
			if typeof(fp) != TYPE_VECTOR2I:
				continue
			var is_root: bool = rtiles.has(fp)
			var border := ReferenceRect.new()
			border.position = Vector2(float(fp.x) * TILE_PX + 1.0, float(fp.y) * TILE_PX + 1.0)
			border.size = Vector2(TILE_PX - 2.0, TILE_PX - 2.0)
			border.border_color = Color(1.0, 0.95, 0.32, 0.98) if is_root else Color(0.75, 0.58, 1.0, 0.72)
			border.border_width = 2.4 if is_root else 1.4
			border.editor_only = false
			border.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_debug_root.add_child(border)

func sync_from_sim(sim) -> void:
	_ensure_containers()
	if sim == null or not ("glowmoss_data" in sim) or sim.glowmoss_data == null:
		return
	var sim_id: int = sim.get_instance_id()
	var seed_val: int = int(sim.world_seed)
	var load_rev: int = int(sim.glowmoss_load_revision)
	if _rendered_sim_id != sim_id or _rendered_seed != seed_val or _rendered_load_rev != load_rev:
		rebuild_from_sim(sim)
		return
	var changes: Dictionary = sim.glowmoss_data.consume_render_changes()
	for cid in changes["removed"]:
		_remove_colony_node(int(cid))
	for cid in changes["dirty"]:
		var icid := int(cid)
		if sim.glowmoss_data.colonies.has(icid):
			_build_or_replace_colony_node(icid, sim.glowmoss_data.colonies[icid])
	if bool(changes["veilcap_dirty"]):
		_rebuild_veilcap_microbes(sim.glowmoss_data.veilcap_microbes)

func rebuild_from_sim(sim) -> void:
	_ensure_containers()
	clear_all()
	if sim == null or not ("glowmoss_data" in sim) or sim.glowmoss_data == null:
		return
	_rendered_sim_id = sim.get_instance_id()
	_rendered_seed = int(sim.world_seed)
	_rendered_load_rev = int(sim.glowmoss_load_revision)
	Assets.ensure_ready()

	var data = sim.glowmoss_data
	data.consume_render_changes()
	for cid in data.colonies.keys():
		_build_or_replace_colony_node(int(cid), data.colonies[cid])
	_rebuild_veilcap_microbes(data.veilcap_microbes)

func _remove_colony_node(cid: int) -> void:
	if _colony_nodes.has(cid):
		var n: Node = _colony_nodes[cid]
		if is_instance_valid(n):
			n.queue_free()
		_colony_nodes.erase(cid)

func _make_sprite(tex: Texture2D, dst_sz: Array, norm: Array, wp: Vector2, flip_h: bool, flip_v: bool = false, rot_deg: float = 0.0) -> Sprite2D:
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.centered = true
	var sw: float = maxf(1.0, float(tex.get_width()))
	var sh: float = maxf(1.0, float(tex.get_height()))
	var off_x: float = (0.5 - float(norm[0])) * sw
	var off_y: float = (0.5 - float(norm[1])) * sh
	spr.offset = Vector2(-off_x if flip_h else off_x, -off_y if flip_v else off_y)
	spr.scale = Vector2(float(dst_sz[0]) / sw, float(dst_sz[1]) / sh)
	spr.flip_h = flip_h
	spr.flip_v = flip_v
	if absf(rot_deg) > 0.01:
		spr.rotation_degrees = rot_deg
	spr.position = wp
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return spr

func _add_l1_sprite(container: Node2D, pdict: Dictionary, depth_mod: float, depth_desat: float, z_ord: int) -> void:
	var t1 := Assets.get_texture(str(pdict.get("nat_path", "")), true)
	var e1 := Assets.get_texture(str(pdict.get("em_path", "")), false)
	if t1 == null:
		return
	var s1 := _make_sprite(
		t1,
		pdict["world_px"],
		pdict["anchor"],
		pdict["pos"],
		bool(pdict.get("flip_h", false)),
		bool(pdict.get("flip_v", false)),
		float(pdict.get("rot_deg", 0.0))
	)
	s1.z_index = z_ord
	var amb := depth_mod * (0.38 if low_light_diagnostic else 1.0)
	var em_s: float = float(pdict.get("emission_strength", L1_EMISSION_STRENGTH)) * depth_mod
	s1.material = Assets.make_emission_material(
		e1,
		str(pdict.get("color_family", "P2")),
		em_s,
		amb,
		depth_desat,
		emission_enabled,
		emission_only,
		L1_MIP_BIAS
	)
	container.add_child(s1)

func _build_or_replace_colony_node(cid: int, col: Dictionary) -> void:
	_remove_colony_node(cid)
	var is_bg: bool = (str(col.get("layer_group", "fg")) == "bg")
	if is_bg and not show_bg_colonies:
		return
	if not is_bg and not show_fg_colonies:
		return

	var parent: Node2D = _bg_root if is_bg else _fg_root
	var container := Node2D.new()
	container.name = "Colony_%d" % cid
	container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	var depth_mod: float = 0.82 if is_bg else 1.0
	var depth_desat: float = 0.22 if is_bg else 0.0
	var amb_l2 := depth_mod * (0.38 if low_light_diagnostic else 1.0)

	# L1 Collective Microbial Foundation (primary + optional overlapping sub-patches)
	if show_l1:
		var l1: Dictionary = col.get("l1", {})
		if not l1.is_empty():
			_add_l1_sprite(container, l1, depth_mod, depth_desat, 1)
		for patch in col.get("l1_patches", []):
			if patch is Dictionary and not patch.is_empty():
				_add_l1_sprite(container, patch, depth_mod, depth_desat, 1)

	# L2 Grouped Non-Luminous Supporting Flora
	if show_l2 and not emission_only:
		for o2 in col.get("l2_group", []):
			var t2 := Assets.get_texture(str(o2.get("nat_path", "")), false)
			if t2 != null:
				var s2 := _make_sprite(t2, o2["world_px"], o2["anchor"], o2["pos"], bool(o2.get("flip_h", false)))
				s2.z_index = 2
				s2.modulate = Color(amb_l2, amb_l2, amb_l2, 1.0)
				container.add_child(s2)

	# L3 Individually Identifiable Luminous Flora
	if show_l3:
		for o3 in col.get("l3_organisms", []):
			var t3 := Assets.get_texture(str(o3.get("nat_path", "")), true)
			var e3 := Assets.get_texture(str(o3.get("em_path", "")), false)
			if t3 != null:
				var s3 := _make_sprite(t3, o3["world_px"], o3["anchor"], o3["pos"], bool(o3.get("flip_h", false)))
				s3.z_index = 3
				var l3_str: float = float(o3.get("emission_strength", L3_EMISSION_STRENGTH))
				var amb3 := depth_mod * (0.38 if low_light_diagnostic else 1.0)
				s3.material = Assets.make_emission_material(
					e3,
					str(o3.get("color_family", "P2")),
					l3_str * depth_mod,
					amb3,
					depth_desat,
					emission_enabled,
					emission_only,
					L3_MIP_BIAS
				)
				container.add_child(s3)

	parent.add_child(container)
	_colony_nodes[cid] = container

func _rebuild_veilcap_microbes(vm_list: Array) -> void:
	for c in _vm_root.get_children():
		c.queue_free()
	if not show_veilcap_microbes:
		return
	var amb := 0.38 if low_light_diagnostic else 1.0
	for vm in vm_list:
		if not (vm is Dictionary):
			continue
		var layer_t: String = str(vm.get("layer", "L1"))
		if layer_t == "L2":
			if not show_l2 or emission_only:
				continue
			var t2 := Assets.get_texture(str(vm.get("nat_path", "")), false)
			if t2 != null:
				var s2 := _make_sprite(t2, vm["world_px"], vm["anchor"], vm["pos"], bool(vm.get("flip_h", false)))
				s2.z_index = 2
				s2.modulate = Color(amb, amb, amb, 1.0)
				_vm_root.add_child(s2)
		else:
			if not show_l1:
				continue
			var t1 := Assets.get_texture(str(vm.get("nat_path", "")), true)
			var e1 := Assets.get_texture(str(vm.get("em_path", "")), false)
			if t1 != null:
				var spr := _make_sprite(t1, vm["world_px"], vm["anchor"], vm["pos"], bool(vm.get("flip_h", false)))
				spr.z_index = int(vm.get("z_index", 2))
				spr.material = Assets.make_emission_material(
					e1,
					str(vm.get("color_family", "P1")),
					L1_EMISSION_STRENGTH,
					amb,
					0.0,
					emission_enabled,
					emission_only,
					L1_MIP_BIAS
				)
				_vm_root.add_child(spr)

func get_rendered_node_count() -> int:
	var total := 0
	for cid in _colony_nodes.keys():
		var n: Node = _colony_nodes[cid]
		if is_instance_valid(n):
			total += n.get_child_count()
	if _vm_root != null:
		total += _vm_root.get_child_count()
	return total
