class_name GameRegistry
extends RefCounted

const BuildingDefScript = preload("res://data/building_def.gd")
const MaterialDefScript = preload("res://data/material_def.gd")
const PlantDefScript = preload("res://data/plant_def.gd")
const ToolDefScript = preload("res://data/tool_def.gd")

const BUILDINGS_DIR = "res://data/buildings"
const MATERIALS_DIR = "res://data/materials"
const PLANTS_DIR = "res://data/plants"
const TOOLS_DIR = "res://data/tools"

var buildings: Dictionary = {}          # int (Sim building id) -> BuildingDef
var buildings_by_key: Dictionary = {}   # String -> BuildingDef
var materials: Dictionary = {}          # String (material id) -> MaterialDef
var materials_by_block: Dictionary = {} # int (Sim block kind) -> MaterialDef
var plants: Dictionary = {}             # String (plant id) -> PlantDef
var plants_by_kind: Dictionary = {}     # int (Sim plant kind) -> PlantDef
var tools: Dictionary = {}              # String (tool id) -> ToolDef

func _init() -> void:
	reload()

func reload() -> void:
	buildings.clear()
	buildings_by_key.clear()
	materials.clear()
	materials_by_block.clear()
	plants.clear()
	plants_by_kind.clear()
	tools.clear()

	for res in _load_dir(BUILDINGS_DIR):
		if is_instance_of(res, BuildingDefScript):
			buildings[res.id] = res
			if res.key != "":
				buildings_by_key[res.key] = res

	for res in _load_dir(MATERIALS_DIR):
		if is_instance_of(res, MaterialDefScript):
			materials[res.id] = res
			if res.block_kind >= 0:
				materials_by_block[res.block_kind] = res

	for res in _load_dir(PLANTS_DIR):
		if is_instance_of(res, PlantDefScript):
			plants[res.id] = res
			if res.kind >= 0:
				plants_by_kind[res.kind] = res

	for res in _load_dir(TOOLS_DIR):
		if is_instance_of(res, ToolDefScript):
			tools[res.id] = res

func get_building(kind: int):
	return buildings.get(kind, null)

func get_material(id: String):
	return materials.get(id, null)

func get_plant(id: String):
	return plants.get(id, null)

func get_plant_by_kind(kind: int):
	return plants_by_kind.get(kind, null)

func get_tool(id: String):
	return tools.get(id, null)

func _load_dir(dir_path: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and (fname.ends_with(".tres") or fname.ends_with(".res")):
			var res := ResourceLoader.load(dir_path + "/" + fname)
			if res != null:
				out.append(res)
		fname = dir.get_next()
	dir.list_dir_end()
	return out
