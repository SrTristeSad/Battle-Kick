extends RefCounted
var runner


func _path() -> String:
	return "user://bk_store_test_%d.json" % Time.get_ticks_usec()


func _write(path: String, raw: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(raw)
		file.close()


func _record(c: Career) -> void:
	var fx := c.next_user_fixture()
	c.record_user_match({"score": [3, 0] if int(fx[0]) == c.user_team else [0, 3]}, c.fixture_token())


func test_save_rotation_keeps_previous_valid_state_and_skips_unchanged() -> void:
	var path := _path()
	var c := Career.create(71)
	runner.check(CareerStore.save(path, c.to_dict()), "first save")
	runner.check(not FileAccess.file_exists(path + ".bak"), "first save needs no previous generation")
	_record(c)
	runner.check(CareerStore.save(path, c.to_dict()), "pending reward saved")
	var current := CareerStore.read(path)
	var old := CareerStore.read(path + ".bak")
	runner.check(int(current.get("round", -1)) == 1 and bool(current.get("pending_summary", false)), "new state validated")
	runner.check(int(old.get("round", -1)) == 0, "backup is previous good state")
	var previous := FileAccess.get_file_as_string(path + ".bak")
	runner.check(CareerStore.save(path, c.to_dict()) and FileAccess.get_file_as_string(path + ".bak") == previous, "unchanged save does not rotate backup")
	runner.check(CareerStore.delete(path), "test cleanup")


func test_corrupted_primary_recovers_backup_without_destroying_it() -> void:
	var path := _path()
	var c := Career.create(72)
	CareerStore.save(path, c.to_dict())
	_record(c)
	CareerStore.save(path, c.to_dict())
	_write(path, "{ truncated")
	var inspection := CareerStore.inspect(path)
	runner.check(inspection["status"] == "recovered" and inspection["source"] == ".bak", "corrupt main falls back to backup")
	runner.check(FileAccess.get_file_as_string(path) == "{ truncated", "inspection never modifies files")
	var backup := FileAccess.get_file_as_string(path + ".bak")
	var restored := Career.from_dict(inspection["data"])
	runner.check(CareerStore.save(path, restored.to_dict()), "recovered state can be saved")
	runner.check(CareerStore.inspect(path)["status"] == "ok" and FileAccess.get_file_as_string(path + ".bak") == backup, "good backup preserved")
	runner.check(FileAccess.get_file_as_string(path + ".damaged") == "{ truncated", "damaged file quarantined")
	CareerStore.delete(path)
	runner.check(CareerStore.inspect(path)["status"] == "empty" and not FileAccess.file_exists(path + ".damaged"), "delete removes this slot's recovery files")


func test_interrupted_rotation_recovers_verified_pending_save() -> void:
	var path := _path()
	var c := Career.create(73)
	CareerStore.save(path, c.to_dict())
	_record(c)
	var staged := CareerStore.encode(c.to_dict())
	_write(path + ".tmp", staged)
	runner.check(CareerStore.inspect(path)["source"] == "", "valid committed main wins before rotation")
	runner.check(DirAccess.rename_absolute(path, path + ".bak") == OK, "simulate interruption between renames")
	var inspection := CareerStore.inspect(path)
	runner.check(inspection["source"] == ".tmp" and int(inspection["data"]["round"]) == 1, "recover newer staged state")
	var restored := Career.from_dict(inspection["data"])
	runner.check(restored.pending_summary, "pending upgrade survives interruption")
	restored.confirm_upgrades([])
	runner.check(CareerStore.save(path, restored.to_dict()), "retry preserves sole pending state before writing")
	runner.check(not bool(CareerStore.read(path)["pending_summary"]) and bool(CareerStore.read(path + ".bak")["pending_summary"]), "backup retains unconsumed previous state")
	CareerStore.delete(path)


func test_save_integrity_rejects_tampering_and_malformed_nested_data() -> void:
	var path := _path()
	var c := Career.create(74)
	var raw := CareerStore.encode(c.to_dict())
	var parser := JSON.new()
	runner.check(parser.parse(raw) == OK, "parse checksummed format")
	var modified: Dictionary = parser.data
	modified["teams"][0]["name"] = "Tampered"
	_write(path, JSON.stringify(modified))
	runner.check(CareerStore.inspect(path)["status"] == "corrupt", "checksum catches otherwise valid JSON modification")
	var broken := c.to_dict().duplicate(true)
	broken["fixtures"][0][0] = [[-1, 2]]
	_write(path, JSON.stringify(broken))
	runner.check(CareerStore.read(path).is_empty(), "legacy-shaped malformed schedule rejected")
	broken = c.to_dict().duplicate(true)
	broken["teams"][0]["players"][0]["stats"] = "wrong"
	_write(path, JSON.stringify(broken))
	runner.check(CareerStore.read(path).is_empty(), "malformed player rejected before deserialization")
	CareerStore.delete(path)


func test_legacy_saves_and_finished_seasons_remain_compatible() -> void:
	var path := _path()
	var c := Career.create(75)
	var old := c.to_dict()
	old["version"] = 1
	old.erase("achievements")
	old.erase("last_summary")
	old.erase("pending_summary")
	_write(path, JSON.stringify(old))
	var read := CareerStore.read(path)
	runner.check(not read.is_empty(), "legacy unchecksummed save accepted")
	var loaded := Career.from_dict(read)
	runner.check(CareerStore.save(path, loaded.to_dict()), "legacy save upgraded on next write")
	for i in 25:
		if loaded.phase == "offseason":
			break
		if loaded.next_user_fixture().is_empty():
			loaded.skip_without_user()
		else:
			_record(loaded)
			loaded.confirm_upgrades([])
	runner.check(loaded.phase == "offseason" and CareerStore.save(path, loaded.to_dict()), "completed season after promotion validates historical membership")
	var finished := CareerStore.read(path)
	runner.check(not finished.is_empty() and finished["phase"] == "offseason", "offseason loads safely")
	CareerStore.delete(path)


func test_invalid_write_cannot_replace_last_valid_save() -> void:
	var path := _path()
	var c := Career.create(76)
	CareerStore.save(path, c.to_dict())
	var original := FileAccess.get_file_as_string(path)
	var bad := c.to_dict().duplicate(true)
	bad["user_team"] = 999
	runner.check(not CareerStore.save(path, bad) and FileAccess.get_file_as_string(path) == original, "reject invalid new state without overwriting valid main")
	var adjacent := path + "other"
	_write(adjacent, "unrelated")
	CareerStore.delete(path)
	runner.check(FileAccess.get_file_as_string(adjacent) == "unrelated", "slot deletion leaves unrelated files untouched")
	DirAccess.remove_absolute(adjacent)
