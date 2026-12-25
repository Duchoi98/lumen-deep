extends Node2D
class_name GlimmerRigV3
## Production Multi-Body Glimmer V3 Character Rig (Standard, Plump, Slender).
## Architecture: Adaptive contour-following Polygon2D mesh driven by 17-bone Skeleton2D,
## continuous 2D natural pigmentation shader, skin markings, modular facial expression overlays,
## rigid AntennaBulb with BulbLightAnchor tracking, and immobile GroundAnchor.

const PIGMENTATION_SHADER: Shader = preload("res://scenes/world/glimmer/shaders/glimmer_pigmentation.gdshader")
const EYE_EXPR_SHADER: Shader = preload("res://scenes/world/glimmer/shaders/glimmer_eye_expression.gdshader")
const MOUTH_READABILITY_SHADER: Shader = preload("res://scenes/world/glimmer/shaders/glimmer_mouth_readability.gdshader")

const ASSETS_BASE := "res://prototypes/glimmer_v3_variation/assets"
const RIGS_BASE := "res://scenes/world/glimmer/rigs"

const BODY_CONFIGS := {
	GlimmerAppearance.BodyVariant.STANDARD: {
		"key": "standard",
		"rig_json": RIGS_BASE + "/standard_idle_rig_data.json",
		"eye_l": Vector2(311.3, 357.2),
		"eye_r": Vector2(462.8, 346.2),
		"mouth": Vector2(400.0, 403.4),
		"bulb": Vector2(480.5, 129.4),
		"body_root": Vector2(358.4, 568.2),
		"ground": Vector2(341.5, 745.0),
		"head_bone": Vector2(365.0, 445.0),
		"torso_lower_bone": Vector2(355.0, 625.0),
		"eye_scale": 1.00,
		"mouth_scale": 1.00,
	},
	GlimmerAppearance.BodyVariant.PLUMP: {
		"key": "plump",
		"rig_json": RIGS_BASE + "/plump_idle_rig_data.json",
		"eye_l": Vector2(288.0, 357.0),
		"eye_r": Vector2(434.0, 348.0),
		"mouth": Vector2(368.0, 404.0),
		"bulb": Vector2(446.0, 174.0),
		"body_root": Vector2(320.0, 570.0),
		"ground": Vector2(318.0, 745.0),
		"head_bone": Vector2(340.0, 440.0),
		"torso_lower_bone": Vector2(330.0, 625.0),
		"eye_scale": 0.78,
		"mouth_scale": 1.05,
	},
	GlimmerAppearance.BodyVariant.SLENDER: {
		"key": "slender",
		"rig_json": RIGS_BASE + "/slender_idle_rig_data.json",
		"eye_l": Vector2(282.0, 304.0),
		"eye_r": Vector2(416.0, 296.0),
		"mouth": Vector2(356.0, 358.0),
		"bulb": Vector2(412.0, 118.0),
		"body_root": Vector2(314.0, 530.0),
		"ground": Vector2(310.0, 745.0),
		"head_bone": Vector2(325.0, 395.0),
		"torso_lower_bone": Vector2(318.0, 615.0),
		"eye_scale": 0.90,
		"mouth_scale": 0.98,
	},
}

const EYE_VARIANT_KEYS := {
	GlimmerAppearance.EyeVariant.ROUND: "round",
	GlimmerAppearance.EyeVariant.OVAL: "oval",
	GlimmerAppearance.EyeVariant.GENTLE: "gentle",
	GlimmerAppearance.EyeVariant.ALMOND: "almond",
}

const MOUTH_VARIANT_KEYS := {
	GlimmerAppearance.MouthVariant.GENTLE_SMILE: "gentle_smile",
	GlimmerAppearance.MouthVariant.WAVY_SMILE: "wavy_smile",
	GlimmerAppearance.MouthVariant.SMALL_SMILE: "small_smile",
	GlimmerAppearance.MouthVariant.RELAXED_NEUTRAL: "relaxed_neutral",
}

const MARKING_KEYS := {
	GlimmerAppearance.MarkingType.FRECKLED: "freckled",
	GlimmerAppearance.MarkingType.SPOTTED: "spotted",
	GlimmerAppearance.MarkingType.STRIPED: "striped",
	GlimmerAppearance.MarkingType.MARBLED: "marbled",
}

static var _rig_data_cache: Dictionary = {} # BodyVariant -> Dictionary
static var _tex_cache: Dictionary = {} # path -> Texture2D

var _built_body: int = -1
var _appearance: GlimmerAppearance = null
var _expression_state: GlimmerExpression.ExpressionState = GlimmerExpression.ExpressionState.NEUTRAL
var _blink_amount: float = 0.0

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


static func _get_tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	return _tex_cache[path]


static func get_rig_data_for_body(body_variant: int) -> Dictionary:
	if not _rig_data_cache.has(body_variant):
		var cfg: Dictionary = BODY_CONFIGS.get(body_variant, BODY_CONFIGS[GlimmerAppearance.BodyVariant.STANDARD])
		var path: String = cfg["rig_json"]
		var text := FileAccess.get_file_as_string(path)
		var parsed = JSON.parse_string(text)
		if parsed is Dictionary:
			_rig_data_cache[body_variant] = parsed
		else:
			push_error("GlimmerRigV3: Failed to parse rig JSON at " + path)
			_rig_data_cache[body_variant] = {}
	return _rig_data_cache[body_variant]


func get_rig_data() -> Dictionary:
	return get_rig_data_for_body(_built_body if _built_body >= 0 else GlimmerAppearance.BodyVariant.STANDARD)


func get_bulb_local_position() -> Vector2:
	if bulb_light_anchor != null and is_instance_valid(bulb_light_anchor):
		return to_local(bulb_light_anchor.global_position)
	var cfg: Dictionary = BODY_CONFIGS.get(_built_body, BODY_CONFIGS[GlimmerAppearance.BodyVariant.STANDARD])
	return (cfg["bulb"] as Vector2) - (cfg["ground"] as Vector2)


func set_blink_amount(val: float) -> void:
	var clamped := clampf(val, 0.0, 1.0)
	if absf(_blink_amount - clamped) <= 0.002 and not (clamped == 0.0 and _blink_amount != 0.0):
		return
	_blink_amount = clamped
	if _appearance != null and eye_left_sprite != null:
		_update_eye_shader_params()


func get_blink_amount() -> float:
	return _blink_amount


func apply_appearance(app: GlimmerAppearance) -> void:
	if app == null:
		return
	_appearance = app
	var target_body := int(app.body_variant)
	if _built_body != target_body:
		_rebuild_rig(target_body)
	if body_mesh == null:
		return

	var cfg: Dictionary = BODY_CONFIGS.get(target_body, BODY_CONFIGS[GlimmerAppearance.BodyVariant.STANDARD])
	var bkey: String = cfg["key"]
	var pig_mask_tex := _get_tex("%s/bodies/%s/pigmentation_mask.png" % [ASSETS_BASE, bkey])

	var mat := body_mesh.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("pigmentation_mask", pig_mask_tex)
		mat.set_shader_parameter("skin_color", app.skin_color)
		mat.set_shader_parameter("belly_color", app.belly_color)
		mat.set_shader_parameter("gill_color", app.gill_color)
		mat.set_shader_parameter("bulb_color", app.bulb_color)
		if app.marking_type == GlimmerAppearance.MarkingType.PLAIN or app.marking_intensity <= 0.001:
			mat.set_shader_parameter("pattern_intensity", 0.0)
		else:
			var mkey: String = MARKING_KEYS.get(app.marking_type, "spotted")
			var pat_tex := _get_tex("%s/bodies/%s/mask_pattern_%s.png" % [ASSETS_BASE, bkey, mkey])
			mat.set_shader_parameter("pattern_mask", pat_tex)
			mat.set_shader_parameter("pattern_intensity", app.marking_intensity)
			mat.set_shader_parameter("pattern_color", app.marking_color)

	apply_expression(_expression_state)


func apply_expression(state: GlimmerExpression.ExpressionState) -> void:
	_expression_state = state
	if _appearance == null or eye_left_sprite == null:
		return

	var cfg: Dictionary = BODY_CONFIGS.get(_built_body, BODY_CONFIGS[GlimmerAppearance.BodyVariant.STANDARD])
	var body_eye_scale: float = float(cfg["eye_scale"])
	var body_mouth_scale: float = float(cfg["mouth_scale"])

	var params: Dictionary = GlimmerExpression.get_eye_params(state)
	var eye_mode: String = params["eye_mode"]
	var ekey: String = EYE_VARIANT_KEYS.get(_appearance.eye_variant, "round")

	if eye_mode == "open":
		eye_left_sprite.texture = _get_tex("%s/eyes/%s_left.png" % [ASSETS_BASE, ekey])
		eye_right_sprite.texture = _get_tex("%s/eyes/%s_right.png" % [ASSETS_BASE, ekey])
	else:
		eye_left_sprite.texture = _get_tex("%s/expressions/eyes/%s_%s_left.png" % [ASSETS_BASE, ekey, eye_mode])
		eye_right_sprite.texture = _get_tex("%s/expressions/eyes/%s_%s_right.png" % [ASSETS_BASE, ekey, eye_mode])

	var scale_mult: Vector2 = params["scale_mult"]
	var eye_off: Vector2 = params["offset"]
	eye_left_sprite.position = eye_left_anchor.position + eye_off * body_eye_scale
	eye_right_sprite.position = eye_right_anchor.position + eye_off * body_eye_scale
	eye_left_sprite.scale = scale_mult * body_eye_scale
	eye_right_sprite.scale = scale_mult * body_eye_scale

	_update_eye_shader_params()

	var mkey: String = MOUTH_VARIANT_KEYS.get(_appearance.mouth_variant, "wavy_smile")
	if state == GlimmerExpression.ExpressionState.NEUTRAL:
		mouth_sprite.texture = _get_tex("%s/mouths/%s.png" % [ASSETS_BASE, mkey])
	else:
		var exkey: String = GlimmerExpression.get_expression_key(state)
		mouth_sprite.texture = _get_tex("%s/expressions/mouths/%s_%s.png" % [ASSETS_BASE, mkey, exkey])

	var mouth_off: Vector2 = params["mouth_offset"]
	mouth_sprite.position = mouth_anchor.position + mouth_off * body_mouth_scale
	mouth_sprite.scale = Vector2.ONE * body_mouth_scale

	var mmat := mouth_sprite.material as ShaderMaterial
	if mmat != null:
		var c: Color = _appearance.skin_color
		var luma := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
		var dark_boost := clampf((0.52 - luma) / 0.22, 0.0, 1.0)
		mmat.set_shader_parameter("skin_color", Vector3(c.r, c.g, c.b))
		mmat.set_shader_parameter("dark_skin_boost", dark_boost)


func _update_eye_shader_params() -> void:
	if _appearance == null or eye_left_sprite == null:
		return
	var params: Dictionary = GlimmerExpression.get_eye_params(_expression_state)
	var eye_mode: String = params["eye_mode"]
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


func _clear_rig() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	skeleton = null
	body_mesh = null
	bones.clear()
	bone_rest_pos.clear()
	bone_rest_rot.clear()
	face_rig = null
	eye_left_sprite = null
	eye_right_sprite = null
	mouth_sprite = null
	eye_left_anchor = null
	eye_right_anchor = null
	mouth_anchor = null
	bulb_light_anchor = null
	body_root_anchor = null
	ground_anchor = null
	_built_body = -1


func _rebuild_rig(body_variant: int) -> void:
	_clear_rig()
	var data := get_rig_data_for_body(body_variant)
	if data.is_empty():
		return

	var cfg: Dictionary = BODY_CONFIGS.get(body_variant, BODY_CONFIGS[GlimmerAppearance.BodyVariant.STANDARD])
	var bkey: String = cfg["key"]
	var body_tex := _get_tex("%s/bodies/%s/body_master.png" % [ASSETS_BASE, bkey])
	var pig_mask_tex := _get_tex("%s/bodies/%s/pigmentation_mask.png" % [ASSETS_BASE, bkey])

	# 1. Build 17-bone Skeleton2D hierarchy
	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	add_child(skeleton)

	var bone_specs: Array = data["bones"]
	var bone_paths: Dictionary = {}
	var bone_world_local: Dictionary = {}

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

	# 2. Build weighted adaptive Polygon2D mesh
	body_mesh = Polygon2D.new()
	body_mesh.name = "BodyMesh"
	body_mesh.texture = body_tex
	body_mesh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	var pig_mat := ShaderMaterial.new()
	pig_mat.shader = PIGMENTATION_SHADER
	pig_mat.set_shader_parameter("pigmentation_mask", pig_mask_tex)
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
	var head_px: Vector2 = cfg["head_bone"]
	face_rig = Node2D.new()
	face_rig.name = "FaceRig"
	face_rig.z_index = 2
	head_bone.add_child(face_rig)

	eye_left_anchor = Marker2D.new()
	eye_left_anchor.name = "EyeLeftAnchor"
	eye_left_anchor.position = (cfg["eye_l"] as Vector2) - head_px
	face_rig.add_child(eye_left_anchor)

	eye_right_anchor = Marker2D.new()
	eye_right_anchor.name = "EyeRightAnchor"
	eye_right_anchor.position = (cfg["eye_r"] as Vector2) - head_px
	face_rig.add_child(eye_right_anchor)

	mouth_anchor = Marker2D.new()
	mouth_anchor.name = "MouthAnchor"
	mouth_anchor.position = (cfg["mouth"] as Vector2) - head_px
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

	# 4. Anchors: BulbLightAnchor under AntennaBulb, BodyRoot under TorsoLower, GroundAnchor fixed
	bulb_light_anchor = Marker2D.new()
	bulb_light_anchor.name = "BulbLightAnchor"
	bulb_light_anchor.position = Vector2.ZERO
	(bones["AntennaBulb"] as Bone2D).add_child(bulb_light_anchor)

	body_root_anchor = Marker2D.new()
	body_root_anchor.name = "BodyRoot"
	body_root_anchor.position = (cfg["body_root"] as Vector2) - (cfg["torso_lower_bone"] as Vector2)
	(bones["TorsoLower"] as Bone2D).add_child(body_root_anchor)

	ground_anchor = Marker2D.new()
	ground_anchor.name = "GroundAnchor"
	ground_anchor.position = Vector2.ZERO
	add_child(ground_anchor)

	_built_body = body_variant
