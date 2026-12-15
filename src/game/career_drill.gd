class_name CareerDrill
extends RefCounted
## Timed, isolated career practice with actual simulation counters.
## A fixed athlete, including the keeper, must perform the challenge.

const DURATION := 90.0
const TITLES := {"sht": "Chutes no alvo", "pas": "Passes certos", "tkl": "Desarmes", "kep": "Defesas do goleiro", "spd": "Movimentação"}
const TARGETS := {"sht": 2, "pas": 4, "tkl": 2, "kep": 1, "spd": 12}
const METRICS := {"sht": "released_on_target", "pas": "completed_passes", "tkl": "tackles"}
const SERIES_SIZE := 5
const SERIES_READY := 1.4
const SERIES_TIMEOUT := 3.0
const SERIES_REQUIRED := [2, 3, 3, 4]
const SERIES_NAMES := ["Iniciante", "Normal", "Difícil", "Especialista"]

var slot := -1
var key := ""
var progress := 0.0
var dive_saves := 0
var actor := -1
var previous_pos := Vector2.ZERO
var previous_value := 0
var playing := false
var sequence := false
var difficulty := 1
var outcomes: Array[String] = []
var prepared := false
var launched := false
var released := false
var launch_failed := false
var ready_time := 0.0
var shot_time := 0.0


func configure(sim: MatchSim, options: Dictionary) -> bool:
	slot = int(options.get("slot", -1))
	key = str(options.get("key", ""))
	progress = 0.0
	dive_saves = 0
	sequence = false
	outcomes.clear()
	prepared = false
	launched = false
	released = false
	launch_failed = false
	ready_time = 0.0
	shot_time = 0.0
	var valid: bool = slot >= 0 and slot < 6 and TARGETS.has(key) and (key != "kep" or slot == 0) and not sim.practice and sim.field_type == C.FIELD_COURT and sim.humans.size() == 1 and sim.fixed_drill_controller(sim.humans[0]) and sim.drill_slot == slot
	if valid and key == "kep" and bool(options.get("keeper_sequence", false)):
		sequence = true
		difficulty = clampi(int(options.get("difficulty", 1)), 0, 3)
		sim.keeper_shot_drill = true
	return valid


static func required_saves(level: int) -> int:
	return int(SERIES_REQUIRED[clampi(level, 0, 3)])


static func shot_profile(index: int, level: int) -> Dictionary:
	var shot := clampi(index, 0, SERIES_SIZE - 1)
	var diff := clampi(level, 0, 3)
	var side: float = [0.0, -1.0, 1.0, -1.0, 1.0][shot]
	var origin_side: float = [0.0, 1.0, -1.0, -1.0, 1.0][shot]
	var height: float = [0.45, 0.85, 1.30, 1.65, 1.05][shot]
	var distance: float = [11.0, 10.0, 12.0, 10.5, 9.5][shot]
	return {"distance": distance, "origin_z": origin_side * (1.4 + float(diff) * 0.45),
		"target_z": side * (0.75 + float(diff) * 0.34 + float(shot) * 0.06),
		"height": height, "speed": 18.0 + float(diff) * 2.3 + float(shot) * 0.55}


func prepare_tick(sim: MatchSim) -> void:
	if not sequence or outcomes.size() >= SERIES_SIZE or sim.phase == C.PH_FULLTIME:
		return
	var profile := shot_profile(outcomes.size(), difficulty)
	if not prepared:
		if sim.phase != C.PH_PLAY and sim.phase != C.PH_GOAL:
			return
		var origin := sim.own_goal(0) + Vector2(float(profile["distance"]), float(profile["origin_z"]))
		if not sim.prepare_keeper_trial(origin):
			return
		prepared = true
		launched = false
		released = false
		launch_failed = false
		ready_time = SERIES_READY
		shot_time = 0.0
		return
	if launched:
		return
	ready_time = maxf(0.0, ready_time - C.TICK)
	if ready_time <= 0.0:
		launched = sim.launch_keeper_trial(float(profile["target_z"]), float(profile["height"]), float(profile["speed"]))
		launch_failed = not launched


func _resolve_trial(sim: MatchSim, outcome: String) -> void:
	if outcomes.size() >= SERIES_SIZE:
		return
	outcomes.append(outcome)
	if outcome == "save":
		progress += 1.0
	prepared = false
	launched = false
	released = false
	launch_failed = false
	if outcomes.size() == SERIES_SIZE and sim.phase != C.PH_FULLTIME:
		sim.clock = 0.0
		sim._full_time()


func _observe_trial(sim: MatchSim) -> void:
	if outcomes.size() >= SERIES_SIZE:
		return
	# Resolve after tick() so a final fulltime event cannot be cleared.
	if launch_failed:
		_resolve_trial(sim, "miss")
		return
	if not launched:
		return
	shot_time += C.TICK
	for event in sim.events:
		if event.get("type") == "kick" and event.get("kind") == "shot" and int(event.get("by", -1)) == 11:
			released = true
	if not released:
		if shot_time >= SERIES_TIMEOUT:
			_resolve_trial(sim, "miss")
		return
	for event in sim.events:
		if event.get("type") == "save" and int(event.get("by", -1)) == 0 and int(event.get("attacking_team", -1)) == 1:
			if bool(event.get("diving", false)):
				dive_saves += 1
			_resolve_trial(sim, "save")
			return
		if event.get("type") == "goal":
			_resolve_trial(sim, "goal")
			return
		if str(event.get("type", "")) in ["post", "wall", "ball_out"]:
			_resolve_trial(sim, "miss")
			return
	if shot_time >= SERIES_TIMEOUT:
		_resolve_trial(sim, "miss")


func before_tick(sim: MatchSim) -> void:
	playing = sim.phase == C.PH_PLAY
	actor = int(sim.humans[0]["player"])
	if actor < 0 or actor >= 6:
		playing = false
		return
	var p := sim.players[actor] as SimPlayer
	previous_pos = p.pos
	if METRICS.has(key):
		previous_value = int(sim.pstats[actor].get(METRICS[key], 0))


func after_tick(sim: MatchSim) -> void:
	if sequence:
		_observe_trial(sim)
		return
	if not playing or actor < 0 or actor >= 6 or completed():
		return
	var p := sim.players[actor] as SimPlayer
	if actor != slot:
		return
	if key == "kep":
		if not sim.manual_drill_keeper(p):
			return
		for event in sim.events:
			if event.get("type") == "save" and int(event.get("by", -1)) == actor and int(event.get("attacking_team", -1)) == 1:
				progress += 1.0
				if bool(event.get("diving", false)):
					dive_saves += 1
		return
	if key == "spd":
		var distance := p.pos.distance_to(previous_pos)
		if sim.phase == C.PH_PLAY and p.control_move.length() > 0.15 and distance <= 0.5:
			progress += distance
	elif METRICS.has(key):
		progress += maxi(0, int(sim.pstats[actor].get(METRICS[key], 0)) - previous_value)


func completed() -> bool:
	if sequence:
		return outcomes.size() == SERIES_SIZE and progress >= required_saves(difficulty)
	return TARGETS.has(key) and progress >= float(TARGETS[key])


func heading() -> String:
	if sequence:
		return "DEFESAS %d/%d · CHUTE %d/%d · %s" % [int(progress), required_saves(difficulty), mini(outcomes.size() + 1, SERIES_SIZE), SERIES_SIZE, SERIES_NAMES[difficulty]]
	return "%s · %d/%d" % [str(TITLES.get(key, "")), mini(floori(progress), int(TARGETS.get(key, 0))), int(TARGETS.get(key, 0))]


func outcome_text() -> String:
	var marks: Array[String] = []
	for i in SERIES_SIZE:
		if i >= outcomes.size():
			marks.append("—")
		else:
			marks.append(str({"save": "D", "goal": "G", "miss": "F"}.get(outcomes[i], "?")))
	return "Tentativas: " + " · ".join(marks) + "  (D defesa / G gol / F falha)"


func instruction(sim: MatchSim = null) -> String:
	if sequence:
		var cue := "Prepare-se · %.1f s" % ready_time
		if launched:
			cue = "DEFENDA!" if released else "Preparando o chute…"
		if sim != null and sim.keeper(0).state == C.ST_RECOVER:
			cue += " · Recuperando"
		elif sim != null and sim.keeper(0).state == C.ST_DIVE:
			cue += " · Mergulho"
		return cue + " | Direção lateral + CHUTE\n" + outcome_text()
	if completed():
		return "Objetivo atingido! Termine o desafio para receber a evolução."
	if key == "kep":
		return "Posicione-se na área. Direção lateral + CHUTE: mergulho. Defenda um chute adversário."
	if slot == 0 and key == "pas":
		return "Ao segurar a bola, escolha a direção e use PASSE ou ALTO para repor."
	return "Cumpra o objetivo controlando o atleta escolhido. Termine a partida."


func summary_text() -> String:
	if not sequence:
		return ""
	return ("Treino de goleiro: %d/%d defesas · %d necessárias · %d mergulhos com defesa." % [int(progress), SERIES_SIZE, required_saves(difficulty), dive_saves]) + "\n" + outcome_text()


func result() -> Dictionary:
	var report := {"slot": slot, "key": key, "progress": progress, "dive_saves": dive_saves, "manual_keeper": slot == 0, "completed": completed()}
	if sequence:
		report["sequence"] = true
		report["difficulty"] = difficulty
		report["outcomes"] = outcomes.duplicate()
	return report


static func passed(report: Dictionary) -> bool:
	var k := str(report.get("key", ""))
	var value: Variant = report.get("progress", -1)
	if bool(report.get("sequence", false)):
		var rows: Variant = report.get("outcomes", [])
		var level: Variant = report.get("difficulty", -1)
		if k != "kep" or int(report.get("slot", -1)) != 0 or not bool(report.get("manual_keeper", false)) or not rows is Array or rows.size() != SERIES_SIZE:
			return false
		if not (level is int or level is float) or not is_finite(float(level)) or float(level) < 0.0 or float(level) > 3.0 or floorf(float(level)) != float(level):
			return false
		var saves := 0
		for row in rows:
			if row not in ["save", "goal", "miss"]:
				return false
			if row == "save":
				saves += 1
		return bool(report.get("completed", false)) and (value is int or value is float) and float(value) == float(saves) and saves >= required_saves(int(level))
	return TARGETS.has(k) and bool(report.get("completed", false)) and (value is int or value is float) and is_finite(float(value)) and float(value) >= float(TARGETS[k]) and (k != "kep" or (int(report.get("slot", -1)) == 0 and bool(report.get("manual_keeper", false))))
