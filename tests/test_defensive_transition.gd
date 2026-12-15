extends RefCounted
var runner


func _sim(field: int = C.FIELD_COURT, human: bool = true) -> MatchSim:
	var pair := TeamFactory.quick_pair(741)
	var sim := MatchSim.new()
	var humans := [{"id": 0, "team": 0}] if human else []
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": humans})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(0, sim.half_width() - 1.0)
		p.vel = Vector2.ZERO
		p.human = -1
		p.set_state(C.ST_RUN, 0.0)
	if human:
		sim.humans[0]["player"] = -1
	sim.reset_transition()
	return sim


func test_counter_window_requires_confirmed_turnover_and_expires() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		sim.ball.owner = 1
		sim._update_transition(C.TICK)
		runner.check(not sim.counterattacking(0), "first possession is not recovery")
		sim.ball.owner = -1
		sim.pass_target = 7
		sim._update_transition(C.TICK)
		runner.check(not sim.counterattacking(1) and sim.transition_team == -1, "destination alone is not possession")
		sim.ball.owner = 7
		sim._update_transition(C.TICK)
		runner.check(sim.counterattacking(1) and sim.recovering_shape(0), "actual opponent control opens counter window")
		runner.check(is_equal_approx(sim.transition_remaining, DefensiveTransition.COUNTER_SECONDS), "bounded duration")
		sim.ball.owner = 8
		sim._update_transition(0.5)
		runner.check(sim.transition_remaining < DefensiveTransition.COUNTER_SECONDS and sim.counterattacking(1), "teammate possession does not restart window")
		sim._update_transition(2.3)
		runner.check(not sim.counterattacking(1) and sim.transition_team == -1, "window expires")
		sim.ball.owner = 1
		sim._update_transition(C.TICK)
		runner.check(sim.counterattacking(0), "next real recovery reverses roles")


func test_counter_pass_continuity_and_no_stale_loose_ball() -> void:
	var sim := _sim()
	sim.reset_transition(1)
	sim.ball.owner = 1
	sim._update_transition(C.TICK)
	sim.ball.owner = -1
	sim.pass_target = 2
	sim.visual_pass_target = 2
	sim.visual_pass_from = 1
	sim.visual_pass_touch = sim.touch_id
	sim.ball.last_touch = 1
	sim.pass_t = 1.0
	runner.check(sim.counterattacking(0), "released intended pass continues counter")
	sim.touch_id += 1
	runner.check(not sim.counterattacking(0), "deflection invalidates pass")
	sim._update_transition(DefensiveTransition.LOOSE_MEMORY + 0.1)
	sim.ball.owner = 7
	sim._update_transition(C.TICK)
	runner.check(not sim.counterattacking(1), "long loose-ball interval is not rapid turnover")
	sim.ball.owner = 1
	sim._update_transition(C.TICK)
	runner.check(sim.counterattacking(0), "new recovery recognized")
	sim.start_kickoff(0)
	runner.check(sim.transition_remaining == 0.0 and sim.transition_owner == 0, "kickoff clears counter")
	sim.phase = C.PH_PLAY
	sim.start_setpiece(1, Vector2.ZERO, false)
	runner.check(sim.transition_team == -1 and sim.transition_owner == 1, "setpiece is not a counter")


func test_cover_prioritizes_goal_side_and_excludes_manual_players() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		for team in 2:
			var sim := _sim(field)
			var attacker := sim.players[(1 - team) * 6 + 1] as SimPlayer
			attacker.pos = Vector2.ZERO
			sim.ball.owner = attacker.index
			sim.ball.pos = Vector3(0, C.BALL_R, 0)
			var first := team * 6 + 1
			var second := team * 6 + 2
			var third := team * 6 + 3
			var a := sim.players[second] as SimPlayer
			var b := sim.players[third] as SimPlayer
			a.role = "MID"
			b.role = "MID"
			a.pos = Vector2(sim.attack_dir(team) * 1.0, 0)
			b.pos = TeamAI.defensive_cover_spot(sim, b)
			var order := [first, second, third]
			runner.check(DefensiveTransition.choose_cover(sim, team, order, first, -1) == third, "best goal-side cover even if farther from ball")
			b.human = 0
			runner.check(DefensiveTransition.choose_cover(sim, team, order, first, third) == second, "manual athlete not reassigned")
			a.knock_down()
			runner.check(DefensiveTransition.choose_cover(sim, team, order, first, second) == -1, "unavailable players not assigned")


func test_marking_assigns_distinct_runners_and_tracks_live_movement() -> void:
	var sim := _sim()
	var anchor := sim.players[9] as SimPlayer
	anchor.pos = Vector2(-4, 0)
	sim.ball.owner = anchor.index
	sim.ball.pos = C.v3(anchor.pos, C.BALL_R)
	sim.presser[0] = 1
	sim.cover[0] = 2
	for id in [3, 4, 5]:
		var p := sim.players[id] as SimPlayer
		var rival := sim.players[7 if id == 3 else (8 if id == 4 else 10)] as SimPlayer
		rival.pos = TeamAI.defend_spot(sim, p, false)
		p.pos = rival.pos + Vector2(-1, 0)
	var plan := DefensiveTransition.court_marks(sim, 0, anchor.index, {})
	runner.check(plan.size() >= 2, "multiple runners covered")
	var claimed := {}
	for id in plan:
		var rival_id := int(plan[id]["rival"])
		runner.check(not claimed.has(rival_id) and rival_id != anchor.index and id not in [1, 2], "one mark per runner, press and cover excluded")
		claimed[rival_id] = true
		var p := sim.players[id] as SimPlayer
		var rival := sim.players[rival_id] as SimPlayer
		var before := DefensiveTransition.mark_spot(sim, p, rival)
		rival.vel = Vector2(0, -4)
		var moving := DefensiveTransition.mark_spot(sim, p, rival)
		runner.check(moving.y < before.y and moving.x <= rival.pos.x + 0.001, "live tracking stays goal side")
		runner.check(absf(moving.x) < sim.half_length() and absf(moving.y) < sim.half_width(), "inside court")
		rival.vel = Vector2.ZERO
	var repeated := DefensiveTransition.court_marks(sim, 0, anchor.index, {})
	runner.check(repeated == plan, "same positions produce same assignments")
	sim._update_court_tactics(C.TICK)
	runner.check(sim.court_mark_assignments.size() == plan.size(), "planner integrated")


func test_counter_prefers_only_safe_forward_lanes_and_preserves_normal_modes() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		runner.check(DefensiveTransition.counter_bonus(6.0, 2.0, 2.0, field) > 0.0, "open forward lane rewarded")
		runner.check(DefensiveTransition.counter_bonus(6.0, 0.2, 3.0, field) == 0.0, "blocked lane not rewarded")
		runner.check(DefensiveTransition.counter_bonus(6.0, 2.0, 0.2, field) == 0.0, "marked receiver not rewarded")
		runner.check(DefensiveTransition.counter_bonus(-4.0, 4.0, 4.0, field) == 0.0, "backwards remains normal safe outlet")
		var sim := _sim(field, false)
		sim.reset_transition(1)
		sim.ball.owner = 1
		sim._update_transition(C.TICK)
		runner.check(not DefensiveTransition.enabled(sim) and not sim.counterattacking(0), "CPU-only remains unchanged")
		sim = _sim(field)
		sim.practice = true
		sim.reset_transition(1)
		sim.ball.owner = 1
		sim._update_transition(C.TICK)
		runner.check(not sim.counterattacking(0), "practice remains unchanged")
