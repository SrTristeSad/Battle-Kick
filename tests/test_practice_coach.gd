extends RefCounted
var runner


func _sim(field: int, practice: bool = true, combat: bool = true, human_count: int = 1) -> MatchSim:
	var pair := TeamFactory.quick_pair(418)
	var humans := []
	for i in human_count:
		humans.append({"id": i + 7, "team": 0})
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "practice": practice, "street_combat": combat, "humans": humans, "length": 0.0, "auto_switch": false})
	sim.phase = C.PH_PLAY
	return sim


func _coach(sim: MatchSim) -> PracticeCoach:
	var coach := PracticeCoach.new()
	runner.check(coach.configure(sim), "valid single-human practice")
	return coach


func test_training_only_runs_in_single_human_practice() -> void:
	for field in [C.FIELD_STREET, C.FIELD_COURT]:
		var sim := _sim(field)
		var coach := _coach(sim)
		runner.check(coach.steps.size() == 9 and coach.human_id == 7, "all football and combat lessons")
		runner.check(not coach.configure(_sim(field, false)), "regular match unaffected")
		runner.check(not coach.configure(_sim(field, true, true, 0)), "CPU-only practice stays free")
		runner.check(not coach.configure(_sim(field, true, true, 2)), "group practice stays free")
		runner.check(coach.configure(_sim(field, true, false)) and coach.steps.size() == 6, "noncombat variant only football")


func test_training_counts_actual_controlled_movement_not_input_or_teleport() -> void:
	var sim := _sim(C.FIELD_STREET)
	var coach := _coach(sim)
	var player := sim.players[coach.active_player(sim)] as SimPlayer
	var frame := InputFrame.new()
	frame.move = Vector2.RIGHT
	var inputs := {7: frame}
	coach.before_tick(sim, inputs)
	coach.after_tick(sim)
	runner.check(coach.movement == 0.0, "held direction alone does not count")
	coach.before_tick(sim, inputs)
	player.pos.x += 5.0
	coach.after_tick(sim)
	runner.check(coach.movement == 0.0, "teleport not counted")
	player.pos = Vector2.ZERO
	for i in 150:
		coach.before_tick(sim, inputs)
		player.pos.x += 0.03
		coach.after_tick(sim)
		if coach.step_index > 0:
			break
	runner.check(coach.step_index == 1 and coach.success_time > 0.0, "three metres of real displacement")
	runner.check(not coach.take_reset_request(), "brief feedback before reset")
	coach.after_tick(sim, PracticeCoach.SUCCESS_SECONDS + 0.01)
	runner.check(coach.take_reset_request() and not coach.take_reset_request(), "next exercise requests one reset")
	runner.check(coach.current() == "pass", "reset does not lose completed exercise")


func test_training_ignores_cpu_events_and_tracks_kick_release() -> void:
	for field in [C.FIELD_STREET, C.FIELD_COURT]:
		var sim := _sim(field)
		var coach := _coach(sim)
		coach.step_index = 1
		var actor := coach.active_player(sim)
		coach.before_tick(sim, {})
		sim.events = [{"type": "kick", "kind": "pass", "by": actor + 1}]
		coach.after_tick(sim)
		runner.check(coach.current() == "pass", "AI pass not credited")
		coach.before_tick(sim, {})
		sim.events = [{"type": "kick", "kind": "shot", "by": actor}]
		coach.after_tick(sim)
		runner.check(coach.current() == "pass", "wrong action not credited")
		coach.before_tick(sim, {})
		sim._release_kick(sim.players[actor], Vector3(10, 0.3, 0), "pass")
		coach.after_tick(sim)
		runner.check(coach.current() == "lob", "actual kick release credited")
		coach.after_tick(sim, PracticeCoach.SUCCESS_SECONDS + 0.01)
		runner.check(coach.take_reset_request(), "reset at next exercise")
		coach.before_tick(sim, {})
		sim.events = []
		sim._release_kick(sim.players[actor], Vector3(10, 5, 0), "lob")
		coach.after_tick(sim)
		runner.check(coach.current() == "shoot", "actual lob release credited")


func test_training_guard_requires_real_continuous_guard() -> void:
	var sim := _sim(C.FIELD_COURT)
	var coach := _coach(sim)
	coach.step_index = coach.steps.find("block")
	var player := sim.players[coach.active_player(sim)] as SimPlayer
	var frame := InputFrame.new()
	frame.block_held = true
	var inputs := {7: frame}
	coach.before_tick(sim, inputs)
	coach.after_tick(sim, 0.5)
	runner.check(coach.guarding == 0.0, "button alone does not count")
	player.blocking = true
	coach.before_tick(sim, inputs)
	coach.after_tick(sim, 0.4)
	frame.block_held = false
	coach.before_tick(sim, inputs)
	coach.after_tick(sim, 0.1)
	runner.check(coach.guarding == 0.0, "release resets continuous hold")
	frame.block_held = true
	coach.before_tick(sim, inputs)
	coach.after_tick(sim, 0.4)
	coach.before_tick(sim, inputs)
	coach.after_tick(sim, 0.3)
	runner.check(coach.current() == "power", "actual sustained guard credited")


func test_training_power_uses_real_cost_and_cooldown() -> void:
	var sim := _sim(C.FIELD_STREET)
	var coach := _coach(sim)
	coach.step_index = coach.steps.find("power")
	var player := sim.players[coach.active_player(sim)] as SimPlayer
	player.power_kind = C.POWER_SPEED
	player.power_energy = C.POWER_COST - 1.0
	coach.before_tick(sim, {})
	sim.events.clear()
	runner.check(not sim.try_power(player), "insufficient energy blocks power")
	coach.after_tick(sim)
	runner.check(not coach.completed(), "failed power does not advance")
	player.power_energy = C.POWER_COST + 10.0
	coach.before_tick(sim, {})
	runner.check(sim.try_power(player), "real power succeeds")
	coach.after_tick(sim)
	runner.check(coach.completed() and coach.completion_time > 0.0, "training completed")
	runner.check(is_equal_approx(player.power_energy, 10.0) and player.power_cd > 0.0, "normal cost and cooldown unchanged")
	runner.check(not coach.take_reset_request(), "completion does not restart game")


func test_training_remapped_hints_and_manual_ball_reset() -> void:
	var sim := _sim(C.FIELD_COURT)
	var coach := _coach(sim)
	var bindings := InputRouter.remap_pad({}, "pass", JOY_BUTTON_Y)
	runner.check(coach.control_name("pass", "joy0", {"pad_buttons": bindings}) == InputRouter.BUTTON_NAMES[JOY_BUTTON_Y], "controller remap reflected in lesson")
	runner.check(coach.control_name("shoot", "kb1").contains("Espaço") and coach.control_name("block", "touch") == "DEFESA", "device-specific labels")
	runner.check(coach.control_name("move", "touch", {"steering": "tilt"}).contains("Inclinação"), "tilt instructions")
	coach.step_index = 2
	coach.movement = 2.5
	coach.request_ball_reset()
	runner.check(coach.take_reset_request() and coach.step_index == 2 and coach.movement == 0.0, "manual reset preserves previous lessons")
	sim.phase = C.PH_KICKOFF
	coach.before_tick(sim, {})
	sim.events = [{"type": "kick", "kind": "lob", "by": coach.active_player(sim)}]
	coach.after_tick(sim)
	runner.check(coach.current() == "lob", "kickoff never advances exercise")


func test_training_manual_switch_only_counts_real_controller_transfer() -> void:
	var sim := _sim(C.FIELD_STREET)
	var coach := _coach(sim)
	coach.step_index = coach.steps.find("switch")
	var actor := coach.active_player(sim)
	var other: SimPlayer
	for obj in sim.team_players(0, true):
		var p := obj as SimPlayer
		if p.index != actor:
			other = p
			break
	runner.check(other != null, "teammate exists")
	coach.before_tick(sim, {})
	sim.events = [{"type": "switch", "human": coach.human_id, "from": actor, "to": other.index, "reason": "pass"}]
	coach.after_tick(sim)
	runner.check(coach.current() == "switch", "automatic transfer does not teach manual switching")
	coach.before_tick(sim, {})
	sim.events = [{"type": "switch", "human": coach.human_id, "from": actor, "to": other.index, "reason": "manual"}]
	coach.after_tick(sim)
	runner.check(coach.current() == "switch", "event without actual transfer does not count")
	coach.before_tick(sim, {})
	sim.events.clear()
	sim._assign_switch(sim.humans[0], other, "manual", 0.45)
	coach.after_tick(sim)
	runner.check(coach.current() == "flick", "actual intentional controller transfer counts")


func test_training_flick_requires_real_ball_release() -> void:
	var sim := _sim(C.FIELD_COURT)
	var coach := _coach(sim)
	coach.step_index = coach.steps.find("flick")
	var actor := coach.active_player(sim)
	coach.before_tick(sim, {})
	sim.events = [{"type": "aerial", "by": actor}]
	coach.after_tick(sim)
	runner.check(coach.current() == "flick", "aerial animation alone does not count as lifting the ball")
	coach.before_tick(sim, {})
	sim.events.clear()
	sim._release_kick(sim.players[actor], Vector3(1.6, 5.2, 0), "flick")
	coach.after_tick(sim)
	runner.check(coach.current() == "skill", "actual lifted ball advances lesson")
	var bindings := InputRouter.remap_pad({}, "aerial", JOY_BUTTON_Y)
	runner.check(coach.control_name("flick", "joy0", {"pad_buttons": bindings}) == InputRouter.BUTTON_NAMES[JOY_BUTTON_Y], "aerial lesson respects button remap")


func test_training_completion_records_separate_field_revisions() -> void:
	var settings := {}
	runner.check(not PracticeCoach.course_completed(settings, C.FIELD_COURT), "new player has no completion")
	runner.check(PracticeCoach.mark_course_completed(settings, C.FIELD_COURT), "first completion recorded")
	runner.check(PracticeCoach.course_completed(settings, C.FIELD_COURT) and not PracticeCoach.course_completed(settings, C.FIELD_STREET), "field completion independent")
	runner.check(not PracticeCoach.mark_course_completed(settings, C.FIELD_COURT), "no repeated write")
	settings["training_progress"]["street"] = 1
	runner.check(not PracticeCoach.course_completed(settings, C.FIELD_STREET), "old curriculum not marked current")
	runner.check(PracticeCoach.mark_course_completed(settings, C.FIELD_STREET), "updated course recorded")
	runner.check(PracticeCoach.course_completed(settings, C.FIELD_COURT) and PracticeCoach.course_completed(settings, C.FIELD_STREET), "both fields retain completion")
