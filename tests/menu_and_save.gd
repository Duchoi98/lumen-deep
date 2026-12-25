extends SceneTree

const Sim = preload("res://colony.gd")
const SaveMgr = preload("res://save_manager.gd")
const SettingsMgr = preload("res://settings_manager.gd")
const MainMenuScene = preload("res://scenes/ui/MainMenu.tscn")
const MainScene = preload("res://main.tscn")

const TEST_SAVE = "res://.test-menu-outpost.dat"
const TEST_SETTINGS = "res://.test-menu-settings.cfg"
const TEST_KEYBINDS = "res://.test-menu-keybinds.cfg"
const TEST_HOTBAR = "res://.test-menu-hotbar.cfg"

var errors: int = 0

func expect(ok: bool, msg: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL: " + msg)

func _cleanup() -> void:
	SaveMgr.delete_save_files(TEST_SAVE)
	for p in [TEST_SETTINGS, TEST_KEYBINDS, TEST_HOTBAR]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	SaveMgr.consume_pending_launch()

func _make_menu() -> Node2D:
	var menu = MainMenuScene.instantiate()
	menu.save_path = TEST_SAVE
	menu.auto_change_scene = false
	menu.settings_mgr.settings_path = TEST_SETTINGS
	menu.settings_mgr.keybinds_path = TEST_KEYBINDS
	menu.settings_mgr.hotbar_path = TEST_HOTBAR
	menu.settings_mgr.persist = true
	root.add_child(menu)
	return menu

func _make_game() -> Node2D:
	var game = MainScene.instantiate()
	game.save_path = TEST_SAVE
	game.settings_path = TEST_SETTINGS
	game.keybinds_path = TEST_KEYBINDS
	game.hotbar_path = TEST_HOTBAR
	game.persist_prefs = true
	game.auto_change_scene = false
	root.add_child(game)
	return game

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	_cleanup()

	# 1. First launch without a save
	var menu = _make_menu()
	await process_frame
	await process_frame
	expect(not menu.can_continue(), "1. First launch without save disables Continue")
	expect(not menu.ui_layer.buttons.has("continue"), "1. Continue button is not clickable when no valid save exists")
	expect(menu.ui_layer.buttons.has("new_game") and menu.ui_layer.buttons.has("settings") and menu.ui_layer.buttons.has("exit"), "1. Main menu displays New Game, Settings, and Exit")
	menu.trigger_action("continue")
	expect(menu.last_launch_mode == "", "1. Triggering disabled Continue does not launch")

	# 2. Creating a new game (no existing save -> no overwrite dialog)
	menu.trigger_action("new_game")
	expect(not menu.confirm_new_open and menu.last_launch_mode == "new", "2. New Game launches directly when no save exists")
	menu.queue_free()
	await process_frame

	var game = _make_game()
	await process_frame
	expect(SaveMgr.has_valid_save(TEST_SAVE), "2. New Game saves fresh colony immediately after creation")
	var meta1 := SaveMgr.inspect_save(TEST_SAVE)
	expect(meta1.valid and meta1.cycle == 1 and meta1.population == 3, "2. Saved metadata shows Cycle 1 and 3 Glimmers")

	# Pause menu button verification
	game.action("menu")
	await process_frame
	await process_frame
	for btn_id in ["back", "save", "settings", "help", "main_menu", "quit"]:
		expect(game.hud.buttons.has(btn_id), "Pause menu contains button: " + btn_id)
	game.action("back")

	# Mutate rich simulation state to test full save/load round-trip
	game.sim.ticks = Sim.DAY * 2 + 50
	game.sim.elapsed = game.sim.ticks * Sim.STEP
	game.sim.rp = 17
	game.sim.known["Leverage"] = true
	game.sim.set_schedule_block(6, Sim.SCHED_EAT)
	game.sim.set_schedule_block(20, Sim.SCHED_SLEEP)
	game.sim.eggs.append({"pos": Sim.HOME, "hatch": game.sim.ticks + 400, "parent": "Pip", "color": 0})
	game.sim.crew[0]["carry"] = {"Stone": 4}
	game.sim.order(Vector2i(19, 16), Sim.HARVEST)
	game.sim.open_cell(Vector2i(20, 17), 0.95)
	game.sim.store_in_nest(Sim.HOME, "Fiber", 6)
	expect(SaveMgr.save_colony(game.sim, TEST_SAVE), "3. Manual save succeeds")
	game.queue_free()
	await process_frame

	# 3. Continuing an existing save
	var menu2 = _make_menu()
	await process_frame
	await process_frame
	expect(menu2.can_continue(), "3. Continue enabled when valid save exists")
	expect(menu2.save_info.cycle == 3 and menu2.save_info.population == 3, "3. Main menu displays saved cycle (3) and population (3)")
	menu2.trigger_action("continue")
	expect(menu2.last_launch_mode == "continue", "3. Continue sets continue launch mode")
	menu2.queue_free()
	await process_frame

	var loaded_game = _make_game()
	await process_frame
	expect(loaded_game.speed == 0, "3. Loaded game starts paused")
	expect(loaded_game.sim.current_cycle() == 3, "3. Loaded cycle matches")
	expect(loaded_game.sim.rp == 17 and loaded_game.sim.known.has("Leverage"), "3. Research state preserved")
	expect(loaded_game.sim.schedule[6] == Sim.SCHED_EAT and loaded_game.sim.schedule[20] == Sim.SCHED_SLEEP, "3. Schedule preserved")
	expect(loaded_game.sim.eggs.size() == 1, "3. Eggs preserved")
	expect(loaded_game.sim.crew[0].get("carry", {}).get("Stone", 0) == 4, "3. Carried materials preserved")
	expect(loaded_game.sim.jobs.has(Vector2i(19, 16)), "3. Orders preserved")
	expect(not loaded_game.sim.cells.has(Vector2i(20, 17)), "3. Excavated terrain preserved")
	expect(loaded_game.sim.nest_stock("Fiber") == 6, "3. Inventory/storage preserved")

	# 4. Automatic saving: cycle boundary + exit + extinction guard
	loaded_game.speed = 1
	loaded_game.sim.ticks = Sim.DAY * 3 - 1
	loaded_game.sim.elapsed = loaded_game.sim.ticks * Sim.STEP
	loaded_game.last_saved_cycle = 3
	loaded_game._process(Sim.STEP + 0.01)
	var meta_cyc := SaveMgr.inspect_save(TEST_SAVE)
	expect(meta_cyc.valid and meta_cyc.cycle == 4, "4. Auto-saves at the beginning of a new cycle (Cycle 4)")

	# Return to main menu auto-save (6)
	loaded_game.sim.rp = 29
	loaded_game.action("main_menu")
	var verify_return = Sim.new()
	expect(SaveMgr.load_colony(verify_return, TEST_SAVE).ok and verify_return.rp == 29, "6. Returning to main menu auto-saves active colony")

	# Exit game auto-save (4)
	loaded_game.sim.rp = 33
	loaded_game.action("quit")
	var verify_exit = Sim.new()
	expect(SaveMgr.load_colony(verify_exit, TEST_SAVE).ok and verify_exit.rp == 33, "4. Exiting an active game auto-saves colony")
	var pre_extinct_pop: int = verify_exit.crew.size()

	# Extinction guard: must NOT overwrite last playable save
	loaded_game.sim.lost = "The colony perished."
	loaded_game.sim.crew.clear()
	loaded_game.sim.rp = 999
	expect(not loaded_game.auto_save(""), "4. Auto-save refused after colony extinction")
	loaded_game.action("main_menu")
	loaded_game.action("quit")
	loaded_game.action("save")
	var verify_preserved = Sim.new()
	expect(SaveMgr.load_colony(verify_preserved, TEST_SAVE).ok and verify_preserved.rp == 33 and verify_preserved.crew.size() == pre_extinct_pop and pre_extinct_pop >= 3, "4. Last playable save preserved after colony extinction")
	loaded_game.queue_free()
	await process_frame

	# 5. New-game overwrite confirmation
	var menu3 = _make_menu()
	await process_frame
	await process_frame
	menu3.trigger_action("new_game")
	expect(menu3.confirm_new_open and menu3.last_launch_mode == "", "5. Clicking New Game with existing save opens confirmation dialog")
	menu3.trigger_action("confirm_new_cancel")
	expect(not menu3.confirm_new_open and menu3.last_launch_mode == "", "5. Canceling confirmation keeps existing save")
	menu3.trigger_action("new_game")
	menu3.trigger_action("confirm_new_yes")
	expect(not menu3.confirm_new_open and menu3.last_launch_mode == "new", "5. Confirming overwrite launches New Game")
	menu3.queue_free()
	await process_frame

	var fresh_game = _make_game()
	await process_frame
	var meta_fresh := SaveMgr.inspect_save(TEST_SAVE)
	expect(meta_fresh.valid and meta_fresh.cycle == 1 and fresh_game.sim.rp == 0, "5. Confirmed New Game replaces save with fresh Cycle 1 colony")
	fresh_game.queue_free()
	await process_frame

	# 7. Settings persistence (independent of colony saves)
	var menu4 = _make_menu()
	await process_frame
	menu4.trigger_action("settings")
	expect(menu4.settings_overlay.active, "7. Settings overlay opens from Main Menu")
	menu4.settings_overlay.trigger_action("master_dec")
	menu4.settings_overlay.trigger_action("sfx_dec")
	menu4.settings_overlay.trigger_action("fullscreen")
	menu4.settings_mgr.bind_key("research", KEY_K)
	menu4.settings_overlay.trigger_action("back")
	expect(not menu4.settings_overlay.active, "7. Back closes Settings overlay")
	menu4.queue_free()
	await process_frame

	var reloaded_cfg := SettingsMgr.new()
	reloaded_cfg.settings_path = TEST_SETTINGS
	reloaded_cfg.keybinds_path = TEST_KEYBINDS
	reloaded_cfg.hotbar_path = TEST_HOTBAR
	reloaded_cfg.load_all()
	expect(is_equal_approx(reloaded_cfg.master_volume, 0.9), "7. Master volume persisted")
	expect(is_equal_approx(reloaded_cfg.sfx_volume, 0.75), "7. SFX volume persisted")
	expect(reloaded_cfg.fullscreen == true, "7. Fullscreen toggle persisted")
	expect(int(reloaded_cfg.keybinds["research"]) == KEY_K, "7. Keyboard shortcut persisted")

	# Reset settings restores defaults
	reloaded_cfg.reset_all()
	var after_reset := SettingsMgr.new()
	after_reset.settings_path = TEST_SETTINGS
	after_reset.keybinds_path = TEST_KEYBINDS
	after_reset.hotbar_path = TEST_HOTBAR
	after_reset.load_all()
	expect(is_equal_approx(after_reset.master_volume, SettingsMgr.DEFAULT_MASTER_VOLUME) and not after_reset.fullscreen and int(after_reset.keybinds["research"]) == KEY_R, "7. Reset settings restores and persists defaults")

	# 8. Corrupted save recovery from internal backup
	var good_sim = Sim.new()
	good_sim.rp = 42
	good_sim.ticks = Sim.DAY * 4 + 10
	good_sim.elapsed = good_sim.ticks * Sim.STEP
	expect(SaveMgr.save_colony(good_sim, TEST_SAVE), "8. Save good colony with internal backup")
	expect(FileAccess.file_exists(SaveMgr.backup_path_for(TEST_SAVE)), "8. Internal backup file exists")

	# Corrupt the primary save file
	var corrupt := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	corrupt.store_string("CORRUPTED_TRUNCATED_SAVE_BYTES")
	corrupt.close()

	var inspect_rec := SaveMgr.inspect_save(TEST_SAVE)
	expect(inspect_rec.valid and inspect_rec.used_backup and inspect_rec.cycle == 5 and inspect_rec.population == 3, "8. Inspect detects valid backup when primary save is corrupted")

	var recovered_sim = Sim.new()
	var load_res := SaveMgr.load_colony(recovered_sim, TEST_SAVE)
	expect(load_res.ok and load_res.recovered_from_backup, "8. Load recovers cleanly from internal backup")
	expect(recovered_sim.rp == 42 and recovered_sim.current_cycle() == 5, "8. Recovered colony state matches backup")
	expect(not SaveMgr.inspect_save(TEST_SAVE).used_backup, "8. Primary save self-healed after backup recovery")

	_cleanup()
	print("Main Menu & Single-Save tests finished with %d errors." % errors)
	quit(1 if errors else 0)
