extends RefCounted
var runner


func _sim() -> MatchSim:
	var teams := TeamFactory.quick_pair(904)
	var sim := MatchSim.new()
	sim.setup(teams[0], teams[1], {"field_type": C.FIELD_COURT, "street_combat": true, "humans": [{"id": 0, "team": 0}]})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.human = -1
		p.pos = Vector2(sim.attack_dir(p.team) * float(p.slot - 3) * 2.0, float(p.slot - 3) * 2.5)
		p.set_state(C.ST_RUN, 0.0)
	sim.humans[0]["player"] = -1
	return sim


func test_court_support_creates_two_distinct_outlets() -> void:
	for team in 2:
		var sim := _sim()
		var carrier := sim.players[team * 6 + 3] as SimPlayer
		carrier.pos = Vector2.ZERO
		sim.ball.owner = carrier.index
		for obj in sim.team_players(1 - team, true):
			(obj as SimPlayer).pos = Vector2(15.0 * sim.attack_dir(team), 0.0)
		var plan := TeamAI.court_support_plan(sim, carrier)
		runner.check(plan.size() == 2, "two supports, remaining players retain formation")
		if plan.size() != 2:
			continue
		var spots := plan.values()
		var first: Vector2 = spots[0]
		var second: Vector2 = spots[1]
		runner.check(first.x * second.x < 0.0 and first.distance_to(second) >= 4.5, "forward and backward outlets")
		for idx in plan:
			var p := sim.players[idx] as SimPlayer
			runner.check(not p.is_gk() and p.index != carrier.index, "outfield support only")
			var spot: Vector2 = plan[idx]
			runner.check(absf(spot.x) < sim.half_length() and absf(spot.y) < sim.half_width(), "legal court location")


func test_court_support_respects_manual_and_unavailable_players() -> void:
	var sim := _sim()
	var carrier := sim.players[3] as SimPlayer
	sim.ball.owner = carrier.index
	(sim.players[1] as SimPlayer).human = 0
	(sim.players[2] as SimPlayer).knock_down()
	sim._update_court_tactics(C.TICK)
	runner.check(not sim.court_support_targets.has(1) and not sim.court_support_targets.has(2), "manual and fallen players excluded")
	for idx in sim.court_support_targets:
		runner.check(idx in [4, 5], "only available teammates assigned")
	(sim.players[4] as SimPlayer).knock_down()
	sim._update_court_tactics(C.TICK)
	runner.check(not sim.court_support_targets.has(4), "availability change invalidates cached plan")
	sim.ball.owner = -1
	sim.pass_target = 5
	sim._update_court_tactics(C.TICK)
	runner.check(sim.court_tactics_anchor == 5 and not sim.court_support_targets.has(5), "incoming pass receiver becomes anchor")
	sim.pass_target = -1
	sim._update_court_tactics(C.TICK)
	runner.check(sim.court_support_targets.is_empty() and sim.court_mark_targets.is_empty(), "loose ball clears coordinated roles")


func test_court_mark_assignments_are_unique() -> void:
	var sim := _sim()
	var carrier := sim.players[9] as SimPlayer
	carrier.pos = Vector2(-4, 0)
	sim.ball.owner = carrier.index
	sim.ball.pos = C.v3(carrier.pos, C.BALL_R)
	sim.presser[0] = 1
	sim.cover[0] = 2
	for i in [3, 4, 5]:
		var p := sim.players[i] as SimPlayer
		var rival := sim.players[7 if i == 3 else (8 if i == 4 else 10)] as SimPlayer
		rival.pos = TeamAI.defend_spot(sim, p, false)
		p.pos = rival.pos + Vector2(-1, 0)
	var plan := TeamAI.court_mark_plan(sim, 0, carrier.index)
	runner.check(plan.size() >= 2, "nearby runners get coordinated markers")
	var claimed := []
	for idx in plan:
		var rival := int(plan[idx]["rival"])
		runner.check(idx not in [0, 1, 2] and rival != carrier.index, "keeper, presser, cover and carrier excluded")
		runner.check(not claimed.has(rival), "one defender per rival")
		claimed.append(rival)
		var spot: Vector2 = plan[idx]["spot"]
		runner.check(absf(spot.x) < sim.half_length() and absf(spot.y) < sim.half_width(), "mark stays in field")
	sim._update_court_tactics(C.TICK)
	runner.check(sim.court_mark_assignments.size() == plan.size(), "assignments used by match")
	sim.phase = C.PH_GOAL
	sim._update_court_tactics(C.TICK)
	runner.check(sim.court_mark_assignments.is_empty(), "interruption invalidates plan")


func test_court_unavailable_defender_does_not_press_or_cover() -> void:
	var sim := _sim()
	(sim.players[1] as SimPlayer).knock_down()
	(sim.players[2] as SimPlayer).knock_down()
	sim._pick_presser(0, [1, 2, 3, 4, 5], {1: 0.1, 2: 0.2, 3: 0.3, 4: 0.4, 5: 0.5})
	runner.check(sim.presser[0] == 3, "available player takes press")
	runner.check(sim.cover[0] not in [1, 2, 3], "fallen players cannot cover")


func test_court_support_at_boundary_and_practice_exclusion() -> void:
	var sim := _sim()
	var carrier := sim.players[3] as SimPlayer
	carrier.pos = Vector2(sim.half_length() - C.PLAYER_R, sim.half_width() - C.PLAYER_R)
	sim.ball.owner = carrier.index
	var plan := TeamAI.court_support_plan(sim, carrier)
	runner.check(not plan.is_empty(), "support available in corner")
	for spot: Vector2 in plan.values():
		runner.check(absf(spot.x) < sim.half_length() and absf(spot.y) < sim.half_width(), "corner support stays in bounds")
	sim.practice = true
	sim._update_court_tactics(C.TICK)
	runner.check(sim.court_support_targets.is_empty(), "practice mode unchanged")
