class_name GlimmerPigmentationPalettes
extends RefCounted
## Two-dimensional continuous natural pigmentation system for Glimmer V3.
## Axis 1: pigmentation_depth     [0.00 = Very Pale .. 0.50 = Medium .. 1.00 = Very Dark]
## Axis 2: pigmentation_undertone [-1.00 = Cool     .. 0.00 = Neutral .. +1.00 = Warm]
## Center point (depth = 0.50, undertone = 0.00) preserves exact Original Lagoon (#6FD8C8).
## Earlier standalone palettes remain available strictly as optional dev presets.

# 5 Depths x 3 Aquatic Undertones (Cool / Neutral / Warm)
# Very Pale: Near-white aquatic with subtle blue, mint, or seafoam undertones
# Light:     Clear pastel aquatic (Glacier-referenced)
# Medium:    Cerulean / exact Original Lagoon / Jade
# Deep:      Deep Cerulean / Abyss / Deep Jade
# Very Dark: Midnight Aquatic Blue / Abyssal Teal / Dark Emerald
const DEPTH_STOPS := [0.00, 0.25, 0.50, 0.75, 1.00]

const GRID_SKIN := [
	[Color("#EAF4FA"), Color("#E9F7F4"), Color("#ECF7EE")], # 0.00 Very Pale
	[Color("#A8D4EE"), Color("#A6E6DC"), Color("#ACE4C3")], # 0.25 Light (Glacier ref)
	[Color("#5FA6D8"), Color("#6FD8C8"), Color("#5BC68E")], # 0.50 Medium (Lagoon ref)
	[Color("#326EA3"), Color("#348B96"), Color("#2E8E64")], # 0.75 Deep (Abyss ref)
	[Color("#1E4872"), Color("#1D5B62"), Color("#1D6147")], # 1.00 Very Dark
]

const GRID_BELLY := [
	[Color("#F7FAFC"), Color("#FAF9F2"), Color("#F9FAF2")], # 0.00 Very Pale
	[Color("#F0F6FA"), Color("#F4F2E2"), Color("#F5F4E3")], # 0.25 Light
	[Color("#E8EEF2"), Color("#EFEBD2"), Color("#F0EFE0")], # 0.50 Medium (Lagoon ref)
	[Color("#C8DAE4"), Color("#CBE0DC"), Color("#D4E0CE")], # 0.75 Deep
	[Color("#B0C5D2"), Color("#B2CDC9"), Color("#B9CFBF")], # 1.00 Very Dark
]

const DEPTH_GILL := [
	Color("#F4BDC5"), # 0.00 Very Pale (soft coral-pink)
	Color("#ECA1AB"), # 0.25 Light
	Color("#E48996"), # 0.50 Medium (Lagoon ref)
	Color("#D86E7D"), # 0.75 Deep (rich coral)
	Color("#C95668"), # 1.00 Very Dark (deep coral)
]

const DEPTH_BULB := [
	Color("#F6EBB2"), # 0.00 Very Pale (pale gold)
	Color("#F1DF9F"), # 0.25 Light
	Color("#EBD594"), # 0.50 Medium (Lagoon ref)
	Color("#E6C274"), # 0.75 Deep (warm gold)
	Color("#E2AE58"), # 1.00 Very Dark (warm amber)
]

# Optional development presets (excluded from normal random generation)
const PALETTES := {
	"LAGOON": {
		"skin": Color("#6FD8C8"),
		"belly": Color("#EFEBD2"),
		"gills": Color("#E48996"),
		"bulb": Color("#EBD594"),
	},
	"JADE": {
		"skin": Color("#6CD49B"),
		"belly": Color("#F4EFE0"),
		"gills": Color("#F0A586"),
		"bulb": Color("#F0B85A"),
	},
	"GLACIER": {
		"skin": Color("#9ACCE8"),
		"belly": Color("#F2F6FA"),
		"gills": Color("#E8A6BA"),
		"bulb": Color("#A6E2F8"),
	},
	"ABYSS": {
		"skin": Color("#348B96"),
		"belly": Color("#BCE4E8"),
		"gills": Color("#9C72CF"),
		"bulb": Color("#6CE4F0"),
	},
	"ORCHID": {
		"skin": Color("#B59CE2"),
		"belly": Color("#F2EEF8"),
		"gills": Color("#D86CA8"),
		"bulb": Color("#EFE0A4"),
	},
	"HONEYDEW": {
		"skin": Color("#9ED876"),
		"belly": Color("#F5EFD4"),
		"gills": Color("#F0925A"),
		"bulb": Color("#F4E46C"),
	},
}


static func _sample_1d_colors(stops: Array, t: float) -> Color:
	var c := clampf(t, 0.0, 1.0)
	var scaled := c * float(stops.size() - 1)
	var i0 := clampi(int(floor(scaled)), 0, stops.size() - 1)
	var i1 := clampi(i0 + 1, 0, stops.size() - 1)
	var frac := scaled - float(i0)
	return (stops[i0] as Color).lerp(stops[i1] as Color, frac)


static func _sample_2d_grid(grid: Array, depth: float, undertone: float) -> Color:
	var d := clampf(depth, 0.0, 1.0)
	var u := clampf(undertone, -1.0, 1.0)
	var scaled := d * float(grid.size() - 1)
	var r0 := clampi(int(floor(scaled)), 0, grid.size() - 1)
	var r1 := clampi(r0 + 1, 0, grid.size() - 1)
	var rf := scaled - float(r0)

	var row0: Array = grid[r0]
	var row1: Array = grid[r1]
	var c0: Color = (row0[1] as Color).lerp(row0[0] as Color, -u) if u < 0.0 else (row0[1] as Color).lerp(row0[2] as Color, u)
	var c1: Color = (row1[1] as Color).lerp(row1[0] as Color, -u) if u < 0.0 else (row1[1] as Color).lerp(row1[2] as Color, u)
	return c0.lerp(c1, rf)


static func sample_natural_2d_palette(
	depth: float = 0.50,
	undertone: float = 0.00,
	saturation_bias: float = 0.00,
	gill_offset: float = 0.00,
	bulb_offset: float = 0.00
) -> Dictionary:
	var d := clampf(depth, 0.0, 1.0)
	var u := clampf(undertone, -1.0, 1.0)

	# Exact identity at Medium Neutral (0.50, 0.00) when secondary offsets are neutral
	if is_equal_approx(d, 0.50) and absf(u) < 0.0001 and absf(saturation_bias) < 0.0001 and absf(gill_offset) < 0.0001 and absf(bulb_offset) < 0.0001:
		return PALETTES["LAGOON"].duplicate()

	var skin := _sample_2d_grid(GRID_SKIN, d, u)
	if absf(saturation_bias) > 0.0001:
		# Damp saturation jitter near Very Pale so near-white individuals stay cleanly pastel/pale
		var pale_damp := clampf(d * 2.5, 0.15, 1.0)
		var s := clampf(skin.s + clampf(saturation_bias, -1.0, 1.0) * 0.055 * pale_damp, 0.03, 0.78)
		skin = Color.from_hsv(skin.h, s, skin.v, 1.0)

	var belly := _sample_2d_grid(GRID_BELLY, d, u)
	var gills := _sample_1d_colors(DEPTH_GILL, clampf(d + clampf(gill_offset, -0.35, 0.35), 0.0, 1.0))
	var bulb := _sample_1d_colors(DEPTH_BULB, clampf(d + clampf(bulb_offset, -0.35, 0.35), 0.0, 1.0))

	return {
		"skin": skin,
		"belly": belly,
		"gills": gills,
		"bulb": bulb,
	}


static func derive_marking_color(skin_color: Color, depth: float, darker: bool) -> Color:
	if darker:
		var h := clampf(skin_color.h + 0.010, 0.36, 0.60)
		var s := clampf(skin_color.s + 0.16, 0.18, 0.80)
		var v := clampf(skin_color.v * (0.68 if depth < 0.30 else 0.56), 0.16, 0.66)
		return Color.from_hsv(h, s, v, 1.0)
	else:
		var h := clampf(skin_color.h - 0.008, 0.36, 0.60)
		var s := clampf(skin_color.s * 0.40, 0.06, 0.34)
		var v := clampf(lerpf(skin_color.v, 0.97, 0.72), 0.76, 0.97)
		return Color.from_hsv(h, s, v, 1.0)


static func get_palette(palette_name: String) -> Dictionary:
	var key := palette_name.to_upper()
	if PALETTES.has(key):
		return PALETTES[key]
	return PALETTES["LAGOON"]


static func get_palette_names() -> PackedStringArray:
	return PackedStringArray(["LAGOON", "JADE", "GLACIER", "ABYSS", "ORCHID", "HONEYDEW"])
