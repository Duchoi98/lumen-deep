extends SceneTree

const Sim = preload("res://colony.gd")
var errors = 0

func expect(ok, msg):
	if not ok:
		errors += 1
		printerr("FAIL: " + msg)

func run_100_cycle_simulation():
	print("=== 100-CYCLE UNACCELERATED ECOSYSTEM SIMULATION ===")
	var s = Sim.new()
	var total_cycles := 100
	var deaths_old_age := 0
	var deaths_starvation := 0
	var deaths_oxygen := 0
	var total_starvation_events := 0
	var peak_pop: int = s.crew.size()
	var min_o2_all := 1.0
	var min_food_all: int = s.stock()
	var first_egg_cycle := -1
	var first_hatch_cycle := -1
	var prev_starving = {}

	for cyc in range(1, total_cycles + 1):
		var o2_sum := 0.0
		var o2_min := 1.0
		var cyc_births_start: int = s.born
		var cyc_deaths_old := 0
		var cyc_deaths_starve := 0
		var cyc_deaths_o2 := 0
		var cyc_starve_events := 0
		for t in Sim.DAY:
			s.tick()
			var o2: float = s.oxygen()
			o2_sum += o2
			if o2 < o2_min:
				o2_min = o2
			if o2 < min_o2_all:
				min_o2_all = o2
			var cur_food: int = s.stock()
			if cur_food < min_food_all:
				min_food_all = cur_food
			if s.crew.size() > peak_pop:
				peak_pop = s.crew.size()
			if first_egg_cycle < 0 and s.laid > 0:
				first_egg_cycle = cyc
			if first_hatch_cycle < 0 and s.born > 0:
				first_hatch_cycle = cyc
			for c in s.crew:
				var was_starving: bool = prev_starving.get(c.name, false)
				var is_starving: bool = c.kcal == 0
				if is_starving and not was_starving:
					cyc_starve_events += 1
					total_starvation_events += 1
				prev_starving[c.name] = is_starving
			for note in s.notices:
				if note.ends_with("died of old age"):
					deaths_old_age += 1
					cyc_deaths_old += 1
				elif note.ends_with("died of starvation"):
					deaths_starvation += 1
					cyc_deaths_starve += 1
				elif note.ends_with("ran out of oxygen"):
					deaths_oxygen += 1
					cyc_deaths_o2 += 1
			s.notices.clear()
			if s.lost != "":
				break
		var adults := 0
		var hatchlings := 0
		for c in s.crew:
			if c.age >= Sim.MATURITY:
				adults += 1
			else:
				hatchlings += 1
		var avg_o2: float = o2_sum / float(Sim.DAY)
		var cyc_births: int = s.born - cyc_births_start
		if cyc % 10 == 0 or cyc_deaths_starve > 0 or cyc_deaths_o2 > 0 or s.lost != "":
			print("Cycle %3d | Pop: %d (A:%d H:%d) | Eggs: %d | Born: %d (+%d) | Deaths: %d (old:%d starv:%d o2:%d) | Food: %d | Spoiled: %d | AvgO2: %.3f (Min: %.3f) | StarvEv: %d" % [
				cyc, s.crew.size(), adults, hatchlings, s.eggs.size(), s.born, cyc_births,
				s.deaths, deaths_old_age, deaths_starvation, deaths_oxygen,
				s.stock(), s.spoiled, avg_o2, o2_min, cyc_starve_events
			])
		if s.lost != "":
			print("COLONY LOST at cycle %d: %s" % [cyc, s.lost])
			break

	print("100-Cycle Summary: living=%d eggs=%d born=%d deaths=%d (old_age=%d starvation=%d oxygen=%d) peak_pop=%d first_egg_cyc=%d first_hatch_cyc=%d min_food=%d min_o2=%.3f total_starve_events=%d lost='%s'" % [
		s.crew.size(), s.eggs.size(), s.born, s.deaths,
		deaths_old_age, deaths_starvation, deaths_oxygen,
		peak_pop, first_egg_cycle, first_hatch_cycle,
		min_food_all, min_o2_all, total_starvation_events, s.lost
	])
	expect(s.lost == "", "Colony survives 100 natural cycles without extinction")
	expect(s.crew.size() >= 3, "Colony sustains at least 3 living Glimmers at cycle 100")
	expect(s.born >= 6, "Colony achieves multi-generational replacement over 100 cycles")
	expect(deaths_starvation == 0, "Zero starvation deaths over 100 cycles")
	expect(deaths_oxygen == 0, "Zero oxygen deaths over 100 cycles")

func run_six_adult_sustained_test():
	print("=== 6-ADULT SUSTAINED FEEDING & OXYGEN TEST (20 CYCLES) ===")
	var s = Sim.new()
	# Add 3 more adult Glimmers (total 6 adults) on the starting ledge.
	for i in 3:
		var c = s.glimmer(["Nori", "Tarn", "Luma"][i], Vector2i([22, 27, 30][i], 16), i)
		c.age = Sim.MATURITY
		c.kcal = 900 + i * 100
		s.crew.append(c)
	expect(s.crew.size() == 6, "Six adult test starts with 6 adults")
	var cycles := 20
	var deaths_starve := 0
	var deaths_o2 := 0
	var deaths_old := 0
	var starve_events := 0
	var min_o2 := 1.0
	var min_kcal: int = Sim.MAX_KCAL
	var min_food: int = s.stock()
	var prev_starving = {}
	for cyc in range(1, cycles + 1):
		var o2_sum := 0.0
		for t in Sim.DAY:
			s.tick()
			var o2: float = s.oxygen()
			o2_sum += o2
			if o2 < min_o2:
				min_o2 = o2
			if s.stock() < min_food:
				min_food = s.stock()
			for c in s.crew:
				if c.kcal < min_kcal:
					min_kcal = c.kcal
				var was_s: bool = prev_starving.get(c.name, false)
				var is_s: bool = c.kcal == 0
				if is_s and not was_s:
					starve_events += 1
				prev_starving[c.name] = is_s
			for note in s.notices:
				if note.ends_with("died of starvation"):
					deaths_starve += 1
				elif note.ends_with("ran out of oxygen"):
					deaths_o2 += 1
				elif note.ends_with("died of old age"):
					deaths_old += 1
			s.notices.clear()
			if s.lost != "":
				break
		if cyc % 5 == 0 or s.lost != "":
			print("6-Adult Cycle %2d | Pop: %d | Food: %d | Spoiled: %d | AvgO2: %.3f (MinO2: %.3f) | MinKcal: %d | StarvEv: %d | Deaths(starv:%d o2:%d)" % [
				cyc, s.crew.size(), s.stock(), s.spoiled, o2_sum / float(Sim.DAY), min_o2, min_kcal, starve_events, deaths_starve, deaths_o2
			])
		if s.lost != "":
			break
	print("6-Adult Summary: living=%d min_food=%d min_kcal=%d min_o2=%.3f starve_events=%d deaths_starve=%d deaths_o2=%d" % [
		s.crew.size(), min_food, min_kcal, min_o2, starve_events, deaths_starve, deaths_o2
	])
	expect(s.crew.size() == 6 and deaths_starve == 0, "Six adult Glimmers are sustained by 3 native sunberry bushes without starvation")
	expect(deaths_o2 == 0, "Six adult Glimmers survive without oxygen deaths")

func _initialize():
	run_100_cycle_simulation()
	run_six_adult_sustained_test()
	print("Ecosystem tests finished with %d errors." % errors)
	quit(1 if errors else 0)
