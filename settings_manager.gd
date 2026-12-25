extends RefCounted

const Sim = preload("res://colony.gd")

const SETTINGS_PATH = "user://settings.cfg"
const KEYBINDS_PATH = "user://keybinds.cfg"
const HOTBAR_PATH = "user://hotbar.cfg"

const DEFAULT_MASTER_VOLUME: float = 1.0
const DEFAULT_SFX_VOLUME: float = 0.85
const DEFAULT_FULLSCREEN: bool = false
const DEFAULT_MUTED: bool = false

const BIND_ORDER = [
	"research", "population", "pause",
	"air", "center", "mute"
]
const BIND_LABELS = {
	"research": "Research",
	"population": "Population",
	"pause": "Pause / Resume",
	"air": "Air overlay",
	"center": "Recenter",
	"mute": "Mute sound"
}
const DEFAULT_BINDS = {
	"research": KEY_R,
	"population": KEY_P,
	"pause": KEY_SPACE,
	"air": KEY_O,
	"center": KEY_HOME,
	"mute": KEY_M
}
const DEFAULT_HOTBAR = {
	1: Sim.HARVEST,
	2: Sim.DIG,
	3: Sim.NEST,
	4: Sim.LADDER,
	5: Sim.FLOOR,
	9: Sim.CANCEL
}

var settings_path: String = SETTINGS_PATH
var keybinds_path: String = KEYBINDS_PATH
var hotbar_path: String = HOTBAR_PATH
var persist: bool = true

var master_volume: float = DEFAULT_MASTER_VOLUME
var sfx_volume: float = DEFAULT_SFX_VOLUME
var fullscreen: bool = DEFAULT_FULLSCREEN
var muted: bool = DEFAULT_MUTED
var keybinds: Dictionary = DEFAULT_BINDS.duplicate()
var hotbar: Dictionary = DEFAULT_HOTBAR.duplicate()

func load_all() -> void:
	load_settings()
	load_keybinds()
	load_hotbar()
	apply_audio()
	apply_display()

func load_settings(path: String = "") -> void:
	master_volume = DEFAULT_MASTER_VOLUME
	sfx_volume = DEFAULT_SFX_VOLUME
	fullscreen = DEFAULT_FULLSCREEN
	muted = DEFAULT_MUTED
	var target: String = path if path != "" else settings_path
	var cfg := ConfigFile.new()
	if cfg.load(target) != OK:
		return
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", DEFAULT_MASTER_VOLUME)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", DEFAULT_SFX_VOLUME)), 0.0, 1.0)
	muted = bool(cfg.get_value("audio", "muted", DEFAULT_MUTED))
	fullscreen = bool(cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN))

func save_settings(path: String = "") -> bool:
	if path == "" and not persist:
		return true
	var target: String = path if path != "" else settings_path
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("display", "fullscreen", fullscreen)
	return cfg.save(target) == OK

func set_master_volume(v: float, save_to_disk: bool = true) -> void:
	master_volume = clampf(snappedf(v, 0.05), 0.0, 1.0)
	apply_audio()
	if save_to_disk:
		save_settings()

func set_sfx_volume(v: float, save_to_disk: bool = true) -> void:
	sfx_volume = clampf(snappedf(v, 0.05), 0.0, 1.0)
	apply_audio()
	if save_to_disk:
		save_settings()

func set_muted(on: bool, save_to_disk: bool = true) -> void:
	muted = on
	apply_audio()
	if save_to_disk:
		save_settings()

func set_fullscreen(on: bool, save_to_disk: bool = true) -> void:
	fullscreen = on
	apply_display()
	if save_to_disk:
		save_settings()

func apply_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx < 0:
		return
	var effective_mute := muted or master_volume <= 0.001
	AudioServer.set_bus_mute(bus_idx, effective_mute)
	if not effective_mute:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(master_volume))

func sfx_volume_db() -> float:
	if muted or sfx_volume <= 0.001:
		return -80.0
	return linear_to_db(sfx_volume)

func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)

func load_keybinds(path: String = "") -> void:
	keybinds = DEFAULT_BINDS.duplicate()
	var target: String = path if path != "" else keybinds_path
	var cfg := ConfigFile.new()
	if cfg.load(target) != OK:
		return
	for id in BIND_ORDER:
		if cfg.has_section_key("keys", id):
			keybinds[id] = int(cfg.get_value("keys", id, DEFAULT_BINDS[id]))

func save_keybinds(path: String = "") -> bool:
	if path == "" and not persist:
		return true
	var target: String = path if path != "" else keybinds_path
	var cfg := ConfigFile.new()
	for id in BIND_ORDER:
		cfg.set_value("keys", id, int(keybinds.get(id, 0)))
	return cfg.save(target) == OK

func bind_key(action_id: String, keycode: int, save_to_disk: bool = true) -> String:
	if not BIND_LABELS.has(action_id):
		return ""
	var cleared_name := ""
	for other in BIND_ORDER:
		if other != action_id and int(keybinds.get(other, 0)) == keycode:
			keybinds[other] = 0
			cleared_name = BIND_LABELS[other]
	keybinds[action_id] = keycode
	if save_to_disk:
		save_keybinds()
	if cleared_name != "":
		return "Bound %s to %s (cleared %s)" % [BIND_LABELS[action_id], key_label(keycode), cleared_name]
	return "Bound %s to %s" % [BIND_LABELS[action_id], key_label(keycode)]

func load_hotbar(path: String = "") -> void:
	hotbar = DEFAULT_HOTBAR.duplicate()
	var target: String = path if path != "" else hotbar_path
	var cfg := ConfigFile.new()
	if cfg.load(target) != OK:
		return
	hotbar.clear()
	for slot in range(10):
		if cfg.has_section_key("slots", str(slot)):
			var tid := int(cfg.get_value("slots", str(slot), -1))
			if tid >= 0:
				hotbar[slot] = tid

func save_hotbar(path: String = "") -> bool:
	if path == "" and not persist:
		return true
	var target: String = path if path != "" else hotbar_path
	var cfg := ConfigFile.new()
	for slot in hotbar:
		cfg.set_value("slots", str(slot), int(hotbar[slot]))
	return cfg.save(target) == OK

func reset_all(save_to_disk: bool = true) -> void:
	master_volume = DEFAULT_MASTER_VOLUME
	sfx_volume = DEFAULT_SFX_VOLUME
	fullscreen = DEFAULT_FULLSCREEN
	muted = DEFAULT_MUTED
	keybinds = DEFAULT_BINDS.duplicate()
	hotbar = DEFAULT_HOTBAR.duplicate()
	apply_audio()
	apply_display()
	if save_to_disk:
		save_settings()
		save_keybinds()
		save_hotbar()

static func key_label(keycode: int) -> String:
	if keycode <= 0:
		return "--"
	if keycode == KEY_SPACE:
		return "Space"
	var s := OS.get_keycode_string(keycode)
	return s if s != "" else str(keycode)
