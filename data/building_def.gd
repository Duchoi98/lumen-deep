class_name BuildingDef
extends Resource

@export_group("Identity & Simulation")
@export var id: int = 0
@export var key: String = ""
@export var display_name: String = ""
@export var cost_material: String = "Stone"
@export var cost_amount: int = 0
@export var power_delta: int = 0

@export_group("Visuals")
@export var is_tile_structure: bool = false
@export var tile_atlas_coords: Vector2i = Vector2i.ZERO
@export var sprite_frames: SpriteFrames
@export var texture: Texture2D
@export var light_color: Color = Color(1.0, 0.75, 0.4, 1.0)
@export var light_radius: float = 0.0
@export var light_energy: float = 0.45
