class_name PlantDef
extends Resource

@export_group("Identity & Simulation")
@export var id: String = ""
@export var display_name: String = ""
@export var kind: int = -1
@export var decorative: bool = false

@export_group("Visuals")
@export var sprite_frames: SpriteFrames
@export var texture: Texture2D
@export var light_color: Color = Color(1.0, 0.65, 0.35, 1.0)
@export var light_radius: float = 0.0
@export var light_energy: float = 0.35
