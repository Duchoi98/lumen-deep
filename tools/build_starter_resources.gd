extends SceneTree

# Builds Godot TileSet & SpriteFrames .tres resources referencing the imported PNGs in res://assets/.

func _initialize() -> void:
	_build_cavern_tileset()
	_build_glimmer_frames()
	_build_machine_frames("dynamo", 0)
	_build_machine_frames("aerator", 1)
	_build_machine_frames("farm", 2)
	_build_wide_nest_frames()
	_build_plant_frames("sunberry", "res://assets/sprites/plants/sunberry_sheet.png", 112, 120, 4, true)
	_build_plant_frames("reed", "res://assets/sprites/plants/reed_sheet.png", 112, 120, 4, true)
	_build_plant_frames("fan_fungus", "res://assets/sprites/plants/fan_fungus_sheet.png", 192, 216, 3, false)
	print("Built starter .tres TileSet and SpriteFrames resources.")
	quit(0)

func _build_cavern_tileset() -> void:
	var tex: Texture2D = load("res://assets/tilesets/cavern_tiles.png")
	assert(tex != null, "cavern_tiles.png must be imported first")
	var ts := TileSet.new()
	ts.tile_size = Vector2i(96, 96)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(96, 96)
	for col in 6:
		src.create_tile(Vector2i(col, 0))
	for col in 6:
		src.create_tile(Vector2i(col, 1))
	ts.add_source(src, 0)
	ResourceSaver.save(ts, "res://assets/tilesets/cavern_tileset.tres")

func _atlas_frame(tex: Texture2D, col: int, row: int, fw: int, fh: int) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(col * fw, row * fh, fw, fh)
	return at

func _build_glimmer_frames() -> void:
	var tex: Texture2D = load("res://assets/sprites/glimmer_sheet.png")
	assert(tex != null, "glimmer_sheet.png must be imported first")
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	var rows := [
		["idle", 3.5],
		["walk", 9.0],
		["work", 10.0],
		["carry", 8.0],
		["eat", 6.0],
		["sleep", 2.0],
	]
	for r in rows.size():
		var anim: String = rows[r][0]
		var fps: float = rows[r][1]
		sf.add_animation(anim)
		sf.set_animation_speed(anim, fps)
		sf.set_animation_loop(anim, true)
		for col in 4:
			sf.add_frame(anim, _atlas_frame(tex, col, r, 96, 96))
	ResourceSaver.save(sf, "res://assets/sprites/glimmer_frames.tres")

func _build_machine_frames(key: String, row: int) -> void:
	var tex: Texture2D = load("res://assets/sprites/machines_sheet.png")
	assert(tex != null, "machines_sheet.png must be imported first")
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	sf.add_animation("off")
	sf.set_animation_speed("off", 2.0)
	sf.set_animation_loop("off", true)
	sf.add_frame("off", _atlas_frame(tex, 0, row, 48, 48))

	sf.add_animation("on")
	sf.set_animation_speed("on", 6.0)
	sf.set_animation_loop("on", true)
	for col in range(1, 4):
		sf.add_frame("on", _atlas_frame(tex, col, row, 48, 48))
	ResourceSaver.save(sf, "res://assets/sprites/%s_frames.tres" % key)

func _build_wide_nest_frames() -> void:
	var tex: Texture2D = load("res://assets/sprites/nest_sheet.png")
	assert(tex != null, "nest_sheet.png must be imported first")
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	sf.add_animation("off")
	sf.set_animation_speed("off", 2.0)
	sf.set_animation_loop("off", true)
	sf.add_frame("off", _atlas_frame(tex, 0, 0, 288, 96))
	sf.add_animation("on")
	sf.set_animation_speed("on", 4.0)
	sf.set_animation_loop("on", true)
	for col in range(1, 4):
		sf.add_frame("on", _atlas_frame(tex, col, 0, 288, 96))
	ResourceSaver.save(sf, "res://assets/sprites/nest_frames.tres")

func _build_plant_frames(key: String, path: String, fw: int, fh: int, cols: int, has_growing: bool) -> void:
	var tex: Texture2D = load(path)
	assert(tex != null, "%s must be imported first" % path)
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")

	sf.add_animation("growing")
	sf.set_animation_speed("growing", 2.0)
	sf.set_animation_loop("growing", true)
	sf.add_frame("growing", _atlas_frame(tex, 0, 0, fw, fh))

	sf.add_animation("ripe")
	sf.set_animation_speed("ripe", 3.0)
	sf.set_animation_loop("ripe", true)
	var start_col: int = 1 if has_growing else 0
	for col in range(start_col, cols):
		sf.add_frame("ripe", _atlas_frame(tex, col, 0, fw, fh))
	ResourceSaver.save(sf, "res://assets/sprites/plants/%s_frames.tres" % key)
