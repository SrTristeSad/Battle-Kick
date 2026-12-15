class_name SettingsStore
extends RefCounted
## Local JSON journal. Keep legacy plain dictionaries and unknown options,
## but validate known values before they are consumed by the game.
const MAX_BYTES := 1024 * 1024
const ENUMS := {
	"commentary_density": ["low", "normal", "high"],
	"graphics": ["auto", "high", "low"],
	"visual_fx": ["auto", "reduced", "minimal"],
	"fps_limit": ["auto", "30", "45", "60", "120", "unlimited"],
	"markers": ["all", "human"],
	"touch_layout": ["compact", "classic"],
	"steering": ["stick", "fixed", "tilt"],
}
const RANGES := {
	"volume": Vector2(0, 1), "effects_volume": Vector2(0, 1),
	"crowd_volume": Vector2(0, 1), "ambience_volume": Vector2(0, 1),
	"commentary_volume": Vector2(0, 1), "pad_vibration": Vector2(0, 1),
	"touch_opacity": Vector2(0.3, 0.85), "touch_size": Vector2(0.8, 1.4),
	"pad_deadzone": Vector2(0.10, 0.35),
	"camera": Vector2(0, CameraRig.CAM_TACTICAL), "difficulty": Vector2(0, 3),
	"length": Vector2(120, 600),
}


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _profile(value: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	for key in ["home", "away"]:
		if not result.has(key):
			continue
		var reference: Variant = result[key]
		if not reference is Dictionary or not _number(reference.get("id")) or not reference.get("name") is String:
			result.erase(key)
	for key in ["length", "difficulty", "surface_i", "field"]:
		if result.has(key) and not _number(result[key]):
			result.erase(key)
	if result.has("roleplay") and not result["roleplay"] is bool:
		result.erase("roleplay")
	return result


static func sanitize(saved: Dictionary, defaults: Dictionary) -> Dictionary:
	var clean := defaults.duplicate(true)
	# Preserve unknown fields for forward compatibility, but do not accept
	# malformed known fields just because the overall JSON is syntactically valid.
	clean.merge(saved.duplicate(true), true)
	for key in defaults:
		if not saved.has(key):
			continue
		var value: Variant = saved[key]
		var fallback: Variant = defaults[key]
		if ENUMS.has(key):
			if not value is String or not ENUMS[key].has(value):
				clean[key] = fallback
		elif fallback is bool:
			if not value is bool:
				clean[key] = fallback
		elif _number(fallback):
			if not _number(value):
				clean[key] = fallback
				continue
			var amount := float(value)
			if RANGES.has(key):
				var limits: Vector2 = RANGES[key]
				amount = clampf(amount, limits.x, limits.y)
			clean[key] = int(amount) if fallback is int else amount
		elif typeof(value) != typeof(fallback):
			clean[key] = fallback
	for key in ["camera", "camera_court", "camera_street"]:
		if clean.has(key):
			var value: Variant = clean[key]
			if _number(value):
				var field := C.FIELD_STREET if key == "camera_street" else C.FIELD_COURT
				clean[key] = CameraRig.saved_mode(field, int(clampf(float(value), 0.0, float(CameraRig.CAM_TACTICAL))))
			else:
				clean.erase(key)
	if clean.has("match_setup_profiles") and clean["match_setup_profiles"] is Dictionary:
		var profiles: Dictionary = clean["match_setup_profiles"]
		for key in ["court", "street", "practice"]:
			if profiles.has(key):
				if profiles[key] is Dictionary:
					profiles[key] = _profile(profiles[key])
				else:
					profiles.erase(key)
	if clean.has("touch_button_offsets"):
		clean["touch_button_offsets"] = MatchLayout.sanitize_offsets(clean["touch_button_offsets"])
	if clean.has("touch_button_styles"):
		clean["touch_button_styles"] = MatchLayout.sanitize_style_profiles(clean["touch_button_styles"])
	return clean


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	if file.get_length() <= 0 or file.get_length() > MAX_BYTES:
		file.close()
		return {}
	var parser := JSON.new()
	var error := parser.parse(file.get_as_text())
	file.close()
	if error != OK or not parser.data is Dictionary:
		return {}
	return parser.data


static func inspect(path: String) -> Dictionary:
	var exists := false
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			exists = true
		var data := read(path + suffix)
		if not data.is_empty():
			return {"status": "ok" if suffix == "" else "recovered", "source": suffix, "data": data}
	return {"status": "corrupt" if exists else "empty", "source": "", "data": {}}


static func _quarantine(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	var archive := path + ".damaged"
	var index := 0
	while FileAccess.file_exists(archive):
		index += 1
		archive = path + ".damaged." + str(index)
	return DirAccess.rename_absolute(path, archive) == OK


static func save(path: String, data: Dictionary) -> bool:
	if data.is_empty():
		return false
	var serialized := JSON.stringify(data, "  ", true, true)
	if serialized.to_utf8_buffer().size() > MAX_BYTES:
		return false
	var parser := JSON.new()
	if parser.parse(serialized) != OK or not parser.data is Dictionary:
		return false
	var pending := path + ".tmp"
	var backup := path + ".bak"
	var main := read(path)
	# Keep the only valid pending generation before opening a new file.
	if main.is_empty() and not read(pending).is_empty():
		if not _quarantine(path) or DirAccess.rename_absolute(pending, path) != OK:
			return false
		main = read(path)
		if main.is_empty():
			return false
	if not main.is_empty() and FileAccess.get_file_as_string(path) == serialized:
		return true
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(serialized)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or read(pending).is_empty() or FileAccess.get_file_as_string(pending) != serialized:
		return false
	if not main.is_empty():
		if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
			return false
		if DirAccess.rename_absolute(path, backup) != OK:
			return false
	elif not _quarantine(path):
		return false
	if DirAccess.rename_absolute(pending, path) != OK:
		return false
	return not read(path).is_empty()
