extends Node2D
class_name GlimmerModular
## Isolated prototype controller for the modular Glimmer #1 character rig.
## Supports horizontal facing, eye-state swapping, modular texture swapping,
## and static/procedural pose adjustments without touching gameplay code.

const ASSETS_DIR := "res://prototypes/glimmer_modular/assets/"

const PART_FILES := {
	"head_base": "head_base.png",
	"eye_open_left": "eye_open_left.png",
	"eye_open_right": "eye_open_right.png",
	"eye_closed": "eye_closed.png",
	"mouth_smile": "mouth_smile.png",
	"gills_left": "gills_left.png",
	"gills_right": "gills_right.png",
	"antenna_stalk": "antenna_stalk.png",
	"antenna_bulb": "antenna_bulb.png",
	"bulb_glow": "bulb_glow.png",
	"torso": "torso.png",
	"arm_near": "arm_near.png",
	"arm_far": "arm_far.png",
	"leg_near": "leg_near.png",
	"leg_far": "leg_far.png",
	"tail": "tail.png",
}

const DEFAULT_ROTATIONS_DEG := {
	"BodyRoot": 0.0,
	"TailPivot": 0.0,
	"HipFar": -4.0,
	"ShoulderFar": -10.0,
	"HipNear": 4.0,
	"ShoulderNear": 0.0,
	"NeckPivot": 0.0,
	"GillRightPivot": 6.0,
	"GillLeftPivot": -6.0,
	"AntennaPivot": 0.0,
	"BulbPivot": -12.0,
}

@export var facing_right: bool = true:
	set(value):
		facing_right = value
		set_facing(1 if value else -1)

@export var eyes_closed: bool = false:
	set(value):
		eyes_closed = value
		set_eyes_closed(value)

@onready var body_root: Node2D = $BodyRoot
@onready var tail_pivot: Node2D = $BodyRoot/TailPivot
@onready var hip_far: Node2D = $BodyRoot/HipFar
@onready var shoulder_far: Node2D = $BodyRoot/ShoulderFar
@onready var hip_near: Node2D = $BodyRoot/HipNear
@onready var shoulder_near: Node2D = $BodyRoot/ShoulderNear
@onready var neck_pivot: Node2D = $BodyRoot/NeckPivot
@onready var gill_right_pivot: Node2D = $BodyRoot/NeckPivot/GillRightPivot
@onready var gill_left_pivot: Node2D = $BodyRoot/NeckPivot/GillLeftPivot
@onready var antenna_pivot: Node2D = $BodyRoot/NeckPivot/AntennaPivot
@onready var bulb_pivot: Node2D = $BodyRoot/NeckPivot/AntennaPivot/BulbPivot

@onready var _sprites := {
	"torso": $BodyRoot/TorsoSprite,
	"tail": $BodyRoot/TailPivot/TailSprite,
	"leg_far": $BodyRoot/HipFar/LegFarSprite,
	"arm_far": $BodyRoot/ShoulderFar/ArmFarSprite,
	"leg_near": $BodyRoot/HipNear/LegNearSprite,
	"arm_near": $BodyRoot/ShoulderNear/ArmNearSprite,
	"head_base": $BodyRoot/NeckPivot/HeadBaseSprite,
	"gills_right": $BodyRoot/NeckPivot/GillRightPivot/GillRightSprite,
	"gills_left": $BodyRoot/NeckPivot/GillLeftPivot/GillLeftSprite,
	"antenna_stalk": $BodyRoot/NeckPivot/AntennaPivot/AntennaStalkSprite,
	"bulb_glow": $BodyRoot/NeckPivot/AntennaPivot/BulbGlowSprite,
	"antenna_bulb": $BodyRoot/NeckPivot/AntennaPivot/BulbPivot/AntennaBulbSprite,
	"eye_open_left": $BodyRoot/NeckPivot/EyeLeftSprite,
	"eye_open_right": $BodyRoot/NeckPivot/EyeRightSprite,
	"mouth_smile": $BodyRoot/NeckPivot/MouthSprite,
}

@onready var _pivots := {
	"BodyRoot": body_root,
	"TailPivot": tail_pivot,
	"HipFar": hip_far,
	"ShoulderFar": shoulder_far,
	"HipNear": hip_near,
	"ShoulderNear": shoulder_near,
	"NeckPivot": neck_pivot,
	"GillRightPivot": gill_right_pivot,
	"GillLeftPivot": gill_left_pivot,
	"AntennaPivot": antenna_pivot,
	"BulbPivot": bulb_pivot,
}

var _eye_open_left_tex: Texture2D
var _eye_open_right_tex: Texture2D
var _eye_closed_tex: Texture2D


func _ready() -> void:
	_load_default_textures()
	set_facing(1 if facing_right else -1)
	set_eyes_closed(eyes_closed)


func _load_default_textures() -> void:
	for part_name in _sprites.keys():
		var path: String = ASSETS_DIR + PART_FILES.get(part_name, "")
		if ResourceLoader.exists(path):
			var tex := load(path) as Texture2D
			if tex:
				_sprites[part_name].texture = tex

	_eye_open_left_tex = _sprites["eye_open_left"].texture
	_eye_open_right_tex = _sprites["eye_open_right"].texture

	var closed_path: String = ASSETS_DIR + PART_FILES["eye_closed"]
	if ResourceLoader.exists(closed_path):
		_eye_closed_tex = load(closed_path) as Texture2D


## Sets horizontal facing direction (+1 right, -1 left) from the ground-center root.
func set_facing(dir: int) -> void:
	var sign_x := 1.0 if dir >= 0 else -1.0
	scale.x = abs(scale.x) * sign_x


## Swaps both eye sprites between open and closed textures.
func set_eyes_closed(closed: bool) -> void:
	if not is_node_ready():
		return
	if closed and _eye_closed_tex:
		_sprites["eye_open_left"].texture = _eye_closed_tex
		_sprites["eye_open_right"].texture = _eye_closed_tex
	else:
		if _eye_open_left_tex:
			_sprites["eye_open_left"].texture = _eye_open_left_tex
		if _eye_open_right_tex:
			_sprites["eye_open_right"].texture = _eye_open_right_tex


## Replaces a single modular component texture at runtime (for future genetics/variants).
func set_part_texture(part_name: String, tex: Texture2D) -> bool:
	if not _sprites.has(part_name):
		push_warning("GlimmerModular: unknown part '%s'" % part_name)
		return false
	_sprites[part_name].texture = tex
	if part_name == "eye_open_left":
		_eye_open_left_tex = tex
	elif part_name == "eye_open_right":
		_eye_open_right_tex = tex
	elif part_name == "eye_closed":
		_eye_closed_tex = tex
	return true


## Applies relative rotation offsets in degrees keyed by pivot node name,
## plus optional "eyes_closed" boolean.
func apply_pose(pose: Dictionary) -> void:
	reset_pose()
	for key in pose.keys():
		if key == "eyes_closed":
			set_eyes_closed(bool(pose[key]))
		elif _pivots.has(key):
			var base_deg: float = DEFAULT_ROTATIONS_DEG.get(key, 0.0)
			_pivots[key].rotation_degrees = base_deg + float(pose[key])


## Restores all pivot rotations and eye state to neutral standing pose.
func reset_pose() -> void:
	for pivot_name in DEFAULT_ROTATIONS_DEG.keys():
		if _pivots.has(pivot_name):
			_pivots[pivot_name].rotation_degrees = DEFAULT_ROTATIONS_DEG[pivot_name]
	set_eyes_closed(false)
