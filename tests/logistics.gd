extends SceneTree

const Sim = preload("res://colony.gd")
var errors = 0

func expect(ok, message):
	if not ok:
		printerr("FAIL: ",message)
		errors += 1

func _initialize():
	run.call_deferred()

func capacity_test():
	var s = Sim.new()
	s.crew.resize(1)
	s.crew[0].age = 0
	s.drops.clear()
	s.drop(s.crew[0].pos,"Fiber",12)
	var site = Vector2i(24,16)
	s.known["Ladder"] = true
	# Override only this simulation's definition for a three-trip build.
	var definition = s.registry.get_building(Sim.LADDER).duplicate()
	definition.cost_amount = 12
	s.registry.buildings[Sim.LADDER] = definition
	expect(s.order(site,Sim.LADDER) == "", "Order oversized delivery")
	var loads = []
	for i in 120:
		s.tick()
		var kg = s.carrying_kg(s.crew[0])
		if not s.jobs.has(site):
			break
		var task = s.jobs[site]
		if kg > 0 and (loads.is_empty() or loads.back()[0] != task.delivered):
			loads.append([task.delivered,kg])
		expect(kg + task.delivered + s.ground_kg("Fiber") == 12,"Mass conserved every tick")
		expect(task.delivered == 12 or task.done == 0,"Await complete supply")
	expect(loads == [[0,5],[5,5],[10,2]] and s.machines.get(site) == Sim.LADDER,"Hatchling observes 5 kg limit across three trips")

func delivery_tests():
	var s = Sim.new()
	var a = Vector2i(31,16)
	var site = Vector2i(21,16)
	s.crew.resize(1)
	s.crew[0].pos = a
	s.drops.clear()
	s.drop(a,"Fiber",1)
	s.store_in_nest(Sim.HOME,"Fiber",3)
	expect(s.stock_of("Fiber") == 4,"Combine loose and stored fiber")
	expect(s.order(site,Sim.NEST) == "", "Reserve from multiple sources")
	expect(s.stock_of("Fiber") == 0 and s.ground_kg("Fiber") == 1 and s.fiber == 3,"Reserve without teleporting")
	s.known["Ladder"] = true
	expect(s.order(Vector2i(24,16),Sim.LADDER) != "", "Cannot double book")
	s.tick()
	var c = s.crew[0]
	expect(s.carrying_kg(c) == 1 and s.fiber == 3 and s.jobs[site].done == 0,"Nearest loose fiber first")
	expect(s.reserved_kg("Fiber") == 3 and s.stock_of("Fiber") == 0,"Cargo excluded once")
	s.tick()
	var slot = "res://.haul-test.dat"
	expect(s.save_game(slot),"Save a delivery in progress")
	var copy = Sim.new()
	expect(copy.load_game(slot) and copy.crew == s.crew and copy.jobs == s.jobs,"Reload cargo and site")
	var stop = c.pos
	s.order(site,Sim.CANCEL)
	expect(s.stock_of("Fiber") == 4 and s.drops.get(stop,{}).get("Fiber") == 1 and c.cargo.is_empty(),"Cancel en route")
	for i in 60:
		copy.tick()
		if copy.jobs[site].delivered > 0:
			break
	expect(copy.jobs[site].delivered == 1 and copy.jobs[site].done == 0,"No building on partial delivery")
	expect(copy.save_game(slot),"Save partial delivery")
	s = Sim.new()
	expect(s.load_game(slot),"Load partial delivery")
	s.order(site,Sim.CANCEL)
	expect(s.drops.get(site,{}).get("Fiber") == 1 and s.stock_of("Fiber") == 4,"Cancel drops only delivered mass")
	for i in 100: copy.tick()
	expect(copy.machines.get(site) == Sim.NEST and copy.fiber == 0 and copy.ground_kg("Fiber") == 0,"Finish from two sources")
	s = Sim.new()
	s.crew.resize(1)
	s.crew[0].pos = Sim.HOME
	s.drops.clear()
	s.store_in_nest(Sim.HOME,"Fiber",4)
	s.drop(a,"Fiber",4)
	expect(s.order(site,Sim.NEST) == "", "Reserve nest supplies")
	s.tick()
	expect(s.fiber == 0 and s.ground_kg("Fiber") == 4 and s.stock_of("Fiber") == 4,"Take closest nest before distant pile")
	s.crew[0].rest_due = true
	s.tick()
	expect(s.crew[0].cargo.is_empty() and s.ground_kg("Fiber") == 8 and s.stock_of("Fiber") == 4,"Rest drops cargo and retains reservation")
	for i in 100: s.tick()
	expect(s.machines.get(site) == Sim.NEST and s.stock_of("Fiber") == 4,"Resume after resting")
	s = Sim.new()
	s.order(Sim.HOME,Sim.CANCEL)
	expect(s.order(site,Sim.NEST) == "", "Rebuild from loose salvage with no storage")
	for i in 100: s.tick()
	expect(s.machines.get(site) == Sim.NEST,"Ground-only construction completed")
	s = Sim.new()
	s.drops.clear()
	s.drop(Vector2i(1,4),"Stone",10)
	expect(s.stock_of("Stone") == 0,"Inaccessible stone excluded")
	s.drop(a,"Stone",2)
	s.drop(a,"Fiber",1)
	s.known["Floor"] = true
	s.known["Leverage"] = true
	s.materials["Stone"] = true
	s.rp = 10
	s.order(Vector2i(21,15),Sim.FLOOR)
	expect(Sim.Research.learn(s,"Stone pick") != "", "Toolmaking respects reservations")
	s.order(Vector2i(21,15),Sim.CANCEL)
	expect(Sim.Research.learn(s,"Stone pick") == "" and s.stock_of("Stone") == 1 and s.stock_of("Fiber") == 0,"Toolmaking consumes free loose materials")
	s = Sim.new()
	s.jobs[site] = {"kind":Sim.NEST,"done":0.3,"worker":-1}
	s.fiber = 2
	s.save_game(slot)
	copy = Sim.new()
	expect(copy.load_game(slot) and copy.jobs[site].delivered == 4 and copy.stock_of("Fiber") == 2,"Legacy prepaid orders and unlocated stock")
	copy.order(site,Sim.CANCEL)
	expect(copy.stock_of("Fiber") == 6,"Refund a legacy order once")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))

func supply_routing_tests():
	# 1. Two piles: one near worker (away from site), one near site (farther from worker).
	# Worker at x=24, near_worker_pile at x=21 (3 steps west), near_site_pile at x=29 (5 steps east), site at x=31.
	# Via near_worker_pile (x=21): 24->22 (2) + 22->30 (8) = 10 steps.
	# Via near_site_pile (x=29): 24->28 (4) + 28->30 (2) = 6 steps (shorter total trip!).
	var s = Sim.new()
	s.crew.resize(1)
	s.drops.clear()
	s.known["Ladder"] = true
	var worker_pos = Vector2i(24,16)
	var near_worker_pile = Vector2i(21,16)
	var near_site_pile = Vector2i(29,16)
	var site = Vector2i(31,16)
	s.crew[0].pos = worker_pos
	s.crew[0].from = worker_pos
	s.drop(near_worker_pile, "Fiber", 2)
	s.drop(near_site_pile, "Fiber", 2)
	expect(s.order(site, Sim.LADDER) == "", "Queue ladder for shortest-total-route test")
	s.tick()
	expect(s.jobs[site].get("supply_source") == near_site_pile, "Scheduler retains near-site source for shorter total trip")
	var picked_near_site := false
	for i in 40:
		s.tick()
		if s.ground_kg("Fiber") == 2:
			picked_near_site = not s.drops.has(near_site_pile) and s.drops.has(near_worker_pile)
			break
	expect(picked_near_site, "Worker actually fetches from retained near-site source, not closer near-worker pile")
	for i in 40:
		s.tick()
		if not s.jobs.has(site):
			break
	expect(s.machines.get(site) == Sim.LADDER and s.drops.get(near_worker_pile,{}).get("Fiber",0) == 2, "Delivery completes leaving unused pile intact")
	# 2. Source invalidation mid-walk + partial delivery recalculation.
	s = Sim.new()
	s.crew.resize(1)
	s.drops.clear()
	s.known["Ladder"] = true
	var def = s.registry.get_building(Sim.LADDER).duplicate()
	def.cost_amount = 12
	s.registry.buildings[Sim.LADDER] = def
	s.crew[0].pos = Vector2i(24,16)
	s.crew[0].from = Vector2i(24,16)
	s.drop(near_worker_pile, "Fiber", 12)
	s.drop(near_site_pile, "Fiber", 6)
	expect(s.order(site, Sim.LADDER) == "", "Queue 12 kg ladder for invalidation & partial delivery test")
	s.tick()
	expect(s.jobs[site].get("supply_source") == near_site_pile, "Initial route targets near-site pile")
	# Simulate another consumer removing the chosen source while worker is en route.
	s.drops.erase(near_site_pile)
	s.tick()
	expect(s.jobs[site].get("supply_source") == near_worker_pile, "Invalidated source recalculates to remaining pile")
	for i in 220:
		s.tick()
		if not s.jobs.has(site):
			break
	expect(s.machines.get(site) == Sim.LADDER and s.ground_kg("Fiber") == 0 and s.fiber == 0, "Recalculated partial multi-trip delivery completes without duplication or negative stock")

func run():
	capacity_test()
	delivery_tests()
	supply_routing_tests()
	var a = Vector2i(20,16)
	var b = Vector2i(21,16)
	var s = Sim.new()
	expect(s.cost_amount(Sim.NEST) == 4 and s.block_yield(Sim.DIRT) == ["Dirt",2] and s.registry.get_tool("stone_pick") != null, "Imported definitions")
	expect(s.registry.get_material("Sunstone") == null and s.registry.get_material("Lumen core") == null, "Fantasy materials removed")
	s = Sim.new()
	s.crew.resize(1)
	s.drops.clear()
	s.drop(a,"Stone",55)
	expect(s.order(a,Sim.HARVEST) == "", "Manual pickup")
	for i in 8: s.tick()
	expect(s.carrying_kg(s.crew[0]) == 10 and s.rock == 0,"Carry before credit")
	for i in 180: s.tick()
	expect(s.rock == 40 and s.stored_kg(Sim.HOME) == 40 and s.ground_kg("Stone") == 15,"Nest capacity")
	s = Sim.new()
	s.store_in_nest(Sim.HOME,"Fiber",8)
	s.known["Floor"] = true
	expect(s.order(b,Sim.NEST) == "", "Reserve nest")
	expect(s.order(a,Sim.FLOOR) != "" and s.order(a+Vector2i.DOWN,Sim.DIG) != "", "Protect pending nest and ground")
	s.order(b,Sim.CANCEL)
	expect(s.check(a,Sim.FLOOR) == "" and s.check(a+Vector2i.DOWN,Sim.DIG) == "", "Release reservation")
	s = Sim.new()
	expect(s.order(Vector2i(1,4),Sim.DIG) == "", "Queue unreachable dig")
	for i in 75: s.tick()
	expect(s.rock == 2 and s.jobs.size() == 1,"Haul around unreachable jobs")
	var game = load("res://main.tscn").instantiate()
	game.persist_prefs = false
	root.add_child(game)
	game.speed = 0
	for c in game.sim.crew: c.fertility = Sim.EGG_COST-1
	game.sim.tick()
	game.refresh()
	await process_frame
	await process_frame
	expect(game.sim.eggs.size() == 3 and game.actors.get_egg_offsets(Sim.HOME).size() == 3, "Render three eggs")
	print("Logistics tests finished with ",errors," errors.")
	quit(errors)
