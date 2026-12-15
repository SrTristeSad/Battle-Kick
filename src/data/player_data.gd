class_name PlayerData
extends RefCounted
## A squad member: identity, looks, attributes and statistics.

var name: String = "Player"
var number: int = 1
var stats: Dictionary = {"spd": 5, "sht": 5, "pas": 5, "tkl": 5, "kep": 5}
# Looks: indices into palettes defined by the renderer (see game/looks.gd)
var skin: int = 0
var hair: int = 0
var hair_color: int = 0
var beard: int = 0
# Presentation-only shape indices, independent of ability, stats and role.
const SHAPE_COUNT := 3
var body_shape: int = 1
var face_shape: int = 1
# Statistics: "season" resets every season, "career" accumulates
var season: Dictionary = {}
var career: Dictionary = {}

const COUNTERS := ["apps", "goals", "assists", "shots", "tackles", "saves", "rated_matches", "rating_tenths", "best_rating", "upgrade_points", "training_sessions"]
const HISTORY_LIMIT := 10
const RECORD_KEYS := ["year", "apps", "goals", "assists", "tackles", "saves", "rated_matches", "rating_tenths", "best_rating", "upgrade_points", "overall_tenths"]
var season_records: Array[Dictionary] = []
var training_focus := ""
var training_records: Dictionary = {}
const TRAINING_RECORD_TYPES := ["kep", "pas", "sht", "tkl", "spd", "spd_gk"]


func _init() -> void:
	reset_season()
	for k in COUNTERS:
		career[k] = 0


static func default_shape(identity: String, channel: String) -> int:
	# Stable variation for generated athletes and legacy saves. Does not
	# consume any random values from roster generation or match simulation.
	return posmod((identity + "|" + channel).hash(), SHAPE_COUNT)


func assign_visual_shapes() -> void:
	var identity := "%s:%d" % [name, number]
	body_shape = default_shape(identity, "body")
	face_shape = default_shape(identity, "face")


func stat(key: String) -> int:
	return int(stats.get(key, 5))


func add_stat(key: String, amount: int) -> int:
	var before := stat(key)
	stats[key] = clampi(before + amount, C.STAT_MIN, C.STAT_MAX)
	return stats[key] - before


func overall(role: String) -> float:
	match role:
		"GK":
			return stat("kep") * 0.7 + stat("pas") * 0.15 + stat("spd") * 0.15
		"DEF":
			return stat("tkl") * 0.4 + stat("spd") * 0.25 + stat("pas") * 0.2 + stat("sht") * 0.15
		"MID":
			return stat("pas") * 0.35 + stat("spd") * 0.25 + stat("tkl") * 0.2 + stat("sht") * 0.2
		_:
			return stat("sht") * 0.45 + stat("spd") * 0.3 + stat("pas") * 0.15 + stat("tkl") * 0.1


func reset_season() -> void:
	for k in COUNTERS:
		season[k] = 0


func count(key: String, amount: int = 1) -> void:
	season[key] = int(season.get(key, 0)) + amount
	career[key] = int(career.get(key, 0)) + amount


func record_rating(note: float) -> void:
	if not is_finite(note) or note < 1.0 or note > 10.0:
		return
	var tenths := roundi(note * 10.0)
	count("rated_matches")
	count("rating_tenths", tenths)
	season["best_rating"] = maxi(int(season.get("best_rating", 0)), tenths)
	career["best_rating"] = maxi(int(career.get("best_rating", 0)), tenths)


static func average_rating(data: Dictionary) -> String:
	var games := int(data.get("rated_matches", 0))
	return "—" if games <= 0 else "%.1f" % (float(data.get("rating_tenths", 0)) / (10.0 * games))


func archive_season(year: int, role: String) -> void:
	if year <= 0 or (not season_records.is_empty() and int(season_records.back()["year"]) >= year):
		return
	var row := {"year": year, "overall_tenths": roundi(overall(role) * 10.0)}
	for k in RECORD_KEYS:
		if not row.has(k):
			row[k] = int(season.get(k, 0))
	season_records.append(row)
	if season_records.size() > HISTORY_LIMIT:
		season_records.pop_front()


static func valid_season_record(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for k in RECORD_KEYS:
		var v: Variant = value.get(k)
		var limit := 1000000000
		if k == "year":
			limit = 1000000
		elif k == "best_rating":
			limit = 100
		elif k == "overall_tenths":
			limit = 200
		if not (v is int or v is float) or not is_finite(float(v)) or float(v) < 0.0 or float(v) > float(limit) or float(v) != floorf(float(v)):
			return false
	return int(value["year"]) > 0


static func training_record_id(key: String, level: int, keeper: bool) -> String:
	return ("%s:%d" % ["spd_gk" if key == "spd" and keeper else key, level])


static func _record_integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= float(low) and float(value) <= float(high) and floorf(float(value)) == float(value)


static func valid_training_records(value: Variant, sessions: int) -> bool:
	if not value is Dictionary or value.size() > TRAINING_RECORD_TYPES.size() * 4:
		return false
	var award_sum := 0
	for id in value:
		if not id is String:
			return false
		var parts := str(id).split(":")
		if parts.size() != 2 or not TRAINING_RECORD_TYPES.has(parts[0]) or parts[1] not in ["0", "1", "2", "3"]:
			return false
		var row: Variant = value[id]
		if not row is Dictionary:
			return false
		for key in ["attempts", "successes", "awards"]:
			if not _record_integer(row.get(key), 0, 1000000000):
				return false
		if not _record_integer(row.get("best_score"), 0, 5) or not _record_integer(row.get("best_ticks"), 0, 1080) or not _record_integer(row.get("best_year"), 1, 1000000):
			return false
		var attempts := int(row["attempts"])
		var successes := int(row["successes"])
		var awards := int(row["awards"])
		var ticks := int(row["best_ticks"])
		var score := int(row["best_score"])
		var agility := parts[0] in ["spd", "spd_gk"]
		if attempts < 1 or awards > successes or successes > attempts:
			return false
		if agility:
			if (successes > 0 and (ticks <= 0 or score != 5)) or (successes == 0 and ticks != 0):
				return false
		elif ticks != 0:
			return false
		award_sum += awards
	return award_sum <= sessions


func record_training(key: String, level: int, keeper: bool, year: int, score: int, success: bool, awarded: bool, ticks: int = 0) -> bool:
	var id := training_record_id(key, level, keeper)
	var row: Dictionary = training_records.get(id, {"attempts": 0, "successes": 0, "awards": 0, "best_score": 0, "best_ticks": 0, "best_year": year})
	var best := int(row["attempts"]) == 0 or score > int(row["best_score"])
	if success and ticks > 0 and (int(row["best_ticks"]) == 0 or ticks < int(row["best_ticks"])):
		row["best_ticks"] = ticks
		best = true
	row["best_score"] = maxi(int(row["best_score"]), score)
	row["attempts"] = int(row["attempts"]) + 1
	row["successes"] = int(row["successes"]) + (1 if success else 0)
	row["awards"] = int(row["awards"]) + (1 if awarded else 0)
	if best:
		row["best_year"] = year
	training_records[id] = row
	return best


func to_dict() -> Dictionary:
	return {
		"name": name, "number": number, "stats": stats.duplicate(),
		"skin": skin, "hair": hair, "hair_color": hair_color, "beard": beard,
		"body_shape": body_shape, "face_shape": face_shape,
		"season": season.duplicate(), "career": career.duplicate(),
		"season_records": season_records.duplicate(true), "training_focus": training_focus,
		"training_records": training_records.duplicate(true),
	}


static func from_dict(d: Dictionary) -> PlayerData:
	var p := PlayerData.new()
	p.name = str(d.get("name", "Player"))
	p.number = int(d.get("number", 1))
	var s: Dictionary = d.get("stats", {})
	for k in C.STAT_KEYS:
		p.stats[k] = clampi(int(s.get(k, 5)), C.STAT_MIN, C.STAT_MAX)
	p.skin = int(d.get("skin", 0))
	p.hair = int(d.get("hair", 0))
	p.hair_color = int(d.get("hair_color", 0))
	p.beard = int(d.get("beard", 0))
	p.assign_visual_shapes()
	p.body_shape = clampi(int(d.get("body_shape", p.body_shape)), 0, SHAPE_COUNT - 1)
	p.face_shape = clampi(int(d.get("face_shape", p.face_shape)), 0, SHAPE_COUNT - 1)
	var se: Dictionary = d.get("season", {})
	var ca: Dictionary = d.get("career", {})
	for k in COUNTERS:
		p.season[k] = int(se.get(k, 0))
		p.career[k] = int(ca.get(k, 0))
	var focus := str(d.get("training_focus", ""))
	p.training_focus = focus if C.STAT_KEYS.has(focus) else ""
	var training: Variant = d.get("training_records", {})
	if valid_training_records(training, int(p.career["training_sessions"])):
		# JSON parses numeric fields as floats. Restore canonical integer
		# records so equality, save comparisons and updates stay stable.
		for id in training:
			var row: Dictionary = training[id]
			var normalized := {}
			for key in ["attempts", "successes", "awards", "best_score", "best_ticks", "best_year"]:
				normalized[key] = int(row[key])
			p.training_records[id] = normalized
	var records: Variant = d.get("season_records", [])
	if records is Array:
		var last_year := 0
		for row in records.slice(-HISTORY_LIMIT):
			if valid_season_record(row) and int(row["year"]) > last_year:
				p.season_records.append(row.duplicate(true))
				last_year = int(row["year"])
	return p
