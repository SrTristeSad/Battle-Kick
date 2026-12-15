extends RefCounted
var runner


func _folder() -> String:
	var folder := "user://bk_backup_test_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	return folder


func _cleanup(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(folder.path_join(name))
	for name in dir.get_directories():
		_cleanup(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func test_backup_integrity_and_non_destructive_export() -> void:
	var folder := _folder()
	var package := BackupStore.create("settings", {"volume": 0.4, "graphics": "low"})
	runner.check(BackupStore.valid(package), "checksummed settings package")
	var path := folder.path_join("portable.bkbackup")
	runner.check(BackupStore.write_new(path, package) and BackupStore.valid(BackupStore.read(path)), "verified portable file")
	var old := FileAccess.get_file_as_string(path)
	runner.check(not BackupStore.write_new(path, package) and FileAccess.get_file_as_string(path) == old, "existing backup never overwritten")
	runner.check(not BackupStore.write_new(folder.path_join("settings.json"), package), "cannot export to live save filename")
	var broken := package.duplicate(true)
	broken["data"]["volume"] = 1.0
	runner.check(not BackupStore.valid(broken), "tampered payload rejected")
	broken = package.duplicate(true)
	broken["schema"] = 99
	runner.check(not BackupStore.valid(broken), "unsupported schema rejected")
	_cleanup(folder)


func test_backup_restores_settings_and_preserves_current_copy() -> void:
	var folder := _folder()
	var path := folder.path_join("settings.json")
	var backups := folder.path_join("backups")
	var defaults := {"volume": 0.8, "graphics": "auto", "replays": true}
	SettingsStore.save(path, {"volume": 0.9, "graphics": "high"})
	var package := BackupStore.create("settings", {"volume": 0.2, "graphics": "low"})
	var result := BackupStore.restore_to(path, "settings", package, backups, defaults)
	runner.check(result["ok"] and SettingsStore.read(path)["graphics"] == "low", "target restored")
	runner.check(BackupStore.read(result["safety"])["data"]["graphics"] == "high", "old preferences independently backed up")
	runner.check(SettingsStore.read(path)["replays"], "new defaults retained")
	var raw := FileAccess.get_file_as_string(path)
	package["data"]["graphics"] = "high"
	runner.check(not BackupStore.restore_to(path, "settings", package, backups, defaults)["ok"] and FileAccess.get_file_as_string(path) == raw, "invalid restore leaves target untouched")
	_cleanup(folder)


func test_backup_restores_only_selected_career_and_rejects_wrong_kind() -> void:
	var folder := _folder()
	var target := folder.path_join("career_0.json")
	var other := folder.path_join("career_1.json")
	var backups := folder.path_join("backups")
	var first := Career.create(720)
	var replacement := Career.create(721)
	CareerStore.save(target, first.to_dict())
	CareerStore.save(other, first.to_dict())
	var original_other := FileAccess.get_file_as_string(other)
	var package := BackupStore.create("career", replacement.to_dict())
	runner.check(BackupStore.valid(package), "career payload validated with original save schema")
	var result := BackupStore.restore_to(target, "career", package, backups)
	runner.check(result["ok"] and int(CareerStore.read(target)["seed"]) == int(replacement.seed), "selected career replaced")
	runner.check(FileAccess.get_file_as_string(other) == original_other, "adjacent slot unchanged")
	runner.check(int(BackupStore.read(result["safety"])["data"]["seed"]) == int(first.seed), "previous career remains portable")
	var raw := FileAccess.get_file_as_string(target)
	runner.check(not BackupStore.restore_to(target, "career", BackupStore.create("settings", {"volume": 1.0}), backups)["ok"] and FileAccess.get_file_as_string(target) == raw, "wrong type cannot overwrite career")
	_cleanup(folder)


func test_restore_requires_writable_safety_copy() -> void:
	var folder := _folder()
	var path := folder.path_join("settings.json")
	SettingsStore.save(path, {"volume": 0.8})
	var raw := FileAccess.get_file_as_string(path)
	var blocked := folder.path_join("not-a-directory")
	var file := FileAccess.open(blocked, FileAccess.WRITE)
	file.store_string("blocked")
	file.close()
	var result := BackupStore.restore_to(path, "settings", BackupStore.create("settings", {"volume": 0.1}), blocked, {"volume": 0.8})
	runner.check(not result["ok"] and FileAccess.get_file_as_string(path) == raw, "restore fails before mutation if safety directory unavailable")
	_cleanup(folder)
