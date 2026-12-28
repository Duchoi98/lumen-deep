extends Node2D

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")

const TARGET_SCENE := "res://main.tscn"

enum Phase {
	INIT,
	LOAD_SCENE,
	PREPARE_SIM,
	WAIT_SIM_THREAD,
	INSTANTIATE_MAIN,
	SETTLE_MAIN,
	FADE_OUT,
	DONE,
}

const TIPS := [
	"Glimmers rest best in warm, well-lit cavern pockets near glowing mineral veins.",
	"Press Space at any time to pause and queue dig or build orders calmly.",
	"Digging into bioluminescent chambers expands breathable space for your colony.",
	"Auto-saves run at the end of each cycle and whenever you exit to the menu.",
	"Hover over any tile or Glimmer to inspect oxygen, temperature, and mood.",
]

var phase: int = Phase.INIT
var launch_mode: String = "new"
var launch_save_path: String = Sim.SAVE_PATH
var launch_world_seed: int = -1
var save_meta: Dictionary = {}

var target_progress: float = 0.04
var display_progress: float = 0.02
var status_text: String = "Preparing cavern systems..."
var tip_text: String = ""
var elapsed: float = 0.0
var fade_alpha: float = 1.0
var settle_frames: int = 0

# Test / preview helper: when false, stops before instantiating main.tscn so previews
# or headless tests can inspect the loading screen cleanly.
var auto_transition: bool = true

var _scene_packed: PackedScene = null
var _worker_thread: Thread = null
var _worker_done: bool = false
var _worker_sim = null
var _worker_load_res: Dictionary = {}
var _worker_mutex := Mutex.new()

var _canvas_layer: CanvasLayer
var _view: _LoadingView


func _ready() -> void:
	var launch := SaveMgr.consume_pending_launch()
	launch_mode = str(launch.get("mode", "new"))
	if launch_mode != "continue" and launch_mode != "new":
		launch_mode = "new"
	var lpath: String = str(launch.get("save_path", ""))
	launch_save_path = lpath if lpath != "" else Sim.SAVE_PATH
	launch_world_seed = int(launch.get("world_seed", -1))

	if launch_mode == "continue":
		save_meta = SaveMgr.inspect_save(launch_save_path)
		status_text = "Reading saved colony manifest..."
	else:
		status_text = "Preparing asteroid cavern generator..."

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	tip_text = TIPS[rng.randi_range(0, TIPS.size() - 1)]

	_canvas_layer = CanvasLayer.new()
	_canvas_layer.name = "LoadingCanvasLayer"
	_canvas_layer.layer = 100
	add_child(_canvas_layer)

	_view = _LoadingView.new()
	_view.name = "LoadingView"
	_view.screen = self
	_view.light_mask = 0
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_view.material = mat
	_canvas_layer.add_child(_view)
	_view.queue_redraw()


func _exit_tree() -> void:
	if _worker_thread != null and _worker_thread.is_started():
		_worker_thread.wait_to_finish()
		_worker_thread = null


func _input(e: InputEvent) -> void:
	# Swallow stray clicks/keys while loading so inputs don't leak into gameplay on frame 1.
	if phase != Phase.FADE_OUT and phase != Phase.DONE:
		if e is InputEventMouseButton or e is InputEventKey:
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	elapsed += minf(delta, 0.05)

	# Smoothly ease displayed progress toward target_progress
	var ease_speed := 6.5 if phase != Phase.FADE_OUT else 12.0
	display_progress = lerpf(display_progress, target_progress, clampf(delta * ease_speed, 0.0, 1.0))
	if absf(target_progress - display_progress) < 0.002:
		display_progress = target_progress

	match phase:
		Phase.INIT:
			# Render at least one visible frame before kicking off threaded resource loading.
			if elapsed >= 0.04 and auto_transition:
				var err := ResourceLoader.load_threaded_request(TARGET_SCENE)
				if err == OK:
					status_text = "Loading cavern renderer & shaders..."
					target_progress = 0.14
					phase = Phase.LOAD_SCENE
				else:
					# Fallback if threaded request is unavailable
					_scene_packed = load(TARGET_SCENE)
					target_progress = 0.38
					phase = Phase.PREPARE_SIM

		Phase.LOAD_SCENE:
			var prog := []
			var st := ResourceLoader.load_threaded_get_status(TARGET_SCENE, prog)
			var frac := float(prog[0]) if prog.size() > 0 else 0.0
			target_progress = maxf(target_progress, 0.14 + frac * 0.26)
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				_scene_packed = ResourceLoader.load_threaded_get(TARGET_SCENE) as PackedScene
				target_progress = 0.42
				phase = Phase.PREPARE_SIM
			elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_scene_packed = load(TARGET_SCENE)
				target_progress = 0.42
				phase = Phase.PREPARE_SIM

		Phase.PREPARE_SIM:
			if launch_mode == "continue":
				status_text = "Restoring colony state & Glimmers..."
			else:
				status_text = "Carving asteroid cavern & mineral veins..."
			target_progress = 0.52
			_start_sim_worker()
			phase = Phase.WAIT_SIM_THREAD

		Phase.WAIT_SIM_THREAD:
			# Gently creep bar while the worker thread builds the cavern or parses the save
			target_progress = minf(0.76, target_progress + delta * 0.18)
			var done := false
			_worker_mutex.lock()
			done = _worker_done
			_worker_mutex.unlock()
			if done:
				if _worker_thread != null and _worker_thread.is_started():
					_worker_thread.wait_to_finish()
					_worker_thread = null
				status_text = "Sculpting geology & waking Glimmers..."
				target_progress = 0.86
				phase = Phase.INSTANTIATE_MAIN

		Phase.INSTANTIATE_MAIN:
			# Wait until the status label has had one frame to paint at ~82%+
			if display_progress >= 0.72:
				_hand_off_to_main()
				target_progress = 1.0
				settle_frames = 0
				phase = Phase.SETTLE_MAIN

		Phase.SETTLE_MAIN:
			settle_frames += 1
			if settle_frames >= 2:
				status_text = "Entering cavern..."
				phase = Phase.FADE_OUT

		Phase.FADE_OUT:
			fade_alpha = maxf(0.0, fade_alpha - delta / 0.28)
			if fade_alpha <= 0.001:
				phase = Phase.DONE
				queue_free()

	if _view != null:
		_view.queue_redraw()


func _start_sim_worker() -> void:
	_worker_mutex.lock()
	_worker_done = false
	_worker_sim = null
	_worker_load_res = {}
	_worker_mutex.unlock()

	var mode := launch_mode
	var path := launch_save_path
	var seed_val := launch_world_seed

	_worker_thread = Thread.new()
	var err := _worker_thread.start(func() -> void:
		var built_sim = null
		var res := {}
		if mode == "continue":
			built_sim = Sim.new()
			res = SaveMgr.load_colony(built_sim, path)
		else:
			var s := seed_val if seed_val >= 0 else Sim.generate_random_world_seed()
			built_sim = Sim.new(s)
		_worker_mutex.lock()
		_worker_sim = built_sim
		_worker_load_res = res
		_worker_done = true
		_worker_mutex.unlock()
	)
	if err != OK:
		# Synchronous fallback if threads are disabled on platform
		if mode == "continue":
			_worker_sim = Sim.new()
			_worker_load_res = SaveMgr.load_colony(_worker_sim, path)
		else:
			var s := seed_val if seed_val >= 0 else Sim.generate_random_world_seed()
			_worker_sim = Sim.new(s)
		_worker_done = true


func _hand_off_to_main() -> void:
	SaveMgr.set_preloaded_launch(launch_mode, launch_save_path, _worker_sim, _worker_load_res)
	if _scene_packed == null:
		_scene_packed = load(TARGET_SCENE)
	var main_node := _scene_packed.instantiate()
	var tree := get_tree()
	if tree != null:
		tree.root.add_child(main_node)
		tree.current_scene = main_node


class _LoadingView extends "res://art.gd":
	const WHITE = 0xf2f4ef
	const GOLD = 0xffc35c
	const GRAY = 0xa1b5c8
	const MINT = 0x68e2c5
	const INK = 0x0d1625
	const PANEL = 0x132033
	const LINE = 0x35475f

	var screen
	var font := SystemFont.new()
	var bold := SystemFont.new()
	var spores: Array = []

	func _ready() -> void:
		font.font_names = PackedStringArray(["Segoe UI", "DejaVu Sans", "Arial"])
		bold.font_names = font.font_names
		bold.font_weight = 700
		var rng := RandomNumberGenerator.new()
		rng.seed = 202604
		for i in 34:
			spores.append({
				"x": rng.randf_range(60.0, 1380.0),
				"y": rng.randf_range(40.0, 860.0),
				"r": rng.randf_range(1.6, 4.2),
				"speed": rng.randf_range(10.0, 28.0),
				"sway": rng.randf_range(8.0, 26.0),
				"phase": rng.randf_range(0.0, TAU),
				"warm": rng.randf() < 0.28,
			})

	func _label(x: float, y: float, s: String, size: int = 16, c = WHITE, strong: bool = false, center: bool = false, alpha: float = 1.0) -> void:
		var f = bold if strong else font
		var col: Color = ink(c)
		col.a *= alpha
		var width = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x if center else 0.0
		draw_string(f, Vector2(roundf(x - width / 2.0), y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

	func _box(r: Rect2, fill, stroke, radius: int = 12, border: int = 1, alpha: float = 1.0) -> void:
		var style := StyleBoxFlat.new()
		var fc: Color = ink(fill)
		fc.a *= alpha
		var sc: Color = ink(stroke)
		sc.a *= alpha
		style.bg_color = fc
		style.set_corner_radius_all(radius)
		style.border_color = sc
		style.set_border_width_all(border)
		draw_style_box(style, r)

	func _draw() -> void:
		if screen == null:
			return
		var a: float = screen.fade_alpha
		if a <= 0.001:
			return
		var t: float = screen.elapsed
		var W := 1440.0
		var H := 900.0
		var cx := W * 0.5
		var cy := H * 0.5

		# Deep asteroid cavern backdrop
		b(0, 0, W, H, Color(0.028, 0.046, 0.080, a))
		# Soft radial cavern glow centered behind the crystal emblem
		glow(cx, cy - 60.0, 380.0, 0x1e7e86, 0.22 * a)
		glow(cx, cy - 110.0, 175.0, 0x38e5c5, (0.18 + 0.06 * sin(t * 2.4)) * a)
		glow(cx + 220.0, cy + 160.0, 210.0, 0xffbe4d, 0.08 * a)

		# Subtle cavern rock framing at top & bottom corners
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, 0), Vector2(340, 0), Vector2(210, 82), Vector2(95, 132), Vector2(0, 185)
		]), Color(0.016, 0.027, 0.048, 0.85 * a))
		draw_colored_polygon(PackedVector2Array([
			Vector2(W, 0), Vector2(W - 360, 0), Vector2(W - 220, 74), Vector2(W - 90, 128), Vector2(W, 190)
		]), Color(0.016, 0.027, 0.048, 0.85 * a))
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, H), Vector2(0, H - 150), Vector2(180, H - 84), Vector2(410, H - 42), Vector2(560, H)
		]), Color(0.014, 0.024, 0.044, 0.90 * a))
		draw_colored_polygon(PackedVector2Array([
			Vector2(W, H), Vector2(W, H - 165), Vector2(W - 190, H - 92), Vector2(W - 430, H - 46), Vector2(W - 580, H)
		]), Color(0.014, 0.024, 0.044, 0.90 * a))

		# Drifting bioluminescent cavern spores
		for sp in spores:
			var sy := fposmod(sp.y - t * sp.speed, H + 40.0) - 20.0
			var sx: float = sp.x + sin(t * 1.1 + sp.phase) * sp.sway
			var pulse := 0.55 + 0.45 * sin(t * 2.6 + sp.phase)
			var col := Color(1.0, 0.82, 0.42, 0.34 * pulse * a) if sp.warm else Color(0.41, 0.90, 0.78, 0.36 * pulse * a)
			draw_circle(Vector2(sx, sy), sp.r * 2.1, Color(col.r, col.g, col.b, col.a * 0.25))
			draw_circle(Vector2(sx, sy), sp.r, col)

		# Central loading card
		var card := Rect2(cx - 330.0, cy - 195.0, 660.0, 390.0)
		_box(card, Color(0.055, 0.095, 0.155, 0.92), LINE, 18, 2, a)

		# Animated crystal cluster emblem
		var emblem_y := cy - 105.0
		var breathe := 1.0 + 0.07 * sin(t * 3.0)
		glow(cx, emblem_y, 74.0 * breathe, 0x2cffbd, 0.28 * a)
		if a > 0.2:
			var old_mod := modulate
			modulate.a = a
			gem(cx - 24.0, emblem_y + 12.0, 14.0, 0x288f94, 0x50d4ba, 0xc1fff1)
			gem(cx + 24.0, emblem_y + 10.0, 12.0, 0x288f94, 0x50d4ba, 0xc1fff1)
			gem(cx, emblem_y, 23.0, 0x208689, 0x59e4c2, 0xc1fff1)
			modulate = old_mod

		# Subtle orbiting light motes around the crystal
		for k in 3:
			var ang := t * 1.9 + float(k) * (TAU / 3.0)
			var ox := cx + cos(ang) * 44.0
			var oy := emblem_y + sin(ang) * 16.0
			var mote_col := Color(0.75, 1.0, 0.94, 0.75 * a) if k != 1 else Color(1.0, 0.85, 0.45, 0.75 * a)
			draw_circle(Vector2(ox, oy), 2.8, mote_col)

		# Title & mode header
		_label(cx - 56.0, cy - 26.0, "LUMEN", 34, WHITE, true, true, a)
		_label(cx + 62.0, cy - 26.0, "DEEP", 34, MINT, true, true, a)

		var is_continue: bool = screen.launch_mode == "continue"
		var mode_title := "LOADING SAVED COLONY" if is_continue else "GENERATING NEW COLONY"
		var mode_col = MINT if is_continue else GOLD
		_label(cx, cy + 8.0, mode_title, 14, mode_col, true, true, a)

		if is_continue and bool(screen.save_meta.get("valid", false)):
			var cyc: int = int(screen.save_meta.get("cycle", 1))
			var pop: int = int(screen.save_meta.get("population", 0))
			var noun := "Glimmer" if pop == 1 else "Glimmers"
			_label(cx, cy + 32.0, "Cycle %02d  ·  %d %s" % [cyc, pop, noun], 13, GRAY, false, true, a)

		# Progress bar track & glowing fill
		var bar_w := 520.0
		var bar_h := 16.0
		var bar_rect := Rect2(cx - bar_w * 0.5, cy + 56.0, bar_w, bar_h)
		_box(bar_rect, 0x0a1220, LINE, 8, 1, a)

		var frac: float = clampf(screen.display_progress, 0.02, 1.0)
		var fill_w := maxf(16.0, (bar_w - 4.0) * frac)
		var fill_rect := Rect2(bar_rect.position.x + 2.0, bar_rect.position.y + 2.0, fill_w, bar_h - 4.0)
		var fill_col = MINT if is_continue else GOLD
		_box(fill_rect, fill_col, fill_col, 6, 0, a)

		# Animated sheen highlight traveling along the filled bar
		var sheen_x := fill_rect.position.x + fposmod(t * 165.0, maxf(fill_w, 40.0))
		if sheen_x < fill_rect.end.x - 10.0:
			var sheen_rect := Rect2(sheen_x, fill_rect.position.y, minf(36.0, fill_rect.end.x - sheen_x), fill_rect.size.y)
			_box(sheen_rect, Color(1.0, 1.0, 1.0, 0.32), Color(1.0, 1.0, 1.0, 0.0), 5, 0, a)

		# Stage status + percentage readout
		var pct := int(roundf(frac * 100.0))
		_label(bar_rect.position.x, cy + 96.0, screen.status_text, 14, WHITE, false, false, a)
		_label(bar_rect.end.x - 38.0, cy + 96.0, "%3d%%" % pct, 14, mode_col, true, false, a)

		# Divider & helpful cavern tip
		b(bar_rect.position.x, cy + 122.0, bar_w, 1.0, Color(0.21, 0.28, 0.37, 0.65 * a))
		_label(cx, cy + 154.0, screen.tip_text, 13, GRAY, false, true, a * 0.92)
