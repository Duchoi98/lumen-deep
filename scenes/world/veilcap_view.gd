extends Node2D

const T: float = 24.0
const ARTWORK_PATH: String = "res://assets/sprites/veilcap/veilcap_c4b.png"
const WORLD_HEIGHT_PX: float = 47.60
const GROUND_SEAT_PX: float = 1.0

static var _cached_texture: Texture2D = null

@onready var sprite: Sprite2D = $Sprite2D

var _last_pos: Vector2i = Vector2i(-9999, -9999)
var _last_facing: int = 0

static func get_veilcap_texture() -> Texture2D:
	if _cached_texture != null:
		return _cached_texture
	var import_path := ARTWORK_PATH + ".import"
	if FileAccess.file_exists(import_path) and ResourceLoader.exists(ARTWORK_PATH):
		var loaded = ResourceLoader.load(ARTWORK_PATH)
		if loaded is Texture2D:
			_cached_texture = loaded
			return _cached_texture
	var abs_path := ProjectSettings.globalize_path(ARTWORK_PATH)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			_cached_texture = ImageTexture.create_from_image(img)
			return _cached_texture
	push_warning("VeilcapView: Failed to load Veilcap artwork at %s" % ARTWORK_PATH)
	return null

func _ready() -> void:
	_configure_sprite()

func _configure_sprite() -> void:
	if sprite == null:
		return
	var tex := get_veilcap_texture()
	if tex == null:
		return
	sprite.texture = tex
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.centered = true
	var tex_size := tex.get_size()
	if tex_size.y > 0.0:
		var s: float = WORLD_HEIGHT_PX / tex_size.y
		sprite.scale = Vector2(s, s)
		sprite.position = Vector2(0.0, -WORLD_HEIGHT_PX * 0.5 + GROUND_SEAT_PX)

func sync(entry: Dictionary) -> void:
	var cell_pos: Vector2i = entry.get("pos", Vector2i.ZERO)
	var facing: int = -1 if int(entry.get("facing", 1)) < 0 else 1
	if sprite != null and sprite.texture == null:
		_configure_sprite()
	if cell_pos != _last_pos:
		_last_pos = cell_pos
		position = Vector2((float(cell_pos.x) + 1.0) * T, float(cell_pos.y + 1) * T)
	if facing != _last_facing:
		_last_facing = facing
		if sprite != null:
			sprite.flip_h = (facing < 0)

func _draw() -> void:
	# Subtle grounded contact shadow beneath the continuous R4B root foundation.
	var pts := PackedVector2Array()
	const SEGMENTS := 16
	const RX := 15.0
	const RY := 2.6
	for i in SEGMENTS:
		var a: float = TAU * float(i) / float(SEGMENTS)
		pts.append(Vector2(cos(a) * RX, 0.5 + sin(a) * RY))
	draw_colored_polygon(pts, Color(0.02, 0.04, 0.08, 0.30))
