extends RefCounted
var runner


func _sim(field: int) -> MatchSim:
	var pair := TeamFactory.quick_pair(427)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": [{"id": 0, "team": 0}]})
	sim.phase = C.PH_PLAY
	return sim


func test_controlled_braking_and_reversal() -> void:
	var sim := _sim(C.FIELD_STREET)
	var p := sim.players[1] as SimPlayer
	var initial := Vector2.RIGHT * p.max_speed()
	p.vel = initial
	p.steer(Vector2.ZERO, C.TICK)
	var ordinary := p.vel.length()
	p.vel = initial
	p.steer_controlled(Vector2.ZERO, C.TICK)
	runner.check(p.vel.length() < ordinary and p.vel.x >= 0.0, "human brakes more promptly without reversing")
	p.vel = initial
	p.steer(Vector2.LEFT * p.max_speed(), C.TICK)
	ordinary = p.vel.x
	p.vel = initial
	p.steer_controlled(Vector2.LEFT * p.max_speed(), C.TICK)
	runner.check(p.vel.x < ordinary, "direction reversal reacts faster")
	for i in 120:
		p.steer_controlled(Vector2.LEFT * p.max_speed(), C.TICK)
	runner.check(p.vel.is_equal_approx(Vector2.LEFT * p.max_speed()), "no acceleration beyond top speed")
	p.steer_controlled(Vector2.ZERO, 1.0)
	runner.check(p.vel == Vector2.ZERO, "braking settles without overshoot")


func test_controlled_ball_running_touch_both_modes() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		p.human = 0
		p.pos = Vector2.ZERO
		p.facing = Vector2.RIGHT
		p.vel = Vector2.RIGHT * p.max_speed() * C.CARRY_SPEED_MUL
		sim.ball.owner = p.index
		var target := DribbleControl.target(p, field)
		var current := target - p.vel * C.TICK
		var legacy := current.lerp(target, 0.55)
		sim.ball.pos = C.v3(current, C.BALL_R)
		sim._keep_ball_with_owner()
		runner.check(sim.ball_flat().distance_to(target) < legacy.distance_to(target), "less trailing behind the running touch")
		runner.check(sim.ball.owner == p.index and is_equal_approx(sim.ball.pos.y, C.BALL_R), "ground possession preserved")
		p.vel = Vector2.ZERO
		p.facing = Vector2.LEFT
		sim.ball.pos = C.v3(Vector2(4, 1), C.BALL_R)
		sim._keep_ball_with_owner()
		runner.check(sim.ball_flat().distance_to(p.pos) <= C.CONTROL_BALL_MAX_REACH + 0.001, "control stays within reach")
		p.pos = Vector2(0, sim.half_width() - C.PLAYER_R)
		p.vel = Vector2.DOWN * p.max_speed()
		p.facing = Vector2.DOWN
		sim.ball.pos = C.v3(p.pos, C.BALL_R)
		sim._keep_ball_with_owner()
		runner.check(absf(sim.ball.pos.z) <= sim.half_width() - C.BALL_R + 0.001, "ball stays within legal field")


func test_court_footwork_keeps_stationary_offset_and_alternates() -> void:
	var sim := _sim(C.FIELD_COURT)
	var p := sim.players[1] as SimPlayer
	p.pos = Vector2.ZERO
	p.facing = Vector2.RIGHT
	p.vel = Vector2.ZERO
	runner.check(sim._court_control_target(p).is_equal_approx(Vector2(C.DRIBBLE_OFFSET, 0)), "stationary foot position unchanged")
	p.vel = Vector2.RIGHT * p.max_speed()
	var first := sim._court_control_target(p)
	runner.check(is_equal_approx(first.x, C.COURT_DRIBBLE_RUN), "running touch extends ahead")
	sim.time_played += 0.2
	var second := sim._court_control_target(p)
	runner.check(absf(second.y - first.y) > 0.01, "running feet alternate with simulation time")


func test_windup_keeps_original_follow_and_manual_guard_uses_new_footwork() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		p.human = 0
		p.pos = Vector2.ZERO
		p.facing = Vector2.RIGHT
		p.vel = Vector2.RIGHT * p.max_speed() * C.CARRY_SPEED_MUL
		sim.ball.owner = p.index
		p.set_state(C.ST_KICK, 0.3)
		var target := sim._street_dribble_target(p) if field == C.FIELD_STREET else p.pos + p.facing * C.DRIBBLE_OFFSET
		var start := Vector2(0.2, 0)
		sim.ball.pos = C.v3(start, C.BALL_R)
		sim._keep_ball_with_owner()
		runner.check(sim.ball_flat().is_equal_approx(start.lerp(target, 0.55)), "windup uses original controlled touch")
		if field == C.FIELD_STREET:
			p.set_state(C.ST_RUN, 0.0)
			p.blocking = true
			target = sim._street_dribble_target(p)
			sim.ball.pos = C.v3(start, C.BALL_R)
			sim._keep_ball_with_owner()
			var expected := MatchSim.controlled_ball_step(start, target, p.pos, p.vel)
			expected = DribbleControl.arc_follow(start, target, p.pos, p.vel, expected, C.TICK)
			runner.check(sim.ball_flat().is_equal_approx(expected), "manual guard uses bounded footwork")
			p.human = -1
			target = sim._street_dribble_target(p)
			sim.ball.pos = C.v3(start, C.BALL_R)
			sim._keep_ball_with_owner()
			runner.check(sim.ball_flat().is_equal_approx(start.lerp(target, 0.55)), "AI guard retains original follow")


func test_pressure_touch_requires_deliberate_escape_and_preserves_reach() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var rival := sim.players[7] as SimPlayer
		p.human = 0
		p.pos = Vector2.ZERO
		p.facing = Vector2.RIGHT
		p.vel = Vector2.ZERO
		rival.pos = Vector2(0.9, 0.0)
		rival.set_state(C.ST_RUN, 0.0)
		var ordinary := DribbleControl.target(p, field)
		p.control_move = Vector2.ZERO
		runner.check(DribbleControl.pressure_offset(p, ordinary, rival) == Vector2.ZERO, "no automatic dodge at rest")
		p.control_move = Vector2.RIGHT
		runner.check(DribbleControl.pressure_offset(p, ordinary, rival) == Vector2.ZERO, "approaching defender gets no escape assist")
		p.control_move = Vector2.LEFT
		var bias := DribbleControl.pressure_offset(p, ordinary, rival)
		runner.check(bias.x < 0.0 and bias.length() <= DribbleControl.PRESSURE_BIAS_MAX + 0.0001, "deliberate cut shortens exposed touch")
		p.pressure_bias = DribbleControl.pressure_step(Vector2.ZERO, bias, C.TICK)
		runner.check(p.pressure_bias.length() < bias.length(), "bias applied gradually")
		var target := DribbleControl.pressure_target(p, ordinary)
		runner.check(target.distance_to(p.pos) <= ordinary.length() + 0.0001 and target.distance_to(rival.pos) > ordinary.distance_to(rival.pos), "closer foot and more clearance without increased reach")
		rival.pos = Vector2(3, 0)
		runner.check(DribbleControl.pressure_offset(p, ordinary, rival) == Vector2.ZERO, "far defender ignored")
		for i in 10:
			p.pressure_bias = DribbleControl.pressure_step(p.pressure_bias, Vector2.ZERO, C.TICK)
		runner.check(p.pressure_bias == Vector2.ZERO and DribbleControl.pressure_target(p, ordinary).is_equal_approx(ordinary), "ordinary footwork restored")
		p.pressure_bias = bias
		p.set_state(C.ST_KICK, C.KICK_WINDUP)
		runner.check(p.pressure_bias == Vector2.ZERO, "windup clears transient bias")


func test_pressure_footwork_does_not_grant_possession_or_guard() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var rival := sim.players[7] as SimPlayer
		for obj in sim.players:
			(obj as SimPlayer).pos = Vector2(-5, -3)
		p.human = 0
		p.pos = Vector2.ZERO
		p.vel = Vector2.ZERO
		p.facing = Vector2.RIGHT
		p.control_move = Vector2.LEFT
		rival.pos = Vector2(0.9, 0)
		rival.facing = Vector2.LEFT
		sim.ball.owner = p.index
		sim.ball.pos = C.v3(DribbleControl.target(p, field), C.BALL_R)
		p.steal_guard = 0.0
		var reach := p.max_speed()
		var resistance := p.resistance
		sim._keep_ball_with_owner()
		runner.check(p.pressure_bias.x < 0.0 and p.steal_guard == 0.0, "pressure touch adds no invulnerability")
		runner.check(p.max_speed() == reach and p.resistance == resistance and not p.blocking, "no hidden stat or resource change")
		sim._steals(100.0)
		runner.check(sim.ball.owner == rival.index and p.pressure_bias == Vector2.ZERO, "real exposed-foot steal still possible")
