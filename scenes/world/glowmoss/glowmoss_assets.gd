extends RefCounted
class_name GlowmossAssets

## Glowmoss V3.4 Stage C.2.2 — Production Runtime Asset & Material Cache
## Loads strictly from res://assets/glowmoss/ (zero prototypes/ dependencies).
## Enforces approved F3 rendering configuration:
##   - mipmaps + fix_alpha_edges + premultiplied alpha on shader naturals
##   - linear single-channel emission with mip bias (-0.85 L1, -0.51 L3)
##   - unified M-C microbial emission masks
##   - Stage C.2.2 MF1–MF6 microbial morphology library, 3x BG variants per family,
##     and Veilcap root-integration overlays.

const MANIFEST_PATH := "res://assets/glowmoss/manifests/glowmoss_runtime_manifest.json"
const SHADER_PATH := "res://scenes/world/glowmoss/glowmoss_emission.gdshader"

const REGIONAL_COMMUNITIES := {
	"Community_A": {
		"l1": "P1",
		"l3_primary": "P1",
		"l3_secondary": "P2",
		"accent": "P6",
	},
	"Community_B": {
		"l1": "P2",
		"l3_primary": "P2",
		"l3_secondary": "P3",
		"accent": "P4",
	},
	"Community_C": {
		"l1": "P3",
		"l3_primary": "P3",
		"l3_secondary": "P4",
		"accent": "P5",
	},
	"Community_D": {
		"l1": "P1",
		"l3_primary": "P2",
		"l3_secondary": "P5",
		"accent": "P7",
	},
	"Community_E": {
		"l1": "P2",
		"l3_primary": "P1",
		"l3_secondary": "P6",
		"accent": "P7",
	},
}

const EXPOSURE_MODES := {
	"X1": {
		"l2_cluster_strength": 0.0,
		"l1_width_mul": 1.0,
		"satellite_prob": 0.0,
	},
	"X2": {
		"l2_cluster_strength": 0.62,
		"l1_width_mul": 1.06,
		"satellite_prob": 0.35,
	},
	"X3": {
		"l2_cluster_strength": 0.84,
		"l1_width_mul": 1.14,
		"satellite_prob": 0.55,
	},
}

static var _ready: bool = false
static var _manifest: Dictionary = {}
static var _shader: Shader = null
static var _tex_cache: Dictionary = {}
static var _color_rgb_by_id: Dictionary = {}
static var _bg_by_id: Dictionary = {}
static var _veilcap_by_id: Dictionary = {}
static var _mf_by_id: Dictionary = {}

static func ensure_ready() -> void:
	if _ready:
		return
	_ready = true
	_shader = load(SHADER_PATH) as Shader
	var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			_manifest = parsed
	for cf in _manifest.get("color_families", []):
		if cf is Dictionary and cf.has("id") and cf.has("rgb"):
			var rgb: Array = cf["rgb"]
			if rgb.size() >= 3:
				_color_rgb_by_id[str(cf["id"])] = Color(float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0)
	if _color_rgb_by_id.is_empty():
		_color_rgb_by_id = {
			"P1": Color(0.22, 0.92, 0.62, 1.0),
			"P2": Color(0.20, 0.88, 0.88, 1.0),
			"P3": Color(0.26, 0.62, 0.98, 1.0),
			"P4": Color(0.64, 0.44, 0.98, 1.0),
			"P5": Color(0.94, 0.56, 0.78, 1.0),
			"P6": Color(0.96, 0.66, 0.28, 1.0),
			"P7": Color(0.94, 0.34, 0.38, 1.0),
		}
	for bg in _manifest.get("bg_structures", []):
		if bg is Dictionary and bg.has("id"):
			_bg_by_id[str(bg["id"])] = bg
	for vm in _manifest.get("veilcap_microbes", []):
		if vm is Dictionary and vm.has("id"):
			_veilcap_by_id[str(vm["id"])] = vm
	var mf_dict: Dictionary = _manifest.get("foundations_mf", {})
	for mk in mf_dict.keys():
		_mf_by_id[str(mk)] = mf_dict[mk]

static func get_manifest() -> Dictionary:
	ensure_ready()
	return _manifest

static func get_shader() -> Shader:
	ensure_ready()
	return _shader

static func get_foundation_def(fid: String) -> Dictionary:
	ensure_ready()
	var fdict: Dictionary = _manifest.get("foundations", {})
	return fdict.get(fid, {})

static func get_mf_def(mf_id: String) -> Dictionary:
	ensure_ready()
	return _mf_by_id.get(mf_id, {})

static func get_bg_def(bg_id: String) -> Dictionary:
	ensure_ready()
	return _bg_by_id.get(bg_id, {})

## Returns all 3 structurally distinct variants for a BG family ("BG1".."BG4"):
## [original substrate variant, v2 illustrated variant, v3 illustrated variant]
static func get_bg_family_variants(bg_prefix: String, sub: String) -> Array:
	ensure_ready()
	var out: Array = []
	var v1_id := "%s_%s" % [bg_prefix, sub]
	if _bg_by_id.has(v1_id):
		out.append(_bg_by_id[v1_id])
	var v2_id := "%s_v2" % bg_prefix
	if _bg_by_id.has(v2_id):
		out.append(_bg_by_id[v2_id])
	var v3_id := "%s_v3" % bg_prefix
	if _bg_by_id.has(v3_id):
		out.append(_bg_by_id[v3_id])
	return out

static func get_l2_def(lid: String) -> Dictionary:
	ensure_ready()
	var l2dict: Dictionary = _manifest.get("l2_supporting", {})
	return l2dict.get(lid, {})

static func get_l3_def(aid: String) -> Dictionary:
	ensure_ready()
	var l3dict: Dictionary = _manifest.get("l3_luminous", {})
	if l3dict.has(aid):
		return l3dict[aid]
	var bg_l3: Dictionary = _manifest.get("basalt_bg_species", {})
	return bg_l3.get(aid, {})

static func get_veilcap_microbe_def(vid: String) -> Dictionary:
	ensure_ready()
	return _veilcap_by_id.get(vid, {})

static func get_color_rgb(pal_key: String) -> Color:
	ensure_ready()
	if _color_rgb_by_id.has(pal_key):
		return _color_rgb_by_id[pal_key]
	if pal_key.length() >= 2:
		var short_key := pal_key.substr(0, 2)
		if _color_rgb_by_id.has(short_key):
			return _color_rgb_by_id[short_key]
	return _color_rgb_by_id.get("P2", Color(0.20, 0.88, 0.88, 1.0))

static func get_texture(res_path: String, is_shader_natural: bool = false) -> Texture2D:
	ensure_ready()
	if res_path == "":
		return null
	var cache_key := "%s|%s" % [res_path, "premult" if is_shader_natural else "raw"]
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key]
	# Primary path: Godot imported Texture2D when .import exists (F3 flags baked in)
	var abs_p := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p + ".import") and ResourceLoader.exists(res_path):
		var res := ResourceLoader.load(res_path)
		if res is Texture2D:
			_tex_cache[cache_key] = res
			return res
	# Direct F3 runtime texture loader (alpha-edge fix + premultiply + mipmaps)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null and img.get_width() > 0 and img.get_height() > 0:
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			img.fix_alpha_edges()
			if is_shader_natural:
				img.premultiply_alpha()
			img.generate_mipmaps()
			var tex := ImageTexture.create_from_image(img)
			_tex_cache[cache_key] = tex
			return tex
	return null

static func make_emission_material(
	em_tex: Texture2D,
	color_family: String,
	emission_strength: float,
	ambient_response: float,
	depth_desat: float,
	emission_enabled: bool,
	emission_only: bool,
	emission_mip_bias: float
) -> ShaderMaterial:
	ensure_ready()
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("emission_mask", em_tex)
	mat.set_shader_parameter("emission_color", get_color_rgb(color_family))
	mat.set_shader_parameter("emission_strength", emission_strength)
	mat.set_shader_parameter("ambient_response", ambient_response)
	mat.set_shader_parameter("depth_desat", depth_desat)
	mat.set_shader_parameter("emission_enabled", emission_enabled)
	mat.set_shader_parameter("emission_only", emission_only)
	mat.set_shader_parameter("filter_mode", 3)
	mat.set_shader_parameter("premultiplied_natural", true)
	mat.set_shader_parameter("emission_mip_bias", emission_mip_bias)
	return mat
