extends SceneTree

const Sim = preload("res://colony.gd")
var errors = 0

func expect(ok,msg):
	if not ok:
		printerr("FAIL: "+msg)
		errors += 1

func test_tools():
	var s = Sim.new()
	var target = Vector2i(16,16)
	expect(s.order(target,Sim.DIG) != "" and not s.jobs.has(target) and s.rejected_digs.has(target),"Reject unavailable tools")
	var hard = s.registry.materials_by_block[Sim.ROCK].duplicate()
	hard.required_dig_level = 2
	s.registry.materials_by_block[Sim.ROCK] = hard
	s.known["Stone pick"] = true
	expect(s.order(target,Sim.DIG) != "", "Level one cannot dig level two")
	var pick = s.registry.get_tool("stone_pick").duplicate()
	pick.id = "test_pick"
	pick.dig_level = 2
	pick.required_research = "Test only"
	s.registry.tools[pick.id] = pick
	s.equip_tool(s.crew[2],pick.id)
	expect(s.order(target,Sim.DIG) == "", "Equipped worker qualifies")
	s.tick()
	expect(s.jobs[target].worker == 2, "Skip closer under-equipped Glimmers")
	s.equip_tool(s.crew[2],"")
	s.tick()
	expect(not s.jobs.has(target) and s.rejected_digs.has(target) and s.cells.has(target), "Lost last suitable tool")
	# Equipment slot cycling toggles between unlocked tool and explicit None.
	var eq = Sim.new()
	expect(eq.tool_label(eq.crew[0]) == "None", "Starts with no tool equipped")
	eq.known["Stone pick"] = true
	expect(eq.tool_label(eq.crew[0]) == "Stone Pick", "Unlocked shared pick shows in equipment slot")
	eq.cycle_tool(0)
	expect(eq.crew[0].equipped_tool == "none" and eq.tool_label(eq.crew[0]) == "None" and eq.dig_level(eq.crew[0]) == 0, "Cycling slot unequips tool to bare paws")
	eq.cycle_tool(0)
	expect(eq.crew[0].equipped_tool == "stone_pick" and eq.tool_label(eq.crew[0]) == "Stone Pick" and eq.dig_level(eq.crew[0]) == 1, "Cycling slot re-equips Stone Pick")

func test_access():
	var s = Sim.new()
	var upper = Vector2i(20,17)
	var lower = Vector2i(20,18)
	s.drops.clear()
	s.known["Stone pick"] = true
	expect(s.order(lower,Sim.DIG) == "", "Queue a blocked dig")
	for i in 5: s.tick()
	expect(not s.job_reachable(lower) and s.jobs[lower].worker == -1 and s.rejected_digs.is_empty(),"No assignment or rejection through solid ground")
	expect(s.order(upper,Sim.DIG) == "", "Dig an approach")
	for i in 60: s.tick()
	expect(not s.cells.has(lower) and not s.jobs.has(lower),"Blocked order resumes automatically")

func test_takeover():
	var s = Sim.new()
	s.drops.clear()
	var far = Vector2i(35,15)
	var near = Vector2i(20,17)
	s.crew[1].sleep = 15
	s.crew[2].sleep = 2
	s.order(far,Sim.DIG)
	s.tick()
	expect(s.jobs[far].worker == 0 and s.jobs[far].done == 0,"Only available worker walks toward task")
	s.tick()
	s.tick()
	expect(s.jobs[far].worker == 2 and s.crew[0].job == null, "Closer worker takes over before work starts")
	for i in 9: s.tick()
	expect(s.jobs[far].done > 0, "Worker starts digging")
	s.crew[1].sleep = 0
	s.crew[1].pos = Vector2i(35,16)
	s.tick()
	expect(s.jobs[far].worker == 2, "Active dig stays with its worker")
	s = Sim.new()
	s.crew.resize(1)
	s.drops.clear()
	s.order(far,Sim.DIG)
	s.tick()
	s.order(near,Sim.DIG)
	s.tick()
	expect(s.jobs[near].worker == 0 and s.jobs[far].worker == -1, "Reconsider a long walk when local work appears")

func test_era():
	var s = Sim.new()
	for kind in [Sim.DYNAMO,Sim.VENT,Sim.FARM]:
		var name = Sim.TOOLS[kind]
		s.known[name] = true
		expect(not s.unlocked(kind) and not s.toolbar().has(kind) and Sim.Research.entry(name) == null, "Retired "+name)
	s.known["Stone pick"] = true
	s.known["Floor"] = true
	s.known["Ladder"] = true
	s.store_in_nest(Sim.HOME,"Fiber",6)
	s.store_in_nest(Sim.HOME,"Stone",2)
	s.order(Vector2i(21,16),Sim.NEST)
	s.order(Vector2i(24,16),Sim.LADDER)
	s.order(Vector2i(24,15),Sim.FLOOR)
	for i in 180: s.tick()
	expect(s.won and s.settlement_goals().count(true) == 3,"Stone age settlement goal")

func test_supply_to_build():
	# 1. Total-trip scoring prefers a worker with a shorter worker->material->site trip.
	var s = Sim.new()
	s.drops.clear()
	s.known["Ladder"] = true
	var site = Vector2i(21,16)
	var near_pile = Vector2i(22,16)
	var far_pile = Vector2i(35,16)
	s.drop(near_pile,"Fiber",2)
	s.drop(far_pile,"Fiber",2)
	s.crew[0].pos = far_pile # 0 to far_pile, ~13 to site
	s.crew[1].pos = Vector2i(23,16) # 0-1 to near_pile, 1 to site
	s.crew[2].sleep = 20
	expect(s.order(site,Sim.LADDER) == "", "Queue ladder supply job")
	expect(s.jobs[site].stage == "supply", "Construction starts in supply stage")
	s.tick()
	expect(s.jobs[site].worker == 1, "Shorter total supply trip wins over closer far pile")
	# 2. Finishing delivery flips the job to an untaken build job so a waiting builder at site takes over.
	s = Sim.new()
	s.drops.clear()
	s.known["Ladder"] = true
	s.drop(Vector2i(24,16),"Fiber",2)
	s.crew[0].pos = Vector2i(24,16)
	s.crew[1].pos = Vector2i(21,16)
	s.crew[1].sleep = 8 # wakes up right as delivery finishes
	s.crew[2].sleep = 40
	s.order(site,Sim.LADDER)
	var handed_off := false
	for i in 30:
		s.tick()
		if s.jobs.has(site) and s.jobs[site].stage == "build":
			if s.jobs[site].worker == -1:
				handed_off = true
				# Supplier gets tired right after dropping off; worker 1 wakes up at site to build.
				s.crew[0].rest_due = true
				s.crew[1].sleep = 0
				s.tick()
				expect(s.jobs[site].worker == 1 and s.jobs[site].stage == "build", "Untaken build job assigned to nearby worker after supply")
				break
	expect(handed_off, "Supply job transitions cleanly to untaken build job on final delivery")
	for i in 40: s.tick()
	expect(s.machines.get(site) == Sim.LADDER, "Build job completes after handoff")

func test_hungry_dig_deadlock():
	# Hungry Glimmer sealed off from food behind an accessible dirt block must dig through and eat before starving.
	var s = Sim.new()
	s.crew.resize(1)
	s.drops.clear()
	s.piles.clear()
	s.food.clear()
	s.machines.clear()
	var c = s.crew[0]
	c.pos = Vector2i(20,16)
	c.from = c.pos
	c.kcal = Sim.HUNGRY - 20
	# Build a dirt barrier at x=21 sealing off x>=22 where food is placed.
	for y in range(10, 17):
		var wall = Vector2i(21, y)
		s.cells[wall] = Sim.DIRT
		s.air.erase(wall)
	# Also seal x=19 so there is no way around.
	for y in range(10, 17):
		var left_wall = Vector2i(19, y)
		s.cells[left_wall] = Sim.BEDROCK
		s.air.erase(left_wall)
	s.revision += 1
	var food_cell = Vector2i(24,16)
	s.machines[food_cell] = Sim.BUSH
	s.food[food_cell] = 1800
	s.food_version += 1
	var dig_cell = Vector2i(21,16)
	expect(not s.has_reachable_food(c), "Food behind dirt wall is initially unreachable")
	expect(s.order(dig_cell, Sim.DIG) == "", "Issue dig order on dirt barrier")
	s.tick()
	expect(c.job == dig_cell and s.jobs[dig_cell].worker == 0, "Hungry Glimmer takes dig job when no food is reachable")
	var dug := false
	var ate := false
	for i in 260:
		s.tick()
		if not s.cells.has(dig_cell):
			dug = true
		if dug and c.kcal >= Sim.SATIATED:
			ate = true
			break
	expect(dug, "Hungry Glimmer completes dirt dig blocking food")
	expect(ate and c.starving == 0 and s.deaths == 0, "Hungry Glimmer reaches food and eats before starving")

func _initialize():
	run.call_deferred()

func run():
	test_tools()
	test_access()
	test_takeover()
	test_era()
	test_supply_to_build()
	test_hungry_dig_deadlock()
	var kb_iso = "res://.iso-keybinds-test.cfg"
	var hb_iso = "res://.iso-hotbar-test.cfg"
	var sv_iso = "res://.iso-save-test.dat"
	var game = load("res://main.tscn").instantiate()
	game.keybinds_path = kb_iso
	game.hotbar_path = hb_iso
	game.save_path = sv_iso
	game.persist_prefs = true
	root.add_child(game)
	game.speed = 0
	var p = Vector2i(16,16)
	game.sim.order(p,Sim.DIG)
	game._process(0.01)
	expect(game.actors.flashes.has(p),"Red feedback while paused")
	await process_frame
	game._process(0.65)
	expect(game.actors.flashes.is_empty(), "Flash expires without a game tick")
	# Actions & Buildings toolbar tabs.
	expect(game.sim.toolbar_for("actions") == [Sim.HARVEST, Sim.DIG, Sim.CANCEL], "Actions tab contains Gather, Dig, Clear")
	expect(game.sim.toolbar_for("buildings") == [Sim.NEST], "Buildings tab starts with Simple nest")
	game.sim.known["Ladder"] = true
	game.sim.known["Floor"] = true
	expect(game.sim.toolbar_for("buildings") == [Sim.NEST, Sim.LADDER, Sim.FLOOR], "Buildings tab gains Ladder and Floor")
	game.action("tab/buildings")
	expect(game.bar_tab == "buildings" and game.tool == Sim.NEST, "Switching to Buildings tab selects first building")
	game.action("tool" + str(Sim.DIG))
	expect(game.bar_tab == "actions" and game.tool == Sim.DIG, "Selecting Dig hotkey switches back to Actions tab")
	# Right-click quick cancel removes 1 queued tile without panning.
	var q = Vector2i(20, 17)
	game.sim.order(q, Sim.DIG)
	expect(game.sim.jobs.has(q), "Queued dig before right-click cancel")
	var screen_pos = game.board.get_transform() * (Vector2(q) * 24 + Vector2(12, 12))
	var press = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	press.position = screen_pos
	game._input(press)
	var release = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_RIGHT
	release.pressed = false
	release.position = screen_pos
	game._input(release)
	expect(not game.sim.jobs.has(q), "Short right-click cancels 1 queued tile")
	# Right-drag beyond threshold pans instead of canceling.
	game.sim.order(q, Sim.DIG)
	game._input(press)
	var motion = InputEventMouseMotion.new()
	motion.position = screen_pos + Vector2(20, 0)
	motion.relative = Vector2(20, 0)
	game._input(motion)
	var release_drag = InputEventMouseButton.new()
	release_drag.button_index = MOUSE_BUTTON_RIGHT
	release_drag.pressed = false
	release_drag.position = motion.position
	game._input(release_drag)
	expect(game.sim.jobs.has(q), "Right-drag pans without canceling tile")
	# System-only Shortcuts modal (no fixed tool rows).
	game.action("keys")
	expect(game.modal == "keys" and not game.BIND_ORDER.has("tool0"), "Shortcuts modal excludes fixed tool rows")
	game.action("bind/research")
	expect(game.rebinding == "research", "Clicking Research starts rebinding")
	var esc_key = InputEventKey.new()
	esc_key.keycode = KEY_ESCAPE
	esc_key.pressed = true
	game._input(esc_key)
	expect(game.rebinding == "" and game.keybinds["research"] == KEY_R, "Escape cancels system key rebind")
	game.action("bind/research")
	var g_key = InputEventKey.new()
	g_key.keycode = KEY_G
	g_key.pressed = true
	game._input(g_key)
	expect(game.keybinds["research"] == KEY_G, "Rebinds Research to G")
	# Keybinds saved to isolated temp file (never user://keybinds.cfg).
	expect(FileAccess.file_exists(kb_iso), "Keybind save writes to isolated temp path")
	game.reset_keybinds(false)
	expect(game.keybinds["research"] == KEY_R, "Reset restores system key default")
	game.load_keybinds(kb_iso)
	expect(game.keybinds["research"] == KEY_G, "System keybinds persist and reload from isolated path")
	game.action("back")
	# Dynamic toolbar number hotbar (1-9, 0).
	game.assigning_tool = Sim.DIG
	var six_key = InputEventKey.new()
	six_key.keycode = KEY_6
	six_key.pressed = true
	game._input(six_key)
	expect(game.hotbar.get(6) == Sim.DIG and game.slot_label_for_tool(Sim.DIG) == "6" and not game.hotbar.has(2), "Assigning Dig to 6 moves it off 2")
	expect(FileAccess.file_exists(hb_iso), "Hotbar save writes to isolated temp path")
	# Assigning another tool to 6 displaces Dig.
	game.assign_hotbar(6, Sim.HARVEST, false)
	expect(game.hotbar.get(6) == Sim.HARVEST and game.slot_label_for_tool(Sim.DIG) == "", "Reassigning 6 displaces previous tool")
	# Backspace clears a tool's assigned number.
	game.assigning_tool = Sim.HARVEST
	var bs_key = InputEventKey.new()
	bs_key.keycode = KEY_BACKSPACE
	bs_key.pressed = true
	game._input(bs_key)
	expect(game.slot_label_for_tool(Sim.HARVEST) == "" and not game.hotbar.has(6), "Backspace clears assigned number")
	# Hotbar persists and reloads.
	game.assign_hotbar(0, Sim.NEST, true)
	game.reset_hotbar(false)
	expect(game.hotbar.get(3) == Sim.NEST and not game.hotbar.has(0), "Reset restores default hotbar")
	game.load_hotbar(hb_iso)
	expect(game.hotbar.get(0) == Sim.NEST and not game.hotbar.has(3), "Hotbar assignments persist and reload from isolated path")
	# Toolbar synchronization on New Game and Load Game while preserving custom shortcuts/hotbar.
	game.action("tab/buildings")
	game.assigning_tool = Sim.DIG
	game.rebinding = "research"
	game.drag = Vector2i(20, 16)
	game.rmb_start = Vector2(10, 10)
	game.rmb_moved = true
	game.painting_schedule = true
	game.action("save")
	expect(FileAccess.file_exists(sv_iso), "Save writes to isolated temp save path")
	game.restart()
	expect(game.bar_tab == "actions" and game.tool == -1, "New game resets active tab to Actions and tool to Inspect mode")
	expect(game.assigning_tool == -1 and game.rebinding == "" and game.drag == null and game.rmb_start == null and not game.rmb_moved and not game.painting_schedule, "New game clears pending assignments and drag states")
	expect(game.keybinds["research"] == KEY_G and game.hotbar.get(0) == Sim.NEST, "New game preserves custom keybinds and hotbar")
	game.action("tab/buildings")
	game.assigning_tool = Sim.NEST
	game.drag = Vector2i(22, 16)
	game.action("load")
	expect(game.bar_tab == "actions" and game.tool == -1 and game.assigning_tool == -1 and game.drag == null, "Load game synchronizes tab to Actions and tool to Inspect mode")
	expect(game.keybinds["research"] == KEY_G and game.hotbar.get(0) == Sim.NEST, "Load game preserves custom keybinds and hotbar")
	# Multi-entity hover list & left-click cycling inspector.
	game.restart()
	var stack_cell := Vector2i(23, 16)
	game.sim.crew[0].pos = stack_cell
	game.sim.crew[0].from = stack_cell
	game.sim.crew[0].move = 0.0
	var stack_items: Array = game.inspect_items(stack_cell)
	expect(stack_items.size() == 4, "Hovering tile with Glimmer + Reed + Air + Background lists all 4 items")
	game.inspect_click(stack_cell)
	expect(game.selected_cell == stack_cell and game.selected_index == 0 and game.current_inspection().item.kind == "glimmer", "First left-click selects top item (Glimmer)")
	game.inspect_click(stack_cell)
	expect(game.selected_index == 1 and game.current_inspection().item.kind == "plant", "Second left-click cycles to second item (Plant)")
	game.inspect_click(stack_cell)
	expect(game.selected_index == 2 and game.current_inspection().item.kind == "air", "Third left-click cycles to third item (Air)")
	game.inspect_click(stack_cell)
	expect(game.selected_index == 3 and game.current_inspection().item.kind == "background", "Fourth left-click cycles to exposed Background Wall")
	game.inspect_click(stack_cell)
	expect(game.selected_index == 0, "Fifth left-click wraps back to first item")
	game.action("tool" + str(Sim.DIG))
	expect(game.tool == Sim.DIG and game.selected_cell == null, "Arming a tool clears inspection")
	game.action("tool" + str(Sim.DIG))
	expect(game.tool == -1, "Clicking active tool again returns to Inspect mode")
	for tmp in [kb_iso, hb_iso, sv_iso]:
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	print("Order tests finished with %d errors."%errors)
	quit(errors)
