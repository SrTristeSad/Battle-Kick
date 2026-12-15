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


func test_manual_presser_requires_engagement_and_stable_handoff() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var h: Dictionary = sim.humans[0]
		var p := sim.players[1] as SimPlayer
		var a := sim.players[2] as SimPlayer
		var b := sim.players[3] as SimPlayer
		sim._give_control(h, p)
		p.pos = Vector2(-2, 0)
		a.pos = Vector2(-3, 0)
		b.pos = Vector2(-4, 1)
		sim.ball.owner = 7
		sim.ball.pos = Vector3(0, C.BALL_R, 0)
		var order := [1, 2, 3]
		var times := {1: 0.3, 2: 0.5, 3: 0.8}
		var inp: InputFrame = h["input"]
		inp.move = Vector2.ZERO
		sim._pick_presser(0, order, times)
		runner.check(sim.presser[0] == a.index and sim.cover[0] == b.index, "idle distant human does not monopolize press")
		inp.move = Vector2.RIGHT
		sim._pick_presser(0, order, times)
		runner.check(sim.presser[0] == p.index and sim.cover[0] != p.index, "engaged human presses; AI covers")
		inp.move = Vector2.LEFT
		sim._pick_presser(0, order, times)
		runner.check(sim.presser[0] == a.index, "retreating human relinquishes press")
		p.pos = Vector2(-0.5, 0)
		inp.move = Vector2.ZERO
		sim._pick_presser(0, order, times)
		runner.check(sim.presser[0] == p.index, "human in real tackle range can hold pressure")
		p.pos = Vector2(-2, 0)
		a.knock_down()
		sim._pick_presser(0, order, times)
		runner.check(sim.presser[0] == b.index and sim.cover[0] == -1, "unavailable athlete cannot retain responsibility")


func test_defensive_roles_refresh_on_same_tick_controller_transfer() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var h: Dictionary = sim.humans[0]
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		sim._give_control(h, p)
		sim.ball.owner = 7
		sim.ball.pos = Vector3(0, C.BALL_R, 0)
		p.pos = Vector2(-8, 0)
		q.pos = Vector2(-2, 0)
		(sim.players[3] as SimPlayer).pos = Vector2(-3, 1)
		sim._compute_chase_order()
		sim._give_control(h, q)
		sim._refresh_defense_after_input()
		runner.check(sim.cover[0] != q.index and sim.presser[0] != q.index and not sim._defense_roles_dirty, "newly controlled idle athlete removed before AI moves")
		var press_id := int(sim.presser[0])
		runner.check(press_id >= 0, "another athlete takes responsibility")
		if press_id >= 0:
			(sim.players[press_id] as SimPlayer).knock_down()
			sim._refresh_defense_after_input()
			runner.check(sim.presser[0] != press_id, "unavailable presser replaced within same tick")


func test_defence_reads_live_pass_not_stale_destination() -> void:
	var sim := _sim(C.FIELD_STREET)
	var q := sim.players[8] as SimPlayer
	var p := sim.players[1] as SimPlayer
	sim.ball.owner = -1
	sim.ball.pos = Vector3(0, C.BALL_R, 0)
	sim.ball.vel = Vector3(-5, 0, 3)
	sim.ball.last_touch = 7
	sim.pass_target = q.index
	sim.pass_from = 7
	sim.pass_t = 1.0
	sim.visual_pass_from = 7
	sim.visual_pass_target = q.index
	sim.visual_pass_touch = sim.touch_id
	q.pos = Vector2(-4, 2)
	sim.ball_path = PackedVector3Array([Vector3(-3, C.BALL_R, 2)])
	runner.check(DefensiveTransition.live_pass_receiver(sim) == q.index, "confirmed opponent pass")
	var live := TeamAI.defensive_cover_spot(sim, p)
	sim.touch_id += 1
	runner.check(DefensiveTransition.live_pass_receiver(sim) == -1, "other contact cancels destination")
	var loose := TeamAI.defensive_cover_spot(sim, p)
	runner.check(live.distance_to(loose) > 0.1 and live.x <= sim.ball_flat().x, "cover anticipates verified pass while goal side")
	sim.visual_pass_touch = sim.touch_id
	q.knock_down()
	runner.check(DefensiveTransition.live_pass_receiver(sim) == -1, "unavailable receiver cannot reserve a lane")


func test_press_and_mark_targets_keep_inside_lane_and_flank() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		for team in 2:
			var sim := _sim(field)
			var p := sim.players[team * 6 + 2] as SimPlayer
			var rival := sim.players[(1 - team) * 6 + 1] as SimPlayer
			var direction := sim.attack_dir(team)
			rival.pos = Vector2.ZERO
			rival.vel = Vector2(-direction * 3.0, 0)
			sim.ball.owner = rival.index
			sim.ball.pos = Vector3(0, C.BALL_R, 0)
			p.pos = Vector2(direction * 4.0, 1.0)
			var press := DefensiveTransition.press_spot(sim, p)
			runner.check(press.x * direction < 0.0 and press.y > 0.0, "far wrong-side presser approaches inside shoulder")
			p.pos = Vector2(direction * 0.8, 0)
			var close := DefensiveTransition.press_spot(sim, p)
			runner.check(is_equal_approx(close.y, 0.0), "close presser targets ball without detour")
			var cover_spot := Vector2(-direction * 3.0, 0)
			var desired := cover_spot + Vector2(0, 0.5)
			var mark := DefensiveTransition.separate_from_cover(sim, p, desired, cover_spot)
			runner.check(mark.y > 0.0 and mark.distance_to(cover_spot) >= (2.48 if field == C.FIELD_STREET else 2.78), "mark keeps flank and separates from cover")
			runner.check(absf(mark.x) < sim.half_length() and absf(mark.y) < sim.half_width(), "mark inside field")


func test_street_cover_tracks_actual_goal_lane_and_tightens_near_goal() -> void:
	for team in 2:
		var sim := _sim(C.FIELD_STREET)
		var direction := sim.attack_dir(team)
		var goal := sim.own_goal(team)
		var p := sim.players[team * 6 + 2] as SimPlayer
		var rival := sim.players[(1 - team) * 6 + 1] as SimPlayer
		rival.vel = Vector2.ZERO
		rival.pos = goal + Vector2(direction * 4.0, 2.8)
		sim.ball.owner = rival.index
		sim.ball.pos = C.v3(rival.pos, C.BALL_R)
		var cover := TeamAI.defensive_cover_spot(sim, p)
		var on_lane := Geometry2D.get_closest_point_to_segment(cover, rival.pos, goal)
		runner.check(cover.distance_to(on_lane) < 0.001 and (cover.x - rival.pos.x) * direction <= 0.0, "goal-side central shooting lane protected")
		var deep_spacing := DefensiveTransition.street_mark_spacing(sim, team)
		var deep_pace := DefensiveTransition.street_cover_pace(sim, p)
		rival.pos = goal + Vector2(direction * 1.2, 1.8)
		sim.ball.pos = C.v3(rival.pos, C.BALL_R)
		cover = TeamAI.defensive_cover_spot(sim, p)
		on_lane = Geometry2D.get_closest_point_to_segment(cover, rival.pos, goal)
		runner.check(cover.distance_to(on_lane) < 0.001 and absf(cover.x) <= sim.half_length() - 0.9 + 0.001, "near-boundary clamp preserves shooting line")
		rival.pos = Vector2.ZERO
		sim.ball.pos = C.v3(rival.pos, C.BALL_R)
		runner.check(deep_spacing < DefensiveTransition.street_mark_spacing(sim, team), "deep marks remain compact")
		runner.check(deep_pace >= DefensiveTransition.street_cover_pace(sim, p) and deep_pace <= 1.0, "bounded recovery pace")
		runner.check(not p.is_gk(), "cover remains an ordinary outfield player")


func test_street_finishing_difficulty_remains_monotonic_at_close_range() -> void:
	var sim := _sim(C.FIELD_STREET)
	var previous := -1.0
	for difficulty in 4:
		sim.difficulty[0] = difficulty
		var desire := TeamAI.street_finish_desire(float(sim.level(0)["shoot"]), 3.0, 9.0, 3.0, true)
		runner.check(desire > previous and desire <= 0.98, "distinct bounded close-range preference for each difficulty")
		previous = desire
	var easy := TeamAI.street_finish_desire(0.35, 3.0, 9.0, 3.0, true)
	runner.check(easy >= 0.48 and easy < previous, "easy still attempts open goals without hard difficulty floor")
	runner.check(TeamAI.street_finish_desire(0.55, 8.0, 9.0, 3.0, false) < TeamAI.street_finish_desire(0.55, 3.0, 9.0, 3.0, true), "distant blocked option less attractive")
