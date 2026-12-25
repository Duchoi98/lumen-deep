extends Node
class_name GlimmerIdleController
## Independent Biological Idle Animation Controller for GlimmerV3Idle.
## Drives breathing, natural blinking (with double blinks), antenna sway + delayed inertia,
## relaxed overlapping tail curl/sway, and subtle asynchronous external gills.
## Every subsystem uses incommensurate periods and randomized per-instance starting phases.

@export var auto_advance: bool = true
@export var idle_seed: int = 1001

var _glimmer: GlimmerV3Idle = null
var _rng := RandomNumberGenerator.new()
var _t: float = 0.0

# Per-instance randomized periods & phases (incommensurate to avoid visible short loops)
var _breath_period: float = 3.25
var _breath_phase: float = 0.0

var _head_drift_period: float = 7.4
var _head_drift_phase: float = 0.0

var _ant_period_a: float = 3.9
var _ant_period_b: float = 6.3
var _ant_phase_a: float = 0.0
var _ant_phase_b: float = 0.0
var _ant_lag_angle: float = 0.0
var _ant_lag_vel: float = 0.0
var _bulb_lag_angle: float = 0.0
var _bulb_lag_vel: float = 0.0
var _prev_head_y: float = 0.0

var _tail_period_a: float = 4.85
var _tail_period_b: float = 8.70
var _tail_curl_period: float = 10.6
var _tail_phase_a: float = 0.0
var _tail_phase_b: float = 0.0
var _tail_curl_phase: float = 0.0

var _gill_l_period: float = 4.15
var _gill_r_period: float = 5.35
var _gill_l_phase: float = 0.0
var _gill_r_phase: float = 0.0
var _gill_head_lag: float = 0.0

# Independent blinking state machine
var _blink_timer: float = 2.4
var _blink_active: bool = false
var _blink_elapsed: float = 0.0
var _blink_close_dur: float = 0.052
var _blink_hold_dur: float = 0.018
var _blink_open_dur: float = 0.095
var _pending_double_blink: bool = false


func bind_glimmer(g: GlimmerV3Idle, seed_override: int = -1) -> void:
	_glimmer = g
	if seed_override >= 0:
		idle_seed = seed_override
	randomize_phases(idle_seed)
	_apply_pose(0.0)


func randomize_phases(seed_val: int) -> void:
	_rng.seed = seed_val
	_t = 0.0

	_breath_period = _rng.randf_range(2.85, 3.75)
	_breath_phase = _rng.randf_range(0.0, TAU)

	_head_drift_period = _rng.randf_range(6.4, 8.8)
	_head_drift_phase = _rng.randf_range(0.0, TAU)

	_ant_period_a = _rng.randf_range(3.5, 4.5)
	_ant_period_b = _rng.randf_range(5.8, 7.4)
	_ant_phase_a = _rng.randf_range(0.0, TAU)
	_ant_phase_b = _rng.randf_range(0.0, TAU)
	_ant_lag_angle = 0.0
	_ant_lag_vel = 0.0
	_bulb_lag_angle = 0.0
	_bulb_lag_vel = 0.0
	_prev_head_y = 0.0

	_tail_period_a = _rng.randf_range(4.4, 5.6)
	_tail_period_b = _rng.randf_range(7.8, 10.2)
	_tail_curl_period = _rng.randf_range(9.5, 13.0)
	_tail_phase_a = _rng.randf_range(0.0, TAU)
	_tail_phase_b = _rng.randf_range(0.0, TAU)
	_tail_curl_phase = _rng.randf_range(0.0, TAU)

	_gill_l_period = _rng.randf_range(3.8, 4.7)
	_gill_r_period = _rng.randf_range(4.9, 6.1)
	_gill_l_phase = _rng.randf_range(0.0, TAU)
	_gill_r_phase = _rng.randf_range(0.0, TAU)
	_gill_head_lag = 0.0

	_blink_active = false
	_blink_elapsed = 0.0
	_pending_double_blink = false
	_blink_timer = _rng.randf_range(1.2, 3.4)


func _process(delta: float) -> void:
	if auto_advance and _glimmer != null:
		step(delta)


func step(dt: float) -> void:
	if _glimmer == null or _glimmer.bones.is_empty():
		return
	var clamped_dt := clampf(dt, 0.0, 0.1)
	_t += clamped_dt
	_step_blink(clamped_dt)
	_apply_pose(clamped_dt)


func _step_blink(dt: float) -> void:
	var blink_val := 0.0
	if _blink_active:
		_blink_elapsed += dt
		var t1 := _blink_close_dur
		var t2 := t1 + _blink_hold_dur
		var t3 := t2 + _blink_open_dur
		if _blink_elapsed < t1:
			# Quick close (ease-in-out cubic)
			var u := _blink_elapsed / t1
			blink_val = u * u * (3.0 - 2.0 * u)
		elif _blink_elapsed < t2:
			blink_val = 1.0
		elif _blink_elapsed < t3:
			# Slightly slower, softer reopen
			var u := (_blink_elapsed - t2) / _blink_open_dur
			var smooth := u * u * (3.0 - 2.0 * u)
			blink_val = 1.0 - smooth
		else:
			_blink_active = false
			blink_val = 0.0
			if _pending_double_blink:
				_pending_double_blink = false
				_blink_timer = _rng.randf_range(0.14, 0.22)
			else:
				_blink_timer = _rng.randf_range(2.2, 5.6)
	else:
		_blink_timer -= dt
		if _blink_timer <= 0.0:
			_blink_active = true
			_blink_elapsed = 0.0
			_blink_close_dur = _rng.randf_range(0.044, 0.058)
			_blink_hold_dur = _rng.randf_range(0.014, 0.022)
			_blink_open_dur = _rng.randf_range(0.078, 0.108)
			# ~22% chance of natural double blink (only when not already second blink)
			_pending_double_blink = (_rng.randf() < 0.22)

	if absf(_glimmer.blink_amount - blink_val) > 0.002 or (blink_val == 0.0 and _glimmer.blink_amount != 0.0):
		_glimmer.blink_amount = blink_val


func _apply_pose(dt: float) -> void:
	var b_map := _glimmer.bones
	var r_pos := _glimmer.bone_rest_pos

	# 1. BREATHING (asymmetric organic inhale/exhale, 2.85-3.75s cycle, feet strictly locked)
	var bp := _breath_phase + (_t / _breath_period) * TAU
	var breath := 0.5 - 0.5 * cos(bp + 0.18 * sin(bp)) # [0.0, 1.0]

	# GroundRoot remains strictly immobile (feet firmly planted)
	var b_gnd: Bone2D = b_map["GroundRoot"]
	b_gnd.position = r_pos["GroundRoot"]
	b_gnd.rotation = 0.0
	b_gnd.scale = Vector2.ONE

	# TorsoLower: tiny organic bridge
	var b_tlow: Bone2D = b_map["TorsoLower"]
	b_tlow.position = r_pos["TorsoLower"] + Vector2(0.0, -0.9 * breath)
	b_tlow.rotation = deg_to_rad(-0.25 * breath)

	# BellyBreath: localized 1-3% expansion/contraction in belly & lower chest
	var b_belly: Bone2D = b_map["BellyBreath"]
	b_belly.position = r_pos["BellyBreath"] + Vector2(3.2 * breath, -1.8 * breath)
	b_belly.scale = Vector2(1.0 + 0.030 * breath, 1.0 + 0.020 * breath)

	# TorsoUpper: subtle chest & shoulder follow-through (keep scale = ONE so Head & AntennaBulb stay strictly rigid!)
	var b_tupp: Bone2D = b_map["TorsoUpper"]
	b_tupp.position = r_pos["TorsoUpper"] + Vector2(0.5 * breath, -3.2 * breath)
	b_tupp.rotation = deg_to_rad(-0.55 * breath)
	b_tupp.scale = Vector2.ONE

	# Head: minimal vertical lift + gentle independent micro-tilt
	var head_drift := sin(_head_drift_phase + (_t / _head_drift_period) * TAU)
	var b_head: Bone2D = b_map["Head"]
	var head_y_off := -1.1 * breath
	b_head.position = r_pos["Head"] + Vector2(0.0, head_y_off)
	b_head.rotation = deg_to_rad(0.75 * breath + 0.55 * head_drift)
	b_head.scale = Vector2.ONE

	# 2. ANTENNA MOVEMENT (curved flexible sway + spring-delayed follow-through + rigid bulb inertia)
	var head_vel_y := 0.0
	if dt > 0.0001:
		head_vel_y = (head_y_off - _prev_head_y) / dt
	_prev_head_y = head_y_off

	var ant_wave_a := sin(_ant_phase_a + (_t / _ant_period_a) * TAU)
	var ant_wave_b := sin(_ant_phase_b + (_t / _ant_period_b) * TAU)
	var target_ant := 0.65 * ant_wave_a + 0.35 * ant_wave_b - clampf(head_vel_y * 0.035, -0.4, 0.4)

	if dt > 0.0001:
		# Soft damped spring for stalk delay
		var k_stalk := 14.0
		var c_stalk := 4.8
		var acc_stalk := k_stalk * (target_ant - _ant_lag_angle) - c_stalk * _ant_lag_vel
		_ant_lag_vel += acc_stalk * dt
		_ant_lag_angle += _ant_lag_vel * dt

		# Secondary softer spring for heavier bulb inertia & settling
		var k_bulb := 9.5
		var c_bulb := 3.6
		var acc_bulb := k_bulb * (_ant_lag_angle - _bulb_lag_angle) - c_bulb * _bulb_lag_vel
		_bulb_lag_vel += acc_bulb * dt
		_bulb_lag_angle += _bulb_lag_vel * dt

	var b_abase: Bone2D = b_map["AntennaBase"]
	var b_amid: Bone2D = b_map["AntennaMid"]
	var b_atip: Bone2D = b_map["AntennaTip"]
	var b_abulb: Bone2D = b_map["AntennaBulb"]

	# Root pinned cleanly to forehead
	b_abase.position = r_pos["AntennaBase"]
	b_abase.rotation = deg_to_rad(1.9 * ant_wave_a + 0.8 * _ant_lag_angle)

	b_amid.position = r_pos["AntennaMid"]
	b_amid.rotation = deg_to_rad(3.1 * _ant_lag_angle + 0.9 * ant_wave_b)

	b_atip.position = r_pos["AntennaTip"]
	b_atip.rotation = deg_to_rad(4.2 * _bulb_lag_angle + 1.1 * (_ant_lag_angle - _bulb_lag_angle))

	# Bulb preserves exact shape and size (scale = ONE), subtle settling rotation only
	b_abulb.position = r_pos["AntennaBulb"]
	b_abulb.rotation = deg_to_rad(-2.2 * _bulb_lag_angle + 2.6 * (_bulb_lag_angle - _ant_lag_angle))
	b_abulb.scale = Vector2.ONE

	# 3. TAIL MOVEMENT (slow relaxed overlapping wave + occasional gentle curl/uncurl)
	var tp_a := _tail_phase_a + (_t / _tail_period_a) * TAU
	var tp_b := _tail_phase_b + (_t / _tail_period_b) * TAU
	var curl_raw := sin(_tail_curl_phase + (_t / _tail_curl_period) * TAU)
	# Occasional smooth curl/uncurl bias (soft cubic shaping so it pauses relaxed between curls)
	var curl_env := curl_raw * curl_raw * curl_raw

	var w0 := 0.65 * sin(tp_a) + 0.35 * sin(tp_b)
	var w1 := 0.65 * sin(tp_a - 0.55) + 0.35 * sin(tp_b - 0.40)
	var w2 := 0.65 * sin(tp_a - 1.15) + 0.35 * sin(tp_b - 0.85)
	var w3 := 0.65 * sin(tp_a - 1.80) + 0.35 * sin(tp_b - 1.35)

	(b_map["TailBase"] as Bone2D).rotation = deg_to_rad(1.5 * w0 + 0.8 * curl_env)
	(b_map["TailMid1"] as Bone2D).rotation = deg_to_rad(3.2 * w1 + 2.4 * curl_env)
	(b_map["TailMid2"] as Bone2D).rotation = deg_to_rad(5.2 * w2 + 4.0 * curl_env)
	(b_map["TailTip"]  as Bone2D).rotation = deg_to_rad(7.6 * w3 + 5.8 * curl_env)

	# 4. EXTERNAL GILLS (barely noticeable flexible tip sway, asynchronous left vs right)
	if dt > 0.0001:
		_gill_head_lag = lerpf(_gill_head_lag, breath, clampf(dt * 3.5, 0.0, 1.0))
	var gl_wave := sin(_gill_l_phase + (_t / _gill_l_period) * TAU)
	var gr_wave := sin(_gill_r_phase + (_t / _gill_r_period) * TAU)

	(b_map["GillLeft"]     as Bone2D).rotation = deg_to_rad(0.55 * gl_wave + 0.45 * _gill_head_lag)
	(b_map["GillLeftTip"]  as Bone2D).rotation = deg_to_rad(1.75 * sin(_gill_l_phase + (_t / _gill_l_period) * TAU - 0.45) + 0.65 * _gill_head_lag)

	(b_map["GillRight"]    as Bone2D).rotation = deg_to_rad(-0.55 * gr_wave - 0.40 * _gill_head_lag)
	(b_map["GillRightTip"] as Bone2D).rotation = deg_to_rad(-1.65 * sin(_gill_r_phase + (_t / _gill_r_period) * TAU - 0.50) - 0.60 * _gill_head_lag)
