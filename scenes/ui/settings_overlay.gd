extends "res://art.gd"

const SettingsMgr = preload("res://settings_manager.gd")

const WHITE = 0xf2f4ef
const GOLD = 0xffc35c
const GRAY = 0xa1b5c8
const MINT = 0x68e2c5
const INK = 0x0d1625
const PANEL = 0x132033
const LINE = 0x35475f

var settings: SettingsMgr
var active: bool = false
var rebinding: String = ""
var dragging_slider: String = ""
var buttons: Dictionary = {}
var sliders: Dictionary = {}
var status_text: String = ""
var status_timer: float = 0.0

var font := SystemFont.new()
var bold := SystemFont.new()
var mouse := Vector2(-1, -1)

signal closed()
signal changed()
signal play_click()

func _ready() -> void:
	font.font_names = PackedStringArray(["Segoe UI", "DejaVu Sans", "Arial"])
	bold.font_names = font.font_names
	bold.font_weight = 700
	light_mask = 0
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = mat
	visible = false

func open(mgr: SettingsMgr) -> void:
	settings = mgr
	active = true
	rebinding = ""
	dragging_slider = ""
	status_text = ""
	status_timer = 0.0
	visible = true
	queue_redraw()

func close() -> void:
	active = false
	rebinding = ""
	dragging_slider = ""
	visible = false
	closed.emit()

func _process(delta: float) -> void:
	if not active:
		return
	if status_timer > 0.0:
		status_timer = maxf(0.0, status_timer - delta)
		if status_timer == 0.0:
			status_text = ""
			queue_redraw()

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

func _button(id: String, r: Rect2, title: String = "", chosen: bool = false, size: int = 15) -> void:
	buttons[id] = r
	var hot: bool = r.has_point(mouse)
	var fill = (0xffdc85 if hot else GOLD) if chosen else (0x30445d if hot else 0x1c2b40)
	var stroke = (0xfff5d6 if hot else GOLD) if chosen else (GOLD if hot else LINE)
	_box(r, fill, stroke, 7, 2 if (chosen and hot) else 1)
	if title != "":
		_label(r.get_center().x, r.get_center().y + size * 0.35, title, size, INK if chosen else WHITE, true, true)

func _draw_slider(id: String, x: float, y: float, w: float, val: float, title: String) -> void:
	_label(x, y + 21, title, 16, WHITE, true)
	var pct_txt := "%d%%" % roundi(val * 100.0)
	_label(x + w - 4, y + 21, pct_txt, 15, GOLD, true, true)

	_button(id + "_dec", Rect2(x + 215, y, 32, 32), "−", false, 16)
	var track := Rect2(x + 255, y + 8, w - 335, 16)
	sliders[id] = track
	_box(track, INK, GOLD if (dragging_slider == id or track.has_point(mouse)) else LINE, 6)
	var fill_w: float = clampf(val, 0.0, 1.0) * (track.size.x - 4.0)
	if fill_w > 0.0:
		_box(Rect2(track.position.x + 2.0, track.position.y + 2.0, fill_w, track.size.y - 4.0), MINT, MINT, 4, 0)
	var knob_x: float = track.position.x + 2.0 + fill_w
	_box(Rect2(knob_x - 5.0, track.position.y - 3.0, 10.0, track.size.y + 6.0), GOLD, INK, 4, 1)
	_button(id + "_inc", Rect2(track.end.x + 8, y, 32, 32), "+", false, 16)

func _draw() -> void:
	if not active or settings == null:
		return
	buttons.clear()
	sliders.clear()
	mouse = get_global_mouse_position()

	# Backdrop dimmer
	b(0, 0, 1440, 900, Color(0.01, 0.03, 0.07, 0.78))

	# Main Settings panel
	var panel := Rect2(290, 98, 860, 704)
	_box(panel, PANEL, LINE, 18, 2)
	_label(332, 150, "Settings", 30, GOLD, true)
	_label(332, 178, "Audio, display and shortcuts persist independently of your colony save.", 14, GRAY)
	_button("back", Rect2(1004, 118, 106, 42), "Back", false, 15)

	# Audio & Display card
	_box(Rect2(330, 198, 780, 176), INK, LINE, 12)
	_label(352, 224, "AUDIO & DISPLAY", 13, MINT, true)
	_draw_slider("master", 352, 240, 728, settings.master_volume, "Master Volume")
	_draw_slider("sfx", 352, 286, 728, settings.sfx_volume, "Sound Effects Volume")

	_label(352, 353, "Fullscreen", 16, WHITE, true)
	_button("fullscreen", Rect2(567, 330, 146, 34), "Fullscreen: On" if settings.fullscreen else "Fullscreen: Off", settings.fullscreen, 14)
	_button("mute", Rect2(729, 330, 134, 34), "Muted" if settings.muted else "Sound: On", settings.muted, 14)

	# Keyboard Shortcuts card
	_box(Rect2(330, 392, 780, 320), INK, LINE, 12)
	_label(352, 418, "KEYBOARD SHORTCUTS", 13, MINT, true)
	_label(540, 418, "Click a key to rebind  •  Toolbar 1–9 / 0 assigned in-game", 13, GRAY)

	for idx in SettingsMgr.BIND_ORDER.size():
		var id: String = SettingsMgr.BIND_ORDER[idx]
		var col: int = idx / 3
		var row: int = idx % 3
		var bx: float = 352 + col * 372
		var by: float = 438 + row * 56
		_label(bx, by + 24, SettingsMgr.BIND_LABELS[id], 15, WHITE, true)
		var waiting: bool = (rebinding == id)
		var btn_text: String = "Press key..." if waiting else SettingsMgr.key_label(int(settings.keybinds.get(id, 0)))
		_button("bind/" + id, Rect2(bx + 186, by, 148, 36), btn_text, waiting, 14)

	_label(352, 632, "Right-click any toolbar button in-game (or hover + Ctrl+number) to assign 1–9 or 0.", 14, GRAY)
	_label(352, 656, "F5 saves manually  •  Esc opens Pause Menu or closes dialogs.", 14, GRAY)

	# Footer actions
	_button("reset", Rect2(330, 732, 210, 44), "Reset Settings", false, 15)
	_button("back_footer", Rect2(950, 732, 160, 44), "Back", true, 15)

	if status_text != "":
		_label(566, 760, status_text, 14, MINT, true)

func _set_status(msg: String) -> void:
	status_text = msg
	status_timer = 2.6
	queue_redraw()

func _apply_slider_from_x(id: String, mx: float) -> void:
	if not sliders.has(id) or settings == null:
		return
	var r: Rect2 = sliders[id]
	var ratio: float = clampf((mx - r.position.x) / maxf(1.0, r.size.x), 0.0, 1.0)
	if id == "master":
		settings.set_master_volume(ratio)
	elif id == "sfx":
		settings.set_sfx_volume(ratio)
	changed.emit()
	queue_redraw()

func trigger_action(id: String) -> String:
	if settings == null:
		return ""
	play_click.emit()
	if id == "back" or id == "back_footer":
		close()
		return "Closed settings"
	elif id == "master_dec":
		settings.set_master_volume(settings.master_volume - 0.1)
		changed.emit()
		_set_status("Master volume: %d%%" % roundi(settings.master_volume * 100.0))
	elif id == "master_inc":
		settings.set_master_volume(settings.master_volume + 0.1)
		changed.emit()
		_set_status("Master volume: %d%%" % roundi(settings.master_volume * 100.0))
	elif id == "sfx_dec":
		settings.set_sfx_volume(settings.sfx_volume - 0.1)
		changed.emit()
		_set_status("SFX volume: %d%%" % roundi(settings.sfx_volume * 100.0))
	elif id == "sfx_inc":
		settings.set_sfx_volume(settings.sfx_volume + 0.1)
		changed.emit()
		_set_status("SFX volume: %d%%" % roundi(settings.sfx_volume * 100.0))
	elif id == "fullscreen":
		settings.set_fullscreen(not settings.fullscreen)
		changed.emit()
		_set_status("Fullscreen enabled" if settings.fullscreen else "Windowed mode")
	elif id == "mute":
		settings.set_muted(not settings.muted)
		changed.emit()
		_set_status("Audio muted" if settings.muted else "Audio unmuted")
	elif id == "reset":
		rebinding = ""
		settings.reset_all()
		changed.emit()
		_set_status("Settings and shortcuts reset to defaults")
	elif id.begins_with("bind/"):
		rebinding = id.trim_prefix("bind/")
		queue_redraw()
	return status_text

func handle_input(e: InputEvent) -> bool:
	if not active:
		return false
	if e is InputEventKey and e.pressed and not e.echo:
		if rebinding != "":
			if e.keycode == KEY_ESCAPE:
				rebinding = ""
				queue_redraw()
			else:
				var msg := settings.bind_key(rebinding, e.keycode)
				rebinding = ""
				changed.emit()
				_set_status(msg)
			return true
		if e.keycode == KEY_ESCAPE:
			close()
			return true
		return true

	if e is InputEventMouseMotion:
		if dragging_slider != "":
			_apply_slider_from_x(dragging_slider, e.position.x)
			return true
		queue_redraw()
		return true

	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if not e.pressed:
				dragging_slider = ""
				return true
			var m: Vector2 = e.position
			for sid in sliders:
				if sliders[sid].grow(4.0).has_point(m):
					dragging_slider = sid
					_apply_slider_from_x(sid, m.x)
					return true
			for bid in buttons:
				if buttons[bid].has_point(m):
					trigger_action(bid)
					return true
		return true
	return false
