class_name MatchIntroPlan
extends RefCounted
## Presentation-only timing and positions. No simulation ticks or RNG.

const REGULAR_SECONDS := 6.4
const FEATURED_SECONDS := 7.4
const OVERVIEW_SECONDS := 0.80
const READY_SECONDS := 0.55
const ENTRY_CLEARANCE := C.PLAYER_R * 2.0 + 0.16
const ENTRY_START := 0.40
const ENTRY_END_MARGIN := 0.45


static func enabled(sim: MatchSim, settings: Dictionary, config: Dictionary = {}) -> bool:
	return bool(config.get("intro", settings.get("match_intro", true))) and not sim.practice and not sim.humans.is_empty()


static func feature(config: Dictionary) -> String:
	if bool(config.get("career_final", false)):
		return "GRANDE FINAL"
	if bool(config.get("career_rivalry", false)):
		return "DUELO DE RIVAIS"
	if bool(config.get("needs_winner", false)):
		return "MATA-MATA"
	return "PARTIDA"


static func duration(config: Dictionary) -> float:
	return REGULAR_SECONDS if feature(config) == "PARTIDA" else FEATURED_SECONDS


static func shot_team(elapsed: float, seconds: float) -> int:
	if elapsed < OVERVIEW_SECONDS or elapsed >= seconds - READY_SECONDS:
		return -1
	return 0 if elapsed < (seconds - READY_SECONDS + OVERVIEW_SECONDS) * 0.5 else 1


static func ready_stage(elapsed: float, seconds: float) -> bool:
	return elapsed >= seconds - READY_SECONDS


static func loading_title(config: Dictionary) -> String:
	var field := C.normalize_field(int(config.get("field_type", C.FIELD_COURT)))
	var title := str(C.FIELD_NAMES[field]) + " · " + feature(config)
	if bool(config.get("practice", false)):
		title = "Treino · " + str(C.FIELD_NAMES[field])
	return title


static func loading_matchup(config: Dictionary) -> String:
	var teams: Array = config.get("teams", [])
	if teams.size() != 2 or not teams[0] is TeamData or not teams[1] is TeamData:
		return ""
	return (teams[0] as TeamData).name + "  ×  " + (teams[1] as TeamData).name


static func match_rules(sim: MatchSim) -> String:
	var format := "3 × 3 · " + ("Terra" if sim.surface_type == C.SURFACE_DIRT else "Asfalto") if sim.field_type == C.FIELD_STREET else "6 × 6 · Quadra"
	var seconds := maxi(0, roundi(sim.length))
	var time := "%d:%02d" % [seconds / 60, seconds % 60]
	return format + " · " + time + " · " + ("Combate" if sim.street_combat else "Sem combate")


static func role_label(role: String) -> String:
	match role:
		"GK": return "GOL"
		"DEF": return "DEF"
		"MID": return "MEI"
	return "ATA"


# The lineup reflects the actual active roster and formation, not the
# kickoff positions (which temporarily move the kicker to midfield).
# Coordinates are normalized in each team's own attacking direction.
static func lineup(sim: MatchSim, team: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for obj in sim.team_players(team):
		var p := obj as SimPlayer
		var slot: Array = [-1, -0.88, 0.0] if p.is_gk() else sim.formation_slot(p)
		result.append({"index": p.index, "name": p.data.name, "number": p.data.number,
			"role": role_label(p.role), "point": Vector2(float(slot[2]), float(slot[1])),
			"controlled": p.human >= 0, "controller": p.human,
			"rating": p.data.overall(p.role)})
	return result


static func control_label(sim: MatchSim, team: int) -> String:
	var count := 0
	for h in sim.humans:
		if int(h["team"]) == team:
			count += 1
	return "CPU" if count == 0 else ("%d controle%s" % [count, "" if count == 1 else "s"])


# A uniform translation preserves the outfield formation throughout
# the entrance. The keeper may travel less near the goal line.
static func entry_offsets(sim: MatchSim) -> Dictionary:
	var offsets := {}
	for team in 2:
		var direction := sim.attack_dir(team)
		var available := 3.6
		var keeper: SimPlayer = null
		var keeper_offset := 0.0
		for obj in sim.team_players(team):
			var p := obj as SimPlayer
			var amount := entry_offset(p.pos, direction, sim.half_length()).length()
			if p.is_gk():
				keeper = p
				keeper_offset = amount
			else:
				available = minf(available, amount)
		if keeper != null:
			for obj in sim.team_players(team, true):
				var p := obj as SimPlayer
				var lateral := absf(p.pos.y - keeper.pos.y)
				if lateral < ENTRY_CLEARANCE:
					var required := sqrt(maxf(0.0, ENTRY_CLEARANCE * ENTRY_CLEARANCE - lateral * lateral))
					var depth := (p.pos.x - keeper.pos.x) * direction
					available = minf(available, maxf(0.0, depth + keeper_offset - required))
		for obj in sim.team_players(team):
			var p := obj as SimPlayer
			offsets[p.index] = Vector2(-direction * (keeper_offset if p.is_gk() else available), 0.0)
	return offsets


static func covered(staged: bool, frame: int) -> bool:
	# Game dismisses the loading card on the third complete frame.
	return staged and frame < 3


static func entry_offset(final_position: Vector2, attack_direction: float, half_length: float) -> Vector2:
	# Enter from one's own half, using a short common translation instead
	# of inventing a tunnel or moving actors across the opposing lineup.
	var available := half_length - C.PLAYER_R - 0.12 + final_position.x * attack_direction
	return Vector2(-attack_direction * clampf(available, 0.0, 3.6), 0.0)


static func entry_sample(final_position: Vector2, offset: Vector2, elapsed: float, seconds: float) -> Vector3:
	var travel := maxf(0.1, seconds - maxf(ENTRY_END_MARGIN, READY_SECONDS) - ENTRY_START)
	var t := clampf((elapsed - ENTRY_START) / travel, 0.0, 1.0)
	var weight := smoothstep(0.0, 1.0, t)
	var pos := final_position + offset * (1.0 - weight)
	var speed := offset.length() * 6.0 * t * (1.0 - t) / travel
	# x/y are pitch coordinates, z is instantaneous animation speed.
	return Vector3(pos.x, pos.y, speed)
