class_name GlimmerAppearanceCodec
extends RefCounted
## Production serialization, deterministic generation, and legacy-save migration
## for GlimmerAppearance configurations.

const BODY_KEYS := ["standard", "plump", "slender"]


static func to_dict(app: GlimmerAppearance) -> Dictionary:
	if app == null:
		return {}
	return {
		"v": 1,
		"appearance_seed": int(app.appearance_seed),
		"body_variant": int(app.body_variant),
		"eye_variant": int(app.eye_variant),
		"mouth_variant": int(app.mouth_variant),
		"pigmentation_depth": float(app.pigmentation_depth),
		"pigmentation_undertone": float(app.pigmentation_undertone),
		"saturation_bias": float(app.saturation_bias),
		"gill_offset": float(app.gill_offset),
		"bulb_offset": float(app.bulb_offset),
		"skin_color": app.skin_color.to_html(false),
		"belly_color": app.belly_color.to_html(false),
		"gill_color": app.gill_color.to_html(false),
		"bulb_color": app.bulb_color.to_html(false),
		"marking_type": int(app.marking_type),
		"marking_intensity": float(app.marking_intensity),
		"marking_color": app.marking_color.to_html(false),
	}


static func from_dict(data: Dictionary) -> GlimmerAppearance:
	if data.is_empty():
		return GlimmerAppearance.create_2d_reference(0.50, 0.00)
	var app := GlimmerAppearance.new()
	app.appearance_seed = int(data.get("appearance_seed", 0))
	app.body_variant = clampi(int(data.get("body_variant", 0)), 0, 2) as GlimmerAppearance.BodyVariant
	app.eye_variant = clampi(int(data.get("eye_variant", 0)), 0, 3) as GlimmerAppearance.EyeVariant
	app.mouth_variant = clampi(int(data.get("mouth_variant", 0)), 0, 3) as GlimmerAppearance.MouthVariant
	app.pigmentation_depth = clampf(float(data.get("pigmentation_depth", 0.50)), 0.0, 1.0)
	app.pigmentation_undertone = clampf(float(data.get("pigmentation_undertone", 0.0)), -1.0, 1.0)
	app.saturation_bias = clampf(float(data.get("saturation_bias", 0.0)), -1.0, 1.0)
	app.gill_offset = clampf(float(data.get("gill_offset", 0.0)), -0.35, 0.35)
	app.bulb_offset = clampf(float(data.get("bulb_offset", 0.0)), -0.35, 0.35)
	app.marking_type = clampi(int(data.get("marking_type", 0)), 0, 4) as GlimmerAppearance.MarkingType
	app.marking_intensity = clampf(float(data.get("marking_intensity", 0.0)), 0.0, 1.0)

	if data.has("skin_color") and data.has("belly_color") and data.has("gill_color") and data.has("bulb_color"):
		app.skin_color = _parse_color(data["skin_color"], Color("#6FD8C8"))
		app.belly_color = _parse_color(data["belly_color"], Color("#EFEBD2"))
		app.gill_color = _parse_color(data["gill_color"], Color("#E48996"))
		app.bulb_color = _parse_color(data["bulb_color"], Color("#EBD594"))
	else:
		app.sync_colors_from_pigmentation()

	if data.has("marking_color"):
		app.marking_color = _parse_color(data["marking_color"], Color("#1D5F6E"))
	else:
		app.marking_color = GlimmerPigmentationPalettes.derive_marking_color(
			app.skin_color, app.pigmentation_depth, app.pigmentation_depth < 0.65
		)
	return app


static func _parse_color(val, fallback: Color) -> Color:
	if val is Color:
		return val
	if val is String and not val.is_empty():
		return Color.html(val)
	return fallback


static func make_deterministic_seed(world_seed: int, salt: String, index: int) -> int:
	var h: int = 2166136261
	var key := "%d:%s:%d" % [world_seed, salt, index]
	for i in range(key.length()):
		h = int((h ^ key.unicode_at(i)) * 16777619) & 0x7FFFFFFF
	if h == 0:
		h = 1337 + index * 97
	return h


static func generate_individual_dict(seed_value: int) -> Dictionary:
	var app := GlimmerAppearance.generate_from_seed(seed_value)
	return to_dict(app)


static func generate_starting_crew_dict(index: int, world_seed: int) -> Dictionary:
	## Guarantees the 3 starting Glimmers are immediately and visibly distinct:
	## covers all 3 body variants (Standard, Plump, Slender), distinct depth/undertone bands,
	## distinct eye/mouth features, and varied natural markings — all deterministic from world_seed.
	var seed_val := make_deterministic_seed(world_seed, "starter", index)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# Deterministic permutation of the 3 body variants & 3 pigmentation bands across slots 0, 1, 2
	var perm_rng := RandomNumberGenerator.new()
	perm_rng.seed = make_deterministic_seed(world_seed, "starter_perm", 0)
	var bodies := [0, 1, 2]
	var depth_bands := [
		Vector2(0.18, 0.34), # Light
		Vector2(0.44, 0.58), # Medium
		Vector2(0.68, 0.86), # Deep
	]
	var undertones := [-0.75, 0.0, 0.75] # Cool, Neutral, Warm
	var eyes := [0, 1, 2, 3]
	var mouths := [0, 1, 2, 3]
	var markings := [
		GlimmerAppearance.MarkingType.PLAIN,
		GlimmerAppearance.MarkingType.SPOTTED,
		GlimmerAppearance.MarkingType.STRIPED,
		GlimmerAppearance.MarkingType.FRECKLED,
		GlimmerAppearance.MarkingType.MARBLED,
	]

	_shuffle_with_rng(bodies, perm_rng)
	_shuffle_with_rng(depth_bands, perm_rng)
	_shuffle_with_rng(undertones, perm_rng)
	_shuffle_with_rng(eyes, perm_rng)
	_shuffle_with_rng(mouths, perm_rng)
	_shuffle_with_rng(markings, perm_rng)

	var slot := posmod(index, 3)
	var app := GlimmerAppearance.new()
	app.appearance_seed = seed_val
	app.body_variant = int(bodies[slot]) as GlimmerAppearance.BodyVariant
	app.eye_variant = int(eyes[slot]) as GlimmerAppearance.EyeVariant
	app.mouth_variant = int(mouths[slot]) as GlimmerAppearance.MouthVariant

	var band: Vector2 = depth_bands[slot]
	app.pigmentation_depth = snappedf(rng.randf_range(band.x, band.y), 0.01)
	app.pigmentation_undertone = clampf(snappedf(float(undertones[slot]) + rng.randf_range(-0.20, 0.20), 0.01), -1.0, 1.0)
	app.saturation_bias = clampf(snappedf(rng.randfn(0.0, 0.25), 0.01), -1.0, 1.0)
	app.gill_offset = clampf(snappedf(rng.randfn(0.0, 0.12), 0.01), -0.30, 0.30)
	app.bulb_offset = clampf(snappedf(rng.randfn(0.0, 0.14), 0.01), -0.30, 0.30)
	app.sync_colors_from_pigmentation()

	app.marking_type = int(markings[slot]) as GlimmerAppearance.MarkingType
	if app.marking_type == GlimmerAppearance.MarkingType.PLAIN:
		app.marking_intensity = 0.0
		app.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app.skin_color, app.pigmentation_depth, true)
	else:
		app.marking_intensity = snappedf(rng.randf_range(0.45, 0.80), 0.01)
		var darker := app.pigmentation_depth < 0.68
		app.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app.skin_color, app.pigmentation_depth, darker)

	return to_dict(app)


static func generate_legacy_dict(world_seed: int, glimmer_name: String, index: int) -> Dictionary:
	## Deterministic migration for saves created before V3 appearance data existed.
	## Guaranteed identical across repeated loads of the same save file.
	if index < 3 and glimmer_name in ["Pip", "Mica", "Sol"]:
		return generate_starting_crew_dict(index, world_seed)
	var seed_val := make_deterministic_seed(world_seed, "legacy:" + glimmer_name, index)
	return generate_individual_dict(seed_val)


static func is_valid_dict(data) -> bool:
	if not (data is Dictionary) or data.is_empty():
		return false
	return data.has("appearance_seed") and data.has("body_variant") and data.has("skin_color")


static func _shuffle_with_rng(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
