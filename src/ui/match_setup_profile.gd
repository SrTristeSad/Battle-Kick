class_name MatchSetupProfile
extends RefCounted
## Save only selection data, never team resources or physical device IDs.
## Per-mode entries keep street and court preferences independent.

const LENGTHS := [120.0, 180.0, 300.0, 600.0]
const SURFACE_NAMES := ["Aleatório", "Asfalto", "Terra"]


static func key(field: int, practice: bool) -> String:
	if practice:
		return "practice"
	return "street" if field == C.FIELD_STREET else "court"


static func team_ref(team: TeamData) -> Dictionary:
	return {"id": team.id, "name": team.name}


static func team_index(teams: Array, reference: Variant, fallback: int) -> int:
	if reference is Dictionary:
		for i in teams.size():
			var team := teams[i] as TeamData
			if team.id == int(reference.get("id", -1)) and team.name == str(reference.get("name", "")):
				return i
	return clampi(fallback, 0, maxi(0, teams.size() - 1))


static func read(teams: Array, stored: Variant, defaults: Dictionary) -> Dictionary:
	var data: Dictionary = stored if stored is Dictionary else {}
	var length := float(data.get("length", defaults.get("length", 180.0)))
	var length_index := LENGTHS.find(length)
	return {
		"home_i": team_index(teams, data.get("home"), 0),
		"away_i": team_index(teams, data.get("away"), 1),
		"length_i": length_index if length_index >= 0 else 1,
		"diff_i": clampi(int(data.get("difficulty", defaults.get("difficulty", 1))), 0, 3),
		"roleplay": bool(data.get("roleplay", false)),
		"surface_i": clampi(int(data.get("surface_i", 0)), 0, 2),
	}


static func capture(home: TeamData, away: TeamData, length_i: int, difficulty: int, roleplay: bool, surface_i: int, field: int) -> Dictionary:
	return {"home": team_ref(home), "away": team_ref(away),
		"length": LENGTHS[clampi(length_i, 0, LENGTHS.size() - 1)],
		"difficulty": clampi(difficulty, 0, 3), "roleplay": roleplay,
		"surface_i": clampi(surface_i, 0, 2), "field": C.normalize_field(field)}


static func apply_surface(cfg: Dictionary, field: int, surface_i: int) -> void:
	# Missing key preserves the existing seeded random surface policy.
	cfg.erase("surface_type")
	if field == C.FIELD_STREET and surface_i in [1, 2]:
		cfg["surface_type"] = C.SURFACE_ASPHALT if surface_i == 1 else C.SURFACE_DIRT


static func available_assignments(available: Array, previous: Dictionary, practice: bool) -> Dictionary:
	var result := {}
	for device in available:
		result[device] = clampi(int(previous.get(device, 0)), 0, 1 if practice else 2)
	return result


static func assignment_limit(field: int) -> int:
	# A keeper is AI-controlled; each human needs a free outfield athlete.
	return C.STREET_PLAYERS if field == C.FIELD_STREET else 5


static func assignment_counts(assign: Dictionary) -> Vector2i:
	var counts := Vector2i.ZERO
	for device in assign:
		match int(assign[device]):
			1: counts.x += 1
			2: counts.y += 1
	return counts


static func assignments_fit(assign: Dictionary, field: int, practice: bool) -> bool:
	var counts := assignment_counts(assign)
	var limit := assignment_limit(field)
	return counts.x <= limit and counts.y <= (0 if practice else limit)
