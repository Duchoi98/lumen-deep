extends RefCounted

# Issue ordinary Gather orders, including on piles that fell down a shaft.
static func gather(s,material,ticks = 120):
	for p in s.drops.keys():
		if s.drops[p].has(material):
			s.order(p,s.HARVEST)
	for i in ticks:
		s.tick()

# Late-game regression tests keep the original mine shaft layout.
# origins.gd covers the path from bare paws to researched construction.
static func industrial(s):
	for key in s.Research.INVENTIONS.keys()+s.Research.THEORIES.keys():
		s.known[key] = true
	for p in s.reeds:
		s.machines.erase(p)
	s.reeds.clear()
	s.store_in_nest(s.HOME,"Stone",16)
	s.store_in_nest(s.HOME,"Fiber",4)
	s.built_nest = true
	s.machines[s.HOME] = s.NEST
	for y in range(16,21):
		var p = Vector2i(22,y)
		s.open_cell(p,0.95)
		s.machines[p] = s.LADDER

# Only historical saves can contain powered buildings.
static func legacy_machine(s,p,kind):
	s.machines[p] = kind
	if kind == s.FARM:
		s.food[p] = 0
	s.power()
