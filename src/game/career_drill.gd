class_name CareerDrill
extends RefCounted
## Timed, isolated career practice with actual simulation counters.
## A fixed athlete, including the keeper, must perform the challenge.

const DURATION := 90.0
const TITLES := {"sht": "Chutes no alvo", "pas": "Passes certos", "tkl": "Desarmes", "kep": "Defesas do goleiro", "spd": "Circuito de agilidade"}
const TARGETS := {"sht": 2, "pas": 4, "tkl": 2, "kep": 1, "spd": 12}
const METRICS := {"sht": "released_on_target", "pas": "completed_passes", "tkl": "tackles"}
const SERIES_SIZE := 5
const SERIES_READY := 1.4
const SERIES_TIMEOUT := 3.0
const SERIES_REQUIRED := [2, 3, 3, 4]
const SERIES_NAMES := ["Iniciante", "Normal", "Difícil", "Especialista"]
const FINISH_REQUIRED := [2, 2, 3, 3]
const FINISH_AIM_TIME := 10.0
const FINISH_FLIGHT_TIME := 4.0
const PASS_REQUIRED := [2, 3, 3, 4]
const PASS_AIM_TIME := 10.0
const PASS_FLIGHT_TIME := 4.0
const DEFENSE_REQUIRED := [2, 3, 3, 4]
const DEFENSE_TIME := 8.0
const DEFENSE_ESCAPE_X := -13.0
const AGILITY_GATES := 5
const AGILITY_CONE_R := 0.28
const AGILITY_PENALTY_TICKS := 90
const AGILITY_FIELD_TIME := [18, 15, 13, 11]
const AGILITY_KEEPER_TIME := [14, 12, 10, 9]
const AGILITY_RADIUS := [1.1, 0.95, 0.8, 0.7]

var slot := -1
var key := ""
var progress := 0.0
var dive_saves := 0
var actor := -1
var previous_pos := Vector2.ZERO
var previous_value := 0
var playing := false
var sequence := false
var precision := false
var agility := false
var agility_ticks := 0
var agility_contacts: Array[int] = []
var agility_done := false
var agility_reason := ""
var defending := false
var defense_pass_touch := -1
var passing := false
var pass_baseline := 0
var precision_errors: Array[float] = []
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
	precision = false
	agility = false
	agility_ticks = 0
	agility_contacts.clear()
	agility_done = false
	agility_reason = ""
	defending = false
	defense_pass_touch = -1
	passing = false
	pass_baseline = 0
	precision_errors.clear()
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
	if valid and key == "sht" and slot > 0 and bool(options.get("finishing_sequence", false)):
		precision = true
		difficulty = clampi(int(options.get("difficulty", 1)), 0, 3)
		sim.finishing_drill = true
	if valid and key == "pas" and bool(options.get("passing_sequence", false)):
		passing = true
		difficulty = clampi(int(options.get("difficulty", 1)), 0, 3)
		sim.passing_drill = true
	if valid and key == "tkl" and slot > 0 and bool(options.get("defense_sequence", false)):
		defending = true
		difficulty = clampi(int(options.get("difficulty", 1)), 0, 3)
		sim.defense_drill = true
		sim.fouls_on = true
	if valid and key == "spd" and bool(options.get("agility_course", false)):
		agility = true
		difficulty = clampi(int(options.get("difficulty", 1)), 0, 3)
		sim.agility_drill = true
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


static func finishing_profile(index: int, level: int) -> Dictionary:
	var i := clampi(index, 0, SERIES_SIZE - 1)
	var diff := clampi(level, 0, 3)
	return {"distance": [8.0, 10.0, 12.0, 14.0, 16.0][i], "origin_z": [0.0, -1.5, 1.5, -2.5, 2.5][i],
		"target_z": [-1.35, 0.0, 1.35, -1.35, 1.35][i], "half_width": [0.9, 0.75, 0.65, 0.55][diff]}


static func finishing_hit(position: Vector3, profile: Dictionary) -> bool:
	return position.is_finite() and position.y >= 0.0 and position.y <= C.GOAL_H and absf(position.z - float(profile["target_z"])) <= float(profile["half_width"])


func _prepare_finishing(sim: MatchSim) -> void:
	if outcomes.size() >= SERIES_SIZE or sim.phase == C.PH_FULLTIME or prepared:
		return
	if sim.phase not in [C.PH_PLAY, C.PH_GOAL]:
		return
	var profile := finishing_profile(outcomes.size(), difficulty)
	var origin := sim.goal_pos(0) + Vector2(-float(profile["distance"]), float(profile["origin_z"]))
	if sim.prepare_finishing_trial(origin):
		prepared = true
		released = false
		ready_time = FINISH_AIM_TIME
		shot_time = 0.0


func _observe_finishing(sim: MatchSim) -> void:
	if not prepared or outcomes.size() >= SERIES_SIZE:
		return
	var profile := finishing_profile(outcomes.size(), difficulty)
	for event in sim.events:
		if event.get("type") == "kick" and event.get("kind") == "shot" and int(event.get("by", -1)) == slot:
			released = true
	if not released:
		ready_time = maxf(0.0, ready_time - C.TICK)
		if ready_time <= 0.0:
			_resolve_trial(sim, "miss")
		return
	shot_time += C.TICK
	# Prefer the confirmed goal over secondary collisions in the same tick.
	for event in sim.events:
		if event.get("type") == "goal" and int(event.get("team", -1)) == 0 and int(event.get("scorer", -1)) == slot and not bool(event.get("own", false)):
			var point: Vector3 = event.get("position", Vector3.INF)
			if point.is_finite():
				precision_errors.append(absf(point.z - float(profile["target_z"])))
			_resolve_trial(sim, "hit" if finishing_hit(point, profile) else "goal")
			return
	for event in sim.events:
		if str(event.get("type", "")) in ["post", "wall", "ball_out"]:
			_resolve_trial(sim, "miss")
			return
	if shot_time >= FINISH_FLIGHT_TIME or sim.ball.owner >= 0:
		_resolve_trial(sim, "miss")


static func passing_profile(index: int) -> Dictionary:
	var i := clampi(index, 0, SERIES_SIZE - 1)
	return {"distance": [5.0, 7.0, 9.0, 11.0, 13.0][i], "side": [-1.0, 1.0, -1.0, 1.0, -1.0][i]}


func _prepare_passing(sim: MatchSim) -> void:
	if prepared or outcomes.size() >= SERIES_SIZE or sim.phase not in [C.PH_PLAY, C.PH_GOAL]:
		return
	var profile := passing_profile(outcomes.size())
	if sim.prepare_passing_trial(float(profile["distance"]), float(profile["side"]), difficulty):
		prepared = true
		released = false
		ready_time = PASS_AIM_TIME
		shot_time = 0.0
		pass_baseline = int(sim.pstats[slot]["completed_passes"])


func _observe_passing(sim: MatchSim) -> void:
	if not prepared or outcomes.size() >= SERIES_SIZE:
		return
	for event in sim.events:
		if event.get("type") == "kick" and event.get("kind") in ["pass", "lob"] and int(event.get("by", -1)) == slot:
			released = true
	if not released:
		ready_time = maxf(0.0, ready_time - C.TICK)
		if ready_time <= 0.0:
			_resolve_trial(sim, "miss")
		return
	shot_time += C.TICK
	if sim.ball.owner >= 0:
		var owner := sim.ball.owner
		var verified := int(sim.pstats[slot]["completed_passes"]) > pass_baseline
		if owner == sim.passing_receiver and verified:
			_resolve_trial(sim, "hit")
		elif owner == sim.passing_decoy and verified:
			_resolve_trial(sim, "wrong")
		elif owner >= 6:
			_resolve_trial(sim, "intercept")
		else:
			_resolve_trial(sim, "miss")
		return
	for event in sim.events:
		if str(event.get("type", "")) in ["wall", "post", "ball_out", "goal", "deflect"]:
			_resolve_trial(sim, "miss")
			return
	if shot_time >= PASS_FLIGHT_TIME:
		_resolve_trial(sim, "miss")


static func defense_profile(index: int) -> Dictionary:
	var i := clampi(index, 0, SERIES_SIZE - 1)
	return {"pass": i == 1 or i == 3, "side": [1.0, -1.0, -1.0, 1.0, 1.0][i]}


func _prepare_defense(sim: MatchSim) -> void:
	if prepared or outcomes.size() >= SERIES_SIZE or sim.phase in [C.PH_KICKOFF, C.PH_FULLTIME]:
		return
	var profile := defense_profile(outcomes.size())
	if sim.prepare_defense_trial(bool(profile["pass"]), float(profile["side"]), difficulty):
		prepared = true
		ready_time = DEFENSE_TIME
		defense_pass_touch = -1
		released = false


func _observe_defense(sim: MatchSim) -> void:
	if not prepared or outcomes.size() >= SERIES_SIZE:
		return
	# Body-first contact never earns a point, even if possession changes.
	for event in sim.events:
		if int(event.get("by", -1)) == slot and event.get("type") in ["foul", "trip"]:
			_resolve_trial(sim, "foul")
			return
	for event in sim.events:
		if event.get("type") == "tackle" and int(event.get("by", -1)) == slot and bool(event.get("won_ball", false)):
			_resolve_trial(sim, "tackle")
			return
		if sim.defense_pass_trial and event.get("type") == "kick" and event.get("kind") == "pass" and int(event.get("by", -1)) == sim.defense_carrier:
			defense_pass_touch = int(event.get("touch_id", -1))
			released = defense_pass_touch >= 0
	if released:
		for event in sim.events:
			if event.get("type") == "receive" and int(event.get("by", -1)) == slot and sim.ball.owner == slot and sim.touch_id == defense_pass_touch:
				_resolve_trial(sim, "intercept")
				return
		if sim.ball.owner >= 0:
			_resolve_trial(sim, "escaped" if sim.ball.owner >= 6 else "miss")
			return
		for event in sim.events:
			if str(event.get("type", "")) in ["deflect", "wall", "post", "ball_out", "goal"]:
				_resolve_trial(sim, "miss")
				return
	elif sim.ball.owner == sim.defense_carrier and (sim.players[sim.defense_carrier] as SimPlayer).pos.x <= DEFENSE_ESCAPE_X:
		_resolve_trial(sim, "escaped")
		return
	ready_time = maxf(0.0, ready_time - C.TICK)
	if ready_time <= 0.0:
		_resolve_trial(sim, "miss")


static func agility_start(keeper: bool) -> Vector2:
	return Vector2(-C.HX + 1.2, 0.0) if keeper else Vector2(-12.0, 0.0)


static func agility_gates(keeper: bool) -> PackedVector2Array:
	if keeper:
		return PackedVector2Array([Vector2(-C.HX + 2.0, 3.0), Vector2(-C.HX + 4.5, 3.0), Vector2(-C.HX + 5.0, -3.0), Vector2(-C.HX + 2.0, -3.0), Vector2(-C.HX + 1.6, 0.0)])
	return PackedVector2Array([Vector2(-8.0, 2.8), Vector2(-4.0, -2.8), Vector2(0.0, 2.8), Vector2(4.0, -2.8), Vector2(8.0, 0.0)])


static func agility_cones(keeper: bool) -> PackedVector2Array:
	if keeper:
		return PackedVector2Array([Vector2(-C.HX + 3.4, -1.4), Vector2(-C.HX + 3.4, 0.0), Vector2(-C.HX + 3.4, 1.4)])
	return PackedVector2Array([Vector2(-8.0, 0.0), Vector2(-4.0, 0.0), Vector2(0.0, 0.0), Vector2(4.0, 0.0)])


static func agility_limit_ticks(level: int, keeper: bool) -> int:
	var seconds: int = (AGILITY_KEEPER_TIME if keeper else AGILITY_FIELD_TIME)[clampi(level, 0, 3)]
	return roundi(float(seconds) / C.TICK)


static func agility_radius(level: int) -> float:
	return float(AGILITY_RADIUS[clampi(level, 0, 3)])


func agility_total_ticks() -> int:
	return agility_ticks + agility_contacts.size() * AGILITY_PENALTY_TICKS


func _prepare_agility(sim: MatchSim) -> void:
	if prepared or agility_done or sim.phase != C.PH_PLAY:
		return
	if sim.prepare_agility_trial(agility_start(slot == 0), slot > 0):
		prepared = true


func _finish_agility(sim: MatchSim, reason: String) -> void:
	if agility_done:
		return
	agility_done = true
	agility_reason = reason
	prepared = false
	if sim.phase != C.PH_FULLTIME:
		sim.clock = 0.0
		sim._full_time()


func _observe_agility(sim: MatchSim) -> void:
	if not prepared or agility_done:
		return
	agility_ticks += 1
	if slot > 0 and sim.ball.owner != slot:
		_finish_agility(sim, "lost")
		return
	var p := sim.players[slot] as SimPlayer
	if playing and actor == slot and p.state == C.ST_RUN and p.control_move.length() > 0.15 and p.pos.distance_to(previous_pos) <= 0.5:
		var cones := agility_cones(slot == 0)
		for i in cones.size():
			if p.pos.distance_to(cones[i]) <= C.PLAYER_R + AGILITY_CONE_R and not agility_contacts.has(i):
				agility_contacts.append(i)
		var gates := agility_gates(slot == 0)
		var next := int(progress)
		# Only the current checkpoint may advance; no credit for a
		# later checkpoint, passive sliding, or a discontinuous teleport.
		if next < gates.size() and p.pos.distance_to(gates[next]) <= agility_radius(difficulty):
			progress += 1.0
	if progress >= AGILITY_GATES and agility_total_ticks() <= agility_limit_ticks(difficulty, slot == 0):
		_finish_agility(sim, "complete")
	elif agility_total_ticks() >= agility_limit_ticks(difficulty, slot == 0):
		_finish_agility(sim, "timeout")


func prepare_tick(sim: MatchSim) -> void:
	if agility:
		_prepare_agility(sim)
		return
	if defending:
		_prepare_defense(sim)
		return
	if passing:
		_prepare_passing(sim)
		return
	if precision:
		_prepare_finishing(sim)
		return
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
	if outcome in ["save", "hit"] or (defending and outcome in ["tackle", "intercept"]):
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
	if agility:
		_observe_agility(sim)
		return
	if defending:
		_observe_defense(sim)
		return
	if passing:
		_observe_passing(sim)
		return
	if precision:
		_observe_finishing(sim)
		return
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
	if agility:
		return agility_done and agility_reason == "complete" and int(progress) == AGILITY_GATES and agility_total_ticks() <= agility_limit_ticks(difficulty, slot == 0)
	if defending:
		return outcomes.size() == SERIES_SIZE and progress >= int(DEFENSE_REQUIRED[difficulty])
	if passing:
		return outcomes.size() == SERIES_SIZE and progress >= int(PASS_REQUIRED[difficulty])
	if precision:
		return outcomes.size() == SERIES_SIZE and progress >= int(FINISH_REQUIRED[difficulty])
	if sequence:
		return outcomes.size() == SERIES_SIZE and progress >= required_saves(difficulty)
	return TARGETS.has(key) and progress >= float(TARGETS[key])


func heading() -> String:
	if agility:
		var remaining := maxi(0, agility_limit_ticks(difficulty, slot == 0) - agility_total_ticks())
		return "AGILIDADE %d/%d · %.1f s · %s" % [int(progress), AGILITY_GATES, float(remaining) * C.TICK, SERIES_NAMES[difficulty]]
	if defending:
		return "DEFESA %d/%d · TENTATIVA %d/%d · %s" % [int(progress), int(DEFENSE_REQUIRED[difficulty]), mini(outcomes.size() + 1, SERIES_SIZE), SERIES_SIZE, SERIES_NAMES[difficulty]]
	if passing:
		return "PASSES %d/%d · TENTATIVA %d/%d · %s" % [int(progress), int(PASS_REQUIRED[difficulty]), mini(outcomes.size() + 1, SERIES_SIZE), SERIES_SIZE, SERIES_NAMES[difficulty]]
	if precision:
		return "ALVOS %d/%d · CHUTE %d/%d · %s" % [int(progress), int(FINISH_REQUIRED[difficulty]), mini(outcomes.size() + 1, SERIES_SIZE), SERIES_SIZE, SERIES_NAMES[difficulty]]
	if sequence:
		return "DEFESAS %d/%d · CHUTE %d/%d · %s" % [int(progress), required_saves(difficulty), mini(outcomes.size() + 1, SERIES_SIZE), SERIES_SIZE, SERIES_NAMES[difficulty]]
	return "%s · %d/%d" % [str(TITLES.get(key, "")), mini(floori(progress), int(TARGETS.get(key, 0))), int(TARGETS.get(key, 0))]


func outcome_text() -> String:
	var marks: Array[String] = []
	for i in SERIES_SIZE:
		if i >= outcomes.size():
			marks.append("—")
		else:
			marks.append(str({"save": "D", "hit": "A", "goal": "G", "miss": "F", "wrong": "T", "intercept": "I", "tackle": "D", "foul": "X", "escaped": "E"}.get(outcomes[i], "?")))
	if defending:
		return "Tentativas: " + " · ".join(marks) + " (D desarme / I interceptação / X falta / E fuga / F falha)"
	if passing:
		return "Tentativas: " + " · ".join(marks) + " (A certo / T outro atleta / I interceptado / F falha)"
	return "Tentativas: " + " · ".join(marks) + (" (A alvo / G gol / F falha)" if precision else " (D defesa / G gol / F falha)")


func instruction(sim: MatchSim = null) -> String:
	if agility:
		var cue := "Movimente o goleiro dentro da área" if slot == 0 else "Conduza a bola pelo circuito"
		return "%s | Passe pelo próximo círculo amarelo.\nCones tocados: %d · +%.1f s de penalidade" % [cue, agility_contacts.size(), float(agility_contacts.size() * AGILITY_PENALTY_TICKS) * C.TICK]
	if defending:
		var pass_trial := bool(defense_profile(outcomes.size())["pass"])
		var cue := "Antecipe o passe" if pass_trial else "Feche o caminho do atacante"
		if released:
			cue = "Intercepte e domine a bola"
		return "%s · %.1f s | Direcional · CHUTE: carrinho\n%s" % [cue, ready_time, outcome_text()]
	if passing:
		var profile := passing_profile(outcomes.size())
		var cue := "Mire no atleta amarelo · %.0f m · %.1f s" % [float(profile["distance"]), ready_time]
		if released:
			cue = "Acompanhe a recepção"
		elif sim != null and sim.passing_choice >= 0:
			cue = ("Alvo selecionado" if sim.passing_choice == sim.passing_receiver else "Outro atleta selecionado") + " · %.1f s" % ready_time
		return cue + " | Direcional · PASSE / ALTO\n" + outcome_text()
	if precision:
		var profile := finishing_profile(outcomes.size(), difficulty)
		var cue := "Mire na faixa · %.0f m · %.1f s" % [float(profile["distance"]), ready_time]
		if released:
			cue = "Acompanhe a finalização"
		return cue + " | Direcional: mira · Segure e solte CHUTE\n" + outcome_text()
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
	if agility:
		var reason := str({"complete": "Concluído", "timeout": "Tempo esgotado", "lost": "Posse perdida"}.get(agility_reason, "Incompleto"))
		return ("%s · %d/%d pontos de passagem\nTempo: %.2f s + %.1f s de penalidade = %.2f s (limite %.0f s)" % [reason, int(progress), AGILITY_GATES, float(agility_ticks) * C.TICK, float(agility_contacts.size() * AGILITY_PENALTY_TICKS) * C.TICK, float(agility_total_ticks()) * C.TICK, float(agility_limit_ticks(difficulty, slot == 0)) * C.TICK])
	if defending:
		return ("Defesa: %d/%d acertos · %d desarmes · %d interceptações · %d faltas · %d fugas" % [int(progress), SERIES_SIZE, outcomes.count("tackle"), outcomes.count("intercept"), outcomes.count("foul"), outcomes.count("escaped")]) + "\n" + outcome_text()
	if passing:
		return ("Passes: %d/%d corretos · %d necessários · %d interceptados · %d no atleta errado" % [int(progress), SERIES_SIZE, int(PASS_REQUIRED[difficulty]), outcomes.count("intercept"), outcomes.count("wrong")]) + "\n" + outcome_text()
	if precision:
		var total := 0.0
		for error in precision_errors:
			total += error
		var error_text := "—" if precision_errors.is_empty() else "%.2f m" % (total / float(precision_errors.size()))
		return ("Finalização: %d/%d alvos · %d necessários · erro lateral médio nos gols: %s" % [int(progress), SERIES_SIZE, int(FINISH_REQUIRED[difficulty]), error_text]) + "\n" + outcome_text()
	if not sequence:
		return ""
	return ("Treino de goleiro: %d/%d defesas · %d necessárias · %d mergulhos com defesa." % [int(progress), SERIES_SIZE, required_saves(difficulty), dive_saves]) + "\n" + outcome_text()


func result() -> Dictionary:
	var report := {"slot": slot, "key": key, "progress": progress, "dive_saves": dive_saves, "manual_keeper": slot == 0, "completed": completed()}
	if agility:
		report["agility"] = true
		report["difficulty"] = difficulty
		report["elapsed_ticks"] = agility_ticks
		report["cone_contacts"] = agility_contacts.size()
		report["reason"] = agility_reason
	if defending:
		report["defending"] = true
		report["difficulty"] = difficulty
		report["outcomes"] = outcomes.duplicate()
	if passing:
		report["passing"] = true
		report["difficulty"] = difficulty
		report["outcomes"] = outcomes.duplicate()
	if precision:
		report["precision"] = true
		report["difficulty"] = difficulty
		report["outcomes"] = outcomes.duplicate()
	if sequence:
		report["sequence"] = true
		report["difficulty"] = difficulty
		report["outcomes"] = outcomes.duplicate()
	return report


static func passed(report: Dictionary) -> bool:
	var k := str(report.get("key", ""))
	var value: Variant = report.get("progress", -1)
	if bool(report.get("agility", false)):
		var slot_id := int(report.get("slot", -1))
		var level: Variant = report.get("difficulty", -1)
		var elapsed: Variant = report.get("elapsed_ticks", -1)
		var contacts: Variant = report.get("cone_contacts", -1)
		if k != "spd" or slot_id < 0 or slot_id > 5 or report.get("reason") != "complete" or not bool(report.get("completed", false)):
			return false
		for number in [level, elapsed, contacts, value]:
			if not (number is int or number is float) or not is_finite(float(number)) or float(number) < 0.0 or float(number) != floorf(float(number)):
				return false
		if float(level) > 3.0 or float(elapsed) < 1.0 or float(elapsed) > float(agility_limit_ticks(int(level), slot_id == 0)) or float(contacts) > float(agility_cones(slot_id == 0).size()) or float(value) != float(AGILITY_GATES):
			return false
		return int(elapsed) + int(contacts) * AGILITY_PENALTY_TICKS <= agility_limit_ticks(int(level), slot_id == 0)
	if bool(report.get("defending", false)):
		var rows: Variant = report.get("outcomes", [])
		var level: Variant = report.get("difficulty", -1)
		var slot_id := int(report.get("slot", -1))
		if k != "tkl" or slot_id < 1 or slot_id > 5 or not rows is Array or rows.size() != SERIES_SIZE:
			return false
		if not (level is int or level is float) or not is_finite(float(level)) or float(level) < 0.0 or float(level) > 3.0 or floorf(float(level)) != float(level):
			return false
		var hits := 0
		for i in rows.size():
			var row: Variant = rows[i]
			if row not in ["tackle", "intercept", "foul", "escaped", "miss"]:
				return false
			if row == "intercept" and not bool(defense_profile(i)["pass"]):
				return false
			if row in ["tackle", "intercept"]:
				hits += 1
		return bool(report.get("completed", false)) and (value is int or value is float) and float(value) == float(hits) and hits >= int(DEFENSE_REQUIRED[int(level)])
	if bool(report.get("passing", false)):
		var rows: Variant = report.get("outcomes", [])
		var level: Variant = report.get("difficulty", -1)
		var slot_id := int(report.get("slot", -1))
		if k != "pas" or slot_id < 0 or slot_id > 5 or not rows is Array or rows.size() != SERIES_SIZE:
			return false
		if not (level is int or level is float) or not is_finite(float(level)) or float(level) < 0.0 or float(level) > 3.0 or floorf(float(level)) != float(level):
			return false
		var hits := 0
		for row in rows:
			if row not in ["hit", "wrong", "intercept", "miss"]:
				return false
			if row == "hit":
				hits += 1
		return bool(report.get("completed", false)) and (value is int or value is float) and float(value) == float(hits) and hits >= int(PASS_REQUIRED[int(level)])
	if bool(report.get("precision", false)):
		var rows: Variant = report.get("outcomes", [])
		var level: Variant = report.get("difficulty", -1)
		var slot_id := int(report.get("slot", -1))
		if k != "sht" or slot_id < 1 or slot_id > 5 or not rows is Array or rows.size() != SERIES_SIZE:
			return false
		if not (level is int or level is float) or not is_finite(float(level)) or float(level) < 0.0 or float(level) > 3.0 or floorf(float(level)) != float(level):
			return false
		var hits := 0
		for row in rows:
			if row not in ["hit", "goal", "miss"]:
				return false
			if row == "hit":
				hits += 1
		return bool(report.get("completed", false)) and (value is int or value is float) and float(value) == float(hits) and hits >= int(FINISH_REQUIRED[int(level)])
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
