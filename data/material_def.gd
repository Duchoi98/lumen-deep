class_name MaterialDef
extends Resource

@export_group("Identity & Simulation")
@export var id: String = ""
@export var display_name: String = ""
@export var block_kind: int = -1
@export_range(0, 99) var required_dig_level: int = 0
@export var yield_kg: int = 1

@export_group("Visuals")
@export var tile_atlas_coords: Vector2i = Vector2i.ZERO
@export var texture: Texture2D
@export var primary_color: Color = Color(0.6, 0.7, 0.8, 1.0)
@export var highlight_color: Color = Color(0.9, 0.95, 1.0, 1.0)
@export var glow_color: Color = Color(0.0, 0.0, 0.0, 0.0)
