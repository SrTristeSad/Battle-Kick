class_name BackupStore
extends RefCounted
## Portable, single-item backups. No path or destination is trusted from JSON.
const FOLDER := "user://backups"
const EXT := ".bkbackup"
const FORMAT := "battle-kick-backup"
const SCHEMA := 1
const MAX_BYTES := 20 * 1024 * 1024


static func _canonical(data: Dictionary) -> String:
	return JSON.stringify(data, "", true, true)


static func _valid_payload(kind: String, data: Variant) -> bool:
	if not data is Dictionary or data.is_empty():
		return false
	if kind == "settings":
		return _canonical(data).to_utf8_buffer().size() <= SettingsStore.MAX_BYTES
	if kind == "career":
		return CareerStore.valid(data) and _canonical(data).to_utf8_buffer().size() <= CareerStore.MAX_BYTES
	return false


static func create(kind: String, data: Dictionary) -> Dictionary:
	if not _valid_payload(kind, data):
		return {}
	var payload := data.duplicate(true)
	payload.erase(CareerStore.HASH_KEY)
	var parser := JSON.new()
	var raw := _canonical({"format": FORMAT, "schema": SCHEMA, "kind": kind,
		"created_utc": Time.get_datetime_string_from_system(true),
		"game_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"data": payload})
	if parser.parse(raw) != OK or not parser.data is Dictionary:
		return {}
	var package: Dictionary = parser.data
	package["sha256"] = _canonical(package).sha256_text()
	return package if valid(package) else {}


static func valid(package: Variant) -> bool:
	if not package is Dictionary or package.get("format") != FORMAT or package.get("schema") != SCHEMA:
		return false
	if not package.get("kind") is String or not package.get("created_utc") is String or not package.get("game_version") is String:
		return false
	if not package.get("sha256") is String:
		return false
	var payload: Dictionary = package.duplicate(true)
	var expected: String = payload["sha256"]
	payload.erase("sha256")
	if _canonical(payload).sha256_text() != expected:
		return false
	return _valid_payload(str(package["kind"]), package.get("data"))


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
	if error != OK or not valid(parser.data):
		return {}
	return parser.data


static func write_new(path: String, package: Dictionary) -> bool:
	# Dedicated extension and no overwrites, even when a native dialog
	# offers overwrite confirmation. Never use an archive-supplied path.
	if not path.to_lower().ends_with(EXT) or FileAccess.file_exists(path) or FileAccess.file_exists(path + ".tmp") or not valid(package):
		return false
	var raw := _canonical(package)
	if raw.to_utf8_buffer().size() > MAX_BYTES:
		return false
	var pending := path + ".tmp"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(raw)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or read(pending).is_empty() or FileAccess.get_file_as_string(pending) != raw:
		return false
	if FileAccess.file_exists(path) or DirAccess.rename_absolute(pending, path) != OK:
		return false
	return not read(path).is_empty()


static func _new_path(folder: String, prefix: String, extension: String) -> String:
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var path := folder.path_join(prefix + "-" + stamp + "-" + str(Time.get_ticks_usec()) + extension)
	var index := 0
	while FileAccess.file_exists(path) or FileAccess.file_exists(path + ".tmp") or DirAccess.dir_exists_absolute(path):
		index += 1
		path = folder.path_join(prefix + "-" + stamp + "-" + str(Time.get_ticks_usec()) + "-" + str(index) + extension)
	return path


static func save_local(folder: String, package: Dictionary, safety: bool = false) -> String:
	if not valid(package) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return ""
	var prefix := ("antes-restaurar-" if safety else "backup-") + str(package["kind"])
	var path := _new_path(folder, prefix, EXT)
	return path if write_new(path, package) else ""


static func list_local(folder: String = FOLDER) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(folder)
	if dir == null:
		return out
	for name in dir.get_files():
		if name.to_lower().ends_with(EXT):
			out.append(folder.path_join(name))
	out.sort()
	out.reverse()
	return out


static func _archive_raw(path: String, folder: String) -> String:
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return ""
	var archive := _new_path(folder, "arquivos-antes-restaurar", "")
	if DirAccess.make_dir_recursive_absolute(archive) != OK:
		return ""
	for suffix: String in ["", ".tmp", ".bak"]:
		var source := path + suffix
		if FileAccess.file_exists(source):
			var destination := archive.path_join(source.get_file())
			if DirAccess.copy_absolute(source, destination) != OK:
				return ""
	return archive


static func restore_to(path: String, kind: String, package: Dictionary, folder: String, defaults: Dictionary = {}, current_settings: Dictionary = {}) -> Dictionary:
	# One target only. Validate all data before touching even the backup
	# directory. The UI supplies a fixed settings path or selected slot.
	if not valid(package) or str(package["kind"]) != kind:
		return {"ok": false, "error": "Backup inválido ou de outro tipo."}
	var data: Dictionary = package["data"]
	var inspection := SettingsStore.inspect(path) if kind == "settings" else CareerStore.inspect(path)
	var old: Dictionary = inspection["data"]
	var safety := ""
	if not old.is_empty():
		safety = save_local(folder, create(kind, old), true)
		if safety == "":
			return {"ok": false, "error": "Não foi possível criar a cópia de segurança. Nenhum dado substituído."}
	# Keep unsaved in-memory preferences too, if they differ from disk.
	if kind == "settings" and not current_settings.is_empty() and _canonical(current_settings) != _canonical(old):
		var memory_backup := save_local(folder, create(kind, current_settings), true)
		if memory_backup == "":
			return {"ok": false, "error": "Não foi possível proteger as opções atuais. Restauração cancelada."}
		if safety == "":
			safety = memory_backup
	if inspection["status"] == "corrupt":
		var archive := _archive_raw(path, folder)
		if archive == "":
			return {"ok": false, "error": "Não foi possível preservar os arquivos danificados. Restauração cancelada."}
		if safety == "":
			safety = archive
	var restored := SettingsStore.sanitize(data, defaults) if kind == "settings" else data
	var saved := SettingsStore.save(path, restored) if kind == "settings" else CareerStore.save(path, restored)
	if not saved:
		return {"ok": false, "error": "Falha na gravação. A cópia de segurança permanece disponível.", "safety": safety}
	return {"ok": true, "safety": safety, "data": restored.duplicate(true)}
