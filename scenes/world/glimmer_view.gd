extends Node2D

const Sim = preload("res://colony.gd")
const ProcArt = preload("res://scenes/world/procedural_art.gd")
const AppearanceCodec = preload("res://scenes/world/glimmer/glimmer_appearance_codec.gd")
const RigScript = preload("res://scenes/world/glimmer/glimmer_rig_v3.gd")
const VisualV4Script = preload("res://scenes/world/glimmer/glimmer_visual_v4.gd")
const IdleMotionScript = preload("res://scenes/world/glimmer/glimmer_idle_motion.gd")
const T = 24
const CROWN_LIGHT_COLOR = Color(1.0, 0.86, 0.48, 1.0)
# Maps the 560x760 high-res V3 rig (~670 px body height) cleanly onto the ~34.5 px gameplay height.
const BASE_RIG_SCALE: float = 0.0515

## Reversible production visual toggle: true = Glimmer V4 static full-body, false = V3 rig fallback.
static var use_v4_visual: bool = true

@onready var rig: RigScript = $Rig
@onready var held_tool: Sprite2D = $HeldTool
@onready var light: PointLight2D = $Light

var _visual_v4: VisualV4Script = null

var _initialized: bool = false
var _idle_motion := IdleMotionScript.new()
var _bound_appearance_key: String = ""
var _bound_seed: int = -1
var _current_expression: GlimmerExpression.ExpressionState = GlimmerExpression.ExpressionState.NEUTRAL
var _expr_hold_timer: float = 0.0
var _happy_burst_timer: float = 0.0
var _happy_cooldown_timer: float = 3.5
var _happy_rng := RandomNumberGenerator.new()
var _blink_rng := RandomNumberGenerator.new()
var _blink_timer: float = 2.4
var _blink_active: bool = false
var _blink_elapsed: float = 0.0
var _blink_close_dur: float = 0.052
var _blink_hold_dur: float = 0.018
var _blink_open_dur: float = 0.095
var _pending_double_blink: bool = false

var _speed_scale: float = 1.0
var _work_phase_t: float = 0.0
var _bar_ratio: float = -1.0
var _bar_color: Color = Color.WHITE
var _well_fed: bool = false
var _sleeping: bool = false
var _last_sz: float = 1.0
var _dig_fx_active: bool = false
var _dig_contact: Vector2 = Vector2.ZERO
var _dig_dir: Vector2 = Vector2.RIGHT
var _dig_color: Color = Color.hex((0x8c5c3b << 8) + 255)
var _dig_phase: int = 0


func _ready() -> void:
	_ensure_setup()


func _ensure_setup() -> void:
	if _initialized or rig == null or light == null:
		return
	if held_tool != null:
		held_tool.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		held_tool.visible = false
	light.texture = ProcArt.make_light_texture()
	light.texture_scale = 0.52
	light.energy = 0.22
	light.color = CROWN_LIGHT_COLOR
	light.position = Vector2(6, -24)
	_initialized = true


func _process(delta: float) -> void:
	if not _initialized or not visible or _speed_scale <= 0.0:
		return
	if not _is_on_screen():
		return
	var scaled_dt := delta * _speed_scale
	_work_phase_t += scaled_dt
	_expr_hold_timer = maxf(0.0, _expr_hold_timer - delta)
	_step_happy_timer(scaled_dt)
	if use_v4_visual:
		_step_v4_blink(scaled_dt)
	else:
		_idle_motion.step(scaled_dt, _sleeping)
	_update_bulb_light()


func _ensure_visual_mode() -> void:
	if use_v4_visual:
		if _visual_v4 == null:
			_visual_v4 = VisualV4Script.new()
			_visual_v4.name = "VisualV4"
			add_child(_visual_v4)
			move_child(_visual_v4, 0)
		_visual_v4.visible = true
		if rig != null:
			rig.visible = false
	else:
		if _visual_v4 != null:
			_visual_v4.visible = false
		if rig != null:
			rig.visible = true


func _step_v4_blink(dt: float) -> void:
	if _visual_v4 == null or dt <= 0.0:
		return
	if _sleeping:
		_visual_v4.set_blink_amount(0.0)
		return
	var clamped_dt := clampf(dt, 0.0, 0.1)
	var blink_val := 0.0
	if _blink_active:
		_blink_elapsed += clamped_dt
		var t1 := _blink_close_dur
		var t2 := t1 + _blink_hold_dur
		var t3 := t2 + _blink_open_dur
		if _blink_elapsed < t1:
			var u := _blink_elapsed / t1
			blink_val = u * u * (3.0 - 2.0 * u)
		elif _blink_elapsed < t2:
			blink_val = 1.0
		elif _blink_elapsed < t3:
			var u := (_blink_elapsed - t2) / _blink_open_dur
			var smooth := u * u * (3.0 - 2.0 * u)
			blink_val = 1.0 - smooth
		else:
			_blink_active = false
			blink_val = 0.0
			if _pending_double_blink:
				_pending_double_blink = false
				_blink_timer = _blink_rng.randf_range(0.14, 0.22)
			else:
				_blink_timer = _blink_rng.randf_range(2.2, 5.6)
	else:
		_blink_timer -= clamped_dt
		if _blink_timer <= 0.0:
			_blink_active = true
			_blink_elapsed = 0.0
			_blink_close_dur = _blink_rng.randf_range(0.044, 0.058)
			_blink_hold_dur = _blink_rng.randf_range(0.014, 0.022)
			_blink_open_dur = _blink_rng.randf_range(0.078, 0.108)
			_pending_double_blink = (_blink_rng.randf() < 0.22)
	_visual_v4.set_blink_amount(blink_val)


func _is_on_screen() -> bool:
	var vp := get_viewport()
	if vp == null:
		return true
	var screen_pos := get_global_transform_with_canvas().origin
	var rect := vp.get_visible_rect().grow(140.0)
	return rect.has_point(screen_pos)


func _step_happy_timer(dt: float) -> void:
	if _happy_burst_timer > 0.0:
		_happy_burst_timer = maxf(0.0, _happy_burst_timer - dt)
		if _happy_burst_timer <= 0.0:
			_happy_cooldown_timer = _happy_rng.randf_range(7.5, 13.0)
	elif _well_fed and not _sleeping:
		_happy_cooldown_timer -= dt
		if _happy_cooldown_timer <= 0.0:
			_happy_burst_timer = _happy_rng.randf_range(2.2, 3.2)


func _resolve_expression(sim, c: Dictionary, stam: float) -> GlimmerExpression.ExpressionState:
	# Priority order grounded strictly in existing gameplay state:
	# 1. Sleeping -> SLEEPING
	if _sleeping:
		return GlimmerExpression.ExpressionState.SLEEPING
	# 2. Oxygen emergency -> FRIGHTENED
	if float(c.get("reserve", 1.0)) < 0.72:
		return GlimmerExpression.ExpressionState.FRIGHTENED
	# 3. Starving -> SAD
	if int(c.get("kcal", 0)) <= 0 or int(c.get("starving", 0)) > 0:
		return GlimmerExpression.ExpressionState.SAD
	# 4. Exhausted -> SLEEPY
	if stam <= Sim.STAMINA_LOW or bool(c.get("rest_due", false)):
		return GlimmerExpression.ExpressionState.SLEEPY
	# 5. Researching / actively investigating -> CURIOUS
	if bool(c.get("researching", false)) or bool(c.get("seeking", false)):
		return GlimmerExpression.ExpressionState.CURIOUS
	# 6. Working -> DETERMINED
	if bool(c.get("work", false)):
		return GlimmerExpression.ExpressionState.DETERMINED
	# 7. Well-fed -> occasional timed HAPPY burst (avoids permanent closed eyes)
	if sim.well_fed(c) and _happy_burst_timer > 0.0:
		return GlimmerExpression.ExpressionState.HAPPY
	# 8. Idle -> NEUTRAL
	return GlimmerExpression.ExpressionState.NEUTRAL


func _is_urgent_expression(state: GlimmerExpression.ExpressionState) -> bool:
	return (
		state == GlimmerExpression.ExpressionState.SLEEPING
		or state == GlimmerExpression.ExpressionState.FRIGHTENED
		or state == GlimmerExpression.ExpressionState.SAD
	)


func _sync_appearance(sim, c: Dictionary, index: int) -> void:
	_ensure_visual_mode()
	var app_dict = c.get("appearance", null)
	if not AppearanceCodec.is_valid_dict(app_dict):
		app_dict = AppearanceCodec.generate_legacy_dict(sim.world_seed, str(c.get("name", "Glimmer")), index)
		c["appearance"] = app_dict
		c["appearance_seed"] = int(app_dict.get("appearance_seed", 0))

	var seed_val := int(app_dict.get("appearance_seed", 0))
	var mode_tag := "v4" if use_v4_visual else "v3"
	var key := "%s:%d:%d:%s:%d:%.2f:%d:%d" % [
		mode_tag,
		seed_val,
		int(app_dict.get("body_variant", 0)),
		str(app_dict.get("skin_color", "")),
		int(app_dict.get("marking_type", 0)),
		float(app_dict.get("marking_intensity", 0.0)),
		int(app_dict.get("eye_variant", 0)),
		int(app_dict.get("mouth_variant", 0)),
	]
	if key != _bound_appearance_key:
		_bound_appearance_key = key
		var app := AppearanceCodec.from_dict(app_dict)
		if use_v4_visual:
			_visual_v4.apply_appearance(app)
			_visual_v4.apply_expression(_current_expression)
		else:
			rig.apply_appearance(app)
			rig.apply_expression(_current_expression)
			_idle_motion.bind(rig, seed_val)
		if _bound_seed != seed_val:
			_bound_seed = seed_val
			_happy_rng.seed = seed_val ^ 0x51F2A3
			_happy_burst_timer = 0.0
			_happy_cooldown_timer = _happy_rng.randf_range(3.0, 7.5)
			_blink_rng.seed = seed_val if seed_val != 0 else 1001
			_blink_active = false
			_blink_elapsed = 0.0
			_pending_double_blink = false
			_blink_timer = _blink_rng.randf_range(1.2, 3.4)


func _update_bulb_light() -> void:
	if light == null:
		return
	if use_v4_visual:
		if _visual_v4 == null:
			return
		var bulb_local := _visual_v4.get_bulb_local_position()
		light.position = _visual_v4.transform * bulb_local
	else:
		if rig == null:
			return
		var bulb_local := rig.get_bulb_local_position()
		light.position = rig.transform * bulb_local
	light.color = CROWN_LIGHT_COLOR
	light.energy = 0.08 if _sleeping else 0.22
	light.enabled = true


func sync(sim, c: Dictionary, index: int, tick_fraction: float, speed_scale: float, registry = null) -> void:
	_ensure_setup()
	_speed_scale = maxf(0.0, speed_scale)
	_sync_appearance(sim, c, index)

	var cell: Vector2 = Sim.worker_position(c, tick_fraction)
	var pos := cell * T + Vector2(12, 24)
	var sz := 0.72 if c.age < Sim.MATURITY else 1.0
	_sleeping = c.sleep > 0
	if _sleeping:
		var n := 0
		for other in sim.crew:
			if other == c:
				break
			if other.sleep > 0 and other.pos == c.pos:
				n += 1
		if c.bed != null:
			var bed_slots: Array[float] = [-22.0, 0.0, 22.0]
			pos.x += bed_slots[n % 3]
			pos.y -= 4.0
		else:
			var floor_slots: Array[float] = [0.0, -14.0, 14.0]
			pos.x += floor_slots[n % 3]

	var frame_idx: int = int(floor(_work_phase_t * 6.0)) % 4
	var work_rot: float = 0.0
	_dig_fx_active = false
	if c.work and not _sleeping and c.job != null and sim.jobs.has(c.job):
		var delta := Vector2(c.job - c.pos)
		var lunges: Array[float] = [0.0, 1.5, 0.9, -0.4]
		var tilts: Array[float] = [2.0, 6.5, 4.5, 0.5]
		if delta.x != 0.0:
			var dx: float = signf(delta.x)
			pos.x += dx * (6.0 + lunges[frame_idx]) * sz
			work_rot = tilts[frame_idx] * dx
		if delta.y > 0.0:
			pos.y += (2.5 + lunges[frame_idx] * 0.6) * sz
			work_rot = (14.0 + tilts[frame_idx] * 0.5) * float(c.face)
		elif delta.y < 0.0:
			pos.y -= (2.5 + lunges[frame_idx] * 0.5) * sz
			work_rot = (-15.0 - tilts[frame_idx] * 0.4) * float(c.face)

		var task: Dictionary = sim.jobs[c.job]
		if task.kind == Sim.DIG and sim.cells.has(c.job):
			_dig_fx_active = true
			_dig_phase = frame_idx
			var target_center := Vector2(c.job) * T + Vector2(12, 12)
			var face_point := target_center
			if delta.x != 0.0:
				face_point.x -= signf(delta.x) * 11.0
				face_point.y += 2.0
				_dig_dir = Vector2(-signf(delta.x), -0.35)
			elif delta.y > 0.0:
				face_point.y -= 11.0
				_dig_dir = Vector2(-float(c.face) * 0.45, -1.0)
			elif delta.y < 0.0:
				face_point.y += 11.0
				_dig_dir = Vector2(-float(c.face) * 0.4, 0.9)
			_dig_contact = face_point - pos
			var cell_kind: int = int(sim.cells[c.job])
			match cell_kind:
				Sim.DIRT:
					_dig_color = Color.hex((0x9e6a43 << 8) + 255)
				Sim.ROCK:
					_dig_color = Color.hex((0x8e9aa6 << 8) + 255)
				Sim.SUN:
					_dig_color = Color.hex((0xf2b949 << 8) + 255)
				Sim.CORE:
					_dig_color = Color.hex((0x6be8f2 << 8) + 255)
				_:
					_dig_color = Color.hex((0x9e6a43 << 8) + 255)

	position = pos
	_last_sz = sz
	if use_v4_visual:
		# GroundAnchor is at (0,0) on GlimmerVisualV4 (feet-to-crown = 25.8 world px at scale 1.0)
		_visual_v4.position = Vector2.ZERO
		_visual_v4.scale = Vector2(float(c.face) * sz, sz)
		_visual_v4.rotation_degrees = work_rot
	else:
		# GroundAnchor is at (0,0) on GlimmerRigV3 so feet sit cleanly on the tile floor!
		rig.position = Vector2.ZERO
		rig.scale = Vector2(float(c.face) * sz * BASE_RIG_SCALE, sz * BASE_RIG_SCALE)
		rig.rotation_degrees = work_rot

	var stam: float = float(c.get("stamina", 1.0))
	var target_expr := _resolve_expression(sim, c, stam)
	if target_expr != _current_expression:
		if _is_urgent_expression(target_expr) or _expr_hold_timer <= 0.0:
			_current_expression = target_expr
			_expr_hold_timer = 0.45
			if use_v4_visual:
				_visual_v4.apply_expression(_current_expression)
			else:
				rig.apply_expression(_current_expression)

	_update_bulb_light()
	_sync_held_tool(sim, c, sz, frame_idx, registry)

	_bar_ratio = -1.0
	_well_fed = false
	if c.reserve < 0.98 or c.kcal <= Sim.HUNGRY:
		var hungry: bool = c.kcal <= Sim.HUNGRY
		_bar_ratio = clampf(c.kcal / float(Sim.HUNGRY) if hungry else c.reserve, 0.05, 1.0)
		_bar_color = Color.hex((0xff7558 << 8) + 255) if hungry else Color.hex((0x53ddea << 8) + 255)
	elif _sleeping or stam < 0.65:
		_bar_ratio = clampf(stam, 0.05, 1.0)
		_bar_color = Color.hex((0xff9b42 << 8) + 255) if stam <= Sim.STAMINA_LOW else Color.hex((0xf2c94c << 8) + 255)
	elif sim.well_fed(c):
		_well_fed = true
	queue_redraw()


func _sync_held_tool(sim, c: Dictionary, sz: float, frame_idx: int, registry) -> void:
	if held_tool == null:
		return
	var tool_id: String = ""
	if not _sleeping and sim.carried(c) == null and c.get("cargo", {}).is_empty() and c.eating == 0:
		if c.work and c.job != null and sim.jobs.has(c.job):
			tool_id = sim.active_tool_for(c, sim.jobs[c.job].kind)
		else:
			tool_id = str(c.get("equipped_tool", ""))

	if tool_id == "" or registry == null:
		held_tool.visible = false
		return

	var tdef = registry.get_tool(tool_id)
	if tdef == null or tdef.texture == null:
		held_tool.visible = false
		return

	held_tool.visible = true
	held_tool.texture = tdef.texture
	var tool_scale: float = (18.0 / maxf(1.0, float(tdef.texture.get_height()))) * sz
	held_tool.scale = Vector2(c.face * tool_scale, tool_scale)
	held_tool.position = Vector2(tdef.hold_offset.x * c.face * sz, tdef.hold_offset.y * sz)
	if c.work and tdef.swing_angles.size() > 0:
		var ang: float = tdef.swing_angles[frame_idx % tdef.swing_angles.size()]
		held_tool.rotation_degrees = ang * c.face
	else:
		held_tool.rotation_degrees = -12.0 * c.face


func _draw() -> void:
	if _dig_fx_active and (_dig_phase == 1 or _dig_phase == 2):
		var c_hi: Color = _dig_color.lightened(0.28)
		var c_sh: Color = _dig_color.darkened(0.25)
		var k: float = 0.65 if _dig_phase == 1 else 1.25
		var perp := Vector2(-_dig_dir.y, _dig_dir.x)
		draw_line(_dig_contact + perp * -3.0, _dig_contact + perp * 2.0 + _dig_dir * 2.5, c_hi, 1.2)
		var p1 := _dig_contact + _dig_dir * (3.0 * k) + perp * (2.5 * k)
		var p2 := _dig_contact + _dig_dir * (5.0 * k) + perp * (-2.0 * k) + Vector2(0, 1.5 * k)
		var p3 := _dig_contact + _dig_dir * (2.0 * k) + perp * (4.0 * k) + Vector2(0, 2.5 * k)
		draw_rect(Rect2(p1, Vector2(2, 2)), _dig_color)
		draw_rect(Rect2(p2, Vector2(2, 2)), c_hi)
		draw_rect(Rect2(p3, Vector2(1.5, 1.5)), c_sh)
	var body_h_ratio: float = (_visual_v4.get_world_height() / 25.80) if (use_v4_visual and _visual_v4 != null) else 1.0
	var z_y: float = -29.0 * body_h_ratio * _last_sz if use_v4_visual else -19.0
	var bar_y: float = -42.0 * body_h_ratio * _last_sz if use_v4_visual else -36.0
	var heart_y: float = -41.0 * body_h_ratio * _last_sz if use_v4_visual else -34.0
	if _sleeping:
		draw_rect(Rect2(-3, z_y, 5, 1), Color.hex((0xe8ffed << 8) + 255))
		draw_rect(Rect2(-3, z_y + 4.0, 5, 1), Color.hex((0xe8ffed << 8) + 255))
		draw_line(Vector2(1, z_y), Vector2(-3, z_y + 4.0), Color.hex((0xe8ffed << 8) + 255), 1.0)
	if _bar_ratio >= 0.0:
		draw_rect(Rect2(-9, bar_y, 18, 4), Color.hex((0x0e1629 << 8) + 255))
		draw_rect(Rect2(-8, bar_y + 1.0, maxi(1, int(16.0 * _bar_ratio)), 2), _bar_color)
	elif _well_fed:
		var heart := Color.hex((0xccff8a << 8) + 255)
		draw_rect(Rect2(-3, heart_y, 2, 2), heart)
		draw_rect(Rect2(1, heart_y, 2, 2), heart)
		draw_rect(Rect2(-2, heart_y + 1.0, 4, 2), heart)
		draw_rect(Rect2(-1, heart_y + 3.0, 2, 1), heart)
