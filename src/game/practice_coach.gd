class_name PracticeCoach
extends RefCounted
## Optional local single-player guided practice. Observe the real simulation,
## never award progress for a raw button edge or change player attributes.

const MOVEMENT_METRES := 3.0
const GUARD_SECONDS := 0.65
const SUCCESS_SECONDS := 1.15
const COMPLETE_SECONDS := 5.0
const COURSE_REVISION := 2
const FOOTBALL_STEPS := ["move", "pass", "lob", "shoot", "switch", "flick"]
const COMBAT_STEPS := ["skill", "block", "power"]
const TITLES := {"move": "Movimentação", "pass": "Passe rasteiro",
	"lob": "Passe alto", "shoot": "Finalização", "switch": "Troca de atleta", "flick": "Elevação da bola", "skill": "Finta",
	"block": "Guarda defensiva", "power": "Poder especial"}
const TOUCH_NAMES := {"move": "Direcional", "pass": "PASSE", "lob": "ALTO",
	"shoot": "CHUTE", "switch": "TROCA", "flick": "VOLEIO", "skill": "FINTA", "block": "DEFESA", "power": "PODER"}
const KB1_NAMES := {"move": "WASD", "pass": "E ou J", "lob": "X ou L",
	"shoot": "Espaço ou K", "switch": "Q ou U", "flick": "V ou I", "skill": "Shift", "block": "G", "power": "R"}
const KB2_NAMES := {"move": "Setas", "pass": "Num 1 ou vírgula", "lob": "Num 3 ou /",
	"shoot": "Num 2 ou ponto", "switch": "Num 0 ou apóstrofo", "flick": "Num 5 ou ;", "skill": "Num 8", "block": "Num 6", "power": "Num 7"}
const MOUSE_NAMES := {"move": "Mouse", "pass": "Botão esquerdo", "lob": "Botão do meio",
	"shoot": "Botão direito", "switch": "Tab ou botão lateral 2", "flick": "Shift ou botão lateral 1", "skill": "E", "block": "G", "power": "R"}

var steps: Array[String] = []
var step_index := 0
var human_id := -1
var movement := 0.0
var guarding := 0.0
var success_time := 0.0
var completion_time := 0.0
var reset_requested := false
var _actor := -1
var _previous_pos := Vector2.ZERO
var _move := Vector2.ZERO
var _guard := false
var _was_playing := false


static func lesson_count(combat: bool = true) -> int:
	return FOOTBALL_STEPS.size() + (COMBAT_STEPS.size() if combat else 0)


static func progress_key(field: int) -> String:
	return "street" if field == C.FIELD_STREET else "court"


static func course_completed(settings: Dictionary, field: int) -> bool:
	var progress: Variant = settings.get("training_progress", {})
	if not progress is Dictionary:
		return false
	var revision: Variant = progress.get(progress_key(field), 0)
	return (revision is int or revision is float) and float(revision) >= COURSE_REVISION


static func mark_course_completed(settings: Dictionary, field: int) -> bool:
	if course_completed(settings, field):
		return false
	var stored: Variant = settings.get("training_progress", {})
	var progress: Dictionary = stored.duplicate(true) if stored is Dictionary else {}
	progress[progress_key(field)] = COURSE_REVISION
	settings["training_progress"] = progress
	return true


func configure(sim: MatchSim) -> bool:
	steps.clear()
	step_index = 0
	human_id = -1
	success_time = 0.0
	completion_time = 0.0
	reset_requested = false
	_reset_measurements()
	if not sim.practice or sim.humans.size() != 1 or int(sim.humans[0]["team"]) != 0:
		return false
	human_id = int(sim.humans[0]["id"])
	for step in FOOTBALL_STEPS:
		steps.append(step)
	if sim.street_combat:
		for step in COMBAT_STEPS:
			steps.append(step)
	return true


func current() -> String:
	return steps[step_index] if step_index < steps.size() else ""


func completed() -> bool:
	return not steps.is_empty() and step_index >= steps.size()


func active_player(sim: MatchSim) -> int:
	for human in sim.humans:
		if int(human["id"]) == human_id:
			var index := int(human["player"])
			if index >= 0 and index < sim.players.size():
				var p := sim.players[index] as SimPlayer
				if p.active and p.human == human_id and p.team == 0:
					return index
	return -1


func _reset_measurements() -> void:
	movement = 0.0
	guarding = 0.0
	_actor = -1
	_was_playing = false


func request_ball_reset() -> void:
	if not steps.is_empty():
		reset_requested = true
		success_time = 0.0
		_reset_measurements()


func take_reset_request() -> bool:
	var requested := reset_requested
	reset_requested = false
	return requested


func before_tick(sim: MatchSim, inputs: Dictionary) -> void:
	_was_playing = sim.phase == C.PH_PLAY
	_actor = active_player(sim)
	_move = Vector2.ZERO
	_guard = false
	if _actor < 0 or not _was_playing:
		return
	var p := sim.players[_actor] as SimPlayer
	_previous_pos = p.pos
	var frame := inputs.get(human_id) as InputFrame
	if frame != null and p.can_act():
		_move = frame.move.limit_length(1.0)
		_guard = frame.block_held


func _advance() -> void:
	step_index += 1
	_reset_measurements()
	if completed():
		completion_time = COMPLETE_SECONDS
	else:
		success_time = SUCCESS_SECONDS


func after_tick(sim: MatchSim, dt: float = C.TICK) -> void:
	if steps.is_empty():
		return
	if completed():
		completion_time = maxf(0.0, completion_time - dt)
		return
	if success_time > 0.0:
		success_time = maxf(0.0, success_time - dt)
		if success_time <= 0.0:
			request_ball_reset()
		return
	# Goal, kickoff, set pieces, pauses and replay cannot contribute progress.
	# A valid event released during PLAY may itself cause a phase transition.
	if not _was_playing or _actor < 0:
		guarding = 0.0
		return
	var step := current()
	var player := sim.players[_actor] as SimPlayer
	if step == "move":
		if sim.phase == C.PH_PLAY and active_player(sim) == _actor and _move.length() > 0.15:
			var displacement := player.pos - _previous_pos
			# Count displacement in the intended direction, not collisions or
			# teleports. At 60 Hz a legitimate athlete moves far less than .5m.
			if displacement.length() <= 0.5:
				movement += maxf(0.0, displacement.dot(_move.normalized()))
			if movement >= MOVEMENT_METRES:
				_advance()
		return
	if step == "block":
		if sim.phase == C.PH_PLAY and active_player(sim) == _actor and _guard and player.blocking and player.can_act():
			guarding += maxf(dt, 0.0)
			if guarding >= GUARD_SECONDS:
				_advance()
		else:
			guarding = 0.0
		return
	for event in sim.events:
		# Switching has a controller ID and two player indices, not a
		# "by" athlete. Only an intentional manual transfer counts.
		if step == "switch":
			if event.get("type") == "switch" and int(event.get("human", -1)) == human_id and int(event.get("from", -1)) == _actor and int(event.get("to", -1)) == active_player(sim) and int(event.get("to", -1)) != _actor and str(event.get("reason", "")) in ["manual", "manual_receive"]:
				_advance()
				return
			continue
		if int(event.get("by", -1)) != _actor:
			continue
		var kind := str(event.get("type", ""))
		var success := false
		match step:
			"pass", "lob":
				success = kind == "kick" and str(event.get("kind", "")) == step
			"shoot":
				success = kind == "kick" and str(event.get("kind", "")) == "shot"
			"flick":
				success = kind == "kick" and str(event.get("kind", "")) == "flick"
			"skill":
				success = kind == "skill"
			"power":
				success = kind == "power_activate"
		if success:
			_advance()
			return


func control_name(step: String, device: String, settings: Dictionary = {}) -> String:
	if device == "kb1":
		return str(KB1_NAMES.get(step, ""))
	if device == "kb2":
		return str(KB2_NAMES.get(step, ""))
	if device == "mouse":
		return str(MOUSE_NAMES.get(step, ""))
	if device.begins_with("joy"):
		if step == "move":
			return "Inclinação / analógico" if bool(settings.get("pad_tilt", false)) else "Analógico esquerdo"
		if step == "block":
			return "LT / L2"
		var bindings := InputRouter.pad_bindings(settings.get("pad_buttons", {}))
		var action := "aerial" if step == "flick" else step
		var label := str(InputRouter.BUTTON_NAMES.get(bindings.get(action, -1), "Botão configurado"))
		return label + " ou RT / R2" if step == "shoot" else label
	if device == "touch" and step == "move" and str(settings.get("steering", "stick")) == "tilt":
		return "Inclinação do aparelho"
	return str(TOUCH_NAMES.get(step, ""))


func instruction(sim: MatchSim, device: String, settings: Dictionary = {}) -> String:
	if completed():
		return "Treino concluído! Continue jogando livremente ou volte ao menu pela pausa."
	if success_time > 0.0:
		return "Exercício concluído! Preparando a próxima jogada."
	if device == "":
		return "Conecte um controle para continuar."
	if sim.phase == C.PH_KICKOFF:
		return "Aguarde o apito para começar o exercício."
	var step := current()
	var control := control_name(step, device, settings)
	var index := active_player(sim)
	var player := sim.players[index] as SimPlayer if index >= 0 else null
	if step in ["pass", "lob", "shoot", "flick"] and (player == null or sim.ball.owner != index):
		return "Recupere a bola ou use Pausa > Repor bola."
	match step:
		"move":
			return "Use %s para se mover. %.1f / %.1f m" % [control, minf(movement, MOVEMENT_METRES), MOVEMENT_METRES]
		"pass":
			return "Aponte para um companheiro e pressione %s." % control
		"lob":
			return "Aponte para um companheiro e pressione %s para levantar a bola." % control
		"shoot":
			return "Aponte para o gol, segure %s para carregar e solte para chutar." % control
		"switch":
			if sim.ball.owner == index:
				return "Faça um passe ou chute para soltar a bola. Sem a posse, pressione %s para trocar de atleta." % control
			return "Sem a bola, pressione %s para selecionar outro companheiro." % control
		"flick":
			return "Com a bola dominada, pressione %s para levantá-la. Use novamente perto da bola no ar para tentar um voleio." % control
		"skill":
			return "Com a bola, use %s: para frente, lateral, para trás ou sem direção (pedalada)." % control
		"block":
			return "Mantenha %s pressionado para fazer a guarda. %d%%" % [control, roundi(clampf(guarding / GUARD_SECONDS, 0.0, 1.0) * 100.0)]
		"power":
			if player != null:
				var name: String = C.POWER_NAMES[player.power_kind]
				if player.power_kind == C.POWER_FIRE and sim.ball.owner != index:
					return "%s: recupere a bola ou use Pausa > Repor bola." % name
				if player.power_cd > 0.0:
					return "Aguarde a recarga de %s: %d s." % [name, ceili(player.power_cd)]
				if player.power_energy < C.POWER_COST:
					return "Recupere energia com passes e jogadas antes de usar %s." % name
				return "Pressione %s para ativar %s." % [control, name]
			return "Pressione %s para ativar o poder do jogador." % control
	return ""


func heading() -> String:
	if completed():
		return "TREINO CONCLUÍDO · %d/%d" % [steps.size(), steps.size()]
	if success_time > 0.0:
		return "EXERCÍCIO CONCLUÍDO · %d/%d" % [step_index, steps.size()]
	return "TREINO %d/%d · %s" % [step_index + 1, steps.size(), str(TITLES.get(current(), ""))]
