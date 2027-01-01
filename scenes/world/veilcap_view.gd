extends Node2D

const T: float = 24.0
const MAX_WORLD_W_PX: float = 24.0
const MAX_WORLD_H_PX: float = 46.5
const GROUND_SEAT_PX: float = 1.0

const VARIANT_PATHS := {
	"V2-A": "res://assets/sprites/veilcap_v2/veilcap_v2_a.png",
	"V2-B": "res://assets/sprites/veilcap_v2/veilcap_v2_b.png",
	"V2-C": "res://assets/sprites/veilcap_v2/veilcap_v2_c.png",
	"V2-D": "res://assets/sprites/veilcap_v2/veilcap_v2_d.png",
}

static var _cached_textures: Dictionary = {}

@onready var sprite: Sprite2D = $Sprite2D

var _last_pos: Vector2i = Vector2i(-9999, -9999)
var _last_facing: int = 0
var _last_variant: String = ""

static func get_veilcap_texture(variant_id: String = "V2-A") -> Texture2D:
	var key: String = variant_id if VARIANT_PATHS.has(variant_id) else "V2-A"
	if _cached_textures.has(key):
		return _cached_textures[key]
	var art_path: String = VARIANT_PATHS[key]
	var import_path := art_path + ".import"
	if FileAccess.file_exists(import_path) and ResourceLoader.exists(art_path):
		var loaded = ResourceLoader.load(art_path)
		if loaded is Texture2D:
			_cached_textures[key] = loaded
			return loaded
	var abs_path := ProjectSettings.globalize_path(art_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			var tex := ImageTexture.create_from_image(img)
			_cached_textures[key] = tex
			return tex
	push_warning("VeilcapView: Failed to load Veilcap V2 artwork at %s" % art_path)
	return null

func _ready() -> void:
	_configure_sprite("V2-A")

func _configure_sprite(variant_id: String) -> void:
	if sprite == null:
		return
	var tex := get_veilcap_texture(variant_id)
	if tex == null:
		return
	sprite.texture = tex
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.centered = true
	# Strict non-luminous Veilcap biology: never apply emission shaders or PointLight2D.
	sprite.material = null
	var tex_size := tex.get_size()
	if tex_size.x > 0.0 and tex_size.y > 0.0:
		# Strict 1x2 (24x48 world px) natural aspect-preserving fit — zero horizontal squashing.
		var s: float = minf(MAX_WORLD_W_PX / tex_size.x, MAX_WORLD_H_PX / tex_size.y)
		sprite.scale = Vector2(s, s)
		var final_h: float = tex_size.y * s
		sprite.position = Vector2(0.0, -final_h * 0.5 + GROUND_SEAT_PX)

func sync(entry: Dictionary) -> void:
	var cell_pos: Vector2i = entry.get("pos", Vector2i.ZERO)
	var facing: int = -1 if int(entry.get("facing", 1)) < 0 else 1
	var variant_id: String = str(entry.get("variant", "V2-A"))
	if not VARIANT_PATHS.has(variant_id):
		variant_id = "V2-A"
	if variant_id != _last_variant or (sprite != null and sprite.texture == null):
		_last_variant = variant_id
		_configure_sprite(variant_id)
	if cell_pos != _last_pos:
		_last_pos = cell_pos
		# 1x2 tile anchor: centered horizontally on the single root column (cell_pos.x + 0.5).
		position = Vector2((float(cell_pos.x) + 0.5) * T, float(cell_pos.y + 1) * T)
	if facing != _last_facing:
		_last_facing = facing
		if sprite != null:
			sprite.flip_h = (facing < 0)

func get_world_bounds() -> Rect2:
	return Rect2(position.x - T * 0.5, position.y - T * 2.0, T, T * 2.0)

func _draw() -> void:
	# Compact grounded contact shadow beneath the 1x2 Veilcap V2 geological root attachment.
	var pts := PackedVector2Array()
	const SEGMENTS := 16
	const RX := 8.5
	const RY := 2.0
	for i in SEGMENTS:
		var a: float = TAU * float(i) / float(SEGMENTS)
		pts.append(Vector2(cos(a) * RX, 0.5 + sin(a) * RY))
	draw_colored_polygon(pts, Color(0.02, 0.04, 0.08, 0.34))
