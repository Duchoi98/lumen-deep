extends Node2D

const Sim = preload("res://colony.gd")
const ProcArt = preload("res://scenes/world/procedural_art.gd")
const T = 24

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var light: PointLight2D = $Light

var _bound_kind: int = -1
var _show_offline: bool = false
var _nest_ratio: float = -1.0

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
		var target_w: float = (3.0 * float(T)) if kind == Sim.NEST else float(T)
		var s: float = target_w / maxf(1.0, float(ref_tex.get_width())) if ref_tex != null else 1.0
		sprite.scale = Vector2(s, s)

	var is_nest: bool = kind == Sim.NEST
	var has_stock: bool = (sim.stored(cell) > 0 or sim.stored_kg(cell) > 0) if is_nest else false
	var on: bool = has_stock if is_nest else sim.active.has(cell)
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

	_show_offline = (not is_nest) and (not on)
	var fill_ratio: float = maxf(float(sim.stored(cell)) / float(Sim.NEST_CAP), float(sim.stored_kg(cell)) / float(Sim.NEST_MAT_CAP)) if is_nest else 0.0
	_nest_ratio = clampf(fill_ratio, 0.0, 1.0) if (is_nest and fill_ratio > 0.0) else -1.0
	queue_redraw()

func _draw() -> void:
	if _show_offline:
		draw_rect(Rect2(-3, -19, 6, 7), Color.hex((0x0e1629 << 8) + 255))
		draw_rect(Rect2(-1, -18, 2, 3), Color.hex((0xffab44 << 8) + 255))
		draw_rect(Rect2(-1, -14, 2, 1), Color.hex((0xffab44 << 8) + 255))
	elif _nest_ratio >= 0.0:
		draw_rect(Rect2(-30, 11, 60, 2), Color.hex((0x0e1629 << 8) + 255))
		draw_rect(Rect2(-29, 11, ceili(58.0 * _nest_ratio), 2), Color.hex((0x95efb1 << 8) + 255))
