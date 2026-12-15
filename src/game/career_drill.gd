class_name CareerDrill
extends RefCounted
## Timed, isolated career practice with actual simulation counters.
## Goalkeepers remain AI controlled: keeper drills require saves plus manual support.

const DURATION := 90.0
const TITLES := {"sht": "Chutes no alvo", "pas": "Passes certos", "tkl": "Desarmes", "kep": "Defesas coletivas", "spd": "Movimentação"}
const TARGETS := {"sht": 2, "pas": 4, "tkl": 2, "kep": 1, "spd": 12}
const METRICS := {"sht": "released_on_target", "pas": "completed_passes", "tkl": "tackles"}

var slot := -1
var key := ""
var progress := 0.0
var support := 0
var actor := -1
var previous_pos := Vector2.ZERO
var previous_value := 0
var previous_support := 0
var playing := false


func configure(sim: MatchSim, options: Dictionary) -> bool:
	slot = int(options.get("slot", -1))
	key = str(options.get("key", ""))
	progress = 0.0
	support = 0
	return slot >= 0 and slot < 6 and TARGETS.has(key) and not sim.practice and sim.field_type == C.FIELD_COURT and sim.humans.size() == 1 and int(sim.humans[0]["team"]) == 0


func _support_count(sim: MatchSim, i: int) -> int:
	var row: Dictionary = sim.pstats[i]
	return int(row.get("completed_passes", 0)) + int(row.get("tackles", 0)) + int(row.get("released_shots", 0))


func before_tick(sim: MatchSim) -> void:
	playing = sim.phase == C.PH_PLAY
	actor = int(sim.humans[0]["player"])
	if actor < 0 or actor >= 6:
		playing = false
		return
	var p := sim.players[actor] as SimPlayer
	previous_pos = p.pos
	previous_support = _support_count(sim, actor)
	if METRICS.has(key):
		previous_value = int(sim.pstats[actor].get(METRICS[key], 0))


func after_tick(sim: MatchSim) -> void:
	if not playing or actor < 0 or actor >= 6 or completed():
		return
	var p := sim.players[actor] as SimPlayer
	if key == "kep":
		progress = float(sim.pstats[0].get("saves", 0))
		support += maxi(0, _support_count(sim, actor) - previous_support)
		return
	if slot > 0 and actor != slot:
		return
	if key == "spd":
		var distance := p.pos.distance_to(previous_pos)
		if sim.phase == C.PH_PLAY and p.control_move.length() > 0.15 and distance <= 0.5:
			progress += distance
	elif METRICS.has(key):
		progress += maxi(0, int(sim.pstats[actor].get(METRICS[key], 0)) - previous_value)


func completed() -> bool:
	return TARGETS.has(key) and progress >= float(TARGETS[key]) and (key != "kep" or support > 0)


func heading() -> String:
	return "%s · %d/%d" % [str(TITLES.get(key, "")), mini(floori(progress), int(TARGETS.get(key, 0))), int(TARGETS.get(key, 0))]


func instruction() -> String:
	if completed():
		return "Objetivo atingido! Termine o desafio para receber a evolução."
	if key == "kep":
		return "Goleiro da IA: consiga uma defesa e participe de uma jogada. Apoio %d/1." % mini(support, 1)
	if slot == 0:
		return "Treino coletivo: cumpra o objetivo com os atletas de linha."
	return "Cumpra o objetivo controlando o atleta escolhido. Termine a partida."


func result() -> Dictionary:
	return {"slot": slot, "key": key, "progress": progress, "support": support, "completed": completed()}


static func passed(report: Dictionary) -> bool:
	var k := str(report.get("key", ""))
	var value: Variant = report.get("progress", -1)
	var assisted: Variant = report.get("support", 0)
	return TARGETS.has(k) and bool(report.get("completed", false)) and (value is int or value is float) and is_finite(float(value)) and float(value) >= float(TARGETS[k]) and (k != "kep" or ((assisted is int or assisted is float) and float(assisted) >= 1.0))
