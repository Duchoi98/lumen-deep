class_name ToolDef
extends Resource

@export_group("Identity & Simulation")
@export var id: String = ""
@export var display_name: String = ""
@export var required_research: String = ""
@export var action_kind: int = 0
@export_range(0, 99) var dig_level: int = 0
@export var work_duration: float = 2.4

@export_group("Visuals")
@export var texture: Texture2D
@export var hold_offset: Vector2 = Vector2(6.0, -9.0)
@export var swing_angles: PackedFloat32Array = PackedFloat32Array([-32.0, -8.0, 28.0, 4.0])
