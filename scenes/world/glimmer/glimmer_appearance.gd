extends Resource
class_name GlimmerAppearance
## Lightweight per-character visual appearance configuration for Glimmer V3.
## Strictly independent from biological attributes, genetics, or emotional state.
## Uses the continuous 2D natural pigmentation system (Depth x Aquatic Undertone)
## with configurable continuous parameters ready for future genetic inheritance.

enum BodyVariant { STANDARD = 0, PLUMP = 1, SLENDER = 2 }
enum EyeVariant { ROUND = 0, OVAL = 1, GENTLE = 2, ALMOND = 3 }
enum MouthVariant { GENTLE_SMILE = 0, WAVY_SMILE = 1, SMALL_SMILE = 2, RELAXED_NEUTRAL = 3 }
enum MarkingType { PLAIN = 0, FRECKLED = 1, SPOTTED = 2, STRIPED = 3, MARBLED = 4 }

# Bell-shaped natural distributions centered at Medium Neutral (Original Lagoon)
const NATURAL_DEPTH_MEAN := 0.50
const NATURAL_DEPTH_STDDEV := 0.22
const NATURAL_UNDERTONE_STDDEV := 0.52

@export var body_variant: BodyVariant = BodyVariant.STANDARD
@export var eye_variant: EyeVariant = EyeVariant.ROUND
@export var mouth_variant: MouthVariant = MouthVariant.WAVY_SMILE

# Configurable continuous 2D pigmentation parameters (0.50, 0.00 = exact Original Lagoon)
@export_range(0.0, 1.0, 0.01) var pigmentation_depth: float = 0.50
@export_range(-1.0, 1.0, 0.01) var pigmentation_undertone: float = 0.00
@export_range(-1.0, 1.0, 0.01) var saturation_bias: float = 0.00
@export_range(-0.35, 0.35, 0.01) var gill_offset: float = 0.00
@export_range(-0.35, 0.35, 0.01) var bulb_offset: float = 0.00

@export var skin_color: Color = Color("#6FD8C8")
@export var belly_color: Color = Color("#EFEBD2")
@export var gill_color: Color = Color("#E48996")
@export var bulb_color: Color = Color("#EBD594")

@export var marking_type: MarkingType = MarkingType.PLAIN
@export_range(0.0, 1.0, 0.01) var marking_intensity: float = 0.0
@export var marking_color: Color = Color("#1D5F6E")
@export var appearance_seed: int = 0


func sync_colors_from_pigmentation() -> void:
	var p := GlimmerPigmentationPalettes.sample_natural_2d_palette(
		pigmentation_depth,
		pigmentation_undertone,
		saturation_bias,
		gill_offset,
		bulb_offset
	)
	skin_color = p["skin"]
	belly_color = p["belly"]
	gill_color = p["gills"]
	bulb_color = p["bulb"]


static func create_2d_reference(depth: float, undertone: float) -> GlimmerAppearance:
	var app := GlimmerAppearance.new()
	app.body_variant = BodyVariant.STANDARD
	app.eye_variant = EyeVariant.ROUND
	app.mouth_variant = MouthVariant.WAVY_SMILE
	app.pigmentation_depth = clampf(depth, 0.0, 1.0)
	app.pigmentation_undertone = clampf(undertone, -1.0, 1.0)
	app.saturation_bias = 0.0
	app.gill_offset = 0.0
	app.bulb_offset = 0.0
	app.marking_type = MarkingType.PLAIN
	app.marking_intensity = 0.0
	app.sync_colors_from_pigmentation()
	return app


static func generate_from_seed(seed_value: int) -> GlimmerAppearance:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var app := GlimmerAppearance.new()
	app.appearance_seed = seed_value

	app.body_variant = rng.randi_range(0, 2) as BodyVariant
	app.eye_variant = rng.randi_range(0, 3) as EyeVariant
	app.mouth_variant = rng.randi_range(0, 3) as MouthVariant

	# Continuous 2D bell-shaped distribution centered at Medium Neutral (Original Lagoon)
	app.pigmentation_depth = clampf(rng.randfn(NATURAL_DEPTH_MEAN, NATURAL_DEPTH_STDDEV), 0.0, 1.0)
	app.pigmentation_undertone = clampf(rng.randfn(0.0, NATURAL_UNDERTONE_STDDEV), -1.0, 1.0)
	app.saturation_bias = clampf(rng.randfn(0.0, 0.35), -1.0, 1.0)
	app.gill_offset = clampf(rng.randfn(0.0, 0.14), -0.30, 0.30)
	app.bulb_offset = clampf(rng.randfn(0.0, 0.16), -0.30, 0.30)
	app.sync_colors_from_pigmentation()

	# Existing skin markings derived organically from individual primary skin color
	app.marking_type = rng.randi_range(0, 4) as MarkingType
	if app.marking_type == MarkingType.PLAIN:
		app.marking_intensity = 0.0
	else:
		if rng.randf() < 0.42:
			app.marking_intensity = snappedf(rng.randf_range(0.30, 0.52), 0.01)
		else:
			app.marking_intensity = snappedf(rng.randf_range(0.62, 0.88), 0.01)
		var darker_prob := 0.62
		if app.pigmentation_depth < 0.28:
			darker_prob = 0.90
		elif app.pigmentation_depth > 0.72:
			darker_prob = 0.25
		app.marking_color = GlimmerPigmentationPalettes.derive_marking_color(app.skin_color, app.pigmentation_depth, rng.randf() < darker_prob)
	return app


func equals_appearance(other: GlimmerAppearance) -> bool:
	if other == null:
		return false
	return (
		body_variant == other.body_variant
		and eye_variant == other.eye_variant
		and mouth_variant == other.mouth_variant
		and is_equal_approx(pigmentation_depth, other.pigmentation_depth)
		and is_equal_approx(pigmentation_undertone, other.pigmentation_undertone)
		and is_equal_approx(saturation_bias, other.saturation_bias)
		and skin_color.is_equal_approx(other.skin_color)
		and belly_color.is_equal_approx(other.belly_color)
		and gill_color.is_equal_approx(other.gill_color)
		and bulb_color.is_equal_approx(other.bulb_color)
		and marking_type == other.marking_type
		and is_equal_approx(marking_intensity, other.marking_intensity)
		and marking_color.is_equal_approx(other.marking_color)
	)
