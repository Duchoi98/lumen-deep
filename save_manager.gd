extends RefCounted

const Sim = preload("res://colony.gd")

# One-shot launch handoff from MainMenu / LoadingScreen -> main.tscn.
# Keys: "mode" ("continue" | "new"), "save_path" (String, optional), "world_seed" (int, optional).
static var pending_launch: Dictionary = {}
# One-shot preloaded simulation handoff from LoadingScreen -> main.tscn so Sim is
# built once on a worker thread and never regenerated synchronously.
static var preloaded_launch: Dictionary = {}

static func temp_path_for(path: String) -> String:
	return path + ".tmp"

static func backup_path_for(path: String) -> String:
	return path + ".bak"

static func set_pending_launch(mode: String, path: String = "", world_seed: int = -1) -> void:
	pending_launch = {"mode": mode, "save_path": path, "world_seed": world_seed}
	preloaded_launch.clear()

static func peek_pending_launch() -> Dictionary:
	return pending_launch.duplicate()

static func consume_pending_launch() -> Dictionary:
	var out := pending_launch.duplicate()
	pending_launch.clear()
	return out

static func set_preloaded_launch(mode: String, path: String, sim_obj, load_result: Dictionary = {}) -> void:
	preloaded_launch = {
		"mode": mode,
		"save_path": path,
		"sim": sim_obj,
		"load_result": load_result.duplicate(),
	}

static func consume_preloaded_launch() -> Dictionary:
	var out := preloaded_launch.duplicate()
	preloaded_launch.clear()
	return out

static func validate_data(data) -> bool:
	if not (data is Dictionary):
		return false
	if not data.has_all(Sim.BASE_STATE):
		return false
	var legacy: bool = data.has("meals")
	if not legacy and not data.has_all(Sim.LIFE_STATE):
		return false
	var modern: bool = data.has("known")
	var with_drops: bool = data.has("drops")
	var with_storage: bool = data.has("storage")
	var req = Sim.STATE if with_storage else (Sim.DROP_STATE if with_drops else Sim.RESEARCH_STATE)
	if modern and not data.has_all(req):
		return false
	if not (data.get("crew") is Array) or not (data.get("cells") is Dictionary):
		return false
	var ticks_val = data.get("ticks", -1)
	if not (ticks_val is int or ticks_val is float) or float(ticks_val) < 0.0:
		return false
	return true

static func read_save_data(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {"ok": false, "data": null}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "data": null}
	var file_len: int = file.get_length()
	if file_len < 8:
		file.close()
		return {"ok": false, "data": null}
	# Pre-validate Godot's 4-byte variant length header so corrupted/truncated
	# files fail cleanly without emitting C++ FileAccess::get_var errors.
	var declared_len: int = file.get_32()
	if declared_len <= 0 or declared_len + 4 > file_len:
		file.close()
		return {"ok": false, "data": null}
	file.seek(0)
	var data = file.get_var()
	file.close()
	if not validate_data(data):
		return {"ok": false, "data": null}
	return {"ok": true, "data": data}

static func _meta_from_data(data: Dictionary, used_backup: bool, resolved_path: String) -> Dictionary:
	var ticks_val: int = int(data.get("ticks", 0))
	var elapsed_sec: float = float(ticks_val) * Sim.STEP
	var cycle_num: int = 1 + int(elapsed_sec / Sim.CYCLE)
	var crew_arr: Array = data.get("crew", [])
	var eggs_arr: Array = data.get("eggs", [])
	return {
		"exists": true,
		"valid": true,
		"used_backup": used_backup,
		"cycle": cycle_num,
		"population": crew_arr.size(),
		"eggs": eggs_arr.size(),
		"path": resolved_path,
	}

static func inspect_save(path: String = Sim.SAVE_PATH) -> Dictionary:
	var primary := read_save_data(path)
	if primary.ok:
		return _meta_from_data(primary.data, false, path)
	var bak_path := backup_path_for(path)
	var backup := read_save_data(bak_path)
	if backup.ok:
		return _meta_from_data(backup.data, true, bak_path)
	return {
		"exists": FileAccess.file_exists(path) or FileAccess.file_exists(bak_path),
		"valid": false,
		"used_backup": false,
		"cycle": 0,
		"population": 0,
		"eggs": 0,
		"path": "",
	}

static func has_valid_save(path: String = Sim.SAVE_PATH) -> bool:
	return bool(inspect_save(path).valid)

static func _copy_file_atomic(src_path: String, dst_path: String) -> bool:
	var raw := FileAccess.get_file_as_bytes(src_path)
	if raw.is_empty():
		return false
	var tmp := dst_path + ".cpy"
	var out := FileAccess.open(tmp, FileAccess.WRITE)
	if out == null:
		return false
	out.store_buffer(raw)
	out.flush()
	out.close()
	return _replace_file(tmp, dst_path)

static func _replace_file(src_path: String, dst_path: String) -> bool:
	var abs_src := ProjectSettings.globalize_path(src_path)
	var abs_dst := ProjectSettings.globalize_path(dst_path)
	var err := DirAccess.rename_absolute(abs_src, abs_dst)
	if err == OK:
		return true
	# On Windows, rename_absolute fails if destination exists; remove destination then rename.
	if FileAccess.file_exists(dst_path):
		DirAccess.remove_absolute(abs_dst)
		err = DirAccess.rename_absolute(abs_src, abs_dst)
		if err == OK:
			return true
	return false

static func save_colony(sim, path: String = Sim.SAVE_PATH, allow_extinct: bool = false) -> bool:
	if sim == null or path.is_empty():
		return false
	if not allow_extinct and (sim.lost != "" or sim.crew.is_empty()):
		return false
	var data: Dictionary = sim.serialize_state()
	if not validate_data(data):
		return false

	var tmp_path := temp_path_for(path)
	var bak_path := backup_path_for(path)
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(data)
	file.flush()
	file.close()

	# Verify temporary file integrity before touching existing save or backup.
	var check := read_save_data(tmp_path)
	if not check.ok:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		return false

	# Rotate current valid primary save into the single internal backup slot.
	var had_valid_primary: bool = read_save_data(path).ok
	if had_valid_primary:
		_copy_file_atomic(path, bak_path)

	# Atomically swap temp file into primary slot; restore backup if swap fails.
	if not _replace_file(tmp_path, path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		if had_valid_primary and not FileAccess.file_exists(path) and FileAccess.file_exists(bak_path):
			_copy_file_atomic(bak_path, path)
		return false

	# Mirror the newly verified primary save into the internal backup slot
	# so backup recovery preserves the latest confirmed playable colony.
	_copy_file_atomic(path, bak_path)
	return true

static func load_colony(sim, path: String = Sim.SAVE_PATH) -> Dictionary:
	if sim == null or path.is_empty():
		return {"ok": false, "recovered_from_backup": false}

	var primary := read_save_data(path)
	if primary.ok and sim.deserialize_state(primary.data):
		return {"ok": true, "recovered_from_backup": false}

	var bak_path := backup_path_for(path)
	var backup := read_save_data(bak_path)
	if backup.ok and sim.deserialize_state(backup.data):
		# Self-heal the corrupted primary save from the verified internal backup.
		_copy_file_atomic(bak_path, path)
		return {"ok": true, "recovered_from_backup": true}

	return {"ok": false, "recovered_from_backup": false}

static func delete_save_files(path: String) -> void:
	for p in [path, temp_path_for(path), backup_path_for(path), path + ".cpy", backup_path_for(path) + ".cpy"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
