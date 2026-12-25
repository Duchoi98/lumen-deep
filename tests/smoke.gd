extends SceneTree

const Sim = preload("res://colony.gd")
const Fixtures = preload("res://tests/fixtures.gd")
const SLOT = "res://.test-outpost.dat"
var errors = 0

func expect(ok,msg):
	if not ok:
		errors += 1
		printerr("FAIL: "+msg)

func advance(s,count):
	for n in count:
		s.tick()


func _initialize():
	run.call_deferred()

func check_travel(game, fps, speed, climb):
	game.action("new")
	Fixtures.industrial(game.sim)
	game.action("speed"+str(speed))
	var worker = game.sim.crew[0 if climb else 2]
	var direction = Vector2.DOWN if climb else Vector2.RIGHT
	if climb:
		worker.pos = Vector2i(22,16)
	var start = Vector2(worker.pos)
	var target = Vector2i(22,21) if climb else Vector2i(36,16)
	game.sim.order(target,Sim.DIG)
	game.sim.tick()
	var frames = floori(0.8 * fps / game.SPEEDS[speed])
	var max_error = 0.0
	for frame in frames:
		game._process(1.0/fps)
		var pos = Sim.worker_position(worker,game.actors.tick_fraction)
		var expected = start + direction * (frame+1) * 5.0 * game.SPEEDS[speed] / fps
		max_error = maxf(max_error,pos.distance_to(expected))
		if frame == 2:
			game.action("pause")
			game._process(0.2)
			expect(pos == Sim.worker_position(worker,game.actors.tick_fraction),"Mid-step pause")
			game.action("pause")
	if max_error >= 0.0001:
		print("Travel error ",max_error," cells, target ",target," worker ",worker)
	expect(max_error < 0.0001,"Continuous movement across four tiles at %d fps, %dx speed"%[fps,game.SPEEDS[speed]])

func run():
	var s = Sim.new()
	Fixtures.industrial(s)
	expect(s.order(Vector2i(26,17),0) != "", "Nest foundation is protected")
	expect(s.order(Vector2i(24,15),3) != "", "Floating dynamo rejected")
	expect(s.order(Vector2i(21,16),Sim.FLOOR) == "" and s.stock_of("Stone") == 16 and s.rock == 16, "Reserve stone")
	s.order(Vector2i(21,16),6)
	expect(s.stock_of("Stone") == 18 and s.jobs.is_empty(), "Refund canceled order")
	s.order(Vector2i(16,16),0)
	s.consume_available("Stone",13)
	Fixtures.legacy_machine(s,Vector2i(23,16),Sim.DYNAMO)
	Fixtures.legacy_machine(s,Vector2i(24,16),Sim.VENT)
	Fixtures.legacy_machine(s,Vector2i(28,16),Sim.FARM)
	advance(s,14)
	expect(s.save_game(SLOT),"Save")
	var loaded = Sim.new()
	expect(loaded.load_game(SLOT),"Reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT))
	expect(loaded.jobs == s.jobs and loaded.crew == s.crew,"Jobs and workers round-trip")
	for sim in [loaded,s]:
		advance(sim,60)
		Fixtures.gather(sim,"Stone",440)
	print("At 51s: O2 ",s.oxygen()," rock ",s.rock," food ",s.stock())
	expect(loaded.air == s.air and loaded.crew == s.crew,"Save resumes deterministically")
	expect(not s.won and s.jobs.is_empty() and s.supported() == 6,"Objective and native grove capacity")
	advance(s,1500)
	print("At 201s: O2 ",s.oxygen()," rock ",s.rock," food ",s.stock())
	expect(s.lost == "", "Colony survival")
	# Reserve additional storage and verify excavation + ladder building.
	expect(loaded.order(Vector2i(31,16),Sim.NEST) == "", "Order east storage")
	advance(loaded,100)
	expect(loaded.machines.get(Vector2i(31,16)) == Sim.NEST, "East nest ready")
	loaded.store_in_nest(Vector2i(31,16),"Fiber",30)
	loaded.store_in_nest(Sim.HOME,"Fiber",16)
	for x in range(36,40):
		loaded.order(Vector2i(x,16),Sim.DIG)
	advance(loaded,350)
	expect(not loaded.cells.has(Vector2i(39,16)),"Horizontal excavation completes")
	for y in range(16,19):
		loaded.order(Vector2i(15,y),Sim.DIG)
		advance(loaded,90)
		loaded.order(Vector2i(15,y),Sim.LADDER)
		advance(loaded,130)
	expect(loaded.machines.get(Vector2i(15,18)) == Sim.LADDER and loaded.lost == "", "Ladder excavation route works")
	var no_air = Sim.new()
	no_air.food.clear()
	for p in no_air.air:
		no_air.air[p] = 0.0
	advance(no_air,360)
	expect(no_air.lost.contains("oxygen"),"Empty air tanks end the game")
	var bridge = Sim.new()
	Fixtures.industrial(bridge)
	bridge.order(Vector2i(21,15),Sim.FLOOR)
	advance(bridge,100)
	expect(bridge.solid(Vector2i(21,15)),"Floor built")
	var rock_before_cancel = bridge.rock
	bridge.order(Vector2i(21,15),Sim.CANCEL)
	expect(bridge.rock == rock_before_cancel and bridge.air.has(Vector2i(21,15)) and bridge.drops[Vector2i(21,16)].Stone == 2,"Floor removal drops its mass onto the ground")
	bridge.order(Vector2i(21,16),Sim.HARVEST)
	advance(bridge,40)
	expect(bridge.rock == rock_before_cancel + 2,"Gather salvaged building stone")
	var u = Sim.new()
	for c in u.crew:
		c.fertility = Sim.EGG_COST - 600
	advance(u,700)
	for egg in u.eggs:
		egg.hatch = u.ticks + 300
	advance(u,400)
	expect(u.born == 3 and u.crew.size() == 6,"Grove supports the first hatch")
	var barren = Sim.new()
	barren.food.clear()
	advance(barren,1800)
	expect(barren.lost.contains("starvation"),"Nest without food dies out")
	var game = load("res://main.tscn").instantiate()
	game.persist_prefs = false
	root.add_child(game)
	await process_frame
	game.action("pause")
	expect(game.speed == 0, "Pause")
	for coord in [Vector2(600,818),Vector2(384,476),Vector2(576,476)]:
		for press in [true,false]:
			var e = InputEventMouseButton.new()
			e.position = coord
			e.pressed = press
			e.button_index = MOUSE_BUTTON_LEFT
			game._input(e)
		await process_frame
	expect(game.sim.jobs.size() == 2 and game.tool == Sim.HARVEST, "Mouse orders via toolbar")
	print("Mouse: ",game.sim.jobs)
	game.action("air")
	game.action("speed3")
	advance(game.sim,120)
	game.refresh()
	await process_frame
	expect(game.sim.fiber + game.sim.ground_kg("Fiber") == 4,"Harvested two reed clumps")
	Fixtures.gather(game.sim,"Fiber")
	expect(game.sim.fiber == 4,"Gathered or auto-hauled two fiber piles")
	game.action("research")
	await process_frame
	await process_frame
	expect(game.hud.buttons.has("learn/Fiber binding"),"Theory button enabled")
	game.action("learn/Fiber binding")
	game.action("back")
	expect(game.sim.unlocked(Sim.NEST),"Simple nest is unlocked from start")
	game.action("new")
	expect(game.sim.jobs.size() == 0 and game.speed == 1 and game.sim.fuel == 0,"Fresh start")
	game.set_process(false)
	for fps in [30,60,144]:
		for speed in [1,2,3]:
			check_travel(game,fps,speed,false)
			check_travel(game,fps,speed,true)
	print("Tested walking, climbing and pausing at 30, 60 and 144 fps at all speeds.")
	game.action("new")
	game.action("pause")
	var key = InputEventKey.new()
	key.keycode = KEY_D
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	for i in 15:
		game._process(1.0/60)
	expect(game.pan_velocity.x == game.PAN_SPEED,"Camera reaches full speed while paused")
	key.pressed = false
	Input.parse_input_event(key)
	await process_frame
	for i in 6:
		game._process(1.0/60)
	expect(game.pan_velocity == Vector2.ZERO,"Camera settles within 100 ms")
	expect(is_equal_approx((game.camera.x-game.START.x)*game.magnify,game.PAN_SPEED*0.25),"Quarter-second pan covers quarter PAN_SPEED screen pixels")
	print("Smoke tests finished with %d errors."%errors)
	quit(1 if errors else 0)
