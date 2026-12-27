extends "res://art.gd"

const GlimmerScene = preload("res://scenes/world/Glimmer.tscn")
const MachineScene = preload("res://scenes/world/Machine.tscn")
const PlantScene = preload("res://scenes/world/Plant.tscn")

var registry
var t = 0.0
var tick_fraction = 0.0
var overlay = false
var selection = []
var inspected_cell = null
var inspected_kind: String = ""
var tool = -1
var bursts = []
var flashes = {}
const COATS = [0xc9ab87, 0xa3a8a1, 0x91a385]
const SHADE = 0x0e1629

var _plants_root := Node2D.new()
var _machines_root := Node2D.new()
var _glimmers_root := Node2D.new()
var _plant_pool: Array = []
var _machine_pool: Array = []
var _glimmer_pool: Array = []
var _pools_ready: bool = false

# Reversible environmental art preview visibility flags (presentation-only; simulation state is untouched).
var show_sunberry: bool = true
var show_fiber_plant: bool = true
var show_simple_nest: bool = true
var show_selection_outlines: bool = true

func _ready() -> void:
	_ensure_pools()

func _ensure_pools() -> void:
	if _pools_ready:
		return
	_plants_root.name = "Plants"
	_plants_root.z_index = -3
	add_child(_plants_root)

	_machines_root.name = "Machines"
	_machines_root.z_index = -2
	add_child(_machines_root)

	_glimmers_root.name = "Glimmers"
	_glimmers_root.z_index = -1
	add_child(_glimmers_root)
	_pools_ready = true

func _acquire(pool: Array, root: Node2D, scene: PackedScene, index: int) -> Node2D:
	while pool.size() <= index:
		var inst := scene.instantiate()
		root.add_child(inst)
		pool.append(inst)
	var node: Node2D = pool[index]
	node.visible = true
	return node

func _hide_unused(pool: Array, used_count: int) -> void:
	for i in range(used_count, pool.size()):
		var node: Node2D = pool[i]
		node.visible = false
		if "light" in node and node.light != null:
			node.light.enabled = false

func sync_entities(speed_scale: float = 1.0) -> void:
	if sim == null:
		return
	_ensure_pools()

	# 1. Pooled Plants (reeds + sunberry bushes)
	var p_idx := 0
	if show_fiber_plant:
		var reed_def = registry.get_plant("reed") if registry != null else null
		for p in sim.reeds:
			var node := _acquire(_plant_pool, _plants_root, PlantScene, p_idx)
			var rem: int = int(sim.reeds[p]) - int(sim.ticks)
			var reed_state := "ripe" if rem <= 0 else ("harvested" if rem > int(Sim.DAY * 0.45) else "regrowing")
			node.sync(Vector2(p.x * T + 12, p.y * T + 24), "reed", reed_def, rem <= 0, speed_scale, reed_state)
			p_idx += 1

	if show_sunberry:
		var bush_def = registry.get_plant("sunberry") if registry != null else null
		for p in sim.food:
			if sim.machines.get(p) == Sim.BUSH:
				var node := _acquire(_plant_pool, _plants_root, PlantScene, p_idx)
				var kcal: int = int(sim.food[p])
				var bush_state := "depleted" if kcal <= 0 else ("growing" if kcal < 900 else ("mature" if kcal < 2400 else "abundant"))
				node.sync(Vector2(p.x * T + 12, p.y * T + 24), "sunberry", bush_def, kcal > 0, speed_scale, bush_state)
				p_idx += 1
	_hide_unused(_plant_pool, p_idx)

	# 2. Pooled Machines (nest, dynamo, aerator, farm — ladders/floors live on CavernView's TileMapLayer)
	var m_idx := 0
	for p in sim.machines:
		var kind: int = sim.machines[p]
		if kind == Sim.NEST and not show_simple_nest:
			continue
		if kind in [Sim.NEST, Sim.DYNAMO, Sim.VENT, Sim.FARM]:
			var bdef = registry.get_building(kind) if registry != null else null
			var node := _acquire(_machine_pool, _machines_root, MachineScene, m_idx)
			node.sync(sim, p, kind, bdef, speed_scale)
			m_idx += 1
	_hide_unused(_machine_pool, m_idx)

	# 3. Pooled Glimmers
	var g_idx := 0
	for i in sim.crew.size():
		var c: Dictionary = sim.crew[i]
		var node := _acquire(_glimmer_pool, _glimmers_root, GlimmerScene, g_idx)
		node.sync(sim, c, i, tick_fraction, speed_scale, registry)
		g_idx += 1
	_hide_unused(_glimmer_pool, g_idx)

func _draw() -> void:
	if sim == null:
		return
	for i in 90:
		var x = 280 + fposmod(i * 81.36 + t * 2, 730)
		var y = 200 + fposmod(i * 51.82 - t * 3, 450)
		if sim.air.has(Vector2i(x / T, y / T)):
			b(x, y, 1, 1, Color(0.7, 1, 0.85, 0.5 + 0.4 * sin(i + t)))

	for batch in sim.piles:
		if not batch.stored and batch.carrier == "":
			var x = batch.pos.x * T + 12
			var y = batch.pos.y * T + 24
			for d in [-5, 0, 5]:
				var yy = y - 5 if d == 0 else y - 2
				b(x + d - 3, yy - 5, 6, 6, SHADE)
				b(x + d - 2, yy - 4, 4, 4, 0xff5943)
				b(x + d - 1, yy - 4, 2, 1, 0xffdf87)
			b(x - 8, y - 13, 16, 3, SHADE)
			b(x - 7, y - 12, ceili(14.0 * batch.life / (2 * Sim.DAY)), 1, 0xff6a54 if batch.life < Sim.DAY / 2 else 0xa3e974)
	var slots = {}
	for egg in sim.eggs:
		var p = egg.pos
		var index = slots.get(p, 0)
		slots[p] = index + 1
		var spread = get_egg_offsets(p)
		var x = p.x * T + 12 + spread[index % 3]
		var y = p.y * T + 20 - 8 * (index / 3)
		b(x - 4, y - 7, 8, 7, SHADE)
		b(x - 3, y - 8, 6, 7, COATS[egg.color])
		b(x - 2, y - 9, 4, 5, 0xffefd3)
		b(x + 1, y - 5, 1, 2, 0xffefcb)
	for p in sim.jobs:
		var j = sim.jobs[p]
		var x = p.x * T
		var y = p.y * T
		var w_px = 3 * T if j.kind == Sim.NEST else T
		var x0 = x - T if j.kind == Sim.NEST else x
		var supplying = sim.needs_supply(j)
		b(x0, y, w_px, T, Color(0.24, 0.85, 0.78, 0.18) if supplying else Color(1, 0.72, 0.22, 0.22))
		draw_rect(Rect2(x0 + 1, y + 1, w_px - 2, 22), ink(0x54e6d0 if supplying else 0xffcc6e), false, 1)
		if j.kind == Sim.DIG:
			pixel_line(x + 6, y + 6, x + 16, y + 16, 0xffd480, 2)
			pixel_line(x + 16, y + 6, x + 6, y + 16, 0xffd480, 2)
		elif j.kind in [Sim.HARVEST, Sim.COLLECT]:
			pixel_line(x + 5, y + 11, x + 10, y + 16, 0xffdf87, 2)
			pixel_line(x + 10, y + 16, x + 18, y + 6, 0xffdf87, 2)
		elif j.kind == Sim.LADDER:
			ladder(x, y)
		elif j.kind == Sim.FLOOR:
			b(x + 2, y + 2, 20, 5, 0xadbcc8)
		elif j.kind == Sim.NEST:
			b(x0 + 4, y + 10, w_px - 8, 12, Color(0.76, 0.60, 0.35, 0.45))
		else:
			b(x + 4, y + 4, 16, 16, Color(0.17, 0.56, 0.83, 0.45))
		if j.has("required") and j.done == 0:
			b(x0 + 1, y + 20, w_px - 2, 4, SHADE)
			b(x0 + 2, y + 21, int(float(j.delivered) / j.required * (w_px - 4)), 2, 0x54e6d0)
		if j.done > 0:
			b(x0 + 1, y + 20, w_px - 2, 4, SHADE)
			b(x0 + 2, y + 21, int(j.done * (w_px - 4)), 2, 0xffcf5f)
	for p in sim.drops:
		var heap = sim.drops[p]
		var n = 0
		for material in heap:
			var offset = (n - (heap.size() - 1) * 0.5) * 5
			material_pile(p.x * T + 12 + offset, p.y * T + 23 - 3 * n, material, heap[material])
			n += 1
		if tool == Sim.HARVEST and not sim.jobs.has(p):
			var x = p.x * T + 12
			var y = p.y * T + 4 + roundi(sin(t * 3))
			b(x - 4, y - 1, 9, 3, SHADE)
			b(x - 2, y + 1, 5, 3, SHADE)
			b(x - 3, y, 7, 1, 0xffed98)
			b(x - 2, y + 1, 5, 1, 0xffed98)
			b(x - 1, y + 2, 3, 1, 0xffed98)
	for data in bursts:
		for n in 9:
			var v = Vector2.RIGHT.rotated(n * 0.698) * data[1] * 38
			v.y += data[1] * data[1] * 50
			b(data[0].x + v.x, data[0].y + v.y, 2, 2, data[2])
	if overlay:
		for p in sim.air:
			var a = sim.air[p]
			var tint = Color("e64759").lerp(Color("49cbfa"), minf(1, a * 1.4))
			b(p.x * T, p.y * T, T, T, Color(tint, 0.45))
	if show_selection_outlines:
		for p in selection:
			if tool < 0:
				var hc = Color(0.75, 0.96, 0.92, 0.72)
				b(p.x * T, p.y * T, T, T, Color(hc, 0.12))
				draw_rect(Rect2(p * T, Vector2(24, 24)), hc, false, 1)
			else:
				var ok = sim.check(p, tool) == ""
				var c = Color("ffcd66") if ok else Color("ef8273")
				b(p.x * T, p.y * T, T, T, Color(c, 0.23))
				draw_rect(Rect2(p * T, Vector2(24, 24)), c, false, 1)
				for d in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
					var r = p * T + d * 23
					b(r.x - d.x * 4, r.y, 5, 2, c)
					b(r.x, r.y - d.y * 4, 2, 5, c)
		if inspected_cell != null:
			var ip: Vector2i = inspected_cell
			if inspected_kind == "background":
				var bc := Color(0.62, 0.82, 0.96, 0.80)
				var bfill := Color(0.55, 0.78, 0.94, 0.08)
				var binner := Color(0.74, 0.90, 1.0, 0.36)
				b(ip.x * T, ip.y * T, T, T, bfill)
				draw_rect(Rect2(Vector2(ip * T) + Vector2(0.5, 0.5), Vector2(T - 1, T - 1)), bc, false, 1.0)
				draw_rect(Rect2(Vector2(ip * T) + Vector2(2.5, 2.5), Vector2(T - 5, T - 5)), binner, false, 1.0)
			else:
				var ic = Color("64f5d2")
				b(ip.x * T, ip.y * T, T, T, Color(ic, 0.16))
				draw_rect(Rect2(ip * T, Vector2(24, 24)), ic, false, 1.5)
				for d in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
					var r = ip * T + d * 23
					b(r.x - d.x * 5, r.y, 6, 2, ic)
					b(r.x, r.y - d.y * 5, 2, 6, ic)

		for p in flashes:
			var fade = flashes[p] / 0.6
			var rect = Rect2(p*T,Vector2(T,T))
			draw_rect(rect, Color(1,0.08,0.06,fade*0.68))
			draw_rect(rect, Color(1,0.17,0.12,fade),false,2)

# Real time keeps invalid orders visible even when planning on pause.
func advance_flashes(delta):
	for p in flashes.keys():
		flashes[p] -= delta
		if flashes[p] <= 0:
			flashes.erase(p)
	for p in sim.rejected_digs:
		flashes[p] = 0.6
	sim.rejected_digs.clear()

func material_pile(x, y, material, kg) -> void:
	var mdef = registry.get_material(material) if registry != null else null
	if mdef != null and mdef.texture != null:
		draw_texture_rect(mdef.texture, Rect2(x - 8, y - 12, 16, 12), false)
		return
	b(x - 10, y - 2, 20, 3, SHADE)
	match material:
		"Fiber":
			b(x - 9, y - 8, 18, 7, SHADE)
			for i in 3:
				var left = x - 8 + (i % 2) * 2
				b(left, y - 7 + i * 2, 15, 2, 0xc6782c)
				b(left, y - 7 + i * 2, 15, 1, 0xffdf79)
			for dx in [-4, 3]:
				b(x + dx, y - 8, 2, 7, 0x733a29)
				b(x + dx, y - 7, 1, 4, 0xc75b41)
		"Stone", "Dirt":
			var stone = material == "Stone"
			var hi = 0xe8f4ff if stone else 0xffbb77
			var mid = 0x95b3d1 if stone else 0xb96940
			var lo = 0x536681 if stone else 0x703b2b
			for piece in [[-8, 6, 5], [1, 7, 4], [-4, 8, 8 if stone or kg > 2 else 6]]:
				var u = x + piece[0]
				var v = y - piece[2]
				b(u - 1, v, piece[1] + 2, piece[2], SHADE)
				b(u, v, piece[1], piece[2] - 1, lo)
				b(u, v, piece[1] - 2, piece[2] - 2, mid)
				b(u + 1, v - 1, piece[1] - 3, 2, hi)


func get_egg_offsets(p) -> Array:
	return [-18, 0, 18] if sim.machines.get(p) == Sim.NEST else [0, -7, 7]
