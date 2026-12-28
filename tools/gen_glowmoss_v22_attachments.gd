extends SceneTree
## Generates 6 dedicated Glowmoss V2.2 attachment & transition textures
## using the exact approved Mode D pale-cyan pigmentation sampled from
## res://assets/textures/glowmoss/glowmoss_strip_rgba.png.
##
## Run via:
## Godot_v4.7.1-stable_win64_console.exe --headless --path "E:\App\lumen-deep" --script "res://tools/gen_glowmoss_v22_attachments.gd"

const ASSET_DIR := "res://assets/textures/glowmoss/"

# Approved Mode D pale-cyan / lichen-teal organic palette (verified against glowmoss_strip_rgba.png)
const COL_DEEP   := Color(0.24, 0.41, 0.40, 1.0)
const COL_SHADOW := Color(0.36, 0.56, 0.54, 1.0)
const COL_MID    := Color(0.55, 0.74, 0.71, 1.0)
const COL_LIGHT  := Color(0.73, 0.87, 0.84, 1.0)
const COL_SPEC   := Color(0.86, 0.95, 0.93, 1.0)

var _noise_a := FastNoiseLite.new()
var _noise_b := FastNoiseLite.new()
var _noise_c := FastNoiseLite.new()


func _init() -> void:
	_setup_noise()
	var pal: Dictionary = _sample_mode_d_palette()
	print("Sampled Mode D palette: ", pal)

	_gen_transition_taper_right(pal)
	_gen_basalt_patch_thin(pal)
	_gen_wall_creep_left(pal)
	_gen_wall_patch_vertical(pal)
	_gen_crack_filament_branch(pal)
	_gen_overhang_underside_lobe(pal)

	print("GLOWMOSS V2.2 ATTACHMENTS GENERATED SUCCESSFULLY.")
	quit(0)


func _setup_noise() -> void:
	_noise_a.seed = 46101
	_noise_a.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_a.frequency = 0.045
	_noise_a.fractal_octaves = 3

	_noise_b.seed = 73319
	_noise_b.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_b.frequency = 0.11
	_noise_b.fractal_octaves = 2

	_noise_c.seed = 91823
	_noise_c.noise_type = FastNoiseLite.TYPE_CELLULAR
	_noise_c.frequency = 0.065
	_noise_c.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB


func _sample_mode_d_palette() -> Dictionary:
	var path: String = ProjectSettings.globalize_path(ASSET_DIR + "glowmoss_strip_rgba.png")
	var img := Image.load_from_file(path)
	if img == null:
		return {
			"deep": COL_DEEP,
			"shadow": COL_SHADOW,
			"mid": COL_MID,
			"light": COL_LIGHT,
			"spec": COL_SPEC,
		}
	# Collect opaque pixels sorted by luminance to anchor exact Mode D color ramp
	var samples: Array = []
	var step_x: int = maxi(1, img.get_width() / 64)
	var step_y: int = maxi(1, img.get_height() / 32)
	for y in range(0, img.get_height(), step_y):
		for x in range(0, img.get_width(), step_x):
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.72:
				var lum: float = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
				samples.append([lum, c])
	if samples.size() < 20:
		return {
			"deep": COL_DEEP,
			"shadow": COL_SHADOW,
			"mid": COL_MID,
			"light": COL_LIGHT,
			"spec": COL_SPEC,
		}
	samples.sort_custom(func(a, b): return a[0] < b[0])
	var n: int = samples.size()
	return {
		"deep": samples[int(n * 0.10)][1],
		"shadow": samples[int(n * 0.28)][1],
		"mid": samples[int(n * 0.55)][1],
		"light": samples[int(n * 0.80)][1],
		"spec": samples[int(n * 0.94)][1],
	}


func _ramp_color(pal: Dictionary, t: float, alpha: float) -> Color:
	var k: float = clampf(t, 0.0, 1.0)
	var col: Color
	if k < 0.25:
		col = (pal["deep"] as Color).lerp(pal["shadow"], k / 0.25)
	elif k < 0.55:
		col = (pal["shadow"] as Color).lerp(pal["mid"], (k - 0.25) / 0.30)
	elif k < 0.82:
		col = (pal["mid"] as Color).lerp(pal["light"], (k - 0.55) / 0.27)
	else:
		col = (pal["light"] as Color).lerp(pal["spec"], (k - 0.82) / 0.18)
	col.a = clampf(alpha, 0.0, 1.0)
	return col


func _save_tex(img: Image, filename: String) -> void:
	var out_path: String = ProjectSettings.globalize_path(ASSET_DIR + filename)
	var err: int = img.save_png(out_path)
	assert(err == OK, "Failed to save " + out_path)
	print("Saved: ", out_path, " (", img.get_width(), "x", img.get_height(), ")")


func _fbm2(x: float, y: float, ox: float = 0.0, oy: float = 0.0) -> float:
	var a: float = _noise_a.get_noise_2d(x + ox, y + oy) * 0.5 + 0.5
	var b: float = _noise_b.get_noise_2d(x + ox * 1.7, y + oy * 1.7) * 0.5 + 0.5
	return a * 0.65 + b * 0.35


## 1. transition_taper_right.png (256x96)
## Continuous dirt-to-basalt tapering membrane: anchored at full Mode D membrane thickness
## on the left edge (u=0) and organically thinning into scalloped tongues & fine wisps by u=1.
## Bottom baseline at v=0.80 so it seats cleanly on the rock surface with 1-2px contact root.
func _gen_transition_taper_right(pal: Dictionary) -> void:
	var w := 256
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var base_y := 76.0

	for y in range(h):
		for x in range(w):
			var u: float = float(x) / float(w - 1)
			var n_macro: float = _fbm2(float(x) * 1.1, float(y) * 0.9, 13.0, 29.0)
			var n_micro: float = _fbm2(float(x) * 2.4, float(y) * 2.4, 71.0, 43.0)

			# Irregular organic tapering profile from left (thick) to right (dissolving)
			var taper: float = pow(maxf(0.0, 1.0 - u), 1.35)
			var lobe_wave: float = 0.5 + 0.5 * sin(u * PI * 4.5 + n_macro * 2.8)
			var top_thick: float = (12.0 + 28.0 * lobe_wave * (0.6 + 0.7 * n_macro)) * taper
			# Subtle trailing tongue/filament along the floor out to u ~ 0.96
			var floor_tongue: float = maxf(0.0, (1.0 - smoothstep(0.55, 0.98, u + (n_macro - 0.5) * 0.24))) * (6.0 + 7.0 * n_micro)
			var max_up: float = maxf(top_thick, floor_tongue)
			var max_down: float = (6.0 + 8.0 * n_micro) * pow(maxf(0.0, 1.0 - u * 0.92), 1.1)

			var dy: float = base_y - float(y) # + above floor, - below floor contact
			if dy > max_up + 3.0 or dy < -max_down - 2.0:
				continue

			var edge_a: float = 1.0
			if dy > 0.0:
				edge_a = 1.0 - smoothstep(max_up - 4.5, max_up + 1.2, dy)
			else:
				edge_a = 1.0 - smoothstep(max_down - 3.5, max_down + 1.0, -dy)

			# Breakup into scalloped holes/wisps near the far right tip
			var breakup_gate: float = smoothstep(0.28 + u * 0.42, 0.52 + u * 0.34, n_macro * 0.65 + n_micro * 0.35 + (1.0 - u) * 0.45)
			var alpha: float = edge_a * breakup_gate * clampf(1.08 - u * 0.65, 0.0, 0.96)
			if alpha <= 0.03:
				continue

			# Top-lit organic lobe shading (brighter on upper crests, deeper at rock contact)
			var h_norm: float = clampf((dy + max_down * 0.35) / maxf(8.0, max_up + max_down * 0.35), 0.0, 1.0)
			var ridge: float = _fbm2(float(x) * 1.9, float(y) * 1.9, 141.0, 88.0)
			var shade: float = clampf(0.18 + h_norm * 0.56 + (ridge - 0.45) * 0.36 - u * 0.14, 0.0, 1.0)
			img.set_pixel(x, y, _ramp_color(pal, shade, alpha))

	_save_tex(img, "transition_taper_right.png")


## 2. basalt_patch_thin.png (256x80)
## Low-profile, irregular translucent basalt microbial film with broken scalloped margins.
func _gen_basalt_patch_thin(pal: Dictionary) -> void:
	var w := 256
	var h := 80
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var base_y := 60.0

	for y in range(h):
		for x in range(w):
			var u: float = float(x) / float(w - 1)
			var env_x: float = sin(u * PI)
			env_x = pow(maxf(0.0, env_x), 0.72)
			var n_macro: float = _fbm2(float(x) * 0.95, float(y) * 0.95, 203.0, 51.0)
			var n_micro: float = _fbm2(float(x) * 2.3, float(y) * 2.3, 311.0, 19.0)

			# Low undulating crust with 2-3 small irregular swellings
			var swell: float = 0.5 + 0.5 * sin(u * PI * 3.0 + 0.6 + n_macro * 1.9)
			var max_up: float = (5.0 + 18.0 * swell * (0.45 + 0.75 * n_macro)) * env_x
			var max_down: float = (4.0 + 6.5 * n_micro) * env_x

			var dy: float = base_y - float(y)
			if dy > max_up + 3.0 or dy < -max_down - 2.0:
				continue

			var edge_a: float = 1.0
			if dy > 0.0:
				edge_a = 1.0 - smoothstep(max_up - 4.0, max_up + 1.0, dy)
			else:
				edge_a = 1.0 - smoothstep(max_down - 3.0, max_down + 1.0, -dy)

			var patch_mask: float = smoothstep(0.24, 0.58, n_macro * 0.7 + n_micro * 0.3 + env_x * 0.25)
			var alpha: float = edge_a * patch_mask * 0.86
			if alpha <= 0.03:
				continue

			var h_norm: float = clampf((dy + 3.0) / maxf(6.0, max_up + 3.0), 0.0, 1.0)
			var shade: float = clampf(0.16 + h_norm * 0.54 + (n_micro - 0.5) * 0.34, 0.0, 1.0)
			img.set_pixel(x, y, _ramp_color(pal, shade, alpha))

	_save_tex(img, "basalt_patch_thin.png")


## 3. wall_creep_left.png (128x256)
## Purpose-built vertical rock-face creeping membrane anchored flush to the left wall (x=0).
## Features gravity-biased downward-curving lobes, thin vertical biofilm, and delicate airward taper.
func _gen_wall_creep_left(pal: Dictionary) -> void:
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var wall_x := 14.0 # Left 14px hugs slightly into rock face for seamless contact

	for y in range(h):
		var v: float = float(y) / float(h - 1)
		var env_y: float = pow(maxf(0.0, sin(v * PI)), 0.65)
		for x in range(w):
			# Subtle gravity sag in noise lookup as we move outward from the wall
			var out_px: float = float(x) - wall_x
			var sag_y: float = float(y) - maxf(0.0, out_px) * 0.32
			var n_macro: float = _fbm2(float(x) * 1.15, sag_y * 0.85, 419.0, 107.0)
			var n_micro: float = _fbm2(float(x) * 2.4, sag_y * 2.1, 503.0, 211.0)

			# Irregular vertical lobe reach into air (max ~52px out of 128px -> restrained)
			var lobe: float = 0.5 + 0.5 * sin(v * PI * 3.5 + n_macro * 2.6)
			var max_out: float = (10.0 + 36.0 * lobe * (0.45 + 0.75 * n_macro)) * env_y
			var max_in: float = (6.0 + 6.0 * n_micro) * env_y

			if out_px > max_out + 3.0 or out_px < -max_in - 2.0:
				continue

			var edge_a: float = 1.0
			if out_px > 0.0:
				edge_a = 1.0 - smoothstep(max_out - 6.0, max_out + 1.5, out_px)
			else:
				edge_a = 1.0 - smoothstep(max_in - 4.0, max_in + 1.0, -out_px)

			var tissue: float = smoothstep(0.24, 0.56, n_macro * 0.65 + n_micro * 0.35 + (1.0 - clampf(out_px / 48.0, 0.0, 1.0)) * 0.25)
			var alpha: float = edge_a * tissue * 0.88
			if alpha <= 0.03:
				continue

			# Upper-outward facets catch soft cavern ambient light; rock seam stays deeper teal
			var out_n: float = clampf(out_px / maxf(10.0, max_out), 0.0, 1.0)
			var top_bias: float = (1.0 - v) * 0.14
			var shade: float = clampf(0.18 + out_n * 0.46 + top_bias + (n_micro - 0.45) * 0.34, 0.0, 1.0)
			img.set_pixel(x, y, _ramp_color(pal, shade, alpha))

	_save_tex(img, "wall_creep_left.png")


## 4. wall_patch_vertical.png (112x224)
## Smaller irregular vertical rock-face microbial patch with 2-3 tiny organic nodes
## connected by thin biofilm ribs along the vertical rock edge.
func _gen_wall_patch_vertical(pal: Dictionary) -> void:
	var w := 112
	var h := 224
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var wall_x := 12.0

	var nodes := [
		Vector3(wall_x + 6.0, 68.0, 26.0),
		Vector3(wall_x + 4.0, 124.0, 32.0),
		Vector3(wall_x + 5.0, 168.0, 20.0),
	]

	for y in range(h):
		var v: float = float(y) / float(h - 1)
		var env_y: float = pow(maxf(0.0, sin(v * PI)), 0.75)
		for x in range(w):
			var out_px: float = float(x) - wall_x
			var n_macro: float = _fbm2(float(x) * 1.2, float(y) * 1.0, 613.0, 331.0)
			var n_micro: float = _fbm2(float(x) * 2.6, float(y) * 2.6, 701.0, 97.0)

			var field := 0.0
			for nd in nodes:
				var dx: float = (float(x) - nd.x) * 1.35
				var dy: float = (float(y) - nd.y) * 0.85
				var dist: float = sqrt(dx * dx + dy * dy)
				field = maxf(field, 1.0 - dist / (nd.z + (n_macro - 0.5) * 14.0))

			# Thin connecting rib along the wall itself
			var rib: float = (1.0 - smoothstep(0.0, 14.0, absf(out_px - 2.0))) * env_y * 0.65
			var val: float = maxf(field, rib) + (n_micro - 0.5) * 0.22
			if out_px < -10.0:
				continue
			var wall_clip: float = 1.0 - smoothstep(-10.0, -4.0, -out_px) if out_px < 0.0 else 1.0
			var alpha: float = smoothstep(0.18, 0.58, val) * wall_clip * 0.84
			if alpha <= 0.03:
				continue

			var shade: float = clampf(0.20 + clampf(out_px / 34.0, 0.0, 1.0) * 0.45 + (n_micro - 0.45) * 0.35, 0.0, 1.0)
			img.set_pixel(x, y, _ramp_color(pal, shade, alpha))

	_save_tex(img, "wall_patch_vertical.png")


## 5. crack_filament_branch.png (192x192)
## Ultra-delicate branching microbial filaments following angular basalt fracture angles.
## Keeps underlying rock detail clearly recognizable.
func _gen_crack_filament_branch(pal: Dictionary) -> void:
	var w := 192
	var h := 192
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Define 4 angular fracture paths radiating softly from top-center / edge
	var branches := [
		[Vector2(96, 12), Vector2(88, 48), Vector2(64, 88), Vector2(44, 134), Vector2(36, 166)],
		[Vector2(88, 48), Vector2(114, 78), Vector2(138, 118), Vector2(154, 156)],
		[Vector2(64, 88), Vector2(86, 122), Vector2(94, 162)],
		[Vector2(114, 78), Vector2(146, 86), Vector2(170, 108)],
	]

	for y in range(h):
		for x in range(w):
			var p := Vector2(float(x), float(y))
			var n_micro: float = _fbm2(float(x) * 2.2, float(y) * 2.2, 811.0, 409.0)
			var best_d := 999.0
			var best_t := 0.0
			for br in branches:
				var pts: Array = br
				for i in range(pts.size() - 1):
					var a: Vector2 = pts[i]
					var b: Vector2 = pts[i + 1]
					var ab: Vector2 = b - a
					var len_sq: float = maxf(1.0, ab.length_squared())
					var seg_t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
					var proj: Vector2 = a + ab * seg_t
					# Organic micro-wobble along fracture
					var wobble: float = (n_micro - 0.5) * 4.2
					var d: float = p.distance_to(proj) + wobble * 0.45
					if d < best_d:
						best_d = d
						best_t = (float(i) + seg_t) / float(pts.size() - 1)

			var width: float = lerpf(4.2, 1.3, best_t) * (0.75 + 0.55 * n_micro)
			if best_d > width + 2.5:
				continue

			var core: float = 1.0 - smoothstep(width * 0.35, width + 1.6, best_d)
			var fade_end: float = 1.0 - smoothstep(0.68, 1.0, best_t)
			var alpha: float = core * fade_end * 0.72
			if alpha <= 0.03:
				continue

			var shade: float = clampf(0.28 + (1.0 - best_t) * 0.38 + (n_micro - 0.5) * 0.30, 0.0, 1.0)
			img.set_pixel(x, y, _ramp_color(pal, shade, alpha))

	_save_tex(img, "crack_filament_branch.png")


## 6. overhang_underside_lobe.png (256x96)
## Rare, restrained underside overhang membrane anchored flush to ceiling rock (y=12).
## Thin clinging film + 2-3 small gravity-rounded translucent lobes (never hanging vines).
func _gen_overhang_underside_lobe(pal: Dictionary) -> void:
	var w := 256
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ceil_y := 14.0

	for y in range(h):
		for x in range(w):
			var u: float = float(x) / float(w - 1)
			var env_x: float = pow(maxf(0.0, sin(u * PI)), 0.72)
			var n_macro: float = _fbm2(float(x) * 1.05, float(y) * 1.05, 929.0, 521.0)
			var n_micro: float = _fbm2(float(x) * 2.4, float(y) * 2.4, 991.0, 617.0)

			# Restrained underside lobes hanging gently downward from ceil_y
			var lobe: float = pow(0.5 + 0.5 * sin(u * PI * 3.0 + 0.3 + n_macro * 1.8), 1.35)
			var max_down: float = (7.0 + 28.0 * lobe * (0.5 + 0.65 * n_macro)) * env_x
			var max_up: float = (5.0 + 5.0 * n_micro) * env_x

			var dy: float = float(y) - ceil_y # + downward into open air, - upward into ceiling rock
			if dy > max_down + 3.0 or dy < -max_up - 2.0:
				continue

			var edge_a: float = 1.0
			if dy > 0.0:
				edge_a = 1.0 - smoothstep(max_down - 5.0, max_down + 1.5, dy)
			else:
				edge_a = 1.0 - smoothstep(max_up - 3.0, max_up + 1.0, -dy)

			var tissue: float = smoothstep(0.22, 0.56, n_macro * 0.65 + n_micro * 0.35 + env_x * 0.25)
			var alpha: float = edge_a * tissue * 0.84
			if alpha <= 0.03:
				continue

			# Underside lighting: slightly deeper shadow at ceiling contact, softly translucent tips
			var d_norm: float = clampf(dy / maxf(8.0, max_down), 0.0, 1.0)
			var shade: float = clampf(0.14 + d_norm * 0.44 + (n_micro - 0.45) * 0.30, 0.0, 1.0)
			img.set_pixel(x, y, _ramp_color(pal, shade, alpha))

	_save_tex(img, "overhang_underside_lobe.png")
