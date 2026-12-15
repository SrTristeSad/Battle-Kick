extends RefCounted
var runner


func _sim(field: int = C.FIELD_STREET) -> MatchSim:
	var teams := TeamFactory.quick_pair(92)
	var sim := MatchSim.new()
	sim.setup(teams[0], teams[1], {"field_type": field, "street_combat": true, "traffic": false})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(-10, -3)
	return sim


func test_street_close_control_and_running_touches() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	p.pos = Vector2.ZERO
	p.facing = Vector2.RIGHT
	p.vel = Vector2.ZERO
	sim.ball.owner = p.index
	var close := sim._street_dribble_target(p)
	runner.check(is_equal_approx(close.x, C.STREET_DRIBBLE_CLOSE), "slow player keeps ball close")
	p.vel = Vector2.RIGHT * p.max_speed()
	var fast := sim._street_dribble_target(p)
	runner.check(is_equal_approx(fast.x, C.STREET_DRIBBLE_RUN), "running touch extends forward")
	runner.check(fast.length() < C.STREET_DRIBBLE_RUN + 0.02, "touch stays near feet")
	var prior := fast.y
	sim.time_played += 0.13
	runner.check(absf(sim._street_dribble_target(p).y - prior) > 0.01, "alternates foot position deterministically")


func test_body_shielding_respects_space_and_exposure() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	var rival := sim.players[7] as SimPlayer
	p.pos = Vector2.ZERO
	p.facing = Vector2.RIGHT
	rival.pos = Vector2(1.0, 0.0)
	sim.ball.owner = p.index
	p.blocking = true
	var target := sim._street_dribble_target(p)
	runner.check(sim.is_shielding(p) and target.x < -0.3, "ball shielded behind body")
	runner.check(is_equal_approx(sim._street_steal_multiplier(p, rival, target), C.STREET_SHIELD_STEAL_MUL), "body shield reduces automatic steal")
	runner.check(sim._street_steal_multiplier(p, rival, Vector2(0.5, 0)) == 1.0, "exposed ball remains stealable")
	p.blocking = false
	runner.check(is_equal_approx(sim._street_steal_multiplier(p, rival, target), C.STREET_BODY_STEAL_MUL), "body position alone helps")
	p.pos = Vector2(0, C.STREET_HZ - C.PLAYER_R)
	rival.pos = p.pos - Vector2(0, 0.9)
	p.blocking = true
	target = sim._street_dribble_target(p)
	runner.check(absf(target.y) <= C.STREET_HZ - C.BALL_R, "shield chooses a legal foot at curb")
	p.set_state(C.ST_STAGGER, 0.2)
	runner.check(not sim.is_shielding(p), "stagger cancels shielding")


func test_shielding_does_not_auto_score() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	p.pos = Vector2(C.STREET_HX - C.PLAYER_R, 0)
	p.facing = Vector2.RIGHT
	p.blocking = true
	sim.ball.owner = p.index
	sim.ball.pos = C.v3(p.pos, C.BALL_R)
	sim._keep_ball_with_owner()
	runner.check(sim.ball.owner == p.index, "shield at goal is not auto release")
	p.blocking = false
	sim._keep_ball_with_owner()
	runner.check(sim.ball.owner == p.index and sim.ball.in_goal == 0, "stationary player cannot force goal")
	sim.ball.pos = Vector3(sim.half_length() - C.BALL_R, C.BALL_R, 0)
	p.vel = Vector2(0, 4)
	sim._keep_ball_with_owner()
	runner.check(sim.ball.owner == p.index, "sideways momentum cannot force goal")
	p.vel = Vector2(4, 0)
	var contact := Vector3(sim.half_length() - C.BALL_R, C.BALL_R, 0)
	sim.ball.pos = contact
	sim._keep_ball_with_owner()
	runner.check(sim.ball.owner == -1 and sim.ball.pos == contact and sim.ball.vel == Vector3(4, 0, 0) and sim.ball.last_touch == p.index, "forward dribble releases with actual momentum")
	for i in 30:
		sim.ball.step(C.TICK)
		if sim.ball.in_goal != 0:
			break
	runner.check(sim.ball.in_goal == 1, "physical crossing can still score")


func test_short_street_pass_and_unavailable_receiver() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	var q := sim.players[2] as SimPlayer
	var third := sim.players[3] as SimPlayer
	p.pos = Vector2.ZERO
	p.facing = Vector2.RIGHT
	q.pos = Vector2(1.5, 0)
	third.pos = Vector2(-4, 0)
	runner.check(sim.choose_pass_target(p, Vector2.RIGHT) == q.index, "near teammate selectable")
	q.set_state(C.ST_DOWN, 1.0)
	runner.check(sim.choose_pass_target(p, Vector2.RIGHT) == -1, "downed teammate not a pass target")
	q.set_state(C.ST_RUN, 0.0)
	sim.ball.owner = p.index
	sim.ball.pos = Vector3(0.5, C.BALL_R, 0)
	sim.pass_to(p, q)
	runner.check(p.pending_kind == "pass" and p.pending_v.length() < C.PASS_MIN and p.pending_v.y < 0.2, "short pass is softer and lower")
	var court := _sim(C.FIELD_COURT)
	var cp := court.players[1] as SimPlayer
	var cq := court.players[2] as SimPlayer
	cp.pos = Vector2.ZERO
	cq.pos = Vector2(1.5, 0)
	cp.blocking = true
	court.ball.owner = cp.index
	runner.check(not court.is_shielding(cp) and court.choose_pass_target(cp, Vector2.RIGHT) == -1, "court keeps existing pass and guard rules")
