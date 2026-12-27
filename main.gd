extends Node2D

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")
const SettingsMgr = preload("res://settings_manager.gd")
const SettingsOverlayScript = preload("res://scenes/ui/settings_overlay.gd")
const CavernViewScene = preload("res://scenes/world/CavernView.tscn")
const Actors = preload("res://actors.gd")
const Hud = preload("res://hud.gd")
const CENTER = Vector2(720,450)
const START = Vector2(26.5,16.0)*24
const PAN_SPEED = 2000.0
const PAN_RAMP = 0.03
const SPEEDS = [0,1,2,4]
var sim = Sim.new()
var camera = START
var pan_velocity = Vector2.ZERO
var magnify = 2.0
var speed = 1
var previous_speed = 1
var tool = -1
var bar_tab = "actions"
var accumulator = 0.0
var drag = null
var selected_cell = null
var selected_index: int = 0
var selected_glimmer: String = ""
var test_mouse_pos = null

func pointer_pos() -> Vector2:
	return test_mouse_pos if test_mouse_pos != null else get_global_mouse_position()
var pan = false
var rmb_start = null
var rmb_moved = false
var last_revision = -1
var terrain: Node2D
var board = Node2D.new()
var actors = Actors.new()
var hud = Hud.new()
var settings_overlay: Node2D
var settings_mgr := SettingsMgr.new()
const SETTINGS_PATH = SettingsMgr.SETTINGS_PATH
const KEYBINDS_PATH = SettingsMgr.KEYBINDS_PATH
const HOTBAR_PATH = SettingsMgr.HOTBAR_PATH
var settings_path: String = SETTINGS_PATH
var keybinds_path: String = KEYBINDS_PATH
var hotbar_path: String = HOTBAR_PATH
var save_path: String = Sim.SAVE_PATH
var persist_prefs: bool = true
var auto_save_enabled: bool = true
var auto_change_scene: bool = true
var last_saved_cycle: int = 1
const BIND_ORDER = SettingsMgr.BIND_ORDER
const BIND_LABELS = SettingsMgr.BIND_LABELS
const DEFAULT_BINDS = SettingsMgr.DEFAULT_BINDS
const DEFAULT_HOTBAR = SettingsMgr.DEFAULT_HOTBAR
var keybinds = DEFAULT_BINDS.duplicate()
var hotbar = DEFAULT_HOTBAR.duplicate()
var rebinding = ""
var assigning_tool = -1
var modal = ""
var page = 0
var schedule_brush = Sim.SCHED_EAT
var painting_schedule = false
var message = ""
var timer = 0.0
var muted = false
var sounds = []
var voices = []
var voice = 0
var env_art_preview_mode: bool = false

func _ready():
	settings_mgr.settings_path = settings_path
	settings_mgr.keybinds_path = keybinds_path
	settings_mgr.hotbar_path = hotbar_path
	settings_mgr.persist = persist_prefs
	settings_mgr.load_all()
	_sync_from_settings()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(board)
	terrain = CavernViewScene.instantiate()
	terrain.z_index = -10
	board.add_child(terrain)
	actors.sim = sim
	actors.registry = sim.registry
	board.add_child(actors)
	hud.game = self
	add_child(hud)
	settings_overlay = SettingsOverlayScript.new()
	settings_overlay.name = "SettingsOverlay"
	settings_overlay.z_index = 40
	settings_overlay.play_click.connect(func(): sound(0))
	settings_overlay.changed.connect(_on_settings_changed)
	settings_overlay.closed.connect(_on_settings_closed)
	add_child(settings_overlay)
	for hz in [430,690,245,960]:
		var audio = AudioStreamWAV.new()
		audio.format = AudioStreamWAV.FORMAT_16_BITS
		audio.mix_rate = 22050
		var bytes = PackedByteArray()
		bytes.resize(6400)
		for i in 3200:
			var time = i/22050.0
			var wave = sin(TAU*hz*time)+0.25*sin(TAU*hz*1.5*time)
			bytes.encode_s16(i*2,int(wave*3600*exp(-time*28)*minf(1,time*300)))
		audio.data = bytes
		sounds.append(audio)
		var player = AudioStreamPlayer.new()
		add_child(player)
		voices.append(player)
	if get_tree() != null:
		get_tree().set_auto_accept_quit(false)
	_apply_pending_launch()
	refresh()

func _sync_from_settings() -> void:
	keybinds = settings_mgr.keybinds.duplicate()
	hotbar = settings_mgr.hotbar.duplicate()
	muted = settings_mgr.muted

func _on_settings_changed() -> void:
	_sync_from_settings()
	refresh()

func _on_settings_closed() -> void:
	_sync_from_settings()
	if modal == "settings":
		modal = "menu"
	refresh()

func _apply_pending_launch() -> void:
	var launch := SaveMgr.consume_pending_launch()
	var lpath: String = str(launch.get("save_path", ""))
	if lpath != "":
		save_path = lpath
	var mode: String = str(launch.get("mode", ""))
	if mode == "continue":
		var res := SaveMgr.load_colony(sim, save_path)
		if res.ok:
			reset_ui_state()
			accumulator = 0.0
			camera = Vector2(sim.home_pos.x + 0.5, sim.home_pos.y) * 24.0
			magnify = 2.0
			modal = ""
			speed = 0
			previous_speed = 1
			last_revision = -1
			last_saved_cycle = sim.current_cycle()
			actors.bursts.clear()
			actors.flashes.clear()
			if res.recovered_from_backup:
				notice("Recovered colony from backup   /   %s to resume" % key_label_for("pause"))
			else:
				notice("Outpost loaded   /   %s to resume" % key_label_for("pause"))
		else:
			last_saved_cycle = sim.current_cycle()
			notice("No valid saved colony found")
	elif mode == "new":
		last_saved_cycle = sim.current_cycle()
		speed = 1
		previous_speed = 1
		if auto_save_enabled:
			SaveMgr.save_colony(sim, save_path)
	else:
		last_saved_cycle = sim.current_cycle()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if auto_save_enabled:
			auto_save("")
		if get_tree() != null:
			get_tree().quit()

func auto_save(toast_msg: String = "") -> bool:
	if sim == null or sim.lost != "" or sim.crew.is_empty():
		return false
	var ok := SaveMgr.save_colony(sim, save_path)
	if ok and toast_msg != "":
		notice(toast_msg)
	return ok

func sound(i):
	if not muted and settings_mgr.master_volume > 0.001 and settings_mgr.sfx_volume > 0.001 and DisplayServer.get_name() != "headless":
		voices[voice].stream = sounds[i]
		voices[voice].volume_db = settings_mgr.sfx_volume_db()
		voices[voice].play()
		voice = (voice+1)%voices.size()

func notice(msg):
	message = msg
	timer = 3.0

func reset_ui_state() -> void:
	bar_tab = "actions"
	tool = -1
	assigning_tool = -1
	rebinding = ""
	drag = null
	selected_cell = null
	selected_index = 0
	selected_glimmer = ""
	pan = false
	rmb_start = null
	rmb_moved = false
	painting_schedule = false

func restart():
	sim = Sim.new()
	actors.sim = sim
	actors.registry = sim.registry
	actors.bursts.clear()
	actors.flashes.clear()
	actors.overlay = false
	last_revision = -1
	accumulator = 0
	speed = 1
	previous_speed = 1
	camera = Vector2(sim.home_pos.x + 0.5, sim.home_pos.y) * 24.0
	magnify = 2
	modal = ""
	timer = 0
	last_saved_cycle = sim.current_cycle()
	reset_ui_state()
	refresh()

# Reversible development environmental art preview mode (presentation-only; simulation untouched).
func set_legacy_visual_visibility(opts: Dictionary) -> void:
	if opts.has("sunberry"):
		actors.show_sunberry = bool(opts["sunberry"])
	if opts.has("fiber_plant"):
		actors.show_fiber_plant = bool(opts["fiber_plant"])
	if opts.has("simple_nest"):
		actors.show_simple_nest = bool(opts["simple_nest"])
	if opts.has("selection_outlines"):
		actors.show_selection_outlines = bool(opts["selection_outlines"])
	if opts.has("legacy_mushrooms"):
		terrain.show_legacy_mushrooms = bool(opts["legacy_mushrooms"])
	if opts.has("procedural_vegetation"):
		terrain.show_procedural_vegetation = bool(opts["procedural_vegetation"])
	if opts.has("glowmoss"):
		terrain.show_glowmoss = bool(opts["glowmoss"])
	if opts.has("legacy_glowmoss"):
		terrain.show_legacy_glowmoss = bool(opts["legacy_glowmoss"])
	if opts.has("hud"):
		hud.visible = bool(opts["hud"])
	if terrain != null and sim != null:
		terrain.sync(sim, sim.registry)
	refresh()

func set_env_art_preview_mode(enabled: bool, hide_hud: bool = true) -> void:
	env_art_preview_mode = enabled
	set_legacy_visual_visibility({
		"sunberry": not enabled,
		"fiber_plant": not enabled,
		"simple_nest": not enabled,
		"legacy_mushrooms": not enabled,
		"procedural_vegetation": not enabled,
		"glowmoss": true,
		"legacy_glowmoss": true,
		"selection_outlines": not enabled,
		"hud": (not hide_hud) if enabled else true,
	})

func refresh():
	var bounds = (CENTER-Vector2(36,150))/magnify
	camera = camera.clamp(bounds,Vector2(Sim.W*24,Sim.H*24)-bounds)
	board.position = (CENTER-camera*magnify).round()
	board.scale = Vector2.ONE*magnify
	if last_revision != sim.revision:
		last_revision = sim.revision
		terrain.sync(sim, sim.registry)
	actors.tool = tool
	actors.tick_fraction = clampf(accumulator / Sim.STEP,0.0,1.0)
	var mouse = pointer_pos()
	actors.selection = selected(mouse) if modal.is_empty() and not hud.blocked(mouse) and not pan else []
	actors.inspected_cell = inspected_highlight_cell()
	var cur_info: Dictionary = current_inspection()
	actors.inspected_kind = str(cur_info.get("item", {}).get("kind", "")) if not cur_info.is_empty() else ""
	actors.sync_entities(SPEEDS[speed])
	actors.queue_redraw()
	hud.queue_redraw()

func cell(mouse):
	return Vector2i(((mouse-board.position)/(magnify*24)).floor())

func selected(mouse):
	var p = cell(mouse)
	if drag == null or tool == Sim.NEST:
		return [p]
	if tool == Sim.LADDER:
		p.x = drag.x
	if tool == Sim.FLOOR:
		p.y = drag.y
	var out = []
	for x in range(mini(drag.x,p.x),maxi(drag.x,p.x)+1):
		for y in range(mini(drag.y,p.y),maxi(drag.y,p.y)+1):
			out.append(Vector2i(x,y))
	return out

func _process(delta):
	timer -= delta
	actors.advance_flashes(delta)
	if modal == "":
		var v = Vector2(float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W)))
		if pan:
			pan_velocity = Vector2.ZERO
		else:
			var target = v.normalized()*PAN_SPEED
			pan_velocity = pan_velocity.move_toward(target,PAN_SPEED*delta/PAN_RAMP)
			camera += pan_velocity*delta/magnify
		accumulator += minf(delta,0.25)*SPEEDS[speed]
		while accumulator >= Sim.STEP:
			accumulator -= Sim.STEP
			var was_won = sim.won
			sim.tick()
			if sim.lost != "":
				modal = "lost"
				sound(2)
				break
			var cyc: int = sim.current_cycle()
			if cyc > last_saved_cycle:
				last_saved_cycle = cyc
				if auto_save_enabled:
					auto_save("Cycle %02d auto-saved" % cyc)
			if not was_won and sim.won:
				modal = "won"
				sound(3)
				break
		actors.t += delta*SPEEDS[speed]
		for item in actors.bursts.duplicate():
			item[1] += delta*SPEEDS[speed]
			if item[1] > 0.45:
				actors.bursts.erase(item)
		for ev in sim.events:
			actors.bursts.append([Vector2(ev[0]*24)+Vector2(12,12),0.0,0xffc465 if ev[1] == 0 else 0x77fff1])
			sound(2 if ev[1] == 0 else 3)
		sim.events.clear()
		if not sim.notices.is_empty():
			notice(sim.notices.back())
			sim.notices.clear()
			sound(3)
	refresh()

func load_keybinds(path: String = "") -> void:
	settings_mgr.keybinds_path = keybinds_path
	settings_mgr.load_keybinds(path)
	keybinds = settings_mgr.keybinds.duplicate()

func save_keybinds(path: String = "") -> void:
	settings_mgr.keybinds_path = keybinds_path
	settings_mgr.persist = persist_prefs
	settings_mgr.keybinds = keybinds.duplicate()
	settings_mgr.save_keybinds(path)

func reset_keybinds(save_to_disk: bool = true) -> void:
	keybinds = DEFAULT_BINDS.duplicate()
	settings_mgr.keybinds = keybinds.duplicate()
	rebinding = ""
	if save_to_disk:
		save_keybinds()

func bind_key(action_id: String, keycode: int, save_to_disk: bool = true) -> String:
	if not BIND_LABELS.has(action_id):
		return ""
	var cleared_name := ""
	for other in BIND_ORDER:
		if other != action_id and int(keybinds.get(other, 0)) == keycode:
			keybinds[other] = 0
			cleared_name = BIND_LABELS[other]
	keybinds[action_id] = keycode
	rebinding = ""
	if save_to_disk:
		save_keybinds()
	if cleared_name != "":
		return "Bound %s to %s (cleared %s)"%[BIND_LABELS[action_id], key_label(keycode), cleared_name]
	return "Bound %s to %s"%[BIND_LABELS[action_id], key_label(keycode)]

func key_label(keycode: int) -> String:
	if keycode <= 0:
		return "--"
	if keycode == KEY_SPACE:
		return "Space"
	var s := OS.get_keycode_string(keycode)
	return s if s != "" else str(keycode)

func key_label_for(action_id: String) -> String:
	return key_label(int(keybinds.get(action_id, 0)))

func key_label_for_tool(tool_id: int) -> String:
	return slot_label_for_tool(tool_id)

func load_hotbar(path: String = "") -> void:
	settings_mgr.hotbar_path = hotbar_path
	settings_mgr.load_hotbar(path)
	hotbar = settings_mgr.hotbar.duplicate()

func save_hotbar(path: String = "") -> void:
	settings_mgr.hotbar_path = hotbar_path
	settings_mgr.persist = persist_prefs
	settings_mgr.hotbar = hotbar.duplicate()
	settings_mgr.save_hotbar(path)

func reset_hotbar(save_to_disk: bool = true) -> void:
	hotbar = DEFAULT_HOTBAR.duplicate()
	settings_mgr.hotbar = hotbar.duplicate()
	assigning_tool = -1
	if save_to_disk:
		save_hotbar()

func slot_for_tool(tool_id: int) -> int:
	for slot in hotbar:
		if int(hotbar[slot]) == tool_id:
			return int(slot)
	return -1

func slot_label_for_tool(tool_id: int) -> String:
	var s := slot_for_tool(tool_id)
	return str(s) if s >= 0 else ""

func assign_hotbar(slot: int, tool_id: int, save_to_disk: bool = true) -> String:
	if slot < 0 or slot > 9:
		return ""
	var prev_slot := slot_for_tool(tool_id)
	if prev_slot >= 0:
		hotbar.erase(prev_slot)
	var displaced := ""
	if hotbar.has(slot):
		var old_tid := int(hotbar[slot])
		if old_tid != tool_id:
			displaced = Sim.TOOLS[old_tid]
		hotbar.erase(slot)
	hotbar[slot] = tool_id
	assigning_tool = -1
	if save_to_disk:
		save_hotbar()
	if displaced != "":
		return "Assigned %s to %d (cleared %s)"%[Sim.TOOLS[tool_id], slot, displaced]
	return "Assigned %s to %d"%[Sim.TOOLS[tool_id], slot]

func clear_hotbar_tool(tool_id: int, save_to_disk: bool = true) -> String:
	var s := slot_for_tool(tool_id)
	assigning_tool = -1
	if s >= 0:
		hotbar.erase(s)
		if save_to_disk:
			save_hotbar()
		return "Cleared number %d from %s"%[s, Sim.TOOLS[tool_id]]
	return "%s has no number assigned"%Sim.TOOLS[tool_id]

func action_for_key(keycode: int) -> String:
	for id in BIND_ORDER:
		if int(keybinds.get(id, 0)) == keycode:
			return id
	return ""

func action(key):
	drag = null
	pan = false
	if key == "research_top":
		key = "research"
	if key in ["center","new","load","help","menu","restart","population","research","keys","settings","main_menu"]:
		pan_velocity = Vector2.ZERO
	if key != "bind" and not key.begins_with("bind/"):
		rebinding = ""
	sound(0)
	if key.begins_with("learn/"):
		var subject = key.trim_prefix("learn/")
		var err = Sim.Research.learn(sim,subject)
		if err == "":
			sound(3)
			var index = Sim.TOOLS.find(subject)
			if index >= 0:
				tool = index
				bar_tab = "buildings" if Sim.BUILD_TOOLS.has(index) else "actions"
	elif key.begins_with("tab/"):
		bar_tab = key.trim_prefix("tab/")
		var items = sim.toolbar_for(bar_tab)
		if not items.is_empty() and not items.has(tool):
			tool = items[0]
	elif key.begins_with("tool"):
		var choice = int(key.trim_prefix("tool"))
		if sim.unlocked(choice):
			if tool == choice:
				tool = -1
			else:
				tool = choice
				bar_tab = "buildings" if Sim.BUILD_TOOLS.has(choice) else "actions"
				clear_inspection()
		else:
			notice("Research "+Sim.TOOLS[choice]+" first   /   " + key_label_for("research"))
	elif key == "inspect_close":
		clear_inspection()
	elif key == "inspect_prev":
		cycle_inspection(-1)
	elif key == "inspect_next":
		cycle_inspection(1)
	elif key.begins_with("bind/"):
		rebinding = key.trim_prefix("bind/")
	elif key.begins_with("equip/"):
		sim.cycle_tool(int(key.trim_prefix("equip/")))
	elif key.begins_with("brush/"):
		schedule_brush = clampi(int(key.trim_prefix("brush/")), Sim.SCHED_WORK, Sim.SCHED_SLEEP)
	elif key.begins_with("preset/"):
		sim.apply_schedule_preset(key.trim_prefix("preset/"))
	elif key.begins_with("sched/"):
		sim.set_schedule_block(int(key.trim_prefix("sched/")), schedule_brush)
	elif key.begins_with("speed"):
		speed = int(key.right(1))
		if speed:
			previous_speed = speed
	else:
		match key:
			"research":
				modal = "research"
			"population":
				page = 0
				modal = "population"
			"prev":
				page = maxi(0,page-1)
			"next":
				page = mini(page+1,maxi(0,(sim.crew.size()-1)/7))
			"plan":
				sim.meal_plan = (sim.meal_plan+1)%Sim.MEAL_PLANS.size()
			"sleep_plan":
				sim.sleep_plan = (sim.sleep_plan+1)%Sim.SLEEP_PLANS.size()
			"quit":
				if auto_save_enabled:
					auto_save("")
				if auto_change_scene and get_tree() != null:
					get_tree().quit()
			"main_menu":
				if auto_save_enabled:
					auto_save("")
				if auto_change_scene and get_tree() != null:
					get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")
			"settings":
				settings_mgr.keybinds = keybinds.duplicate()
				settings_mgr.hotbar = hotbar.duplicate()
				settings_mgr.muted = muted
				modal = "settings"
				settings_overlay.open(settings_mgr)
			"pause":
				speed = previous_speed if speed == 0 else 0
			"air":
				actors.overlay = not actors.overlay
			"center":
				camera = START
				magnify = 2
			"help","menu","restart","keys":
				modal = key
			"keys_reset":
				reset_keybinds()
				reset_hotbar()
				notice("Shortcuts and toolbar numbers reset to defaults")
			"back":
				rebinding = ""
				assigning_tool = -1
				if settings_overlay != null and settings_overlay.active:
					settings_overlay.close()
				else:
					modal = "lost" if sim.lost != "" else ""
			"new":
				restart()
			"save":
				if sim.lost == "":
					notice("Outpost saved" if SaveMgr.save_colony(sim, save_path) else "Save failed")
					modal = ""
				else:
					notice("Cannot save an extinct colony")
			"load":
				var res := SaveMgr.load_colony(sim, save_path)
				if res.ok:
					reset_ui_state()
					accumulator = 0.0
					camera = START
					magnify = 2
					modal = ""
					speed = 0
					last_revision = -1
					last_saved_cycle = sim.current_cycle()
					actors.bursts.clear()
					actors.flashes.clear()
					if res.recovered_from_backup:
						notice("Recovered colony from backup   /   %s to resume" % key_label_for("pause"))
					else:
						notice("Outpost loaded   /   %s to resume" % key_label_for("pause"))
				else:
					notice("No saved outpost yet")
			"mute":
				settings_mgr.set_muted(not muted)
				muted = settings_mgr.muted
	refresh()

func _input(e):
	if settings_overlay != null and settings_overlay.active:
		if settings_overlay.handle_input(e):
			get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if assigning_tool >= 0:
			if e.keycode == KEY_ESCAPE:
				assigning_tool = -1
			elif e.keycode in [KEY_BACKSPACE, KEY_DELETE]:
				notice(clear_hotbar_tool(assigning_tool))
			elif e.keycode >= KEY_0 and e.keycode <= KEY_9:
				notice(assign_hotbar(e.keycode - KEY_0, assigning_tool))
			refresh()
			return
		if rebinding != "":
			if e.keycode == KEY_ESCAPE:
				rebinding = ""
			else:
				notice(bind_key(rebinding, e.keycode))
			refresh()
			return
		if modal == "" and e.keycode >= KEY_0 and e.keycode <= KEY_9:
			var slot: int = e.keycode - KEY_0
			if e.ctrl_pressed:
				var hovered = hud.target(get_viewport().get_mouse_position())
				if hovered.begins_with("tool"):
					notice(assign_hotbar(slot, int(hovered.trim_prefix("tool"))))
					refresh()
					return
			if hotbar.has(slot):
				action("tool" + str(int(hotbar[slot])))
				return
		var mapped := action_for_key(e.keycode)
		if mapped == "research" and modal in ["","research"]:
			action("research" if modal == "" else "back")
			return
		if mapped == "population" and modal in ["","population"]:
			action("population" if modal == "" else "back")
			return
		if e.keycode == KEY_ESCAPE:
			if drag != null:
				drag = null
			elif modal == "" and tool >= 0:
				tool = -1
				refresh()
			elif modal == "" and (selected_cell != null or selected_glimmer != ""):
				clear_inspection()
				refresh()
			elif modal == "":
				action("menu")
			else:
				action("back")
			return
		if modal != "":
			if e.keycode == KEY_ENTER and modal in ["help","won","menu","keys"]:
				action("back")
			return
		if mapped != "":
			action(mapped)
			return
		match e.keycode:
			KEY_H,KEY_F1: action("help")
			KEY_F5: action("save")
			KEY_F8: set_env_art_preview_mode(not env_art_preview_mode)
			KEY_F9: action("load")
	if e is InputEventMouseMotion:
		if painting_schedule and modal == "population":
			var hovered = hud.target(e.position)
			if hovered.begins_with("sched/"):
				sim.set_schedule_block(int(hovered.trim_prefix("sched/")), schedule_brush)
				refresh()
		elif pan:
			if rmb_start != null and e.position.distance_to(rmb_start) > 6.0:
				rmb_moved = true
			camera -= e.relative/magnify
			refresh()
	if not e is InputEventMouseButton:
		return
	var m = e.position
	if e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		painting_schedule = false
	if e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		assigning_tool = -1
		var target = hud.target(m)
		if target != "":
			if target.begins_with("sched/"):
				painting_schedule = true
			action(target)
			return
	if modal != "":
		return
	match e.button_index:
		MOUSE_BUTTON_MIDDLE:
			pan = e.pressed
			drag = null
		MOUSE_BUTTON_RIGHT:
			drag = null
			if e.pressed:
				var rtarget = hud.target(m)
				if rtarget.begins_with("tool"):
					assigning_tool = int(rtarget.trim_prefix("tool"))
					refresh()
					return
				assigning_tool = -1
				pan = true
				rmb_start = m if not hud.blocked(m) else null
				rmb_moved = false
			else:
				pan = false
				if rmb_start != null and not rmb_moved and not hud.blocked(m):
					var err = sim.order(cell(m), Sim.CANCEL)
					if err == "":
						sound(1)
						timer = 0
					elif tool >= 0:
						tool = -1
					elif selected_cell != null or selected_glimmer != "":
						clear_inspection()
					else:
						notice(err)
				rmb_start = null
				rmb_moved = false
		MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed and not hud.blocked(m):
				var old = magnify
				magnify = clampf(magnify+(0.25 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -0.25),1.25,4.0)
				camera += (m-CENTER)*(1/old-1/magnify)
		MOUSE_BUTTON_LEFT:
			if tool < 0:
				if e.pressed and not hud.blocked(m):
					inspect_click(cell(m))
			elif e.pressed:
				if not hud.blocked(m):
					drag = cell(m)
			elif drag != null:
				if not hud.blocked(m):
					var accepted = 0
					var err = ""
					for p in selected(m):
						err = sim.order(p,tool)
						if err == "":
							accepted += 1
					if accepted:
						sound(1)
						timer = 0
					else:
						notice(err)
				drag = null
	refresh()

func clear_inspection() -> void:
	selected_cell = null
	selected_index = 0
	selected_glimmer = ""

func _glimmer_item(c) -> Dictionary:
	var adult := int(c.get("age", 0)) >= Sim.MATURITY
	var life_stage := "Adult" if adult else "Hatchling"
	var state := str(sim.state_of(c))
	var stam := roundi(100.0 * float(c.get("stamina", 1.0)))
	var carry := sim.carrying_kg(c)
	var cap := sim.carry_cap(c)
	return {
		"kind": "glimmer",
		"glimmer_name": str(c.name),
		"title": str(c.name),
		"tag": "Glimmer",
		"summary": "%s ┬╖ %d kcal ┬╖ %s"%[state, int(c.kcal), sim.tool_label(c)],
		"rows": [
			["Stage", life_stage],
			["State", state],
			["Calories", "%d / %d kcal"%[int(c.kcal), Sim.MAX_KCAL]],
			["Stamina", "%d%%"%stam],
			["Tool", str(sim.tool_label(c))],
			["Carry", "%d / %d kg"%[carry, cap]],
		],
	}

func inspect_items(p: Vector2i) -> Array:
	var out: Array = []
	if sim == null:
		return out
	# 1. Glimmers standing on p
	for c in sim.crew:
		if Vector2i(Sim.worker_position(c, actors.tick_fraction).round()) == p:
			out.append(_glimmer_item(c))
	# 2. Eggs at p
	var egg_count := 0
	var soonest_hatch := -1
	for egg in sim.eggs:
		if egg.pos == p:
			egg_count += 1
			var rem := maxi(0, ceili((egg.hatch - sim.ticks) * Sim.STEP))
			if soonest_hatch < 0 or rem < soonest_hatch:
				soonest_hatch = rem
	if egg_count > 0:
		out.append({
			"kind": "egg",
			"title": "Glimmer Egg" if egg_count == 1 else "Glimmer Eggs (%d)"%egg_count,
			"tag": "Egg",
			"summary": "Hatches in %ds"%soonest_hatch,
			"rows": [["Count", str(egg_count)], ["Next hatch", "%ds"%soonest_hatch]],
		})
	# 3. Active job at p
	if sim.jobs.has(p):
		var task = sim.jobs[p]
		var reachable: bool = sim.job_reachable(p)
		var jtitle: String = Sim.TOOLS[task.kind]
		var jphase: String = sim.crew[task.worker].name if task.worker >= 0 else "Waiting for worker"
		var jrows: Array = []
		if task.has("required"):
			var supplying: bool = sim.needs_supply(task)
			jtitle = ("Supply " if supplying else "Build ") + Sim.TOOLS[task.kind]
			if not supplying:
				jphase = "Building %d%%"%int(task.done * 100) if task.done > 0 else (sim.crew[task.worker].name + " heading to build" if task.worker >= 0 else "Ready to build")
			elif task.worker >= 0:
				var w = sim.crew[task.worker]
				jphase = w.name + (" delivering %d kg"%sim.carrying_kg(w) if sim.carrying_kg(w) else " fetching")
			else:
				jphase = "Waiting for supplies"
			jrows = [["Progress", "%d / %d kg %s"%[task.delivered, task.required, task.material]], ["Status", jphase if reachable else "Unreachable"]]
		else:
			jrows = [["Status", jphase if reachable else "Too far to reach"]]
		out.append({
			"kind": "job",
			"title": jtitle,
			"tag": "Order",
			"summary": jphase if reachable else "! Too far to reach",
			"warning": not reachable,
			"rows": jrows,
		})
	# 4. Plants (Sunberry bush / Golden reeds)
	if sim.machines.get(p, -1) == Sim.BUSH:
		var kcal := int(sim.food.get(p, 0))
		out.append({
			"kind": "plant",
			"title": "Sunberry Bush",
			"tag": "Plant",
			"summary": "%d u (%d kcal)"%[Sim.food_units(kcal), kcal],
			"rows": [
				["Ripe fruit", "%d u (%d kcal)"%[Sim.food_units(kcal), kcal]],
				["Growth", "+%d kcal / 30s"%Sim.BUSH_GROW_KCAL],
				["Capacity", "%d kcal max"%Sim.BUSH_MAX_KCAL],
			],
		})
	elif sim.reeds.has(p) or sim.machines.get(p, -1) == Sim.REED:
		var ripe: bool = sim.reeds.get(p, 0) <= sim.ticks
		var rem_s: int = maxi(0, ceili((sim.reeds.get(p, 0) - sim.ticks) * Sim.STEP))
		out.append({
			"kind": "plant",
			"title": "Golden Reeds",
			"tag": "Plant",
			"summary": "Ripe ┬╖ 2 kg fiber" if ripe else "Regrows in %ds"%rem_s,
			"rows": [
				["State", "Ripe" if ripe else "Regrowing (%ds)"%rem_s],
				["Yield", "%d kg Fiber"%Sim.FIBER_KG],
			],
		})
	# 5. Structures / Nest (supports 3-tile Simple nest)
	var nest_pos = sim.nest_at(p)
	if nest_pos != null:
		out.append({
			"kind": "structure",
			"title": "Simple Nest",
			"tag": "Building",
			"summary": "%d/3 asleep ┬╖ %d/%d kg"%[sim.beds_used(nest_pos), sim.stored_kg(nest_pos), Sim.NEST_MAT_CAP],
			"rows": [
				["Beds", "%d / %d asleep"%[sim.beds_used(nest_pos), Sim.BEDS]],
				["Materials", "%d / %d kg"%[sim.stored_kg(nest_pos), Sim.NEST_MAT_CAP]],
				["Food", "%d / %d u (%d kcal)"%[sim.stored_food_units(nest_pos), Sim.NEST_FOOD_UNITS, sim.stored(nest_pos)]],
			],
		})
	elif sim.machines.has(p) and sim.machines[p] not in [Sim.BUSH, Sim.REED, Sim.NEST]:
		var mk: int = sim.machines[p]
		out.append({
			"kind": "structure",
			"title": Sim.TOOLS[mk],
			"tag": "Building",
			"summary": "Built structure",
			"rows": [["Type", Sim.TOOLS[mk]]],
		})
	# 6. Loose food pile
	var batch = sim.pile_at(p)
	if batch != null and not batch.stored:
		var secs: int = ceili(batch.life * Sim.STEP / 2.0)
		out.append({
			"kind": "food",
			"title": "Sunberry (Loose)",
			"tag": "Food",
			"summary": "%d u (%d kcal) ┬╖ Spoils %ds"%[Sim.food_units(batch.kcal), batch.kcal, secs],
			"rows": [
				["Amount", "%d u (%d kcal)"%[Sim.food_units(batch.kcal), batch.kcal]],
				["Spoils in", "%ds"%secs],
			],
		})
	# 7. Dropped materials
	if sim.drops.has(p):
		for material in sim.drops[p]:
			var kg := int(sim.drops[p][material])
			if kg > 0:
				out.append({
					"kind": "drop",
					"title": "%s (%d kg)"%[material, kg],
					"tag": "Loose",
					"summary": "Loose material ┬╖ Gather",
					"rows": [["Material", str(material)], ["Mass", "%d kg"%kg]],
				})
	# 8. Terrain block or Cavern air
	if sim.cells.has(p):
		var kind: int = sim.cells[p]
		if kind == Sim.BEDROCK:
			out.append({
				"kind": "tile",
				"title": "Bedrock",
				"tag": "Terrain",
				"summary": "Indestructible",
				"rows": [["Hardness", "Indestructible"]],
			})
		else:
			var output = sim.block_yield(kind)
			var bname: String = output[0] if not output.is_empty() else "Solid Block"
			var bmass: String = "%d kg"%output[1] if not output.is_empty() else "--"
			var req: int = sim.required_level(p)
			var can_dig: bool = sim.dig_error(p) == ""
			if kind == Sim.DIRT:
				var rich_pct: int = roundi(sim.get_dirt_richness(p))
				var moist_pct: int = roundi(sim.get_dirt_moisture(p))
				out.append({
					"kind": "tile",
					"title": bname,
					"tag": "Terrain",
					"summary": "%s ┬╖ Rich %d%% ┬╖ Moist %d%% ┬╖ Dig lv %d"%[bmass, rich_pct, moist_pct, req],
					"hover_lines": [
						"Mass %s"%bmass,
						"Richness %d%%"%rich_pct,
						"Moisture %d%%"%moist_pct,
					],
					"rows": [
						["Mass", bmass],
						["Richness", "%d%%"%rich_pct],
						["Moisture", "%d%%"%moist_pct],
						["Dig level", str(req)],
					],
				})
			else:
				out.append({
					"kind": "tile",
					"title": bname,
					"tag": "Terrain",
					"summary": "%s ┬╖ Dig lv %d%s"%[bmass, req, "" if can_dig else " ┬╖ No tool"],
					"rows": [
						["Yield", bmass],
						["Dig level", str(req)],
						["Status", "Diggable" if can_dig else "No suitable tool"],
					],
				})
	elif sim.air.has(p):
		var o2_pct: int = roundi(100.0 * float(sim.air[p]))
		var qual := "Good" if o2_pct >= 60 else ("Low" if o2_pct >= 35 else "Critical")
		out.append({
			"kind": "air",
			"title": "Cavern Air",
			"tag": "Gas",
			"summary": "Oxygen %d%%"%o2_pct,
			"rows": [["Oxygen", "%d%%"%o2_pct], ["Quality", qual]],
		})
	# 9. Exposed background geological wall (lowest normal selection priority)
	if sim.is_background_exposed(p):
		var bg_name: String = sim.get_background_material_name(p)
		out.append({
			"kind": "background",
			"title": "%s Wall"%bg_name,
			"tag": "Background geology",
			"summary": "Background geology",
			"rows": [
				["Material", bg_name],
				["Layer", "Background"],
				["Exposure", "Exposed"],
			],
		})
	return out

func inspect_click(p: Vector2i) -> void:
	var items: Array = inspect_items(p)
	if items.is_empty():
		clear_inspection()
		return
	if selected_cell != null and selected_cell == p:
		selected_index = (selected_index + 1) % items.size()
	else:
		selected_cell = p
		selected_index = 0
	var chosen: Dictionary = items[selected_index]
	selected_glimmer = str(chosen.get("glimmer_name", "")) if chosen.get("kind", "") == "glimmer" else ""
	sound(0)

func cycle_inspection(delta: int) -> void:
	if selected_cell == null:
		return
	var items: Array = inspect_items(selected_cell)
	if items.is_empty():
		clear_inspection()
		return
	selected_index = posmod(selected_index + delta, items.size())
	var chosen: Dictionary = items[selected_index]
	selected_glimmer = str(chosen.get("glimmer_name", "")) if chosen.get("kind", "") == "glimmer" else ""

func inspected_highlight_cell():
	if selected_glimmer != "":
		for c in sim.crew:
			if str(c.name) == selected_glimmer:
				return Vector2i(Sim.worker_position(c, actors.tick_fraction).round())
	return selected_cell

func current_inspection() -> Dictionary:
	if selected_cell == null and selected_glimmer == "":
		return {}
	if selected_glimmer != "":
		for c in sim.crew:
			if str(c.name) == selected_glimmer:
				var gp := Vector2i(Sim.worker_position(c, actors.tick_fraction).round())
				var items: Array = inspect_items(gp)
				var idx := 0
				for i in items.size():
					if items[i].get("glimmer_name", "") == selected_glimmer:
						idx = i
						break
				return {"item": _glimmer_item(c), "index": idx, "total": maxi(1, items.size()), "cell": gp}
		selected_glimmer = ""
	if selected_cell == null:
		return {}
	var items: Array = inspect_items(selected_cell)
	if items.is_empty():
		clear_inspection()
		return {}
	selected_index = clampi(selected_index, 0, items.size() - 1)
	return {"item": items[selected_index], "index": selected_index, "total": items.size(), "cell": selected_cell}
