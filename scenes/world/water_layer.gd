extends Node2D

# Visual Water Layer (Phase 3.9 & 3.10)
# Renders calm mineral-tinted turquoise subterranean water with continuous surface
# meniscus (no vertical tile seams), depth darkening, gentle surface shimmer, and
# occasional decorative ceiling condensation droplets & pond ripples.
# Purely visual — never modifies simulation water mass.

const BiomeArt = preload("res://scenes/world/biome_art.gd")
const T: float = 24.0

var _water_cells: Dictionary = {} # Vector2i -> float fill (0.0..1.0)
var _solid_cells: Dictionary = {}
var _anim_t: float = 0.0
var _droplets: Array = [] # [{x, y, start_y, target_y, vy, ripple_t}]
var _drip_timer: float = 1.6
var _drip_sources: Array[Vector2i] = []

func sync_water(sim) -> void:
	if sim == null:
		return
	_solid_cells = sim.cells
	_water_cells.clear()
	_drip_sources.clear()
	var max_mass: float = float(sim.WATER_MAX_KG) if "WATER_MAX_KG" in sim else 1000.0
	if "water" in sim:
		for p in sim.water:
			var kg: float = float(sim.water[p])
			if kg > 0.5:
				_water_cells[p] = clampf(kg / max_mass, 0.0, 1.0)
	# Find ceiling rock cells directly above open water surface for subtle condensation droplets
	for p: Vector2i in _water_cells:
		if float(_water_cells.get(p + Vector2i.UP, 0.0)) > 0.05:
			continue
		var probe := p + Vector2i.UP
		var steps := 0
		while probe.y > 0 and not _solid_cells.has(probe) and steps < 8:
			probe += Vector2i.UP
			steps += 1
		if _solid_cells.has(probe) and steps >= 2:
			_drip_sources.append(Vector2i(p.x, probe.y))
	queue_redraw()

func _process(delta: float) -> void:
	if _water_cells.is_empty():
		return
	_anim_t += delta
	_drip_timer -= delta
	if _drip_timer <= 0.0 and not _drip_sources.is_empty() and _droplets.size() < 2:
		var idx: int = int(absf(sin(_anim_t * 17.3)) * 1000.0) % _drip_sources.size()
		var src: Vector2i = _drip_sources[idx]
		# Find water surface y directly below src
		var target_y: float = -1.0
		for p: Vector2i in _water_cells:
			if p.x == src.x and p.y > src.y and float(_water_cells.get(p + Vector2i.UP, 0.0)) <= 0.05:
				var fill: float = float(_water_cells[p])
				target_y = float(p.y) * T + (1.0 - fill) * T
				break
		if target_y > float(src.y + 1) * T:
			_droplets.append({
				"x": float(src.x) * T + 8.0 + fmod(_anim_t * 11.7, 8.0),
				"y": float(src.y + 1) * T + 1.0,
				"target_y": target_y,
				"vy": 28.0,
				"ripple_t": -1.0,
			})
		_drip_timer = 3.8 + fmod(_anim_t * 1.9, 3.2)

	for i in range(_droplets.size() - 1, -1, -1):
		var d: Dictionary = _droplets[i]
		if d.ripple_t < 0.0:
			d.vy += 120.0 * delta
			d.y += d.vy * delta
			if d.y >= d.target_y:
				d.y = d.target_y
				d.ripple_t = 0.0
		else:
			d.ripple_t += delta
			if d.ripple_t >= 0.75:
				_droplets.remove_at(i)
	queue_redraw()

func _draw() -> void:
	if _water_cells.is_empty():
		return
	for p: Vector2i in _water_cells:
		var fill: float = float(_water_cells[p])
		if fill <= 0.01:
			continue
		var has_above: bool = float(_water_cells.get(p + Vector2i.UP, 0.0)) > 0.05
		var top_y: float = float(p.y) * T if has_above else float(p.y) * T + roundf((1.0 - fill) * T)
		var h: float = float(p.y + 1) * T - top_y
		if h <= 0.5:
			continue
		var rx: float = float(p.x) * T

		# Smooth depth gradient (shallow -> body -> deep)
		var body_col: Color
		if has_above:
			body_col = Color(BiomeArt.WATER_DEEP.r, BiomeArt.WATER_DEEP.g, BiomeArt.WATER_DEEP.b, 0.74)
			draw_rect(Rect2(rx, top_y, T, h), body_col, true)
		else:
			var upper_h: float = minf(h, 8.0)
			var lower_h: float = maxf(0.0, h - upper_h)
			draw_rect(Rect2(rx, top_y, T, upper_h), Color(BiomeArt.WATER_SHAL.r, BiomeArt.WATER_SHAL.g, BiomeArt.WATER_SHAL.b, 0.54), true)
			if lower_h > 0.0:
				draw_rect(Rect2(rx, top_y + upper_h, T, lower_h), Color(BiomeArt.WATER_BODY.r, BiomeArt.WATER_BODY.g, BiomeArt.WATER_BODY.b, 0.66), true)
			# Continuous calm reflective surface meniscus (no vertical tile seams)
			draw_rect(Rect2(rx, top_y, T, 1.5), Color(BiomeArt.WATER_SURF.r, BiomeArt.WATER_SURF.g, BiomeArt.WATER_SURF.b, 0.82), true)
			# Subtle localized shimmer glint
			var glint_x: float = rx + fposmod(float(p.x * 7) + _anim_t * 3.5, T - 6.0)
			var glint_a: float = 0.28 + 0.22 * sin(_anim_t * 1.8 + float(p.x) * 1.3)
			draw_rect(Rect2(glint_x, top_y, 5.0, 1.0), Color(BiomeArt.WATER_REFL.r, BiomeArt.WATER_REFL.g, BiomeArt.WATER_REFL.b, glint_a), true)

	# Decorative ceiling condensation droplets & subtle pond surface ripples
	for d in _droplets:
		if d.ripple_t < 0.0:
			draw_rect(Rect2(roundf(d.x), roundf(d.y), 1.5, 2.5), Color(BiomeArt.WATER_REFL.r, BiomeArt.WATER_REFL.g, BiomeArt.WATER_REFL.b, 0.85), true)
		else:
			var frac: float = d.ripple_t / 0.75
			var rw: float = 3.0 + frac * 11.0
			var ra: float = (1.0 - frac) * 0.65
			draw_rect(Rect2(roundf(d.x - rw * 0.5), roundf(d.target_y), rw, 1.0), Color(BiomeArt.WATER_REFL.r, BiomeArt.WATER_REFL.g, BiomeArt.WATER_REFL.b, ra), true)
