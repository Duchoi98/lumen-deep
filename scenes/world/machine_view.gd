extends Node2D

const Sim = preload("res://colony.gd")
const ProcArt = preload("res://scenes/world/procedural_art.gd")
const T = 24

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var light: PointLight2D = $Light

var _bound_kind: int = -1
var _show_offline: bool = false

func _ready() -> void:
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	light.texture = ProcArt.make_light_texture()

func sync(sim, cell: Vector2i, kind: int, def, speed_scale: float) -> void:
	position = Vector2(cell * T) + Vector2(12, 12)
	if _bound_kind != kind:
		_bound_kind = kind
		if def != null and def.sprite_frames != null:
			sprite.sprite_frames = def.sprite_frames
		elif def != null and def.texture != null:
			sprite.sprite_frames = ProcArt.frames_from_texture(def.texture, ["off", "on"])
		else:
			sprite.sprite_frames = ProcArt.make_machine_frames(kind)
		var ref_tex := sprite.sprite_frames.get_frame_texture("off", 0)
		var s: float = float(T) / maxf(1.0, float(ref_tex.get_width())) if ref_tex != null else 1.0
		sprite.scale = Vector2(s, s)

	var on: bool = sim.active.has(cell)
	var anim := "on" if on else "off"
	sprite.speed_scale = maxf(0.0, speed_scale)
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)

	if def != null and def.light_radius > 0.0 and on:
		light.enabled = true
		light.color = def.light_color
		light.energy = def.light_energy
		light.texture_scale = def.light_radius / 48.0
	else:
		light.enabled = false

	_show_offline = not on
	queue_redraw()

func _draw() -> void:
	if _show_offline:
		draw_rect(Rect2(-3, -19, 6, 7), Color.hex((0x0e1629 << 8) + 255))
		draw_rect(Rect2(-1, -18, 2, 3), Color.hex((0xffab44 << 8) + 255))
		draw_rect(Rect2(-1, -14, 2, 1), Color.hex((0xffab44 << 8) + 255))
