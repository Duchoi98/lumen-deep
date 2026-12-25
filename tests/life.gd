extends SceneTree

const Sim = preload("res://colony.gd")
var errors = 0

func expect(ok,msg):
	if not ok:
		errors += 1
		printerr("FAIL: "+msg)

func run_ticks(s,count):
	for i in count:
		s.tick()

func check_feeding():
	var s = Sim.new()
	var first = s.crew[0]
	expect(s.meal_plan == 0,"New colony defaults to Hunger only")
	s.order(Vector2i(20,17),Sim.DIG)
	first.kcal = Sim.HUNGRY+3
	run_ticks(s,2)
	expect(first.job != null and not first.seeking,"Works above hunger threshold")
	run_ticks(s,1)
	expect(first.seeking and not first.feast and first.job == null,"Hungry Glimmer releases work without feasting")
	var before = s.stock()
	while first.kcal < Sim.SATIATED and s.ticks < 50:
		s.tick()
	expect(first.kcal == Sim.SATIATED and not s.well_fed(first),"Hunger eating stops at satiated without Well fed")
	expect(first.pos.distance_squared_to(Sim.SHRUBS[0]) <= 2,"Walks to fruit")
	expect(before-s.stock() == Sim.SATIATED-(Sim.HUNGRY+3-s.ticks),"Only the missing calories to satiated are eaten")
	# Scheduled Eat block pushes reserves to MAX_KCAL and grants Well fed (with +25% calorie burn).
	var feast_sim = Sim.new()
	feast_sim.set_schedule_block(6, Sim.SCHED_EAT)
	feast_sim.ticks = 6 * Sim.BLOCK_TICKS - 1
	var f0 = feast_sim.crew[0]
	feast_sim.tick()
	expect(f0.seeking and f0.feast,"Eat block triggers feast")
	while f0.kcal < Sim.MAX_KCAL and feast_sim.ticks < 6 * Sim.BLOCK_TICKS + 60:
		feast_sim.tick()
	expect(f0.kcal == Sim.MAX_KCAL and feast_sim.well_fed(f0) and not f0.feast,"Eat block fills to MAX_KCAL for Well fed")
	expect(f0.fed_until - feast_sim.ticks == Sim.DAY,"Full belly grants one cycle")
	var start_kcal = f0.kcal
	feast_sim.apply_schedule_preset("auto")
	run_ticks(feast_sim, 40)
	expect(start_kcal - f0.kcal == 50,"Well fed burns 25% extra calories (50 kcal per 40 ticks)")
	var expiry = f0.fed_until
	feast_sim.ticks = expiry-1
	expect(feast_sim.egg_rate(f0) == 2 and feast_sim.productivity(f0) == 1.25,"Both bonuses last to the final tick")
	feast_sim.ticks = expiry
	expect(feast_sim.egg_rate(f0) == 1 and feast_sim.productivity(f0) == 1.0,"Both bonuses expire together")
	f0.kcal = 0
	expect(feast_sim.egg_rate(f0) == 0,"Starvation suspends reproduction")
	# 24-block daily schedule: Work/Auto, Eat, Sleep blocks + save/load round trip.
	expect(Sim.SCHEDULE_BLOCKS == 24 and Sim.BLOCK_TICKS == 50,"24 equal 50-tick blocks per cycle")
	expect(Sim.HUNGRY == 360 and is_equal_approx(Sim.STAMINA_LOW, 0.2),"Unified 20% thresholds for hunger and tiredness")
	expect(Sim.FOOD_UNIT_KCAL == 300 and Sim.NEST_FOOD_UNITS == 4 and Sim.food_units(1200) == 4 and Sim.food_units(300) == 1,"Food units map 300 kcal per unit and 4 units per nest")
	var sched_sim = Sim.new()
	sched_sim.apply_schedule_preset("balanced")
	sched_sim.crew[0].stamina = 0.6
	sched_sim.ticks = 5 * Sim.BLOCK_TICKS - 1
	sched_sim.tick()
	expect(not sched_sim.crew[0].seeking and not sched_sim.crew[0].rest_due,"Work block keeps default auto behavior")
	sched_sim.ticks = 6 * Sim.BLOCK_TICKS - 1
	sched_sim.tick()
	expect(sched_sim.crew[0].seeking and sched_sim.crew[0].feast,"Block 6 Eat triggers scheduled feast")
	sched_sim.ticks = 18 * Sim.BLOCK_TICKS - 1
	sched_sim.tick()
	expect(sched_sim.crew[0].rest_due,"Block 18 Sleep triggers scheduled rest")
	var spath = "res://.sched-test.dat"
	expect(sched_sim.save_game(spath),"Save 24-block schedule")
	var scopy = Sim.new()
	expect(scopy.load_game(spath) and scopy.schedule == sched_sim.schedule,"Reload 24-block schedule")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(spath))
	var plain = Sim.new()
	var fed = Sim.new()
	fed.crew[0].fed_until = Sim.DAY
	for colony in [plain,fed]:
		colony.order(Vector2i(20,17),Sim.DIG)
		run_ticks(colony,10)
	expect(is_equal_approx(fed.jobs[Vector2i(20,17)].done,1.25*plain.jobs[Vector2i(20,17)].done),"Bonus applies to real digging progress")

func check_generations():
	var base = Sim.new()
	base.crew.resize(1)
	var parent = base.crew[0]
	parent.age = 0
	# Simulate adequate portions that never fill the stomach.
	while parent.age < Sim.LIFESPAN:
		parent.age += 1
		base.ticks += 1
		base.advance_lives()
		if parent.age == Sim.MATURITY-1:
			expect(parent.fertility == 0,"Hatchlings have no egg progress")
		if parent.age == Sim.MATURITY+Sim.EGG_COST:
			expect(parent.offspring == 1,"Fed adult lays at base rate without a full stomach")
	expect(parent.offspring == 1 and base.deaths == 1 and base.born == 1,"Natural lifetime replaces the parent")
	var nest = Sim.new()
	nest.crew.resize(1)
	nest.crew[0].age = Sim.LIFESPAN-1
	nest.crew[0].fertility = Sim.EGG_COST-1
	nest.tick()
	expect(nest.crew.is_empty() and nest.lost == "" and nest.eggs.size() == 1,"An egg keeps an empty nest alive")
	run_ticks(nest,Sim.INCUBATION-1)
	expect(nest.crew.is_empty(),"Egg waits for full incubation")
	nest.tick()
	expect(nest.crew.size() == 1 and nest.crew[0].age == 0,"Egg hatches on time")
	nest.order(Vector2i(20,17),Sim.DIG)
	run_ticks(nest,160)
	expect(nest.dirt + nest.ground_kg("Dirt") == 2,"Hatched Glimmer takes work")
	var team = Sim.new()
	team.order(Vector2i(35,15),Sim.DIG)
	team.crew[0].age = Sim.LIFESPAN-1
	team.tick()
	expect(team.jobs[Vector2i(35,15)].worker == 1,"Jobs follow survivors after a death")
	run_ticks(team,160)
	expect(team.dirt + team.ground_kg("Dirt") == 2,"Survivor finishes the original order")

func check_expansion():
	var s = Sim.new()
	s.apply_schedule_preset("balanced")
	preload("res://tests/fixtures.gd").industrial(s)
	s.consume_available("Stone",16)
	s.order(Vector2i(36,16),Sim.DIG)
	s.order(Vector2i(16,16),Sim.DIG)
	preload("res://tests/fixtures.gd").legacy_machine(s,Vector2i(19,16),Sim.DYNAMO)
	preload("res://tests/fixtures.gd").legacy_machine(s,Vector2i(23,16),Sim.VENT)
	preload("res://tests/fixtures.gd").legacy_machine(s,Vector2i(30,16),Sim.FARM)
	s.order(Sim.LEDGE_STONES[0],Sim.HARVEST)
	run_ticks(s,120)
	for c in s.crew:
		c.fertility = Sim.EGG_COST - 600
	run_ticks(s,700)
	for egg in s.eggs:
		egg.hatch = s.ticks + 300
	run_ticks(s,2400)
	expect(s.supported() == 6 and s.born == 3 and s.crew.size() == 6,"Native grove supports six adults")
	for c in s.crew:
		expect(c.kcal > 0,"Expanded nest feeds "+c.name)

func check_old_save():
	var legacy = Sim.new()
	var data = {"meals":9}
	for p in Sim.SHRUBS:
		legacy.machines.erase(p)
	for c in legacy.crew:
		for key in ["age","color","kcal","fertility","fed_until","starving","seeking","eating","source","offspring"]:
			c.erase(key)
		c.hunger = 0
	for key in Sim.BASE_STATE:
		data[key] = legacy.get(key)
	var path = "res://.migration-test.dat"
	var file = FileAccess.open(path,FileAccess.WRITE)
	file.store_var(data)
	file.close()
	var s = Sim.new()
	expect(s.load_game(path),"Read previous save format")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	expect(s.supported() == 6 and s.stock() == 9000,"Restore native grove (feeds 6) and convert meals")
	run_ticks(s,400)
	expect(s.well_fed(s.crew[0]),"Converted founders can feed")

func check_hatchling_calories():
	# Deterministic integer calorie consumption for hatchlings vs adults (normal and Well Fed).
	var s = Sim.new()
	s.crew.resize(1)
	s.food.clear()
	var h = s.crew[0]
	h.age = 0
	h.kcal = 1800
	h.fed_until = 0
	var burned_normal := 0
	for t in range(1, Sim.DAY + 1):
		burned_normal += s.calorie_burn(h, t)
	expect(burned_normal == Sim.HATCHLING_KCAL_PER_CYCLE, "Normal hatchling burns exactly 600 kcal/cycle")
	h.fed_until = Sim.DAY + 10
	s.ticks = 0
	var burned_fed := 0
	for t in range(1, Sim.DAY + 1):
		burned_fed += s.calorie_burn(h, t)
	expect(burned_fed == 750, "Well fed hatchling burns exactly 750 kcal/cycle (+25%)")
	h.age = Sim.MATURITY
	h.fed_until = 0
	var burned_adult := 0
	for t in range(1, Sim.DAY + 1):
		burned_adult += s.calorie_burn(h, t)
	expect(burned_adult == Sim.ADULT_KCAL_PER_CYCLE, "Adult at maturity burns exactly 1,200 kcal/cycle")
	# Forecast distinguishes adults vs hatchlings.
	var f = Sim.new()
	expect(f.supported() == 6 and f.food_production_per_cycle() == 7200, "3 native bushes produce 7,200 kcal/cycle (feeds 6 adults)")
	expect(f.demand_kcal_per_cycle(false) == 3600, "3 adult founders demand 3,600 kcal/cycle")
	f.crew.append(f.glimmer("Hatch", Sim.HOME, 0))
	expect(f.demand_kcal_per_cycle(false) == 4200, "3 adults + 1 hatchling demand 4,200 kcal/cycle")

func _initialize():
	check_hatchling_calories()
	check_feeding()
	check_generations()
	check_old_save()
	check_expansion()
	expect(Sim.LIFESPAN == 40 * Sim.DAY and Sim.MATURITY == 4 * Sim.DAY and Sim.EGG_COST == 26 * Sim.DAY and Sim.INCUBATION == 3 * Sim.DAY,"Early Stone Age 40-cycle lifespan proportions")
	var s = Sim.new()
	var founders = s.crew.duplicate()
	for i in 6:
		run_ticks(s,600)
		print("Day ",s.elapsed/120," population ",s.crew.size()," eggs ",s.eggs.size()," born ",s.born," food ",s.stock()," oxygen ",snappedf(s.oxygen(),0.01)," deaths ",s.deaths)
		for c in founders:
			expect(c.kcal > 0 and c.starving == 0,"Grove sustains founders on Work/Auto")
	# Fast-forward to replacement egg laying and verify egg persistence + steady 3-Glimmer replacement.
	for c in founders:
		c.age = Sim.MATURITY + Sim.EGG_COST - 600
		c.fertility = Sim.EGG_COST - 600
	run_ticks(s,600)
	expect(s.laid == 3 and s.eggs.size() == 3,"Three fed founders lay one replacement egg each")
	expect(s.save_game("res://.egg-test.dat"),"Save eggs")
	var other = Sim.new()
	expect(other.load_game("res://.egg-test.dat"),"Load eggs")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("res://.egg-test.dat"))
	expect(other.eggs == s.eggs and other.food == s.food and other.crew == s.crew,"Egg and calorie state round trip")
	for egg in s.eggs:
		egg.hatch = s.ticks + 300
	for c in founders:
		c.age = Sim.LIFESPAN - 600
	run_ticks(s,600)
	for c in founders:
		expect(c.offspring == 1,"Each founder laid exactly one replacement egg")
		expect(c.age == Sim.LIFESPAN,"Founders reached old age")
	expect(s.born == 3 and s.crew.size() == 3,"Three-bush grove holds steady at 3 Glimmers on Work/Auto")
	# Turning on scheduled Eat blocks with only 3 bushes accelerates fertility and drains food faster.
	var steady = Sim.new()
	var over = Sim.new()
	over.apply_schedule_preset("balanced")
	run_ticks(steady, 3600)
	run_ticks(over, 3600)
	expect(over.crew[0].fertility > steady.crew[0].fertility and over.stock() < steady.stock(),"Scheduled feasts boost fertility and drain a 3-bush grove")
	print("Life tests finished with %d errors."%errors)
	quit(1 if errors else 0)
