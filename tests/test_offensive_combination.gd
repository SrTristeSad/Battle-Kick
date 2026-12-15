extends RefCounted
var runner


func _sim(field: int, human: bool = true) -> MatchSim:
	var pair := TeamFactory.quick_pair(593)
	var sim := MatchSim.new()
	var humans := [{"id": 0, "team": 0}] if human else []
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": humans})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.human = -1
		p.pos = Vector2(-sim.half_length() + 1.5, -sim.half_width() + 0.8) if p.team == 0 else Vector2(sim.half_length() - 1.0, sim.half_width() - 0.8)
		p.vel = Vector2.ZERO
		p.set_state(C.ST_RUN, 0.0)
		p.facing = Vector2(sim.attack_dir(p.team), 0)
	if human:
		sim.humans[0]["player"] = -1
	var passer := sim.players[1] as SimPlayer
	var receiver := sim.players[2] as SimPlayer
	var outlet := sim.players[3] as SimPlayer
	passer.pos = Vector2(-2, 0)
	receiver.pos = Vector2.ZERO
	outlet.pos = Vector2(-3, -2)
	sim.ball.owner = passer.index
	sim.ball.pos = C.v3(passer.pos, C.BALL_R)
	sim.events.clear()
	return sim


func _release(sim: MatchSim, source: SimPlayer, target: SimPlayer) -> void:
	sim.pass_to(source, target)
	for i in 6:
		sim._update_state(source, C.TICK)


func _receive(sim: MatchSim, p: SimPlayer) -> void:
	sim.ball.pos = C.v3(p.pos, C.BALL_R)
	sim._gain(p)


func test_run_requires_released_ground_pass_and_real_reception() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var passer := sim.players[1] as SimPlayer
		var receiver := sim.players[2] as SimPlayer
		sim.pass_to(passer, receiver)
		runner.check(sim.combination_runner == -1 and sim.combination_release_touch == -1, "windup is not a released pass")
		for i in 6:
			sim._update_state(passer, C.TICK)
		runner.check(sim.ball.owner == -1 and sim.combination_release_touch == sim.touch_id and sim.combination_runner == -1, "released pass waits for receipt")
		_receive(sim, receiver)
		runner.check(sim.attack_run_active(passer.index) and sim.combination_receiver == receiver.index, "real reception creates one run")
		runner.check(sim.combination_spot.x > receiver.pos.x and absf(sim.combination_spot.y) < sim.half_width(), "forward space inside pitch")
		runner.check(int(sim.stats[0]["completed_passes"]) == 1 and sim.ball.owner == receiver.index, "pass credited once and possession intact")


func test_run_keeps_safe_outlet_and_respects_manual_control() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var passer := sim.players[1] as SimPlayer
		var receiver := sim.players[2] as SimPlayer
		_release(sim, passer, receiver)
		_receive(sim, receiver)
		passer.set_state(C.ST_RUN, 0.0)
		var plan := TeamAI.street_support_plan(sim, receiver) if field == C.FIELD_STREET else TeamAI.court_support_plan(sim, receiver)
		runner.check(plan.has(passer.index) and plan.size() == 2, "one running option and one safe outlet")
		for id in plan:
			var spot: Vector2 = plan[id]
			if id != passer.index:
				runner.check(spot.x < receiver.pos.x and spot.distance_to(sim.combination_spot) >= (2.5 if field == C.FIELD_STREET else 4.5), "backwards outlet remains separated")
		passer.human = 0
		sim._update_attack_combination(C.TICK)
		runner.check(sim.combination_runner == -1 and not sim.attack_run_active(passer.index), "manual control cancels AI movement")


func test_return_is_safe_real_pass_and_does_not_chain_forever() -> void:
	var sim := _sim(C.FIELD_COURT)
	var passer := sim.players[1] as SimPlayer
	var receiver := sim.players[2] as SimPlayer
	_release(sim, passer, receiver)
	_receive(sim, receiver)
	passer.set_state(C.ST_RUN, 0.0)
	runner.check(OffensiveCombination.return_bonus(sim, receiver, passer, 4.0, 3.0, 3.0) == 0.0, "no return bonus before run begins")
	passer.pos = sim.combination_spot
	runner.check(OffensiveCombination.return_bonus(sim, receiver, passer, 4.0, 3.0, 3.0) > 0.0, "advanced runner gets return preference")
	runner.check(OffensiveCombination.return_bonus(sim, receiver, passer, 4.0, 0.3, 3.0) == 0.0, "blocked return is not rewarded")
	runner.check(OffensiveCombination.return_bonus(sim, receiver, passer, 4.0, 3.0, 0.3) == 0.0, "marked receiver is not rewarded")
	_release(sim, receiver, passer)
	runner.check(sim.combination_return_touch == sim.touch_id and sim.combination_release_touch == -1, "return release cannot arm another run")
	_receive(sim, passer)
	var completed := 0
	for event in sim.events:
		if event["type"] == "combination":
			completed += 1
	runner.check(completed == 1 and sim.combination_runner == -1 and int(sim.stats[0]["completed_passes"]) == 2, "one completed give-and-go, two normal passes")


func test_interception_lob_and_timeout_never_create_false_run() -> void:
	var sim := _sim(C.FIELD_STREET)
	var passer := sim.players[1] as SimPlayer
	var receiver := sim.players[2] as SimPlayer
	_release(sim, passer, receiver)
	sim.touch_id += 1
	_receive(sim, receiver)
	runner.check(sim.combination_runner == -1, "deflected pass not verified")
	sim = _sim(C.FIELD_STREET)
	passer = sim.players[1] as SimPlayer
	receiver = sim.players[2] as SimPlayer
	sim.lob_to(passer, receiver.pos, receiver.index)
	for i in 6:
		sim._update_state(passer, C.TICK)
	_receive(sim, receiver)
	runner.check(sim.combination_runner == -1, "lob does not trigger ground combination")
	sim = _sim(C.FIELD_STREET)
	passer = sim.players[1] as SimPlayer
	receiver = sim.players[2] as SimPlayer
	_release(sim, passer, receiver)
	_receive(sim, receiver)
	sim._update_attack_combination(OffensiveCombination.WINDOW + 0.1)
	runner.check(sim.combination_runner == -1, "run expires")
	sim.start_kickoff(0)
	runner.check(sim.combination_release_touch == -1 and sim.combination_return_touch == -1, "restart clears all combination metadata")


func test_run_selection_rejects_blocked_space_and_cpu_only() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var passer := sim.players[1] as SimPlayer
		var receiver := sim.players[2] as SimPlayer
		var open := OffensiveCombination.choose_run(sim, passer, receiver)
		runner.check(not open.is_empty(), "reachable forward run in open space")
		var rival := sim.players[7] as SimPlayer
		rival.pos = receiver.pos
		runner.check(OffensiveCombination.choose_run(sim, passer, receiver).is_empty(), "no planned return through a closed lane")
		sim = _sim(field, false)
		passer = sim.players[1] as SimPlayer
		receiver = sim.players[2] as SimPlayer
		_release(sim, passer, receiver)
		_receive(sim, receiver)
		runner.check(sim.combination_runner == -1, "CPU-only does not use new combination")
		sim = _sim(field)
		sim.practice = true
		runner.check(OffensiveCombination.choose_run(sim, sim.players[1], sim.players[2]).is_empty(), "training unchanged")


func test_support_origin_leads_carrier_but_not_incoming_pass() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var c := sim.players[1] as SimPlayer
		c.pos = Vector2.ZERO
		c.vel = Vector2(8, 0)
		var origin := OffensiveCombination.support_origin(sim, c)
		runner.check(origin.x > 0.0 and origin.x <= (0.86 if field == C.FIELD_STREET else 1.46), "bounded lead for moving carrier")
		sim.ball.owner = -1
		sim.pass_target = c.index
		runner.check(OffensiveCombination.support_origin(sim, c) == c.pos, "no fictitious movement during incoming pass")


func test_support_predicts_closing_defender_and_limits_sprint() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var c := sim.players[1] as SimPlayer
		var p := sim.players[2] as SimPlayer
		c.pos = Vector2.ZERO
		p.pos = Vector2(1, 0)
		var spot := Vector2(5, 0)
		for obj in sim.team_players(1, true):
			(obj as SimPlayer).pos = Vector2(-sim.half_length() + 1.0, 0)
		var rival := sim.players[7] as SimPlayer
		rival.pos = Vector2(5, 2.5)
		rival.vel = Vector2.ZERO
		var open := OffensiveCombination.future_space(sim, p, spot)
		var good := OffensiveCombination.movement_bonus(sim, p, c, spot, true)
		runner.check(OffensiveCombination.support_pace(sim, p, c, spot) > 0.8, "open forward run accelerates")
		rival.vel = Vector2(0, -6)
		runner.check(OffensiveCombination.future_space(sim, p, spot) < open, "closing defender shrinks predicted space")
		runner.check(OffensiveCombination.movement_bonus(sim, p, c, spot, true) < good, "contested run loses priority")
		runner.check(OffensiveCombination.support_pace(sim, p, c, spot) == 0.8, "no sprint into a closing defender")
		sim.practice = true
		runner.check(OffensiveCombination.support_pace(sim, p, c, spot) == 0.8, "training retains existing pace")


func test_combination_replans_once_with_original_time_and_origin() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var passer := sim.players[1] as SimPlayer
		var receiver := sim.players[2] as SimPlayer
		_release(sim, passer, receiver)
		_receive(sim, receiver)
		passer.set_state(C.ST_RUN, 0.0)
		runner.check(sim.attack_run_active(passer.index), "initial verified run")
		var original := sim.combination_origin
		# Use a known reachable alternative, then block the old destination.
		var alternative := OffensiveCombination.choose_run(sim, passer, receiver)
		runner.check(not alternative.is_empty(), "initial open alternative")
		if alternative.is_empty():
			continue
		sim.combination_spot = Vector2(2.0, -2.1 if field == C.FIELD_STREET else -3.5)
		var rival := sim.players[7] as SimPlayer
		rival.pos = sim.combination_spot
		var closed := sim.combination_spot
		sim._update_attack_combination(C.TICK)
		runner.check(sim.attack_run_active(passer.index) and sim.combination_replans == 0, "one safe alternative instead of abandoning")
		runner.check(sim.combination_spot.distance_to(closed) >= 0.75 and sim.combination_origin == original and sim.combination_remaining < OffensiveCombination.WINDOW, "same original run and remaining clock")
		rival.pos = sim.combination_spot
		sim._update_attack_combination(OffensiveCombination.RUN_RECHECK + C.TICK)
		runner.check(sim.combination_runner == -1, "second blocked destination ends combination")


func test_run_replan_respects_remaining_travel_budget() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		runner.check(not OffensiveCombination.choose_run(sim, p, q).is_empty(), "normal run possible")
		runner.check(OffensiveCombination.choose_run(sim, p, q, 0.1).is_empty(), "remaining time cannot reach destination")
		runner.check(OffensiveCombination.choose_run(sim, p, q, -1.0).is_empty(), "expired run cannot replan")


func test_wide_support_offers_central_far_side_and_preserves_back_outlet() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var c := sim.players[1] as SimPlayer
		var p := sim.players[2] as SimPlayer
		c.pos = Vector2(sim.half_length() - 7.0, sim.half_width() * 0.78)
		p.pos = Vector2(sim.half_length() - 6.0, 0.0)
		sim.ball.pos = C.v3(c.pos, C.BALL_R)
		for obj in sim.team_players(1):
			(obj as SimPlayer).pos = Vector2(-sim.half_length() + 1.0, 0)
		var forward := OffensiveCombination.support_lanes(sim, c, c.pos, true)
		var back := OffensiveCombination.support_lanes(sim, c, c.pos, false)
		var center := false
		var far := false
		for lane in forward:
			center = center or absf(c.pos.y + lane) < 0.001
			far = far or c.pos.y + lane < -1.0
		runner.check(center and far and forward.size() > 3 and back.size() == 3, "wide attack adds central/far side lanes only to forward plan")
		var target := Vector2(sim.half_length() - 4.0, 0.0)
		runner.check(OffensiveCombination.cross_support_bonus(sim, p, c, target, true) > 0.0, "reachable open central option rewarded")
		var rival := sim.players[7] as SimPlayer
		rival.pos = target
		runner.check(OffensiveCombination.cross_support_bonus(sim, p, c, target, true) == 0.0, "marked target not rewarded")
		runner.check(OffensiveCombination.cross_support_bonus(sim, p, c, target, false) == 0.0, "backwards outlet unchanged")
		sim.practice = true
		runner.check(OffensiveCombination.support_lanes(sim, c, c.pos, true).size() == 3, "practice keeps original lanes")


# An isolated career scene with symmetrical physical geometry. Keep the
# actual planner, pass-release checks and controller ownership intact.
func _career_run_sim(side: int, order: int, rear: bool) -> MatchSim:
	var pair := TeamFactory.quick_pair(593)
	(pair[side] as TeamData).formation = "2-2-1"
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": C.FIELD_COURT, "traffic": false,
		"humans": [{"id": 0, "team": side}], "career_opponent": 1 - side,
		"career_user_orders": [order, 0, 0, 0, 0]})
	sim.phase = C.PH_PLAY
	var direction := sim.attack_dir(side)
	for obj in sim.players:
		var p := obj as SimPlayer
		p.human = -1
		p.vel = Vector2.ZERO
		p.set_state(C.ST_RUN, 0.0)
		p.facing = Vector2(sim.attack_dir(p.team), 0)
		p.pos = Vector2(direction * 18.0, 12.0) if p.team == side else Vector2(direction * 22.0, -12.0)
	sim.humans[0]["player"] = -1
	var passer := sim.players[side * 6 + 1] as SimPlayer
	var receiver := sim.players[side * 6 + 2] as SimPlayer
	var cover := sim.players[side * 6 + 3] as SimPlayer
	passer.pos = Vector2(-2.0 * direction, 0.0)
	receiver.pos = Vector2.ZERO
	cover.pos = Vector2(-4.0 * direction, 4.0) if rear else Vector2(18.0 * direction, 12.0)
	sim.ball.owner = passer.index
	sim.ball.pos = C.v3(passer.pos, C.BALL_R)
	sim.events.clear()
	return sim


func test_holding_runner_requires_rear_cover_after_verified_pass() -> void:
	for side in 2:
		var sim := _career_run_sim(side, IndividualTactics.HOLD, false)
		var passer := sim.players[side * 6 + 1] as SimPlayer
		var receiver := sim.players[side * 6 + 2] as SimPlayer
		runner.check(not OffensiveCombination.rear_cover_available(sim, passer, receiver), "no remaining outfield cover")
		runner.check(OffensiveCombination.choose_run(sim, passer, receiver).is_empty(), "holding player cannot abandon last cover")
		_release(sim, passer, receiver)
		_receive(sim, receiver)
		runner.check(sim.ball.owner == receiver.index and int(sim.stats[side]["completed_passes"]) == 1 and sim.combination_runner == -1, "ordinary pass completes without forced run")
		sim = _career_run_sim(side, IndividualTactics.HOLD, true)
		passer = sim.players[side * 6 + 1] as SimPlayer
		receiver = sim.players[side * 6 + 2] as SimPlayer
		runner.check(OffensiveCombination.rear_cover_available(sim, passer, receiver), "teammate provides cover")
		runner.check(not OffensiveCombination.choose_run(sim, passer, receiver).is_empty(), "holding instruction remains a preference with cover")
		_release(sim, passer, receiver)
		_receive(sim, receiver)
		passer.set_state(C.ST_RUN, 0.0)
		runner.check(sim.attack_run_active(passer.index), "verified pass starts covered run")
		var cover := sim.players[side * 6 + 3] as SimPlayer
		cover.pos = Vector2(18.0 * sim.attack_dir(side), 12.0)
		sim._update_attack_combination(C.TICK)
		runner.check(sim.combination_runner == -1 and sim.ball.owner == receiver.index, "lost cover ends optional run without changing possession")


func test_individual_run_bias_respects_depth_wing_and_existing_safety() -> void:
	runner.check(IndividualTactics.combination_bias(IndividualTactics.ADVANCE, 4.8, 0.0, 0.0) > IndividualTactics.combination_bias(IndividualTactics.ADVANCE, 3.0, 0.0, 0.0), "advance prefers deeper safe target")
	runner.check(IndividualTactics.combination_bias(IndividualTactics.HOLD, 3.0, 0.0, 0.0) > IndividualTactics.combination_bias(IndividualTactics.HOLD, 4.8, 0.0, 0.0), "holding prefers shorter safe target")
	runner.check(IndividualTactics.combination_bias(IndividualTactics.WIDE, 3.0, -3.5, -1.0) > IndividualTactics.combination_bias(IndividualTactics.WIDE, 3.0, 3.5, -1.0), "wing preference follows formation lane")
	for side in 2:
		for order in [IndividualTactics.NORMAL, IndividualTactics.ADVANCE, IndividualTactics.WIDE]:
			var sim := _career_run_sim(side, order, false)
			var passer := sim.players[side * 6 + 1] as SimPlayer
			var receiver := sim.players[side * 6 + 2] as SimPlayer
			var plan := OffensiveCombination.choose_run(sim, passer, receiver)
			runner.check(not plan.is_empty(), "available safe run for non-holding profile")
			if not plan.is_empty():
				var spot: Vector2 = plan["spot"]
				runner.check((spot.x - receiver.pos.x) * sim.attack_dir(side) >= OffensiveCombination.MIN_RUN and absf(spot.y) < sim.half_width(), "physical destination valid")
				if order == IndividualTactics.WIDE:
					runner.check(spot.y < 0.0, "wide runner uses its assigned left lane")
			var rival := sim.players[(1 - side) * 6 + 1] as SimPlayer
			rival.pos = receiver.pos
			runner.check(OffensiveCombination.choose_run(sim, passer, receiver).is_empty(), "preference never bypasses closed-lane guard")
			rival.pos = Vector2(22.0 * sim.attack_dir(side), -12.0)
			passer.human = 0
			runner.check(OffensiveCombination.choose_run(sim, passer, receiver).is_empty(), "human player never receives automatic combination movement")


func test_court_outlet_preserves_last_holding_player_when_alternative_exists() -> void:
	for side in 2:
		var sim := _career_run_sim(side, IndividualTactics.HOLD, false)
		var holder := sim.players[side * 6 + 1] as SimPlayer
		var carrier := sim.players[side * 6 + 2] as SimPlayer
		var advanced := sim.players[side * 6 + 3] as SimPlayer
		advanced.pos = Vector2(4.0 * sim.attack_dir(side), 2.0)
		sim.ball.owner = carrier.index
		sim.ball.pos = C.v3(carrier.pos, C.BALL_R)
		var mates: Array[SimPlayer] = [holder, advanced]
		var forward := TeamAI._court_outlet(sim, carrier, mates, true, Vector2.ZERO, false)
		runner.check(not forward.is_empty() and int(forward["index"]) == advanced.index, "another player takes forward outlet")
		var lone: Array[SimPlayer] = [holder]
		var rear := TeamAI._court_outlet(sim, carrier, lone, false, Vector2.ZERO, false)
		runner.check(not rear.is_empty() and int(rear["index"]) == holder.index, "holding player remains available as rear outlet")
