class_name CareerDrill
extends RefCounted
## Timed, isolated career practice with actual simulation counters.
## A fixed athlete, including the keeper, must perform the challenge.

const DURATION := 90.0
const TITLES := {"sht": "Chutes no alvo", "pas": "Passes certos", "tkl": "Desarmes", "kep": "Defesas do goleiro", "spd": "Movimentação"}
const TARGETS := {"sht": 2, "pas": 4, "tkl": 2, "kep": 1, "spd": 12}
const METRICS := {"sht": "released_on_target", "pas": "completed_passes", "tkl": "tackles"}

var slot := -1
var key := ""
var progress := 0.0
var dive_saves := 0
var actor := -1
var previous_pos := Vector2.ZERO
var previous_value := 0
var playing := false


func configure(sim: MatchSim, options: Dictionary) -> bool:
	slot = int(options.get("slot", -1))
	key = str(options.get("key", ""))
	progress = 0.0
	dive_saves = 0
	return slot >= 0 and slot < 6 and TARGETS.has(key) and (key != "kep" or slot == 0) and not sim.practice and sim.field_type == C.FIELD_COURT and sim.humans.size() == 1 and sim.fixed_drill_controller(sim.humans[0]) and sim.drill_slot == slot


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
	return TARGETS.has(key) and progress >= float(TARGETS[key])


func heading() -> String:
	return "%s · %d/%d" % [str(TITLES.get(key, "")), mini(floori(progress), int(TARGETS.get(key, 0))), int(TARGETS.get(key, 0))]


func instruction() -> String:
	if completed():
		return "Objetivo atingido! Termine o desafio para receber a evolução."
	if key == "kep":
		return "Posicione-se na área. Direção lateral + CHUTE: mergulho. Defenda um chute adversário."
	if slot == 0 and key == "pas":
		return "Ao segurar a bola, escolha a direção e use PASSE ou ALTO para repor."
	return "Cumpra o objetivo controlando o atleta escolhido. Termine a partida."


func result() -> Dictionary:
	return {"slot": slot, "key": key, "progress": progress, "dive_saves": dive_saves, "manual_keeper": slot == 0, "completed": completed()}


static func passed(report: Dictionary) -> bool:
	var k := str(report.get("key", ""))
	var value: Variant = report.get("progress", -1)
	return TARGETS.has(k) and bool(report.get("completed", false)) and (value is int or value is float) and is_finite(float(value)) and float(value) >= float(TARGETS[k]) and (k != "kep" or (int(report.get("slot", -1)) == 0 and bool(report.get("manual_keeper", false))))
