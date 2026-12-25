extends Node2D

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")
const SettingsMgr = preload("res://settings_manager.gd")
const BackdropScript = preload("res://scenes/world/cavern_backdrop.gd")
const SettingsOverlayScript = preload("res://scenes/ui/settings_overlay.gd")
const TilesetRes = preload("res://assets/tilesets/cavern_tileset.tres")
const GlimmerFrames = preload("res://assets/sprites/glimmer_frames.tres")
const NestFrames = preload("res://assets/sprites/nest_frames.tres")
const SunberryFrames = preload("res://assets/sprites/plants/sunberry_frames.tres")
const ReedFrames = preload("res://assets/sprites/plants/reed_frames.tres")

const T: int = 24
const STAGE_SCALE: float = 2.0
const STAGE_W: int = 30
const STAGE_H: int = 19

var save_path: String = Sim.SAVE_PATH
var settings_mgr := SettingsMgr.new()
var save_info: Dictionary = {}
var confirm_new_open: bool = false
var auto_change_scene: bool = true
var last_launch_mode: String = ""

var stage: Node2D
var backdrop: Node2D
var terrain_layer: TileMapLayer
var mineral_layer: _MenuMinerals
var ui_layer: _MenuUI
var settings_overlay: Node2D
var click_sound: AudioStreamWAV
var click_player: AudioStreamPlayer

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	settings_mgr.load_all()
	_setup_audio()
	_build_diorama()
	_build_ui()
	refresh_save_info()

func _setup_audio() -> void:
	click_sound = AudioStreamWAV.new()
	click_sound.format = AudioStreamWAV.FORMAT_16_BITS
	click_sound.mix_rate = 22050
	var bytes := PackedByteArray()
	bytes.resize(6400)
	for i in 3200:
		var t := i / 22050.0
		var wave := sin(TAU * 430.0 * t) + 0.25 * sin(TAU * 645.0 * t)
		bytes.encode_s16(i * 2, int(wave * 3200.0 * exp(-t * 28.0) * minf(1.0, t * 300.0)))
	click_sound.data = bytes
	click_player = AudioStreamPlayer.new()
	click_player.stream = click_sound
	add_child(click_player)

func play_ui_click() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if settings_mgr.muted or settings_mgr.master_volume <= 0.001 or settings_mgr.sfx_volume <= 0.001:
		return
	click_player.volume_db = settings_mgr.sfx_volume_db()
	click_player.play()

func refresh_save_info() -> void:
	save_info = SaveMgr.inspect_save(save_path)
	if ui_layer != null:
		ui_layer.queue_redraw()

func _make_light_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	return tex

func _build_diorama() -> void:
	# Lightweight static asteroid interior pocket — no simulation instance is created or ticked.
	stage = Node2D.new()
	stage.name = "DioramaStage"
	stage.scale = Vector2(STAGE_SCALE, STAGE_SCALE)
	add_child(stage)

	var cells: Dictionary = {}
	var air: Dictionary = {}
	for y in STAGE_H:
		for x in STAGE_W:
			var p := Vector2i(x, y)
			var is_open := false
			# Enclosed arched asteroid chamber on the right/center, rocky framing all around
			if y >= 5 and y <= 14 and x >= 3 and x <= 27:
				is_open = true
				# Natural arched ceiling
				if y == 5 and (x < 9 or x > 22):
					is_open = false
				elif y == 6 and (x < 6 or x > 25):
					is_open = false
				elif y == 7 and (x < 4 or x > 26):
					is_open = false
				# Stepped rock ledges on left & right walls
				if x <= 4 and y >= 12:
					is_open = false
				if x >= 26 and y >= 11:
					is_open = false
				if x == 25 and y == 14:
					is_open = false
			if is_open:
				air[p] = 0.95
			else:
				# Deterministic stone + dirt clusters matching foreground geology
				var is_dirt: bool = ((x * 37 + y * 17) % 13 < 2) or (y == 15 and x in [12, 13, 14, 18, 19, 20, 22]) or (x == 26 and y in [9, 10])
				cells[p] = Sim.DIRT if is_dirt else Sim.ROCK

	# Reuse the exact asteroid stone & dirt back-wall renderer + contact shadows
	backdrop = BackdropScript.new()
	backdrop.name = "Backdrop"
	stage.add_child(backdrop)
	var mock_world := _MenuMockWorld.new(cells)
	backdrop.sync_world(mock_world)

	# Foreground terrain tiles (rock, dirt, grass-covered soil)
	terrain_layer = TileMapLayer.new()
	terrain_layer.name = "TerrainLayer"
	terrain_layer.tile_set = TilesetRes
	var ts_scale: float = 24.0 / maxf(1.0, float(TilesetRes.tile_size.x))
	terrain_layer.scale = Vector2(ts_scale, ts_scale)
	terrain_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	stage.add_child(terrain_layer)

	for p in cells:
		var kind: int = cells[p]
		var above: Vector2i = p + Vector2i.UP
		var atlas := Vector2i(0, 0)
		if kind == Sim.ROCK:
			atlas = Vector2i(5, 0) if air.has(above) else Vector2i(0, 0)
		elif kind == Sim.DIRT:
			atlas = Vector2i(2, 1) if air.has(above) else Vector2i(1, 0)
		terrain_layer.set_cell(p, 0, atlas)
		if air.has(above) and not cells.has(above):
			var variant: int = posmod(above.x * 7 + above.y * 13, 3)
			terrain_layer.set_cell(above, 0, Vector2i(3 + variant, 1))

	# Glowing mineral crystal clusters embedded in the chamber walls
	mineral_layer = _MenuMinerals.new()
	mineral_layer.name = "GlowingMinerals"
	stage.add_child(mineral_layer)

	var light_tex := _make_light_texture()
	# Subtle mineral glows on the left and right rock alcoves
	for m in [
		{"pos": Vector2(4.5 * T, 11.2 * T), "col": Color(0.32, 0.92, 0.78), "energy": 0.45, "scale": 0.85},
		{"pos": Vector2(25.3 * T, 10.5 * T), "col": Color(1.0, 0.78, 0.36), "energy": 0.50, "scale": 0.95},
		{"pos": Vector2(15.2 * T, 5.8 * T), "col": Color(0.38, 0.88, 0.82), "energy": 0.32, "scale": 0.80},
	]:
		var pl := PointLight2D.new()
		pl.position = m.pos
		pl.color = m.col
		pl.energy = m.energy
		pl.texture = light_tex
		pl.texture_scale = m.scale
		stage.add_child(pl)

	# Native vegetation rooted on the chamber floor (y = 14)
	_add_plant(SunberryFrames, "ripe", Vector2(14.5 * T, 14.0 * T + 21.0), 0.25)
	_add_plant(ReedFrames, "ripe", Vector2(16.0 * T, 14.0 * T + 21.0), 0.25)
	_add_plant(ReedFrames, "ripe", Vector2(22.4 * T, 14.0 * T + 21.0), 0.25)
	_add_plant(SunberryFrames, "ripe", Vector2(23.8 * T, 14.0 * T + 21.0), 0.25)

	# Simple Nest on the right-center floor (tiles 18..20, y = 14)
	var nest := AnimatedSprite2D.new()
	nest.sprite_frames = NestFrames
	nest.animation = "on"
	nest.play("on")
	nest.position = Vector2(19.2 * T, 14.0 * T + 12.0)
	nest.scale = Vector2(0.25, 0.25)
	nest.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	stage.add_child(nest)

	# Warm nest campfire-like local illumination on the asteroid back wall
	var nest_light := PointLight2D.new()
	nest_light.position = Vector2(19.2 * T, 13.6 * T)
	nest_light.color = Color(1.0, 0.85, 0.50)
	nest_light.energy = 0.65
	nest_light.texture = light_tex
	nest_light.texture_scale = 1.45
	stage.add_child(nest_light)

	# Three Glimmers resting peacefully near their nest (Pip, Mica, Sol)
	var coats := [Color(0.95, 1.0, 0.98), Color(0.84, 0.96, 1.0), Color(1.0, 0.94, 0.82)]
	var glimmers := [
		{"pos": Vector2(18.6 * T, 14.0 * T + 8.0), "anim": "sleep", "flip": false, "coat": coats[0]},
		{"pos": Vector2(19.8 * T, 14.0 * T + 8.0), "anim": "sleep", "flip": true, "coat": coats[1]},
		{"pos": Vector2(17.1 * T, 14.0 * T + 11.0), "anim": "idle", "flip": false, "coat": coats[2]},
	]
	for g in glimmers:
		var sp := AnimatedSprite2D.new()
		sp.sprite_frames = GlimmerFrames
		sp.animation = g.anim
		sp.play(g.anim)
		sp.position = g.pos
		sp.scale = Vector2(0.25, 0.25)
		sp.flip_h = g.flip
		sp.modulate = g.coat
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		stage.add_child(sp)

func _add_plant(frames: SpriteFrames, anim: String, pos: Vector2, sc: float) -> void:
	var sp := AnimatedSprite2D.new()
	sp.sprite_frames = frames
	sp.animation = anim
	sp.play(anim)
	sp.position = pos
	sp.offset = Vector2(0.0, -48.0)
	sp.scale = Vector2(sc, sc)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	stage.add_child(sp)

func _build_ui() -> void:
	ui_layer = _MenuUI.new()
	ui_layer.name = "MenuUI"
	ui_layer.menu = self
	ui_layer.z_index = 20
	add_child(ui_layer)

	settings_overlay = SettingsOverlayScript.new()
	settings_overlay.name = "SettingsOverlay"
	settings_overlay.z_index = 40
	settings_overlay.play_click.connect(play_ui_click)
	settings_overlay.closed.connect(_on_settings_closed)
	add_child(settings_overlay)

func _on_settings_closed() -> void:
	ui_layer.queue_redraw()

func can_continue() -> bool:
	return bool(save_info.get("valid", false))

func trigger_action(id: String) -> void:
	play_ui_click()
	match id:
		"continue":
			if not can_continue():
				return
			_launch_game("continue")
		"new_game":
			if can_continue():
				confirm_new_open = true
				ui_layer.queue_redraw()
			else:
				_launch_game("new")
		"confirm_new_yes":
			confirm_new_open = false
			_launch_game("new")
		"confirm_new_cancel":
			confirm_new_open = false
			ui_layer.queue_redraw()
		"settings":
			confirm_new_open = false
			settings_overlay.open(settings_mgr)
			ui_layer.queue_redraw()
		"exit":
			if auto_change_scene:
				get_tree().quit()

func _launch_game(mode: String) -> void:
	last_launch_mode = mode
	SaveMgr.set_pending_launch(mode, save_path)
	if auto_change_scene and get_tree() != null:
		get_tree().change_scene_to_file("res://main.tscn")

func _input(e: InputEvent) -> void:
	if settings_overlay != null and settings_overlay.active:
		if settings_overlay.handle_input(e):
			get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE and confirm_new_open:
			trigger_action("confirm_new_cancel")
			return
	if e is InputEventMouseMotion:
		ui_layer.queue_redraw()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		var hit: String = ui_layer.target(e.position)
		if hit != "":
			trigger_action(hit)


class _MenuMockWorld extends RefCounted:
	var cells: Dictionary
	func _init(c: Dictionary) -> void:
		cells = c


class _MenuMinerals extends "res://art.gd":
	func _draw() -> void:
		# Glowing cyan/mint and warm amber mineral clusters embedded in chamber rock
		glow(4.5 * 24, 11.2 * 24, 28, 0x38e5c5, 0.32)
		gem(4.3 * 24, 11.4 * 24, 7, 0x1b7c84, 0x48d6ba, 0xc7fff2)
		gem(4.8 * 24, 11.5 * 24, 5, 0x1b7c84, 0x48d6ba, 0xc7fff2)

		glow(25.3 * 24, 10.5 * 24, 32, 0xffbe4d, 0.36)
		gem(25.1 * 24, 10.8 * 24, 8, 0xb85e22, 0xf7a832, 0xfff0a3)
		gem(25.6 * 24, 10.6 * 24, 5, 0xb85e22, 0xf7a832, 0xfff0a3)

		glow(15.2 * 24, 5.8 * 24, 24, 0x4adcc8, 0.25)
		gem(15.0 * 24, 5.9 * 24, 5, 0x1b7c84, 0x48d6ba, 0xc7fff2)
		gem(15.5 * 24, 5.8 * 24, 4, 0x1b7c84, 0x48d6ba, 0xc7fff2)


class _MenuUI extends "res://art.gd":
	const WHITE = 0xf2f4ef
	const GOLD = 0xffc35c
	const GRAY = 0xa1b5c8
	const MINT = 0x68e2c5
	const RED = 0xff8975
	const INK = 0x0d1625
	const PANEL = 0x132033
	const LINE = 0x35475f

	var menu
	var buttons: Dictionary = {}
	var font := SystemFont.new()
	var bold := SystemFont.new()
	var mouse := Vector2(-1, -1)

	func _ready() -> void:
		font.font_names = PackedStringArray(["Segoe UI", "DejaVu Sans", "Arial"])
		bold.font_names = font.font_names
		bold.font_weight = 700

	func _label(x: float, y: float, s: String, size: int = 16, c = WHITE, strong: bool = false, center: bool = false) -> void:
		var f = bold if strong else font
		var width = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x if center else 0.0
		draw_string(f, Vector2(roundf(x - width / 2.0), y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink(c))

	func _box(r: Rect2, fill = INK, stroke = LINE, radius: int = 10, border: int = 1) -> void:
		var style := StyleBoxFlat.new()
		style.bg_color = ink(fill)
		style.set_corner_radius_all(radius)
		style.border_color = ink(stroke)
		style.set_border_width_all(border)
		draw_style_box(style, r)

	func _button(id: String, r: Rect2, title: String, primary: bool = false, disabled: bool = false, subtitle: String = "") -> void:
		if not disabled:
			buttons[id] = r
		var hot: bool = (not disabled) and r.has_point(mouse)
		var fill = 0x121c2b if disabled else (GOLD if primary else (0x30445d if hot else 0x1c2b40))
		var stroke = 0x243245 if disabled else (GOLD if (primary or hot) else LINE)
		var title_col = 0x5d7087 if disabled else (INK if primary else WHITE)
		var sub_col = 0x4c5d72 if disabled else (0x263549 if primary else MINT)
		_box(r, fill, stroke, 10, 2 if (primary or hot) else 1)
		if subtitle == "":
			_label(r.get_center().x, r.get_center().y + 7.0, title, 19, title_col, true, true)
		else:
			_label(r.get_center().x, r.position.y + 30.0, title, 20, title_col, true, true)
			_label(r.get_center().x, r.position.y + 54.0, subtitle, 13, sub_col, true, true)

	func target(p: Vector2) -> String:
		for key in buttons:
			if buttons[key].has_point(p):
				return key
		return ""

	func _draw() -> void:
		if menu == null:
			return
		buttons.clear()
		var settings_open: bool = menu.settings_overlay != null and menu.settings_overlay.active
		mouse = Vector2(-1, -1) if settings_open else get_global_mouse_position()

		# Soft left-side vignette so title & menu card stay crisp against the asteroid wall
		b(0, 0, 560, 900, Color(0.025, 0.042, 0.072, 0.52))

		# Hero Title Emblem + LUMEN DEEP
		glow(150, 152, 62, 0x2cffbd, 0.24)
		gem(132, 166, 13, 0x288f94, 0x50d4ba, 0xc1fff1)
		gem(171, 164, 11, 0x288f94, 0x50d4ba, 0xc1fff1)
		gem(152, 156, 20, 0x208689, 0x59e4c2, 0xc1fff1)

		# Subtle drop shadow for crisp title legibility
		_label(208, 168, "LUMEN", 50, INK, true)
		_label(392, 168, "DEEP", 50, INK, true)
		_label(206, 165, "LUMEN", 50, WHITE, true)
		_label(390, 165, "DEEP", 50, MINT, true)
		_label(208, 196, "HABITABLE POCKET  ·  ASTEROID INTERIOR", 13, GRAY, true)

		# Main Menu card
		var card := Rect2(104, 244, 412, 390)
		_box(card, Color(0.055, 0.095, 0.155, 0.94), LINE, 16, 2)

		var has_save: bool = menu.can_continue()
		var cont_sub := "No saved colony"
		if has_save:
			var cyc: int = int(menu.save_info.get("cycle", 1))
			var pop: int = int(menu.save_info.get("population", 0))
			var noun := "Glimmer" if pop == 1 else "Glimmers"
			cont_sub = "Cycle %02d  ·  %d %s" % [cyc, pop, noun]
			if bool(menu.save_info.get("used_backup", false)):
				cont_sub += "  ·  Backup ready"

		_button("continue", Rect2(134, 276, 352, 72), "Continue", has_save, not has_save, cont_sub)
		_button("new_game", Rect2(134, 366, 352, 56), "New Game", not has_save, false)
		_button("settings", Rect2(134, 440, 352, 56), "Settings", false, false)
		_button("exit", Rect2(134, 514, 352, 56), "Exit", false, false)

		_label(310, 608, "Single-save colony  ·  Auto-saves each cycle & on exit", 12, GRAY, false, true)

		# Overwrite confirmation dialog
		if menu.confirm_new_open:
			buttons.clear()
			b(0, 0, 1440, 900, Color(0.01, 0.03, 0.07, 0.78))
			var dlg := Rect2(416, 266, 608, 344)
			_box(dlg, PANEL, GOLD, 18, 2)
			_label(720, 326, "Start a New Game?", 30, GOLD, true, true)
			var cyc2: int = int(menu.save_info.get("cycle", 1))
			var pop2: int = int(menu.save_info.get("population", 0))
			var noun2 := "Glimmer" if pop2 == 1 else "Glimmers"
			_label(720, 374, "Existing save: Cycle %02d  ·  %d %s" % [cyc2, pop2, noun2], 17, WHITE, true, true)
			_label(720, 412, "Starting a new colony will overwrite your saved colony.", 16, RED, true, true)
			_label(720, 440, "All existing progress will be permanently lost.", 15, GRAY, false, true)
			_button("confirm_new_cancel", Rect2(464, 512, 236, 52), "Cancel", false, false)
			_button("confirm_new_yes", Rect2(724, 512, 252, 52), "Replace Save", true, false)
