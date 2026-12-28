extends Node2D
class_name GlimmerVisualV4
## Production Static Full-Body Glimmer V4 Visual Node.
## - Three seamless continuous full-body adult masters (Standard 1266x1886, Plump 832x1248, Slender 832x1248)
## - Zero segmented anatomy, zero skeletal rigging, zero body/limb/tail/antenna animation
## - Two-axis continuous natural pigmentation calibrated to V4 Lagoon master (#89D3B7)
## - Five natural non-emissive pigmentation pattern families (Plain, Freckled, Spotted, Striped, Marbled)
## - Protected golden luminous markings, cheek blush, cream belly, warm inner ears, and golden sheaths
## - Independent aligned eye and mouth overlays (4 eye shapes x 4 resting mouth shapes)
## - All 8 V2 facial expressions + natural blinking

const APPEARANCE_SHADER: Shader = preload("res://scenes/world/glimmer/shaders/glimmer_v4_appearance.gdshader")
const EYE_SHADER: Shader = preload("res://scenes/world/glimmer/shaders/glimmer_v4_eye.gdshader")
const MOUTH_SHADER: Shader = preload("res://scenes/world/glimmer/shaders/glimmer_mouth_readability.gdshader")

const ASSET_ROOT := "res://assets/sprites/glimmer_v4/"
const MASK_ROOT := "res://assets/sprites/glimmer_v4/masks/"
const FACE_ROOT := "res://assets/sprites/glimmer_v4/face/"

# Per-body continuous full-body master configs (Standard 1266x1886 unchanged; Plump & Slender 832x1248).
const BODY_CONFIGS := {
	GlimmerAppearance.BodyVariant.STANDARD: {
		"asset_root": "res://assets/sprites/glimmer_v4/",
		"mask_root": "res://assets/sprites/glimmer_v4/masks/",
		"ground_anchor": Vector2(616.0, 1857.0),
		"eye_l_anchor": Vector2(731.0, 845.0),
		"eye_r_anchor": Vector2(1087.0, 815.0),
		"mouth_anchor": Vector2(947.5, 963.0),
		"sheath_centroid": Vector2(305.9, 191.7),
		"world_height": 25.80,
		"base_scale": 25.80 / 1316.0,
		"eye_scale_l": 2.38,
		"eye_scale_r": 2.30,
		"mouth_scale": 2.18,
		"expr_offset_scale": 2.2,
	},
	GlimmerAppearance.BodyVariant.PLUMP: {
		"asset_root": "res://assets/sprites/glimmer_v4/bodies/plump/",
		"mask_root": "res://assets/sprites/glimmer_v4/bodies/plump/masks/",
		"ground_anchor": Vector2(461.6, 1220.0),
		"eye_l_anchor": Vector2(477.0, 558.5),
		"eye_r_anchor": Vector2(720.5, 540.5),
		"mouth_anchor": Vector2(619.0, 637.0),
		"sheath_centroid": Vector2(206.7, 124.1),
		"world_height": 24.80,
		"base_scale": 24.80 / 924.3,
		"eye_scale_l": 1.50,
		"eye_scale_r": 1.44,
		"mouth_scale": 1.42,
		"expr_offset_scale": 1.45,
	},
	GlimmerAppearance.BodyVariant.SLENDER: {
		"asset_root": "res://assets/sprites/glimmer_v4/bodies/slender/",
		"mask_root": "res://assets/sprites/glimmer_v4/bodies/slender/masks/",
		"ground_anchor": Vector2(432.1, 1222.0),
		"eye_l_anchor": Vector2(458.5, 501.0),
		"eye_r_anchor": Vector2(673.5, 497.5),
		"mouth_anchor": Vector2(562.5, 594.0),
		"sheath_centroid": Vector2(208.1, 123.8),
		"world_height": 26.95,
		"base_scale": 26.95 / 892.0,
		"eye_scale_l": 1.48,
		"eye_scale_r": 1.42,
		"mouth_scale": 1.42,
		"expr_offset_scale": 1.45,
	},
}

# V4 Lagoon-calibrated two-axis biological pigmentation tables
# Axis 1: Depth [0.00 Very Pale .. 0.25 Pale .. 0.50 Medium .. 0.75 Dark .. 1.00 Very Dark]
# Axis 2: Undertone [-1.00 Cool Blue .. 0.00 Neutral Turquoise .. +1.00 Warm Jade]
const GRID_SKIN := [
	[Color("#E2F1FA"), Color("#E6F5F0"), Color("#E8F5E8")], # 0.00 Very Pale
	[Color("#A6D5EC"), Color("#B4E5D6"), Color("#B0E3BC")], # 0.25 Pale
	[Color("#6DB5D9"), Color("#89D3B7"), Color("#6EC48C")], # 0.50 Medium (Center = 1:1 V4 Lagoon)
	[Color("#3E7DA0"), Color("#438A83"), Color("#3D8B62")], # 0.75 Dark
	[Color("#295A78"), Color("#2C6362"), Color("#2B674B")], # 1.00 Very Dark
]

const GRID_BELLY := [
	[Color("#F9F4E2"), Color("#FCF6E3"), Color("#FBF6E2")],
	[Color("#F7ECCD"), Color("#FCECC0"), Color("#FBECC2")],
	[Color("#F4DFAD"), Color("#FBE3A0"), Color("#F8E3A4")],
	[Color("#E3D0A2"), Color("#E8D59B"), Color("#E6D59E")],
	[Color("#D0BE94"), Color("#D6C592"), Color("#D4C495")],
]

const DEPTH_EAR := [
	Color("#E5D7B2"),
	Color("#DCCBA0"),
	Color("#D2BE8B"),
	Color("#C2AC7B"),
	Color("#B49E70"),
]

const DEPTH_SHEATH := [
	Color("#F5DC9C"),
	Color("#F0CB82"),
	Color("#EBB96E"),
	Color("#E3AD60"),
	Color("#DBA254"),
]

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

# V2 Refined Facial Expression Parameters (preserves Neutral, Happy, Curious, Sleeping from GlimmerExpression)
const V2_REFINED_PARAMS := {
	GlimmerExpression.ExpressionState.DETERMINED: {
		"eye_mode": "open",
		"upper_lid": 0.30, "lower_lid": 0.11, "lid_tilt": 0.22, "lid_arch": 0.16,
		"highlight_boost": 0.10, "startled_ring": 0.00,
		"scale_mult": Vector2(1.01, 0.98), "offset": Vector2(0.0, 0.8),
		"mouth_offset": Vector2(0.0, -0.8), "mouth_scale_mult": Vector2(1.00, 1.00),
	},
	GlimmerExpression.ExpressionState.SLEEPY: {
		"eye_mode": "open",
		"upper_lid": 0.54, "lower_lid": 0.10, "lid_tilt": -0.07, "lid_arch": 0.19,
		"highlight_boost": 0.00, "startled_ring": 0.00,
		"scale_mult": Vector2(1.00, 0.98), "offset": Vector2(0.0, 1.5),
		"mouth_offset": Vector2(0.0, 1.5), "mouth_scale_mult": Vector2(0.96, 0.96),
	},
	GlimmerExpression.ExpressionState.SAD: {
		"eye_mode": "open",
		"upper_lid": 0.30, "lower_lid": 0.04, "lid_tilt": -0.32, "lid_arch": 0.14,
		"highlight_boost": 0.26, "startled_ring": 0.00,
		"scale_mult": Vector2(0.99, 0.98), "offset": Vector2(0.0, 1.5),
		"mouth_offset": Vector2(0.0, 1.8), "mouth_scale_mult": Vector2(0.92, 0.78),
	},
	GlimmerExpression.ExpressionState.FRIGHTENED: {
		"eye_mode": "open",
		"upper_lid": 0.00, "lower_lid": 0.00, "lid_tilt": 0.00, "lid_arch": 0.16,
		"highlight_boost": 0.26, "startled_ring": 0.62,
		"scale_mult": Vector2(1.08, 1.13), "offset": Vector2(0.0, -2.5),
		"mouth_offset": Vector2(0.0, 2.8), "mouth_scale_mult": Vector2(0.86, 0.86),
	},
}

static var _tex_cache: Dictionary = {}

var art_root: Node2D
var body_sprite: Sprite2D
var eye_left_sprite: Sprite2D
var eye_right_sprite: Sprite2D
var mouth_sprite: Sprite2D

var _appearance: GlimmerAppearance = null
var _built_body: int = -1
var _body_cfg: Dictionary = BODY_CONFIGS[GlimmerAppearance.BodyVariant.STANDARD]
var _resolved_skin: Color = Color("#89D3B7")
var _resolved_identity: bool = true
var _expression_state: GlimmerExpression.ExpressionState = GlimmerExpression.ExpressionState.NEUTRAL
var _blink_amount: float = 0.0


static func _get_tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		var tex: Texture2D = load(path)
		if tex == null:
			var abs_path := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(abs_path):
				var img := Image.load_from_file(abs_path)
				if img != null:
					tex = ImageTexture.create_from_image(img)
		_tex_cache[path] = tex
	return _tex_cache[path]


static func _sample_1d(stops: Array, t: float) -> Color:
	var c := clampf(t, 0.0, 1.0)
	var scaled := c * float(stops.size() - 1)
	var i0 := clampi(int(floor(scaled)), 0, stops.size() - 1)
	var i1 := clampi(i0 + 1, 0, stops.size() - 1)
	return (stops[i0] as Color).lerp(stops[i1] as Color, scaled - float(i0))


static func _sample_2d(grid: Array, depth: float, undertone: float) -> Color:
	var d := clampf(depth, 0.0, 1.0)
	var u := clampf(undertone, -1.0, 1.0)
	var scaled := d * float(grid.size() - 1)
	var r0 := clampi(int(floor(scaled)), 0, grid.size() - 1)
	var r1 := clampi(r0 + 1, 0, grid.size() - 1)
	var rf := scaled - float(r0)

	var row0: Array = grid[r0]
	var row1: Array = grid[r1]
	var c0: Color = (row0[1] as Color).lerp(row0[0] as Color, -u) if u < 0.0 else (row0[1] as Color).lerp(row0[2] as Color, u)
	var c1: Color = (row1[1] as Color).lerp(row1[0] as Color, -u) if u < 0.0 else (row1[1] as Color).lerp(row1[2] as Color, u)
	return c0.lerp(c1, rf)


static func derive_marking_color(skin: Color, depth: float, darker: bool) -> Color:
	var h: float = skin.h
	var s: float = skin.s
	var v: float = skin.v
	if darker:
		var new_h := clampf(h + 0.010, 0.36, 0.60)
		var new_s := clampf(s + 0.16, 0.18, 0.80)
		var new_v := clampf(v * (0.68 if depth < 0.30 else 0.56), 0.16, 0.66)
		return Color.from_hsv(new_h, new_s, new_v)
	else:
		var new_h := clampf(h - 0.008, 0.36, 0.60)
		var new_s := clampf(s * 0.40, 0.06, 0.34)
		var new_v := clampf(lerpf(v, 0.97, 0.72), 0.76, 0.97)
		return Color.from_hsv(new_h, new_s, new_v)


func _ensure_nodes() -> void:
	if body_sprite != null:
		return

	art_root = Node2D.new()
	art_root.name = "ArtRoot"
	art_root.scale = Vector2.ONE * float(_body_cfg["base_scale"])
	add_child(art_root)

	body_sprite = Sprite2D.new()
	body_sprite.name = "BodyMaster"
	body_sprite.centered = false
	body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	var app_mat := ShaderMaterial.new()
	app_mat.shader = APPEARANCE_SHADER
	app_mat.set_shader_parameter("replace_default_markings", 0.0)
	app_mat.set_shader_parameter("forehead_marking_strength", 0.0)
	app_mat.set_shader_parameter("body_tail_marking_strength", 0.0)
	body_sprite.material = app_mat
	art_root.add_child(body_sprite)

	eye_left_sprite = Sprite2D.new()
	eye_left_sprite.name = "EyeLeftOverlay"
	eye_left_sprite.centered = true
	eye_left_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var eye_l_mat := ShaderMaterial.new()
	eye_l_mat.shader = EYE_SHADER
	eye_l_mat.set_shader_parameter("side_sign", 1.0)
	eye_l_mat.set_shader_parameter("iris_tint_strength", 0.0)
	eye_l_mat.set_shader_parameter("legacy_v1_mode", 0.0)
	eye_left_sprite.material = eye_l_mat
	art_root.add_child(eye_left_sprite)

	eye_right_sprite = Sprite2D.new()
	eye_right_sprite.name = "EyeRightOverlay"
	eye_right_sprite.centered = true
	eye_right_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var eye_r_mat := ShaderMaterial.new()
	eye_r_mat.shader = EYE_SHADER
	eye_r_mat.set_shader_parameter("side_sign", -1.0)
	eye_r_mat.set_shader_parameter("iris_tint_strength", 0.0)
	eye_r_mat.set_shader_parameter("legacy_v1_mode", 0.0)
	eye_right_sprite.material = eye_r_mat
	art_root.add_child(eye_right_sprite)

	mouth_sprite = Sprite2D.new()
	mouth_sprite.name = "MouthOverlay"
	mouth_sprite.centered = true
	mouth_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mouth_mat := ShaderMaterial.new()
	mouth_mat.shader = MOUTH_SHADER
	mouth_sprite.material = mouth_mat
	art_root.add_child(mouth_sprite)

	_apply_body_config(GlimmerAppearance.BodyVariant.STANDARD)


func _apply_body_config(body_id: int) -> void:
	var resolved_id: int = body_id if BODY_CONFIGS.has(body_id) else int(GlimmerAppearance.BodyVariant.STANDARD)
	_built_body = resolved_id
	_body_cfg = BODY_CONFIGS[resolved_id]
	var asset_root: String = _body_cfg["asset_root"]
	var mask_root: String = _body_cfg["mask_root"]
	var ground_anchor: Vector2 = _body_cfg["ground_anchor"]
	var base_scale: float = _body_cfg["base_scale"]

	art_root.scale = Vector2.ONE * base_scale
	body_sprite.position = -ground_anchor
	body_sprite.texture = _get_tex(asset_root + "body_master.png")
	var app_mat := body_sprite.material as ShaderMaterial
	if app_mat != null:
		app_mat.set_shader_parameter("pigmentation_mask", _get_tex(mask_root + "pigmentation_mask.png"))
		app_mat.set_shader_parameter("tissue_protection_mask", _get_tex(mask_root + "tissue_protection_mask.png"))


func get_body_variant() -> int:
	return _built_body if _built_body >= 0 else int(GlimmerAppearance.BodyVariant.STANDARD)


func get_world_height() -> float:
	return float(_body_cfg.get("world_height", 25.80))


func get_bulb_local_position() -> Vector2:
	var sheath_centroid: Vector2 = _body_cfg["sheath_centroid"]
	var ground_anchor: Vector2 = _body_cfg["ground_anchor"]
	var base_scale: float = _body_cfg["base_scale"]
	return (sheath_centroid - ground_anchor) * base_scale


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
	_ensure_nodes()
	_appearance = app

	var target_body: int = int(app.body_variant)
	if target_body != _built_body:
		_apply_body_config(target_body)
	var mask_root: String = _body_cfg["mask_root"]

	var d := clampf(app.pigmentation_depth, 0.0, 1.0)
	var u := clampf(app.pigmentation_undertone, -1.0, 1.0)
	_resolved_identity = (absf(d - 0.50) < 0.0001 and absf(u) < 0.0001)

	var skin_col := _sample_2d(GRID_SKIN, d, u)
	var belly_col := _sample_2d(GRID_BELLY, d, u)
	var ear_col := _sample_1d(DEPTH_EAR, d)
	var sheath_col := _sample_1d(DEPTH_SHEATH, d)
	_resolved_skin = skin_col

	var mat := body_sprite.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("is_identity", 1.0 if _resolved_identity else 0.0)
		mat.set_shader_parameter("skin_color", Vector3(skin_col.r, skin_col.g, skin_col.b))
		mat.set_shader_parameter("belly_color", Vector3(belly_col.r, belly_col.g, belly_col.b))
		mat.set_shader_parameter("ear_color", Vector3(ear_col.r, ear_col.g, ear_col.b))
		mat.set_shader_parameter("sheath_color", Vector3(sheath_col.r, sheath_col.g, sheath_col.b))

		var eff_pat_int := 0.0 if app.marking_type == GlimmerAppearance.MarkingType.PLAIN else clampf(app.marking_intensity, 0.0, 1.0)
		mat.set_shader_parameter("pattern_intensity", eff_pat_int)
		if eff_pat_int > 0.001:
			var mkey: String = MARKING_KEYS.get(app.marking_type, "spotted")
			var darker := (app.marking_color.v <= app.skin_color.v)
			var pat_col := derive_marking_color(skin_col, d, darker)
			mat.set_shader_parameter("pattern_mask", _get_tex(mask_root + "mask_pattern_%s.png" % mkey))
			mat.set_shader_parameter("pattern_color", Vector3(pat_col.r, pat_col.g, pat_col.b))

	apply_expression(_expression_state)


func apply_expression(state: GlimmerExpression.ExpressionState) -> void:
	_expression_state = state
	if _appearance == null or eye_left_sprite == null:
		return

	var ground_anchor: Vector2 = _body_cfg["ground_anchor"]
	var eye_l_anchor: Vector2 = _body_cfg["eye_l_anchor"]
	var eye_r_anchor: Vector2 = _body_cfg["eye_r_anchor"]
	var mouth_anchor: Vector2 = _body_cfg["mouth_anchor"]
	var eye_scale_l: float = _body_cfg["eye_scale_l"]
	var eye_scale_r: float = _body_cfg["eye_scale_r"]
	var mouth_scale: float = _body_cfg["mouth_scale"]
	var off_scale: float = _body_cfg["expr_offset_scale"]

	var params: Dictionary = V2_REFINED_PARAMS[state] if V2_REFINED_PARAMS.has(state) else GlimmerExpression.get_eye_params(state)
	var eye_mode: String = params["eye_mode"]
	var scale_mult: Vector2 = params["scale_mult"]
	var eye_off: Vector2 = params["offset"] * off_scale
	var mouth_off: Vector2 = params["mouth_offset"] * off_scale
	var mouth_scale_mult: Vector2 = params.get("mouth_scale_mult", Vector2.ONE)

	var ekey: String = EYE_VARIANT_KEYS.get(_appearance.eye_variant, "round")
	if eye_mode == "open":
		eye_left_sprite.texture = _get_tex(FACE_ROOT + "eyes/%s_left.png" % ekey)
		eye_right_sprite.texture = _get_tex(FACE_ROOT + "eyes/%s_right.png" % ekey)
	else:
		eye_left_sprite.texture = _get_tex(FACE_ROOT + "expressions/eyes/%s_%s_left.png" % [ekey, eye_mode])
		eye_right_sprite.texture = _get_tex(FACE_ROOT + "expressions/eyes/%s_%s_right.png" % [ekey, eye_mode])

	eye_left_sprite.scale = Vector2(eye_scale_l * scale_mult.x, eye_scale_l * scale_mult.y)
	eye_right_sprite.scale = Vector2(eye_scale_r * scale_mult.x, eye_scale_r * scale_mult.y)
	eye_left_sprite.position = (eye_l_anchor - ground_anchor) + eye_off
	eye_right_sprite.position = (eye_r_anchor - ground_anchor) + eye_off

	_update_eye_shader_params()

	var mkey: String = MOUTH_VARIANT_KEYS.get(_appearance.mouth_variant, "wavy_smile")
	if state == GlimmerExpression.ExpressionState.NEUTRAL:
		mouth_sprite.texture = _get_tex(FACE_ROOT + "mouths/%s.png" % mkey)
	else:
		var exkey: String = GlimmerExpression.get_expression_key(state)
		mouth_sprite.texture = _get_tex(FACE_ROOT + "expressions/mouths/%s_%s.png" % [mkey, exkey])

	mouth_sprite.scale = Vector2(mouth_scale * mouth_scale_mult.x, mouth_scale * mouth_scale_mult.y)
	mouth_sprite.position = (mouth_anchor - ground_anchor) + mouth_off

	var mmat := mouth_sprite.material as ShaderMaterial
	if mmat != null:
		var c := _resolved_skin
		var luma := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
		var dark_boost := 0.0 if _resolved_identity else clampf((0.52 - luma) / 0.22, 0.0, 1.0)
		mmat.set_shader_parameter("skin_color", Vector3(c.r, c.g, c.b))
		mmat.set_shader_parameter("dark_skin_boost", dark_boost)


func _update_eye_shader_params() -> void:
	if _appearance == null or eye_left_sprite == null:
		return
	var params: Dictionary = V2_REFINED_PARAMS[_expression_state] if V2_REFINED_PARAMS.has(_expression_state) else GlimmerExpression.get_eye_params(_expression_state)
	var eye_mode: String = params["eye_mode"]

	var eff_upper := maxf(float(params["upper_lid"]), _blink_amount) if eye_mode == "open" else 0.0
	var eff_lower := float(params["lower_lid"]) if eye_mode == "open" else 0.0
	var eff_tilt := float(params["lid_tilt"]) if eye_mode == "open" else 0.0
	var eff_arch := float(params.get("lid_arch", 0.16)) if eye_mode == "open" else 0.16
	var eff_hi := float(params["highlight_boost"]) if eye_mode == "open" else 0.0
	var eff_ring := float(params["startled_ring"]) if eye_mode == "open" else 0.0

	for eye_spr in [eye_left_sprite, eye_right_sprite]:
		var emat := eye_spr.material as ShaderMaterial
		if emat != null:
			emat.set_shader_parameter("lid_skin_color", Vector3(_resolved_skin.r, _resolved_skin.g, _resolved_skin.b))
			emat.set_shader_parameter("upper_lid", eff_upper)
			emat.set_shader_parameter("lower_lid", eff_lower)
			emat.set_shader_parameter("lid_tilt", eff_tilt)
			emat.set_shader_parameter("lid_arch", eff_arch)
			emat.set_shader_parameter("eye_uv_pad", 0.21)
			emat.set_shader_parameter("highlight_boost", eff_hi)
			emat.set_shader_parameter("startled_ring", eff_ring)
