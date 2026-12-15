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


func to_dict() -> Dictionary:
	return {
		"name": name, "number": number, "stats": stats.duplicate(),
		"skin": skin, "hair": hair, "hair_color": hair_color, "beard": beard,
		"body_shape": body_shape, "face_shape": face_shape,
		"season": season.duplicate(), "career": career.duplicate(),
		"season_records": season_records.duplicate(true), "training_focus": training_focus,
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
	var records: Variant = d.get("season_records", [])
	if records is Array:
		var last_year := 0
		for row in records.slice(-HISTORY_LIMIT):
			if valid_season_record(row) and int(row["year"]) > last_year:
				p.season_records.append(row.duplicate(true))
				last_year = int(row["year"])
	return p
