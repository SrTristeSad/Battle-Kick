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
