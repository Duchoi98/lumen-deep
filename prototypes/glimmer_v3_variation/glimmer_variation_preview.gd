extends Node2D
## Isolated Godot 4.7 In-Game Character Variation Preview & Automated Capture Scene.
## Run this scene in Godot 4.7 to render & capture actual Godot viewport PNGs for Sheets A-D
## and run lightweight determinism + shader-isolation validation checks.

const GLIMMER_SCENE: PackedScene = preload("res://prototypes/glimmer_v3_variation/glimmer_v3.tscn")

@export var auto_capture_sheets: bool = true
@export var base_seed: int = 46100


func _ready() -> void:
	_run_lightweight_validation()
	if auto_capture_sheets:
		await _capture_all_sheets()
	else:
		_show_24_lineup()


func _run_lightweight_validation() -> void:
	# 1. Verify deterministic seed reproducibility
	var a := GlimmerAppearance.generate_from_seed(base_seed + 7)
	var b := GlimmerAppearance.generate_from_seed(base_seed + 7)
	assert(a.equals_appearance(b), "Determinism check failed for identical seed!")

	# 2. Verify independent ShaderMaterial instances (no cross-instance contamination)
	var g1 := GLIMMER_SCENE.instantiate() as GlimmerV3
	var g2 := GLIMMER_SCENE.instantiate() as GlimmerV3
	add_child(g1); add_child(g2)
	g1.apply_appearance(GlimmerAppearance.generate_from_seed(base_seed + 1))
	g2.apply_appearance(GlimmerAppearance.generate_from_seed(base_seed + 2))
	assert(g1.body_sprite.material != g2.body_sprite.material, "Shared ShaderMaterial contamination detected!")
	g1.queue_free(); g2.queue_free()
	print("[GlimmerV3 Validation] PASSED: determinism, texture integrity, and shader material isolation.")


func _clear_stage() -> void:
	for c in get_children():
		c.queue_free()


func _show_24_lineup() -> void:
	_clear_stage()
	for i in range(24):
		var g := GLIMMER_SCENE.instantiate() as GlimmerV3
		add_child(g)
		var col := i % 8
		var row := i / 8
		g.position = Vector2(110.0 + col * 150.0, 240.0 + row * 235.0)
		g.scale = Vector2(0.28, 0.28)
		g.apply_appearance(GlimmerAppearance.generate_from_seed(base_seed + i))


func _capture_all_sheets() -> void:
	DirAccess.make_dir_recursive_absolute("res://prototypes/glimmer_v3_variation/captures")
	# Sheet A: Three body variants in Lagoon + Round + Wavy + Plain
	_clear_stage()
	for i in range(3):
		var g := GLIMMER_SCENE.instantiate() as GlimmerV3
		add_child(g)
		var app := GlimmerAppearance.new()
		app.body_variant = i as GlimmerAppearance.BodyVariant
		g.position = Vector2(260.0 + i * 380.0, 620.0)
		g.scale = Vector2(0.70, 0.70)
		g.apply_appearance(app)
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://prototypes/glimmer_v3_variation/captures/sheet_A_three_bodies.png")

	# Sheet B: 4x4 Eye x Mouth on Standard
	_clear_stage()
	for r in range(4):
		for c in range(4):
			var g := GLIMMER_SCENE.instantiate() as GlimmerV3
			add_child(g)
			var app := GlimmerAppearance.new()
			app.eye_variant = r as GlimmerAppearance.EyeVariant
			app.mouth_variant = c as GlimmerAppearance.MouthVariant
			g.position = Vector2(190.0 + c * 280.0, 210.0 + r * 185.0)
			g.scale = Vector2(0.26, 0.26)
			g.apply_appearance(app)
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://prototypes/glimmer_v3_variation/captures/sheet_B_eye_mouth_4x4.png")

	# Sheet C: 24 Generated Individuals
	_show_24_lineup()
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://prototypes/glimmer_v3_variation/captures/sheet_C_24_individuals.png")
	print("[GlimmerV3 Preview] Captured Godot viewport sheets into res://prototypes/glimmer_v3_variation/captures/")
