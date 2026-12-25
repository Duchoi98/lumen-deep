extends Node2D
class_name GlimmerV3Idle
## Isolated Standard Glimmer V2/V3 Idle Animation Rig (Godot 4.7).
## Architecture: Single full-body Polygon2D mesh driven by Skeleton2D + Bone2D,
## preserving glimmer_pigmentation.gdshader, dynamic markings, modular facial overlays,
## GroundAnchor stability, and BulbLightAnchor tracking.

const PIGMENTATION_SHADER: Shader = preload("res://prototypes/glimmer_v3_variation/glimmer_pigmentation.gdshader")
const EYE_EXPR_SHADER: Shader = preload("res://prototypes/glimmer_v3_variation/glimmer_eye_expression.gdshader")
const MOUTH_READABILITY_SHADER: Shader = preload("res://prototypes/glimmer_v3_variation/glimmer_mouth_readability.gdshader")

const BODY_TEX: Texture2D = preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/body_master.png")
const PIG_MASK_TEX: Texture2D = preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/pigmentation_mask.png")
const PATTERN_TEXTURES := {
	GlimmerAppearance.MarkingType.FRECKLED: preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/mask_pattern_freckled.png"),
	GlimmerAppearance.MarkingType.SPOTTED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/mask_pattern_spotted.png"),
	GlimmerAppearance.MarkingType.STRIPED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/mask_pattern_striped.png"),
	GlimmerAppearance.MarkingType.MARBLED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/mask_pattern_marbled.png"),
}

const RIG_DATA_PATH := "res://prototypes/glimmer_v3_variation/idle_prototype/standard_idle_rig_data.json"
const EYE_L_PX := Vector2(311.3, 357.2)
const EYE_R_PX := Vector2(462.8, 346.2)
const MOUTH_PX := Vector2(400.0, 403.4)
const BULB_PX := Vector2(480.5, 129.4)
const BODY_ROOT_PX := Vector2(358.4, 568.2)
const GROUND_PX := Vector2(341.5, 745.0)
const HEAD_BONE_PX := Vector2(365.0, 445.0)

static var _cached_rig_data: Dictionary = {}

var _appearance: GlimmerAppearance = null
@export var appearance: GlimmerAppearance:
	get:
		return _appearance
	set(value):
		_appearance = value
		if is_node_ready():
			apply_appearance(_appearance)

var _expression_state: GlimmerExpression.ExpressionState = GlimmerExpression.ExpressionState.NEUTRAL
@export var expression_state: GlimmerExpression.ExpressionState:
	get:
		return _expression_state
	set(value):
		_expression_state = value
		if is_node_ready():
			apply_expression(_expression_state)

var _blink_amount: float = 0.0
@export_range(0.0, 1.0, 0.01) var blink_amount: float:
	get:
		return _blink_amount
	set(value):
		_blink_amount = clampf(value, 0.0, 1.0)
		if is_node_ready():
			apply_expression(_expression_state)

var skeleton: Skeleton2D
var body_mesh: Polygon2D
var bones: Dictionary = {} # bone_name -> Bone2D
var bone_rest_pos: Dictionary = {} # bone_name -> Vector2
var bone_rest_rot: Dictionary = {} # bone_name -> float

var face_rig: Node2D
var eye_left_sprite: Sprite2D
var eye_right_sprite: Sprite2D
var mouth_sprite: Sprite2D

var eye_left_anchor: Marker2D
var eye_right_anchor: Marker2D
var mouth_anchor: Marker2D
var bulb_light_anchor: Marker2D
var body_root_anchor: Marker2D
var ground_anchor: Marker2D

@onready var idle_controller: GlimmerIdleController = $IdleController


static func _load_rig_data() -> Dictionary:
	if _cached_rig_data.is_empty():
		var text := FileAccess.get_file_as_string(RIG_DATA_PATH)
		var parsed = JSON.parse_string(text)
		if parsed is Dictionary:
			_cached_rig_data = parsed
		else:
			push_error("GlimmerV3Idle: Failed to parse rig JSON at " + RIG_DATA_PATH)
	return _cached_rig_data


func _ready() -> void:
	_build_rig()
	if _appearance == null:
		_appearance = GlimmerAppearance.create_2d_reference(0.50, 0.00)
	apply_appearance(_appearance)
	if idle_controller != null:
		idle_controller.bind_glimmer(self)


func _build_rig() -> void:
	var data := _load_rig_data()
	if data.is_empty():
		return

	# 1. Create Skeleton2D and Bone2D hierarchy
	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	add_child(skeleton)

	var bone_specs: Array = data["bones"]
	var bone_paths: Dictionary = {} # name -> relative path from Skeleton2D
	var bone_world_local: Dictionary = {} # name -> Vector2 relative to GroundAnchor

	for spec in bone_specs:
		var bname: String = spec["name"]
		var pname: String = spec["parent"]
		var pos_local := Vector2(float(spec["pos_local"][0]), float(spec["pos_local"][1]))
		bone_world_local[bname] = pos_local

		var bone := Bone2D.new()
		bone.name = bname
		bone.set_autocalculate_length_and_angle(false)
		bone.set_length(32.0)

		if pname == "":
			bone.position = pos_local
			skeleton.add_child(bone)
			bone_paths[bname] = bname
		else:
			var parent_bone: Bone2D = bones[pname]
			bone.position = pos_local - bone_world_local[pname]
			parent_bone.add_child(bone)
			bone_paths[bname] = bone_paths[pname] + "/" + bname

		bone.rest = bone.transform
		bones[bname] = bone
		bone_rest_pos[bname] = bone.position
		bone_rest_rot[bname] = bone.rotation

	# 2. Create weighted Polygon2D mesh using existing body_master.png & pigmentation shader
	body_mesh = Polygon2D.new()
	body_mesh.name = "BodyMesh"
	body_mesh.texture = BODY_TEX
	body_mesh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	var pig_mat := ShaderMaterial.new()
	pig_mat.shader = PIGMENTATION_SHADER
	pig_mat.set_shader_parameter("pigmentation_mask", PIG_MASK_TEX)
	body_mesh.material = pig_mat

	var poly_arr := PackedVector2Array()
	var uv_arr := PackedVector2Array()
	var raw_poly: Array = data["polygon"]
	var raw_uv: Array = data["uv"]
	poly_arr.resize(raw_poly.size())
	uv_arr.resize(raw_uv.size())
	for i in range(raw_poly.size()):
		poly_arr[i] = Vector2(float(raw_poly[i][0]), float(raw_poly[i][1]))
		uv_arr[i] = Vector2(float(raw_uv[i][0]), float(raw_uv[i][1]))
	body_mesh.polygon = poly_arr
	body_mesh.uv = uv_arr

	var tris: Array = []
	for t in data["polygons"]:
		tris.append(PackedInt32Array([int(t[0]), int(t[1]), int(t[2])]))
	body_mesh.polygons = tris

	add_child(body_mesh)
	body_mesh.skeleton = body_mesh.get_path_to(skeleton)
	body_mesh.clear_bones()

	var raw_weights: Array = data["weights"]
	for bi in range(bone_specs.size()):
		var bname: String = bone_specs[bi]["name"]
		var w_list: Array = raw_weights[bi]
		var w_packed := PackedFloat32Array()
		w_packed.resize(w_list.size())
		for vi in range(w_list.size()):
			w_packed[vi] = float(w_list[vi])
		body_mesh.add_bone(NodePath(bone_paths[bname]), w_packed)

	# 3. Parent modular facial overlays directly under Head Bone2D (rigid face = zero detachment)
	var head_bone: Bone2D = bones["Head"]
	face_rig = Node2D.new()
	face_rig.name = "FaceRig"
	face_rig.z_index = 2
	head_bone.add_child(face_rig)

	eye_left_anchor = Marker2D.new()
	eye_left_anchor.name = "EyeLeftAnchor"
	eye_left_anchor.position = EYE_L_PX - HEAD_BONE_PX
	face_rig.add_child(eye_left_anchor)

	eye_right_anchor = Marker2D.new()
	eye_right_anchor.name = "EyeRightAnchor"
	eye_right_anchor.position = EYE_R_PX - HEAD_BONE_PX
	face_rig.add_child(eye_right_anchor)

	mouth_anchor = Marker2D.new()
	mouth_anchor.name = "MouthAnchor"
	mouth_anchor.position = MOUTH_PX - HEAD_BONE_PX
	face_rig.add_child(mouth_anchor)

	eye_left_sprite = Sprite2D.new()
	eye_left_sprite.name = "EyeLeftOverlay"
	eye_left_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat_l := ShaderMaterial.new()
	mat_l.shader = EYE_EXPR_SHADER
	mat_l.set_shader_parameter("side_sign", 1.0)
	eye_left_sprite.material = mat_l
	face_rig.add_child(eye_left_sprite)

	eye_right_sprite = Sprite2D.new()
	eye_right_sprite.name = "EyeRightOverlay"
	eye_right_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat_r := ShaderMaterial.new()
	mat_r.shader = EYE_EXPR_SHADER
	mat_r.set_shader_parameter("side_sign", -1.0)
	eye_right_sprite.material = mat_r
	face_rig.add_child(eye_right_sprite)

	mouth_sprite = Sprite2D.new()
	mouth_sprite.name = "MouthOverlay"
	mouth_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat_m := ShaderMaterial.new()
	mat_m.shader = MOUTH_READABILITY_SHADER
	mouth_sprite.material = mat_m
	face_rig.add_child(mouth_sprite)

	# 4. Dynamic BulbLightAnchor under AntennaBulb Bone2D, BodyRoot under TorsoLower, GroundAnchor fixed
	bulb_light_anchor = Marker2D.new()
	bulb_light_anchor.name = "BulbLightAnchor"
	bulb_light_anchor.position = Vector2.ZERO
	(bones["AntennaBulb"] as Bone2D).add_child(bulb_light_anchor)

	body_root_anchor = Marker2D.new()
	body_root_anchor.name = "BodyRoot"
	body_root_anchor.position = BODY_ROOT_PX - Vector2(355.0, 625.0)
	(bones["TorsoLower"] as Bone2D).add_child(body_root_anchor)

	ground_anchor = Marker2D.new()
	ground_anchor.name = "GroundAnchor"
	ground_anchor.position = Vector2.ZERO
	add_child(ground_anchor)


func apply_appearance(app: GlimmerAppearance) -> void:
	if app == null or not is_node_ready() or body_mesh == null:
		return
	_appearance = app
	var mat := body_mesh.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("pigmentation_mask", PIG_MASK_TEX)
		mat.set_shader_parameter("skin_color", app.skin_color)
		mat.set_shader_parameter("belly_color", app.belly_color)
		mat.set_shader_parameter("gill_color", app.gill_color)
		mat.set_shader_parameter("bulb_color", app.bulb_color)
		if app.marking_type == GlimmerAppearance.MarkingType.PLAIN or app.marking_intensity <= 0.001:
			mat.set_shader_parameter("pattern_intensity", 0.0)
		else:
			mat.set_shader_parameter("pattern_mask", PATTERN_TEXTURES[app.marking_type])
			mat.set_shader_parameter("pattern_intensity", app.marking_intensity)
			mat.set_shader_parameter("pattern_color", app.marking_color)
	apply_expression(_expression_state)


func apply_expression(state: GlimmerExpression.ExpressionState) -> void:
	_expression_state = state
	if not is_node_ready() or _appearance == null or eye_left_sprite == null:
		return

	var params: Dictionary = GlimmerExpression.get_eye_params(state)
	var eye_mode: String = params["eye_mode"]

	if eye_mode == "open":
		var eyes: Array = GlimmerV3.EYE_TEXTURES[_appearance.eye_variant]
		eye_left_sprite.texture = eyes[0]
		eye_right_sprite.texture = eyes[1]
	else:
		var ekey: String = GlimmerV3.EYE_VARIANT_KEYS[_appearance.eye_variant]
		eye_left_sprite.texture = GlimmerV3._get_expr_texture("eyes/%s_%s_left.png" % [ekey, eye_mode])
		eye_right_sprite.texture = GlimmerV3._get_expr_texture("eyes/%s_%s_right.png" % [ekey, eye_mode])

	var scale_mult: Vector2 = params["scale_mult"]
	var eye_off: Vector2 = params["offset"]
	eye_left_sprite.position = eye_left_anchor.position + eye_off
	eye_right_sprite.position = eye_right_anchor.position + eye_off
	eye_left_sprite.scale = scale_mult
	eye_right_sprite.scale = scale_mult

	# Respect already closed eyes (Happy / Sleeping): blink_amount only applies when eye_mode == "open"
	var eff_upper := maxf(float(params["upper_lid"]), _blink_amount) if eye_mode == "open" else 0.0
	var eff_lower := float(params["lower_lid"]) if eye_mode == "open" else 0.0
	var eff_tilt := float(params["lid_tilt"]) if eye_mode == "open" else 0.0
	var eff_hi := float(params["highlight_boost"]) if eye_mode == "open" else 0.0
	var eff_ring := float(params["startled_ring"]) if eye_mode == "open" else 0.0

	for eye_spr in [eye_left_sprite, eye_right_sprite]:
		var emat := eye_spr.material as ShaderMaterial
		if emat != null:
			emat.set_shader_parameter("lid_skin_color", _appearance.skin_color)
			emat.set_shader_parameter("upper_lid", eff_upper)
			emat.set_shader_parameter("lower_lid", eff_lower)
			emat.set_shader_parameter("lid_tilt", eff_tilt)
			emat.set_shader_parameter("highlight_boost", eff_hi)
			emat.set_shader_parameter("startled_ring", eff_ring)

	if state == GlimmerExpression.ExpressionState.NEUTRAL:
		mouth_sprite.texture = GlimmerV3.MOUTH_TEXTURES[_appearance.mouth_variant]
	else:
		var mkey: String = GlimmerV3.MOUTH_VARIANT_KEYS[_appearance.mouth_variant]
		var exkey: String = GlimmerExpression.get_expression_key(state)
		mouth_sprite.texture = GlimmerV3._get_expr_texture("mouths/%s_%s.png" % [mkey, exkey])

	var mouth_off: Vector2 = params["mouth_offset"]
	mouth_sprite.position = mouth_anchor.position + mouth_off
	mouth_sprite.scale = Vector2.ONE

	var mmat := mouth_sprite.material as ShaderMaterial
	if mmat != null:
		var c: Color = _appearance.skin_color
		var luma := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
		var dark_boost := clampf((0.52 - luma) / 0.22, 0.0, 1.0)
		mmat.set_shader_parameter("skin_color", Vector3(c.r, c.g, c.b))
		mmat.set_shader_parameter("dark_skin_boost", dark_boost)


func get_rig_data() -> Dictionary:
	return _load_rig_data()
