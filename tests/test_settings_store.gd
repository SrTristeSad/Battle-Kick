extends RefCounted
var runner


func _path() -> String:
	return "user://bk_settings_test_%d.json" % Time.get_ticks_usec()


func _write(path: String, raw: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(raw)
		file.close()


func _cleanup(path: String) -> void:
	for suffix in ["", ".tmp", ".bak", ".damaged", ".damaged.1"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func test_settings_load_legacy_and_validate_known_values() -> void:
	var defaults := {"graphics": "auto", "volume": 0.8, "difficulty": 1, "fullscreen": false, "match_setup_profiles": {}, "pad_buttons": {}}
	var saved := {"graphics": "invalid", "volume": 9.0, "difficulty": -3.0, "fullscreen": "true", "camera_street": 99.0,
		"pad_buttons": [], "new_option": {"keep": true},
		"match_setup_profiles": {"court": {"home": {"id": [], "name": "Club"}, "difficulty": {}, "roleplay": true}, "street": "invalid"}}
	var result := SettingsStore.sanitize(saved, defaults)
	runner.check(result["graphics"] == "auto" and result["volume"] == 1.0 and result["difficulty"] == 0 and not result["fullscreen"], "known invalid values safely repaired")
	runner.check(result["camera_street"] == CameraRig.CAM_TACTICAL and result["pad_buttons"] == {}, "camera and mapping types validated")
	runner.check(result["new_option"] == saved["new_option"], "unknown future options kept")
	runner.check(result["match_setup_profiles"] == {"court": {"roleplay": true}}, "malformed nested profiles removed")
	runner.check(saved["volume"] == 9.0 and saved["match_setup_profiles"].has("street"), "input remains unchanged")
	var path := _path()
	_write(path, '{"volume":0.4,"graphics":"low"}')
	runner.check(SettingsStore.inspect(path)["status"] == "ok" and SettingsStore.read(path)["graphics"] == "low", "existing plain JSON remains valid")
	_cleanup(path)


func test_settings_save_rotation_and_corruption_recovery() -> void:
	var path := _path()
	runner.check(SettingsStore.save(path, {"volume": 0.3}), "initial save")
	runner.check(SettingsStore.save(path, {"volume": 0.7}), "updated save")
	var backup := FileAccess.get_file_as_string(path + ".bak")
	runner.check(is_equal_approx(float(SettingsStore.read(path + ".bak")["volume"]), 0.3), "previous generation kept")
	runner.check(SettingsStore.save(path, {"volume": 0.7}) and FileAccess.get_file_as_string(path + ".bak") == backup, "unchanged write keeps backup")
	_write(path, "{ truncated")
	var inspection := SettingsStore.inspect(path)
	runner.check(inspection["status"] == "recovered" and inspection["source"] == ".bak", "recover prior valid options")
	runner.check(FileAccess.get_file_as_string(path) == "{ truncated", "inspection is non-destructive")
	runner.check(SettingsStore.save(path, inspection["data"]), "restore on next save")
	runner.check(FileAccess.get_file_as_string(path + ".damaged") == "{ truncated" and FileAccess.get_file_as_string(path + ".bak") == backup, "damaged file and good backup preserved")
	_cleanup(path)


func test_settings_interrupted_rotation_keeps_only_pending_generation() -> void:
	var path := _path()
	_write(path + ".tmp", '{"graphics":"low","camera":2}')
	runner.check(SettingsStore.inspect(path)["source"] == ".tmp", "valid pending generation recovered")
	runner.check(SettingsStore.save(path, {"graphics": "high", "camera": 1}), "retry saves new values")
	runner.check(SettingsStore.read(path + ".bak")["graphics"] == "low" and SettingsStore.read(path)["graphics"] == "high", "sole recoverable generation preserved before rewrite")
	var raw := FileAccess.get_file_as_string(path)
	runner.check(not SettingsStore.save(path, {}) and FileAccess.get_file_as_string(path) == raw, "empty write cannot erase valid options")
	_cleanup(path)


func test_personal_camera_settings_preserve_legacy_ids_and_field_limits() -> void:
	for i in 11:
		var clean := SettingsStore.sanitize({"camera_street": float(i), "camera_court": float(i)}, {})
		runner.check(clean["camera_street"] == i and clean["camera_street"] is int, "street camera id persists")
		runner.check(clean["camera_court"] == (3 if i in [4, 5, 6] else i), "court retains original IDs and new presets")
	var legacy := SettingsStore.sanitize({"camera_street": 0}, Game.DEFAULT_SETTINGS)
	runner.check(legacy["camera_street"] == 0, "old explicit sideline preference preserved")
	runner.check(SettingsStore.sanitize({}, Game.DEFAULT_SETTINGS)["camera_street"] == CameraRig.CAM_LONGITUDINAL, "new profile starts longitudinal")
