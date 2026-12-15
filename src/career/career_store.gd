class_name CareerStore
extends RefCounted
## Three-file local journal: main, verified pending write, previous valid save.
## Never deserialize an unchecked structure into the career model.

const MAX_BYTES := 16 * 1024 * 1024
const HASH_KEY := "_save_sha256"
const TOTAL := 64
const DIVS := 4
const CLUBS := 16
const ROUNDS := 15
const TABLE_KEYS := ["p", "w", "d", "l", "gf", "ga", "pts"]


static func _integer(v: Variant, low: int, high: int) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v) >= low and float(v) <= high and floorf(float(v)) == float(v)


static func _array(v: Variant, count: int) -> bool:
	return v is Array and v.size() == count


static func _ids(v: Variant, count: int, allowed: Dictionary = {}) -> bool:
	if not _array(v, count):
		return false
	var seen := {}
	for x in v:
		if not _integer(x, 0, TOTAL - 1):
			return false
		var id := int(x)
		if seen.has(id) or (not allowed.is_empty() and not allowed.has(id)):
			return false
		seen[id] = true
	return true


static func _games(v: Variant, count: int, allowed: Dictionary, scored: bool, knockout: bool = false) -> bool:
	if not _array(v, count):
		return false
	var seen := {}
	for game in v:
		if not _array(game, 4 if scored else 2):
			return false
		if not _ids([game[0], game[1]], 2, allowed):
			return false
		for i in 2:
			var id := int(game[i])
			if seen.has(id):
				return false
			seen[id] = true
		if scored and (not _integer(game[2], 0, 1000000) or not _integer(game[3], 0, 1000000)):
			return false
		if scored and knockout and int(game[2]) == int(game[3]):
			return false
	return true


static func _valid_player(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key in ["stats", "season", "career"]:
		var data: Variant = value.get(key, {})
		if not data is Dictionary:
			return false
		for number in data.values():
			if not _integer(number, 0, 1000000000):
				return false
	var focus: Variant = value.get("training_focus", "")
	if not focus is String or (focus != "" and not C.STAT_KEYS.has(focus)):
		return false
	var career: Dictionary = value.get("career", {})
	var season: Dictionary = value.get("season", {})
	var spent := int(career.get("training_sessions", 0))
	if spent * Career.TRAINING_MATCHES > int(career.get("rated_matches", 0)) or int(season.get("training_sessions", 0)) > spent:
		return false
	if not PlayerData.valid_training_records(value.get("training_records", {}), spent):
		return false
	var records: Variant = value.get("season_records", [])
	if not records is Array or records.size() > PlayerData.HISTORY_LIMIT:
		return false
	var last_year := 0
	for row in records:
		if not PlayerData.valid_season_record(row) or int(row["year"]) <= last_year:
			return false
		last_year = int(row["year"])
	for key in ["number", "skin", "hair", "hair_color", "beard", "body_shape", "face_shape"]:
		if value.has(key) and not _integer(value[key], 0, 1000000):
			return false
	return true


static func _valid_individual_prizes(value: Variant, user_team: int) -> bool:
	if not value is Array or value.size() > CareerAwards.SEASON_PRIZES.size():
		return false
	var categories := {}
	for prize in value:
		if not prize is Dictionary or not prize.get("id") is String:
			return false
		var id := str(prize["id"])
		if not CareerAwards.SEASON_PRIZES.has(id) or categories.has(id):
			return false
		categories[id] = true
		if not _integer(prize.get("value"), 10 if id == "mvp" else 1, 100 if id == "mvp" else 1000000000):
			return false
		var winners: Variant = prize.get("winners")
		if not winners is Array or winners.is_empty() or winners.size() > (6 if id == "mvp" else CLUBS * 6):
			return false
		var seen := {}
		for row in winners:
			if not row is Dictionary or not _integer(row.get("team_id"), 0, TOTAL - 1) or not _integer(row.get("slot"), 0, 5) or not _integer(row.get("number"), 0, 1000000):
				return false
			if id == "mvp" and int(row["team_id"]) != user_team:
				return false
			if id == "saves" and int(row["slot"]) != 0:
				return false
			for key in ["name", "club"]:
				if not row.get(key) is String or str(row[key]).length() > 80:
					return false
			var identity := "%d:%d" % [int(row["team_id"]), int(row["slot"])]
			if seen.has(identity):
				return false
			seen[identity] = true
	return true


static func valid(data: Variant) -> bool:
	if not data is Dictionary or not _integer(data.get("version", 1), 1, 4):
		return false
	for key in ["teams", "divisions", "fixtures", "results", "table", "playoffs"]:
		if not _array(data.get(key), TOTAL if key == "teams" else DIVS):
			return false
	if not _integer(data.get("user_team"), 0, TOTAL - 1) or not _integer(data.get("season"), 1, 1000000):
		return false
	if int(data.get("version", 1)) >= 4 and not CareerRivalries.valid_archive(data.get("rivalry_archive"), data.get("rivalry_since"), int(data["season"]), int(data["user_team"])):
		return false
	if not _integer(data.get("round"), 0, ROUNDS) or not _integer(data.get("stage", 0), 0, 3):
		return false
	if not _integer(data.get("seed", 1), -9007199254740991, 9007199254740991):
		return false
	var rng: Variant = data.get("rng_state", "0")
	if not rng is String or not rng.is_valid_int():
		return false
	var phase: Variant = data.get("phase")
	var round_index := int(data["round"])
	var stage := int(data.get("stage", 0))
	if phase not in ["league", "playoffs", "offseason"]:
		return false
	if phase == "league" and (round_index >= ROUNDS or stage != 0):
		return false
	if phase == "playoffs" and (round_index != ROUNDS or stage >= 3):
		return false
	if phase == "offseason" and (round_index != ROUNDS or stage != 3):
		return false
	var teams: Array = data["teams"]
	for i in TOTAL:
		var team: Variant = teams[i]
		if not team is Dictionary or not _integer(team.get("id"), i, i) or not team.get("name") is String or not _array(team.get("players"), 6):
			return false
		for player in team["players"]:
			if not _valid_player(player):
				return false
	var member_ids := {}
	var season_ids := {}
	for d in DIVS:
		var members: Variant = data["divisions"][d]
		if not _ids(members, CLUBS):
			return false
		for id in members:
			if member_ids.has(int(id)):
				return false
			member_ids[int(id)] = true
		var table: Variant = data["table"][d]
		if not table is Dictionary or table.size() != CLUBS:
			return false
		var allowed := {}
		for key in table:
			var key_text := str(key)
			if not key_text.is_valid_int():
				return false
			var id := int(key_text)
			if id < 0 or id >= TOTAL or season_ids.has(id):
				return false
			season_ids[id] = true
			allowed[id] = true
			var row: Variant = table[key]
			if not row is Dictionary:
				return false
			for stat in TABLE_KEYS:
				if not _integer(row.get(stat), 0, 1000000000):
					return false
			if int(row["p"]) != round_index or int(row["w"]) + int(row["d"]) + int(row["l"]) != round_index or int(row["pts"]) != int(row["w"]) * 3 + int(row["d"]):
				return false
		if phase != "offseason":
			for id in members:
				if not allowed.has(int(id)):
					return false
		var fixtures: Variant = data["fixtures"][d]
		var results: Variant = data["results"][d]
		if not _array(fixtures, ROUNDS) or not _array(results, ROUNDS):
			return false
		for i in ROUNDS:
			if not _games(fixtures[i], CLUBS / 2, allowed, false) or not _games(results[i], CLUBS / 2 if i < round_index else 0, allowed, true):
				return false
			for game in results[i]:
				var pair_found := false
				for pair in fixtures[i]:
					if int(game[0]) == int(pair[0]) and int(game[1]) == int(pair[1]):
						pair_found = true
						break
				if not pair_found:
					return false
		var playoffs: Variant = data["playoffs"][d]
		if not playoffs is Dictionary or not _ids(playoffs.get("seeds"), 0 if phase == "league" else 8, allowed) or not _array(playoffs.get("stages"), stage):
			return false
		var possible := {}
		for id in playoffs["seeds"]:
			possible[int(id)] = true
		for i in stage:
			var games: Variant = playoffs["stages"][i]
			if not _games(games, [4, 2, 1][i], possible, true, true):
				return false
			possible.clear()
			for game in games:
				possible[int(game[0] if game[2] > game[3] else game[1])] = true
	for key in ["opts", "last_summary", "achievements"]:
		if not data.get(key, {}) is Dictionary:
			return false
	for key in ["history", "news"]:
		if not data.get(key, []) is Array:
			return false
	if not CareerTacticArchive.valid(data.get("tactical_season", {})):
		return false
	for entry in data.get("history", []):
		if not entry is Dictionary or not _integer(entry.get("season"), 1, int(data["season"])) or not _integer(entry.get("champion"), 0, TOTAL - 1) or not _integer(entry.get("user_div"), 0, DIVS - 1) or not _integer(entry.get("user_pos"), 1, CLUBS):
			return false
		if entry.has("next_div") and not _integer(entry["next_div"], 0, DIVS - 1):
			return false
		if entry.has("tactics") and not CareerTacticArchive.valid(entry["tactics"]):
			return false
		if entry.has("objectives") and not entry["objectives"] is Array:
			return false
		if entry.has("individual_prizes") and not _valid_individual_prizes(entry["individual_prizes"], int(data["user_team"])):
			return false
	var options: Dictionary = data.get("opts", {})
	if options.has("devices") and not options["devices"] is Array:
		return false
	if options.has("difficulty") and not _integer(options["difficulty"], 0, 3):
		return false
	if options.has("tactic") and not ClubTactics.valid_style(options["tactic"]):
		return false
	if options.has("individual_orders") and not IndividualTactics.valid(options["individual_orders"]):
		return false
	var pending: Variant = data.get("pending_summary", false)
	if not pending is bool:
		return false
	if pending:
		var summary: Dictionary = data.get("last_summary", {})
		if not _integer(summary.get("home"), 0, TOTAL - 1) or not _integer(summary.get("away"), 0, TOTAL - 1) or not _integer(summary.get("level"), 0, 4) or not _array(summary.get("score"), 2):
			return false
		if summary.has("player_levels"):
			if not _array(summary["player_levels"], 6):
				return false
			for level in summary["player_levels"]:
				if not _integer(level, 0, 4):
					return false
		for score in summary["score"]:
			if not _integer(score, 0, 1000000):
				return false
		for key in ["new_objectives", "new_achievements"]:
			if not summary.get(key, []) is Array:
				return false
	return true


static func _canonical(data: Dictionary) -> String:
	return JSON.stringify(data, "", true, true)


static func encode(data: Dictionary) -> String:
	# Normalize numeric representation through the JSON parser before
	# hashing, since parsed JSON numbers are floats in Godot.
	var parser := JSON.new()
	if parser.parse(_canonical(data)) != OK or not valid(parser.data):
		return ""
	var payload: Dictionary = parser.data
	payload.erase(HASH_KEY)
	payload[HASH_KEY] = _canonical(payload).sha256_text()
	return _canonical(payload)


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() <= 0 or file.get_length() > MAX_BYTES:
		return {}
	var raw := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(raw) != OK or not parser.data is Dictionary:
		return {}
	var data: Dictionary = parser.data
	if data.has(HASH_KEY):
		var expected: Variant = data[HASH_KEY]
		data.erase(HASH_KEY)
		if not expected is String or _canonical(data).sha256_text() != expected:
			return {}
	return data if valid(data) else {}


static func inspect(path: String) -> Dictionary:
	var exists := false
	# A valid main save always wins. A pending write is considered only if
	# main is missing/damaged; it may be the newest state after interruption.
	for suffix in ["", ".tmp", ".bak"]:
		var candidate: String = path + suffix
		if FileAccess.file_exists(candidate):
			exists = true
		var data := read(candidate)
		if not data.is_empty():
			return {"status": "ok" if suffix == "" else "recovered", "source": suffix, "data": data}
	return {"status": "corrupt" if exists else "empty", "source": "", "data": {}}


static func _remove(path: String) -> bool:
	return not FileAccess.file_exists(path) or DirAccess.remove_absolute(path) == OK


static func _quarantine(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	var archive := path + ".damaged"
	var i := 0
	while FileAccess.file_exists(archive):
		i += 1
		archive = path + ".damaged." + str(i)
	return DirAccess.rename_absolute(path, archive) == OK


static func save(path: String, data: Dictionary) -> bool:
	var serialized := encode(data)
	if serialized.is_empty() or serialized.to_utf8_buffer().size() > MAX_BYTES:
		return false
	var pending := path + ".tmp"
	var backup := path + ".bak"
	var main := read(path)
	# Never truncate the sole recoverable pending save on a retry.
	if main.is_empty() and not read(pending).is_empty():
		if not _quarantine(path) or DirAccess.rename_absolute(pending, path) != OK:
			return false
		main = read(path)
		if main.is_empty():
			return false
	# Avoid cycling the backup on an unchanged save-and-exit.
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
	# At every rotation step there is a validated previous or pending file.
	# No overwrite-rename assumption is needed on Windows or Android.
	if not main.is_empty():
		if not _remove(backup) or DirAccess.rename_absolute(path, backup) != OK:
			return false
	elif not _quarantine(path):
		return false
	if DirAccess.rename_absolute(pending, path) != OK:
		return false
	return not read(path).is_empty()


static func delete(path: String) -> bool:
	# Delete only this slot's known files, including quarantined copies,
	# after explicit UI confirmation. Leave main until last.
	var folder := DirAccess.open(path.get_base_dir())
	if folder == null:
		return false
	var prefix := path.get_file() + ".damaged"
	for name in folder.get_files():
		if name == prefix or (name.begins_with(prefix + ".") and name.trim_prefix(prefix + ".").is_valid_int()):
			if not _remove(path.get_base_dir().path_join(name)):
				return false
	return _remove(path + ".tmp") and _remove(path + ".bak") and _remove(path)
