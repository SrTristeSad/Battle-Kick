extends RefCounted
var runner


func _sim(field: int) -> MatchSim:
	var pair := TeamFactory.quick_pair(1932)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": [{"id": 0, "team": 0}]})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.human = -1
		p.vel = Vector2.ZERO
		p.pos = Vector2(-8, -3)
		p.set_state(C.ST_RUN, 0.0)
	sim.humans[0]["player"] = -1
	var p := sim.players[1] as SimPlayer
	sim._give_control(sim.humans[0], p)
	p.pos = Vector2.ZERO
	p.facing = Vector2.RIGHT
	sim.ball.owner = p.index
	sim.ball.pos = C.v3(Vector2(C.DRIBBLE_OFFSET, 0), C.BALL_R)
	return sim


func test_dribble_phase_follows_distance_not_absolute_clock() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		p.vel = Vector2.RIGHT * p.max_speed() * C.CARRY_SPEED_MUL
		var initial := DribbleControl.target(p, field)
		sim.time_played += 300.0
		runner.check(DribbleControl.target(p, field).is_equal_approx(initial), "absolute clock cannot jump touch cadence")
		var before := p.pos
		sim._integrate_players(C.TICK)
		var expected := DribbleControl.advance_phase(0.0, p.pos.distance_to(before), field)
		runner.check(is_equal_approx(p.dribble_phase, expected) and p.dribble_phase > 0.0, "travel advances phase")
		var saved := p.dribble_phase
		p.vel = Vector2.ZERO
		sim._integrate_players(C.TICK)
		runner.check(is_equal_approx(p.dribble_phase, saved), "stationary cadence does not advance")
		runner.check(DribbleControl.advance_phase(saved, 20.0, field) == saved, "teleport not a stride")
		sim.start_kickoff(0)
		runner.check(p.dribble_phase == 0.0 and p.control_move == Vector2.ZERO, "reset clears footwork")


func test_diagonal_turn_response_is_continuous_and_speed_bounded() -> void:
	var vel := Vector2.RIGHT * 5.0
	var straight := DribbleControl.steering_response(vel, vel)
	var diagonal := DribbleControl.steering_response(vel, vel.rotated(PI / 3.0))
	var perpendicular := DribbleControl.steering_response(vel, Vector2.DOWN * 5.0)
	runner.check(straight == 1.0 and diagonal > straight and diagonal < perpendicular, "gradual directional response")
	runner.check(is_equal_approx(perpendicular, C.CONTROL_TURN_MUL), "existing maximum turn assist")
	var sim := _sim(C.FIELD_COURT)
	var p := sim.players[1] as SimPlayer
	for i in 120:
		p.steer_controlled(Vector2.from_angle(float(i) * 0.25) * p.max_speed(), C.TICK)
		runner.check(p.vel.length() <= p.max_speed() + 0.001, "no artificial speed from rapid turns")


func test_cut_shortens_touch_and_arc_avoids_body_centre() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		p.vel = Vector2.RIGHT * p.max_speed()
		p.control_move = Vector2.RIGHT
		var straight := DribbleControl.target(p, field)
		p.control_move = Vector2.LEFT
		var cut := DribbleControl.target(p, field)
		runner.check(cut.length() < straight.length() and cut.length() >= C.STREET_DRIBBLE_CLOSE, "sharp turn tightens touch")
		var current := Vector2(0.6, 0)
		var target := Vector2(-0.55, 0)
		for i in 15:
			var ordinary := MatchSim.controlled_ball_step(current, target, Vector2.ZERO, Vector2.ZERO)
			current = DribbleControl.arc_follow(current, target, Vector2.ZERO, Vector2.ZERO, ordinary, C.TICK)
			runner.check(current.length() >= DribbleControl.ARC_MIN_RADIUS - 0.001 and current.length() <= C.CONTROL_BALL_MAX_REACH, "turn moves around feet within reach")
		runner.check(current.distance_to(target) < 0.04, "opposite foot reached")
		p.pos = Vector2(0, sim.half_width() - C.PLAYER_R)
		p.facing = Vector2.DOWN
		sim.ball.pos = C.v3(p.pos + Vector2(0, -0.5), C.BALL_R)
		sim._keep_ball_with_owner()
		runner.check(sim.ball.owner == p.index and absf(sim.ball.pos.z) <= sim.half_width() - C.BALL_R, "curb stays legal")


func test_football_action_wins_over_simultaneous_skill_without_cost() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		for action in ["pass", "shoot", "lob"]:
			var sim := _sim(field)
			var p := sim.players[1] as SimPlayer
			var inp := InputFrame.new()
			inp.move = Vector2.RIGHT
			inp.skill_pressed = true
			match action:
				"pass":
					inp.pass_pressed = true
				"shoot":
					inp.shoot_pressed = true
					inp.shoot_released = true
				"lob":
					inp.lob_pressed = true
			sim.humans[0]["input"] = inp
			var resistance := p.resistance
			sim._human_control(sim.humans[0], C.TICK)
			runner.check(p.state == C.ST_KICK and p.pending_kind == ("shot" if action == "shoot" else action), "requested football action remains")
			runner.check(p.resistance == resistance and p.skill_cd == 0.0 and int(sim.stats[0]["skills"]) == 0, "no wasted feint or false statistic")


func test_turn_lean_is_bounded_and_footwork_clears_on_transfer() -> void:
	runner.check(DribbleControl.lean_target(0.0, PI, 10.0, C.TICK) <= DribbleControl.LEAN_MAX, "body bank bounded")
	runner.check(DribbleControl.lean_target(0.0, 1.0, 0.0, C.TICK) == 0.0 and DribbleControl.lean_target(0.0, 1.0, 5.0, 0.0) == 0.0, "idle and frozen pose")
	runner.check(absf(DribbleControl.lean_target(deg_to_rad(179.0), deg_to_rad(-179.0), 5.0, C.TICK)) < 0.05, "short turn across angle wrap")
	var sim := _sim(C.FIELD_STREET)
	var p := sim.players[1] as SimPlayer
	var q := sim.players[2] as SimPlayer
	p.dribble_phase = 1.3
	p.control_move = Vector2.DOWN
	q.dribble_phase = 2.0
	sim._give_control(sim.humans[0], q)
	runner.check(p.dribble_phase == 0.0 and q.dribble_phase == 0.0 and p.control_move == Vector2.ZERO, "controller transfer resets both phases")
	q.dribble_phase = 2.0
	q.set_state(C.ST_STAGGER, 0.2)
	runner.check(q.dribble_phase == 0.0 and q.control_move == Vector2.ZERO, "hit clears ordinary footwork")
	var view := PlayerView.new()
	view.run_lean = 0.12
	view.facing_sample_valid = true
	view.reset_presentation()
	runner.check(view.run_lean == 0.0 and not view.facing_sample_valid, "replay cannot inherit lean")
	view.free()


func test_manual_street_shield_protects_against_more_than_nearest_rival() -> void:
	for side: float in [-1.0, 1.0]:
		var sim := _sim(C.FIELD_STREET)
		var p := sim.players[1] as SimPlayer
		var a := sim.players[7] as SimPlayer
		var b := sim.players[8] as SimPlayer
		p.pos = Vector2.ZERO
		p.facing = Vector2(side, 0.0)
		p.blocking = true
		a.pos = Vector2(side * 0.80, 0.0)
		b.pos = Vector2(-side * 1.05, 0.0)
		sim.ball.pos = C.v3(p.facing * C.STREET_SHIELD_OFFSET, C.BALL_R)
		var legacy := -p.facing * C.STREET_SHIELD_OFFSET
		var target := sim._street_dribble_target(p)
		var old_clearance := minf(legacy.distance_to(a.pos), legacy.distance_to(b.pos))
		var clearance := minf(target.distance_to(a.pos), target.distance_to(b.pos))
		runner.check(clearance > old_clearance + 0.15, "shield considers the second marker instead of exposing ball behind carrier")
		runner.check(is_equal_approx(target.distance_to(p.pos), C.STREET_SHIELD_OFFSET) and absf(target.y) > 0.25, "uses a lateral foot with unchanged reach")
		runner.check(sim._street_steal_multiplier(p, a, a.pos) == 1.0, "an exposed ball remains vulnerable")
		b.set_state(C.ST_DOWN, 1.0)
		var single := sim._street_dribble_target(p)
		runner.check(single.x * side < -0.30, "downed marker no longer determines shield foot")
		p.human = -1
		b.set_state(C.ST_RUN, 0.0)
		var ai_target := sim._street_dribble_target(p)
		runner.check(ai_target.is_equal_approx(legacy), "AI retains original nearest-marker rule")


func test_manual_street_shield_arc_keeps_ball_outside_body_and_no_free_reward() -> void:
	for side: float in [-1.0, 1.0]:
		var sim := _sim(C.FIELD_STREET)
		var p := sim.players[1] as SimPlayer
		var rival := sim.players[7] as SimPlayer
		p.pos = Vector2.ZERO
		p.facing = Vector2(side, 0.0)
		p.vel = Vector2.ZERO
		p.blocking = true
		rival.pos = p.facing * 1.0
		sim.ball.pos = C.v3(p.facing * C.STREET_SHIELD_OFFSET, C.BALL_R)
		var touch := sim.touch_id
		var resource := p.resistance
		var energy := p.power_energy
		for i in 24:
			sim._keep_ball_with_owner()
			var offset := sim.ball_flat() - p.pos
			runner.check(offset.length() >= DribbleControl.ARC_MIN_RADIUS - 0.001 and offset.length() <= C.CONTROL_BALL_MAX_REACH, "guard changes foot around body inside normal reach")
			runner.check(sim.ball.owner == p.index and sim.touch_id == touch and p.pos == Vector2.ZERO and p.vel == Vector2.ZERO, "no free move or possession event")
		runner.check(sim.ball_flat().dot(p.facing) < -0.30, "ball eventually reaches protected foot")
		runner.check(p.resistance == resource and p.power_energy == energy and p.skill_t == 0.0, "no invented skill cost or power gain")


func test_manual_shield_legal_foot_near_curbs_and_no_threat() -> void:
	var sim := _sim(C.FIELD_STREET)
	var p := sim.players[1] as SimPlayer
	var limit := Vector2(sim.half_length() - C.BALL_R, sim.half_width() - C.BALL_R)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			p.pos = Vector2(sx * (sim.half_length() - C.PLAYER_R), sz * (sim.half_width() - C.PLAYER_R))
			p.facing = Vector2(sx, sz).normalized()
			var threats: Array[Vector2] = [p.pos - Vector2(sx, sz)]
			var target := DribbleControl.shield_target(p, threats, p.pos + p.facing * 0.43, limit)
			runner.check(absf(target.x) <= limit.x and absf(target.y) <= limit.y, "guard selects legal foot at corners")
			runner.check(is_equal_approx(target.distance_to(p.pos), C.STREET_SHIELD_OFFSET), "legal candidate preserves normal shield radius")
	p.pos = Vector2.ZERO
	p.facing = Vector2.RIGHT
	var empty: Array[Vector2] = []
	runner.check(DribbleControl.shield_target(p, empty, Vector2.LEFT * 0.48, limit).is_equal_approx(Vector2.RIGHT * C.STREET_SHIELD_OFFSET), "without marker no unnecessary protection bias")
