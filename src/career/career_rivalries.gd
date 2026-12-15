class_name CareerRivalries
extends RefCounted
## Aggregate previous seasons once, before the calendar is replaced.
## The current calendar is always read directly, never counted twice.

const RECENT_LIMIT := 5
const COUNTERS := ["played", "wins", "draws", "losses", "gf", "ga", "close", "knockouts"]


static func empty_record() -> Dictionary:
	return {"played": 0, "wins": 0, "draws": 0, "losses": 0, "gf": 0, "ga": 0,
		"close": 0, "knockouts": 0, "recent": []}


static func _add(row: Dictionary, year: int, label: String, home: bool, gf: int, ga: int, knockout: bool) -> void:
	row["played"] = int(row["played"]) + 1
	var outcome := "wins" if gf > ga else ("draws" if gf == ga else "losses")
	row[outcome] = int(row[outcome]) + 1
	row["gf"] = int(row["gf"]) + gf
	row["ga"] = int(row["ga"]) + ga
	if absi(gf - ga) <= 1:
		row["close"] = int(row["close"]) + 1
	if knockout:
		row["knockouts"] = int(row["knockouts"]) + 1
	var recent: Array = row["recent"]
	recent.append({"season": year, "label": label, "home": home, "gf": gf, "ga": ga, "knockout": knockout})
	if recent.size() > RECENT_LIMIT:
		recent.pop_front()


static func records(c: Career) -> Dictionary:
	var combined := c.rivalry_archive.duplicate(true)
	for game in c.user_calendar():
		var score: Array = game["score"]
		if score.size() != 2:
			continue
		var home := int(game["home"]) == c.user_team
		var opponent := int(game["away"] if home else game["home"])
		var key := str(opponent)
		if not combined.has(key):
			combined[key] = empty_record()
		_add(combined[key], c.season, str(game["label"]), home,
			int(score[0] if home else score[1]), int(score[1] if home else score[0]), bool(game["knockout"]))
	return combined


static func for_opponent(c: Career, opponent: int) -> Dictionary:
	return records(c).get(str(opponent), empty_record())


static func archive_finished_season(c: Career) -> void:
	# Called only by the guarded season transition, before increment/reset.
	if c.phase == "offseason" and not c.pending_summary:
		c.rivalry_archive = records(c)


static func intensity(row: Dictionary) -> int:
	# A transparent narrative indicator, never a simulation modifier.
	var games := int(row["played"])
	if games < 3:
		return 0
	return mini(games, 8) * 3 + mini(int(row["close"]), 6) * 2 + mini(int(row["knockouts"]), 4) * 4 + (5 if int(row["wins"]) > 0 and int(row["losses"]) > 0 else 0)


static func description(row: Dictionary) -> String:
	var games := int(row["played"])
	if games == 0:
		return "Primeiro confronto registrado"
	if games >= 5 and intensity(row) >= 24:
		return "Rivalidade consolidada"
	if games >= 3 and intensity(row) >= 12:
		return "Rivalidade em formação"
	return "Confrontos registrados"


static func ordered_opponents(c: Career) -> Array[int]:
	var data := records(c)
	var ids: Array[int] = []
	for key in data:
		ids.append(int(key))
	ids.sort_custom(func(a, b):
		var left: Dictionary = data[str(a)]
		var right: Dictionary = data[str(b)]
		if intensity(left) != intensity(right):
			return intensity(left) > intensity(right)
		if int(left["played"]) != int(right["played"]):
			return int(left["played"]) > int(right["played"])
		return a < b)
	return ids


static func brief(row: Dictionary) -> String:
	return "%d J · %d V · %d E · %d D" % [int(row["played"]), int(row["wins"]), int(row["draws"]), int(row["losses"])]


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high and floorf(float(value)) == float(value)


static func valid_archive(archive: Variant, since: Variant, season: int, user_team: int) -> bool:
	if not _integer(since, 1, season) or not archive is Dictionary or archive.size() > 63:
		return false
	var maximum := 18 * (season - int(since))
	var total := 0
	for key in archive:
		var text := str(key)
		if not text.is_valid_int() or text != str(int(text)) or int(text) < 0 or int(text) >= 64 or int(text) == user_team:
			return false
		var row: Variant = archive[key]
		if not row is Dictionary:
			return false
		for counter in COUNTERS:
			if not _integer(row.get(counter), 0, 1000000000 if counter in ["gf", "ga"] else maximum):
				return false
		var played := int(row["played"])
		if played <= 0 or int(row["wins"]) + int(row["draws"]) + int(row["losses"]) != played or int(row["close"]) > played or int(row["knockouts"]) > played:
			return false
		total += played
		var recent: Variant = row.get("recent")
		if not recent is Array or recent.size() != mini(RECENT_LIMIT, played):
			return false
		var previous_year := int(since)
		var recent_gf := 0
		var recent_ga := 0
		for game in recent:
			if not game is Dictionary or not _integer(game.get("season"), previous_year, season - 1):
				return false
			if not game.get("label") is String or str(game["label"]).length() > 64 or not game.get("home") is bool or not game.get("knockout") is bool:
				return false
			if not _integer(game.get("gf"), 0, 1000000) or not _integer(game.get("ga"), 0, 1000000):
				return false
			if game["knockout"] and int(game["gf"]) == int(game["ga"]):
				return false
			previous_year = int(game["season"])
			recent_gf += int(game["gf"])
			recent_ga += int(game["ga"])
		if recent_gf > int(row["gf"]) or recent_ga > int(row["ga"]):
			return false
	return total <= maximum


static func normalized_archive(raw: Dictionary) -> Dictionary:
	# JSON stores numbers as floats. Normalize every nested counter and
	# match record so reopening a career produces the exact original model.
	var archive := {}
	for key in raw:
		var source: Dictionary = raw[key]
		var row := empty_record()
		for counter in COUNTERS:
			row[counter] = int(source[counter])
		for game in source["recent"]:
			row["recent"].append({"season": int(game["season"]), "label": str(game["label"]),
				"home": bool(game["home"]), "gf": int(game["gf"]), "ga": int(game["ga"]),
				"knockout": bool(game["knockout"])})
		archive[str(key)] = row
	return archive
