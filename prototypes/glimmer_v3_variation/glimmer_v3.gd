extends Node2D
class_name GlimmerV3
## Isolated Full-Body Glimmer V3 character node supporting 3 anatomical bodies,
## 4 modular eyes, 4 modular mouths, 2D natural pigmentation, 5 skin markings,
## and 8 individual-preserving temporary facial expressions.

const EYE_EXPR_SHADER: Shader = preload("res://prototypes/glimmer_v3_variation/glimmer_eye_expression.gdshader")
const MOUTH_READABILITY_SHADER: Shader = preload("res://prototypes/glimmer_v3_variation/glimmer_mouth_readability.gdshader")

const BODY_ASSETS := {
	GlimmerAppearance.BodyVariant.STANDARD: {
		"body": preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/body_master.png"),
		"pig_mask": preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/pigmentation_mask.png"),
		"patterns": {
			GlimmerAppearance.MarkingType.FRECKLED: preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/mask_pattern_freckled.png"),
			GlimmerAppearance.MarkingType.SPOTTED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/mask_pattern_spotted.png"),
			GlimmerAppearance.MarkingType.STRIPED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/mask_pattern_striped.png"),
			GlimmerAppearance.MarkingType.MARBLED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/standard/mask_pattern_marbled.png"),
		},
		"eye_l": Vector2(311.3, 357.2), "eye_r": Vector2(462.8, 346.2), "mouth": Vector2(400.0, 403.4),
		"bulb": Vector2(480.5, 129.4), "body_root": Vector2(358.4, 568.2), "ground": Vector2(341.5, 745.0),
		"eye_scale": 1.00, "mouth_scale": 1.00,
	},
	GlimmerAppearance.BodyVariant.PLUMP: {
		"body": preload("res://prototypes/glimmer_v3_variation/assets/bodies/plump/body_master.png"),
		"pig_mask": preload("res://prototypes/glimmer_v3_variation/assets/bodies/plump/pigmentation_mask.png"),
		"patterns": {
			GlimmerAppearance.MarkingType.FRECKLED: preload("res://prototypes/glimmer_v3_variation/assets/bodies/plump/mask_pattern_freckled.png"),
			GlimmerAppearance.MarkingType.SPOTTED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/plump/mask_pattern_spotted.png"),
			GlimmerAppearance.MarkingType.STRIPED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/plump/mask_pattern_striped.png"),
			GlimmerAppearance.MarkingType.MARBLED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/plump/mask_pattern_marbled.png"),
		},
		"eye_l": Vector2(288.0, 357.0), "eye_r": Vector2(434.0, 348.0), "mouth": Vector2(368.0, 404.0),
		"bulb": Vector2(446.0, 174.0), "body_root": Vector2(320.0, 570.0), "ground": Vector2(318.0, 745.0),
		"eye_scale": 0.78, "mouth_scale": 1.05,
	},
	GlimmerAppearance.BodyVariant.SLENDER: {
		"body": preload("res://prototypes/glimmer_v3_variation/assets/bodies/slender/body_master.png"),
		"pig_mask": preload("res://prototypes/glimmer_v3_variation/assets/bodies/slender/pigmentation_mask.png"),
		"patterns": {
			GlimmerAppearance.MarkingType.FRECKLED: preload("res://prototypes/glimmer_v3_variation/assets/bodies/slender/mask_pattern_freckled.png"),
			GlimmerAppearance.MarkingType.SPOTTED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/slender/mask_pattern_spotted.png"),
			GlimmerAppearance.MarkingType.STRIPED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/slender/mask_pattern_striped.png"),
			GlimmerAppearance.MarkingType.MARBLED:  preload("res://prototypes/glimmer_v3_variation/assets/bodies/slender/mask_pattern_marbled.png"),
		},
		"eye_l": Vector2(282.0, 304.0), "eye_r": Vector2(416.0, 296.0), "mouth": Vector2(356.0, 358.0),
		"bulb": Vector2(412.0, 118.0), "body_root": Vector2(314.0, 530.0), "ground": Vector2(310.0, 745.0),
		"eye_scale": 0.90, "mouth_scale": 0.98,
	},
}

const EYE_TEXTURES := {
	GlimmerAppearance.EyeVariant.ROUND: [
		preload("res://prototypes/glimmer_v3_variation/assets/eyes/round_left.png"),
		preload("res://prototypes/glimmer_v3_variation/assets/eyes/round_right.png"),
	],
	GlimmerAppearance.EyeVariant.OVAL: [
		preload("res://prototypes/glimmer_v3_variation/assets/eyes/oval_left.png"),
		preload("res://prototypes/glimmer_v3_variation/assets/eyes/oval_right.png"),
	],
	GlimmerAppearance.EyeVariant.GENTLE: [
		preload("res://prototypes/glimmer_v3_variation/assets/eyes/gentle_left.png"),
		preload("res://prototypes/glimmer_v3_variation/assets/eyes/gentle_right.png"),
	],
	GlimmerAppearance.EyeVariant.ALMOND: [
		preload("res://prototypes/glimmer_v3_variation/assets/eyes/almond_left.png"),
		preload("res://prototypes/glimmer_v3_variation/assets/eyes/almond_right.png"),
	],
}

const EYE_VARIANT_KEYS := {
	GlimmerAppearance.EyeVariant.ROUND: "round",
	GlimmerAppearance.EyeVariant.OVAL: "oval",
	GlimmerAppearance.EyeVariant.GENTLE: "gentle",
	GlimmerAppearance.EyeVariant.ALMOND: "almond",
}

const MOUTH_TEXTURES := {
	GlimmerAppearance.MouthVariant.GENTLE_SMILE:    preload("res://prototypes/glimmer_v3_variation/assets/mouths/gentle_smile.png"),
	GlimmerAppearance.MouthVariant.WAVY_SMILE:      preload("res://prototypes/glimmer_v3_variation/assets/mouths/wavy_smile.png"),
	GlimmerAppearance.MouthVariant.SMALL_SMILE:     preload("res://prototypes/glimmer_v3_variation/assets/mouths/small_smile.png"),
	GlimmerAppearance.MouthVariant.RELAXED_NEUTRAL: preload("res://prototypes/glimmer_v3_variation/assets/mouths/relaxed_neutral.png"),
}

const MOUTH_VARIANT_KEYS := {
	GlimmerAppearance.MouthVariant.GENTLE_SMILE: "gentle_smile",
	GlimmerAppearance.MouthVariant.WAVY_SMILE: "wavy_smile",
	GlimmerAppearance.MouthVariant.SMALL_SMILE: "small_smile",
	GlimmerAppearance.MouthVariant.RELAXED_NEUTRAL: "relaxed_neutral",
}

static var _expr_tex_cache: Dictionary = {}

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

# Future-ready independent blink parameter (0.0 = open, 1.0 = closed; no animation implemented yet)
var _blink_amount: float = 0.0
@export_range(0.0, 1.0, 0.01) var blink_amount: float:
	get:
		return _blink_amount
	set(value):
		_blink_amount = clampf(value, 0.0, 1.0)
		if is_node_ready():
			apply_expression(_expression_state)

@onready var body_sprite: Sprite2D = $BodyMasterSprite
@onready var eye_left_sprite: Sprite2D = $EyeLeftOverlay
@onready var eye_right_sprite: Sprite2D = $EyeRightOverlay
@onready var mouth_sprite: Sprite2D = $MouthOverlay
@onready var eye_left_anchor: Marker2D = $Anchors/EyeLeftAnchor
@onready var eye_right_anchor: Marker2D = $Anchors/EyeRightAnchor
@onready var mouth_anchor: Marker2D = $Anchors/MouthAnchor
@onready var bulb_light_anchor: Marker2D = $Anchors/BulbLightAnchor
@onready var body_root: Marker2D = $Anchors/BodyRoot
@onready var ground_anchor: Marker2D = $Anchors/GroundAnchor


static func _get_expr_texture(rel_path: String) -> Texture2D:
	if not _expr_tex_cache.has(rel_path):
		_expr_tex_cache[rel_path] = load("res://prototypes/glimmer_v3_variation/assets/expressions/" + rel_path)
	return _expr_tex_cache[rel_path] as Texture2D


func _ready() -> void:
	# Strictly isolate per-instance ShaderMaterials (body + both eyes + mouth)
	if body_sprite.material is ShaderMaterial:
		body_sprite.material = body_sprite.material.duplicate()
	var mat_l := ShaderMaterial.new()
	mat_l.shader = EYE_EXPR_SHADER
	mat_l.set_shader_parameter("side_sign", 1.0)
	eye_left_sprite.material = mat_l

	var mat_r := ShaderMaterial.new()
	mat_r.shader = EYE_EXPR_SHADER
	mat_r.set_shader_parameter("side_sign", -1.0)
	eye_right_sprite.material = mat_r

	var mat_m := ShaderMaterial.new()
	mat_m.shader = MOUTH_READABILITY_SHADER
	mouth_sprite.material = mat_m

	if _appearance == null:
		_appearance = GlimmerAppearance.new()
	apply_appearance(_appearance)


func apply_appearance(app: GlimmerAppearance) -> void:
	if app == null or not is_node_ready():
		return
	_appearance = app
	var cfg: Dictionary = BODY_ASSETS[app.body_variant]
	var ground: Vector2 = cfg["ground"]

	body_sprite.texture = cfg["body"]
	body_sprite.centered = false
	body_sprite.position = -ground
	body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	eye_left_anchor.position = cfg["eye_l"] - ground
	eye_right_anchor.position = cfg["eye_r"] - ground
	mouth_anchor.position = cfg["mouth"] - ground
	bulb_light_anchor.position = cfg["bulb"] - ground
	body_root.position = cfg["body_root"] - ground
	ground_anchor.position = Vector2.ZERO

	eye_left_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	eye_right_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouth_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	var mat := body_sprite.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("pigmentation_mask", cfg["pig_mask"])
		mat.set_shader_parameter("skin_color", app.skin_color)
		mat.set_shader_parameter("belly_color", app.belly_color)
		mat.set_shader_parameter("gill_color", app.gill_color)
		mat.set_shader_parameter("bulb_color", app.bulb_color)
		if app.marking_type == GlimmerAppearance.MarkingType.PLAIN or app.marking_intensity <= 0.001:
			mat.set_shader_parameter("pattern_intensity", 0.0)
		else:
			mat.set_shader_parameter("pattern_mask", cfg["patterns"][app.marking_type])
			mat.set_shader_parameter("pattern_intensity", app.marking_intensity)
			mat.set_shader_parameter("pattern_color", app.marking_color)

	# Sync facial overlays & eyelid skin tone with current temporary expression state
	apply_expression(_expression_state)


func apply_expression(state: GlimmerExpression.ExpressionState) -> void:
	_expression_state = state
	if not is_node_ready() or _appearance == null:
		return

	var cfg: Dictionary = BODY_ASSETS[_appearance.body_variant]
	var base_eye_scale := float(cfg["eye_scale"])
	var base_mouth_scale := float(cfg["mouth_scale"])
	var params: Dictionary = GlimmerExpression.get_eye_params(state)
	var eye_mode: String = params["eye_mode"]

	# 1. Select eye textures preserving individual eye variant & 3/4 perspective
	if eye_mode == "open":
		var eyes: Array = EYE_TEXTURES[_appearance.eye_variant]
		eye_left_sprite.texture = eyes[0]
		eye_right_sprite.texture = eyes[1]
	else:
		var ekey: String = EYE_VARIANT_KEYS[_appearance.eye_variant]
		eye_left_sprite.texture = _get_expr_texture("eyes/%s_%s_left.png" % [ekey, eye_mode])
		eye_right_sprite.texture = _get_expr_texture("eyes/%s_%s_right.png" % [ekey, eye_mode])

	var scale_mult: Vector2 = params["scale_mult"]
	var eye_off: Vector2 = params["offset"] * base_eye_scale
	eye_left_sprite.position = eye_left_anchor.position + eye_off
	eye_right_sprite.position = eye_right_anchor.position + eye_off
	eye_left_sprite.scale = Vector2(base_eye_scale * scale_mult.x, base_eye_scale * scale_mult.y)
	eye_right_sprite.scale = Vector2(base_eye_scale * scale_mult.x, base_eye_scale * scale_mult.y)

	# 2. Update per-instance eye shader parameters (pigmentation-matched eyelids)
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

	# 3. Select mouth texture preserving individual mouth variant width & curvature
	if state == GlimmerExpression.ExpressionState.NEUTRAL:
		mouth_sprite.texture = MOUTH_TEXTURES[_appearance.mouth_variant]
	else:
		var mkey: String = MOUTH_VARIANT_KEYS[_appearance.mouth_variant]
		var exkey: String = GlimmerExpression.get_expression_key(state)
		mouth_sprite.texture = _get_expr_texture("mouths/%s_%s.png" % [mkey, exkey])

	var mouth_off: Vector2 = params["mouth_offset"] * base_mouth_scale
	mouth_sprite.position = mouth_anchor.position + mouth_off
	mouth_sprite.scale = Vector2.ONE * base_mouth_scale

	var mmat := mouth_sprite.material as ShaderMaterial
	if mmat != null:
		var c: Color = _appearance.skin_color
		var luma := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
		var dark_boost := clampf((0.52 - luma) / 0.22, 0.0, 1.0)
		mmat.set_shader_parameter("skin_color", Vector3(c.r, c.g, c.b))
		mmat.set_shader_parameter("dark_skin_boost", dark_boost)


func reset_expression_to_neutral() -> void:
	_blink_amount = 0.0
	apply_expression(GlimmerExpression.ExpressionState.NEUTRAL)
