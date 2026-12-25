extends SceneTree

const Sim = preload("res://colony.gd")
const Fixtures = preload("res://tests/fixtures.gd")
const Research = Sim.Research
var errors = 0

func expect(ok,msg):
	if not ok:
		printerr("FAIL: "+msg)
		errors += 1

func advance(s,count):
	for i in count:
		s.tick()

func study(s,name):
	var err = Research.learn(s,name)
	expect(err == "",name+"  "+err)

func start():
	var s = Sim.new()
	# Keep the initial food supply intact for the storage measurements.
	for c in s.crew:
		c.kcal = 1600
	expect(s.known.keys() == ["Simple nest"] and s.rp == 0 and s.rock == 0 and s.fiber == 0,"Starting invention is Simple nest")
	expect(s.toolbar() == [Sim.HARVEST,Sim.DIG,Sim.NEST,Sim.CANCEL],"Starting actions include Simple nest")
	expect(s.machines.get(Sim.HOME) == Sim.NEST and s.built_nest,"Starting 3-tile Simple nest placed at HOME")
	for tool in [Sim.LADDER,Sim.FLOOR,Sim.DYNAMO,Sim.VENT,Sim.FARM]:
		expect(s.order(Vector2i(21,16),tool) != "","Technology gate on %d"%tool)
	expect(s.order(Vector2i(16,16),Sim.DIG) != "","Cannot mine rock by hand")
	expect(s.order(Vector2i(25,17),Sim.DIG) != "","Protected 3-tile nest foundation (left)")
	expect(s.order(Vector2i(26,17),Sim.DIG) != "","Protected 3-tile nest foundation (center)")
	expect(s.order(Vector2i(27,17),Sim.DIG) != "","Protected 3-tile nest foundation (right)")
	s.order(Sim.REEDS[0],Sim.HARVEST)
	s.order(Sim.REEDS[0],Sim.CANCEL)
	expect(s.rp == 0,"No credit for a canceled order")
	for p in Sim.REEDS.slice(0,2):
		expect(s.order(p,Sim.HARVEST) == "","Gather reeds")
	advance(s,110)
	expect(s.fiber == 4 and s.stored_kg(Sim.HOME) >= 4,"Idle Pips auto-haul harvested fiber to starting Simple nest")
	expect(s.order(Sim.REEDS[0],Sim.HARVEST) != "","No immediate second cut")
	study(s,"Fiber binding")
	expect(Research.learn(s,"Fiber binding") != "","No double purchase")
	var second_nest = Vector2i(21,16)
	expect(s.order(second_nest,Sim.NEST) == "" and s.stock_of("Fiber") == 0 and s.fiber == 4,"Reserve four fiber for a second 3-tile Simple nest")
	s.order(second_nest,Sim.CANCEL)
	expect(s.fiber == 4,"Return fiber on cancellation")
	return s

func expand():
	expect(Research.missing(Sim.new(),"Leverage").contains("stone"),"Requires finding stone")
	var s = start()
	s.order(Sim.REEDS[2],Sim.HARVEST)
	s.order(Sim.REEDS[3],Sim.HARVEST)
	s.order(Vector2i(20,17),Sim.DIG)
	advance(s,210)
	expect(s.dirt == 2 and s.stored_kg(Sim.HOME) > 0,"Idle Pips auto-haul ground drops to Simple nest")
	expect(s.rock >= 1 and s.materials.has("Stone"),"Idle Pips auto-haul loose stone for a pick")
	# Low stamina sends a Pip to rest in Simple nest and restores stamina
	s.crew[0].stamina = 0.15
	advance(s,110)
	expect(s.crew[0].stamina > 0.9,"Low stamina triggers nest rest and recovery")
	study(s,"Leverage")
	study(s,"Stone pick")
	var rock_before = s.rock
	s.order(Vector2i(16,16),Sim.DIG)
	s.order(Vector2i(36,16),Sim.DIG)
	advance(s,210)
	Fixtures.gather(s,"Stone")
	expect(s.rock > rock_before,"Stone mined and collected after Stone pick")
	for x in [16,36]:
		s.order(Vector2i(x,15),Sim.DIG)
	# Mine two ordinary rock cells on the east side for building stone.
	for x in [37,38,39]:
		s.order(Vector2i(x,16),Sim.DIG)
	advance(s,280)
	Fixtures.gather(s,"Stone")
	s.order(Vector2i(21,17),Sim.DIG)
	s.order(Vector2i(22,17),Sim.DIG)
	advance(s,120)
	study(s,"Ladder")
	expect(s.order(Vector2i(22,17),Sim.LADDER) == "","Ladder uses fiber")
	s.order(Vector2i(22,18),Sim.DIG)
	advance(s,200)
	expect(s.machines.get(Vector2i(22,17)) == Sim.LADDER,"Ladder built")
	for p in Sim.REEDS:
		s.order(p,Sim.HARVEST)
	advance(s,250)
	study(s,"Floor")
	expect(s.known.size() == 6,"Stone-age research complete")
	for kind in [Sim.DYNAMO,Sim.VENT,Sim.FARM]:
		expect(not s.unlocked(kind) and s.order(Vector2i(24,16),kind) != "", "No powered construction")
	expect(s.order(Vector2i(21,15),Sim.FLOOR) == "", "Build a stone floor")
	expect(s.order(Vector2i(30,16),Sim.NEST) != "", "Plants still block nest placement")
	advance(s,200)
	expect(s.machines.get(Vector2i(21,15)) == Sim.FLOOR, "Stone floor completed")
	print("From scratch: ",s.actions," completed actions, ",s.known.size()," discoveries and inventions, ",s.rp," unspent RP")

func provisions():
	var s = start()
	var stock_before = s.stock()
	for c in s.crew:
		c.kcal = Sim.MAX_KCAL-1
	s.meal_plan = 0
	s.order(Sim.SHRUBS[1],Sim.HARVEST)
	advance(s,38)
	expect(s.loose_at(Sim.SHRUBS[1]) != null and s.stock() == stock_before,"Fresh harvest on ground")
	advance(s,100)
	expect(s.stored(Sim.HOME) == Sim.NEST_CAP,"Idle hauling to nest")
	s.order(Sim.SHRUBS[2],Sim.HARVEST)
	advance(s,120)
	expect(s.stored(Sim.HOME) == 1200 and s.loose_at(Sim.SHRUBS[2]) != null,"Storage limit")
	var path = "res://.origins-test.dat"
	expect(s.save_game(path),"Save")
	var copy = Sim.new()
	expect(copy.load_game(path),"Reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	expect(copy.piles == s.piles and copy.known == s.known and copy.rp == s.rp and copy.reeds == s.reeds,"Save freshness, materials and knowledge")
	for i in Sim.DAY: s.age_supplies()
	expect(s.spoiled == 1200 and s.stored(Sim.HOME) == 1200,"Ground food spoils first")
	for i in Sim.DAY: s.age_supplies()
	expect(s.spoiled == 2400 and s.piles.is_empty(),"Storage still spoils")
	for c in copy.crew:
		c.stamina = 0.15
	advance(copy,40)
	expect(copy.beds_used(Sim.HOME) == 3,"Three tired sleepers share one Simple nest")
	advance(copy,90)
	expect(copy.beds_used(Sim.HOME) == 0 and copy.crew[0].stamina > 0.9,"Beds released once stamina recovers")
	var hand = Sim.new()
	hand.machines.erase(Sim.HOME)
	for c in hand.crew: c.kcal = 1700
	hand.order(Vector2i(20,17),Sim.DIG)
	advance(hand,100)
	expect(hand.ground_kg("Dirt") == 0,"Slow hand digging")
	advance(hand,30)
	expect(hand.ground_kg("Dirt") == 2 and hand.rock == 0,"Dirt yields only dirt after twelve seconds")

func materials():
	var s = Sim.new()
	s.machines.erase(Sim.HOME)
	var p = Vector2i(20,17)
	for c in s.crew: c.kcal = 1600
	s.order(p,Sim.DIG)
	advance(s,130)
	expect(s.drops.get(p) == {"Dirt":2} and s.dirt == 0 and s.rp == 1,"No stone or mineral RP from dirt")
	s.order(p,Sim.HARVEST)
	s.order(p,Sim.CANCEL)
	expect(s.drops.get(p) == {"Dirt":2} and s.dirt == 0,"Cancel leaves the pile intact")
	s.machines[Sim.HOME] = Sim.NEST
	s.drops.erase(Sim.LEDGE_STONES[0])
	s.drops.erase(Sim.LEDGE_STONES[1])
	s.order(p,Sim.HARVEST)
	advance(s,30)
	expect(s.dirt == 2 and s.rock == 0 and not s.drops.has(p),"Only one transfer to inventory")
	expect(s.order(p,Sim.HARVEST) != "","Empty ground cannot be collected twice")
	# Remove a support while a pickup is pending. A fall can merge unlike materials.
	s.drop(p,"Dirt",2)
	s.drop(p,"Dirt",2)
	s.order(p,Sim.HARVEST)
	var bottom = Vector2i(20,20)
	s.drop(bottom,"Stone",3)
	s.open_cell(p+Vector2i.DOWN,0.5)
	expect(not s.jobs.has(p) and not s.drops.has(p),"Moved pile releases its obsolete pickup")
	expect(s.drops.get(bottom) == {"Dirt":4,"Stone":3},"Stacks retain their mass after a fall")
	s.known["Floor"] = true
	expect(s.order(bottom,Sim.FLOOR) != "","Floors cannot bury piles")
	var path = "res://.materials-test.dat"
	expect(s.save_game(path),"Save dry piles")
	var restored = Sim.new()
	expect(restored.load_game(path),"Load dry piles")
	expect(restored.dirt == 2 and restored.drops == s.drops,"Saved pile and collected mass match")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	expect(Sim.fruit_mass(300) == "300 g" and Sim.fruit_mass(1200) == "1.2 kg","Food weights match calories")
	# Pre-mass saves need an accessible stone source without gaining a free pick.
	var old = Sim.new()
	var data = {}
	for key in Sim.RESEARCH_STATE: data[key] = old.get(key)
	var file = FileAccess.open(path,FileAccess.WRITE)
	file.store_var(data)
	file.close()
	expect(restored.load_game(path) and restored.ground_kg("Stone") == 2 and restored.dirt == 0,"Earlier save gets two loose stones")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _initialize():
	expand()
	provisions()
	materials()
	print("Origins tests finished with %d errors."%errors)
	quit(1 if errors else 0)
