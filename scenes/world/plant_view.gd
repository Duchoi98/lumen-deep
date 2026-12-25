extends Node2D

const ProcArt = preload("res://scenes/world/procedural_art.gd")
const T = 24
# Per-plant root overlap into the full-tile surface (1-2 px at native scale) so roots nestle naturally into soil/glowmoss.
const ROOT_OVERLAP = {
	"sunberry": 1.8,
	"reed": 1.6,
	"fan_fungus": 2.0,
}

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var light: PointLight2D = $Light

var _bound_id: String = ""

func _ready() -> void:
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	light.texture = ProcArt.make_light_texture()

func sync(world_pos: Vector2, plant_id: String, def, ripe: bool, speed_scale: float, state_override: String = "") -> void:
	position = world_pos
	if _bound_id != plant_id:
		_bound_id = plant_id
		if def != null and def.sprite_frames != null:
			sprite.sprite_frames = def.sprite_frames
		elif def != null and def.texture != null:
			sprite.sprite_frames = ProcArt.frames_from_texture(def.texture, ["growing", "ripe"])
		else:
			sprite.sprite_frames = ProcArt.make_plant_frames(plant_id)
		var tex := sprite.sprite_frames.get_frame_texture("ripe", 0)
		var target_h: float = 72.0 if plant_id == "fan_fungus" else 30.0
		var overlap: float = float(ROOT_OVERLAP.get(plant_id, 1.5))
		if tex != null:
			var s: float = target_h / maxf(1.0, float(tex.get_height()))
			sprite.scale = Vector2(s, s)
			sprite.position = Vector2(0, -target_h * 0.5 + overlap)

	var anim := state_override if (state_override != "" and sprite.sprite_frames.has_animation(state_override)) else ("ripe" if ripe else "growing")
	sprite.speed_scale = maxf(0.0, speed_scale)
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)

	var lit: bool = ripe or state_override in ["mature", "abundant"]
	if def != null and def.light_radius > 0.0 and lit:
		light.enabled = true
		light.color = def.light_color
		light.energy = def.light_energy * (1.2 if state_override == "abundant" else 1.0)
		light.texture_scale = def.light_radius / 48.0
		light.position = Vector2(0, sprite.position.y * 0.65)
	else:
		light.enabled = false
