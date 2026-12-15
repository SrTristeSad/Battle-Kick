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
		var target := sim._court_control_target(p) if field == C.FIELD_COURT else sim._street_dribble_target(p)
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


func test_shield_and_windup_keep_original_follow() -> void:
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
			runner.check(sim.ball_flat().is_equal_approx(start.lerp(target, 0.55)), "shield retains original geometry")
