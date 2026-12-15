extends RefCounted
var runner


func _sim(field: int = C.FIELD_COURT) -> MatchSim:
	var pair := TeamFactory.quick_pair(281)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": [{"id": 0, "team": 0}]})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.human = -1
		p.vel = Vector2.ZERO
		p.pos = Vector2(0, sim.half_width() - 1.0)
		p.set_state(C.ST_RUN, 0.0)
		p.touch_cd = 0.0
	sim.humans[0]["player"] = -1
	sim.ball.owner = -1
	return sim


func test_interception_accounts_for_running_direction() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		p.pos = Vector2.ZERO
		var target := Vector2(4, 0)
		var speed := p.max_speed()
		p.vel = Vector2.RIGHT * speed
		var forward := MatchSim.interception_reach(p, target, 0.2, speed)
		p.vel = Vector2.ZERO
		var stationary := MatchSim.interception_reach(p, target, 0.2, speed)
		p.vel = Vector2.LEFT * speed
		var backward := MatchSim.interception_reach(p, target, 0.2, speed)
		runner.check(forward > stationary and stationary > backward, "turning and acceleration cost time")
		runner.check(forward <= speed * 0.2 + C.CONTROL_DIST + 0.001, "no superhuman interception reach")
		sim.ball_path = PackedVector3Array([Vector3(0.85, C.BALL_R, 0), Vector3(0.95, C.BALL_R, 0)])
		p.vel = Vector2.RIGHT * speed
		var first := sim.intercept_time(p)
		p.vel = Vector2.LEFT * speed
		runner.check(sim.intercept_time(p) > first, "chase ordering respects current momentum")


func test_keeper_goal_prediction_reads_real_threats() -> void:
	for team in 2:
		var sim := _sim()
		var keeper := sim.keeper(team)
		var goal := sim.own_goal(team)
		var dir := sim.attack_dir(team)
		sim.ball.pos = Vector3(goal.x + dir * 8.0, C.BALL_R, 0)
		sim.ball.vel = Vector3(-dir * 22.0, 0, 1.0)
		var threat := sim.keeper_goal_threat(keeper)
		runner.check(not threat.is_empty() and float(threat.get("t", 0.0)) > 0.0 and float(threat.get("z", 0.0)) > 0.0, "real shot approaching keeper line")
		sim.ball.vel = Vector3(dir * 22.0, 0, 0)
		runner.check(sim.keeper_goal_threat(keeper).is_empty(), "ball moving away")
		sim.ball.vel = Vector3(-dir * 3.0, 0, 0)
		runner.check(sim.keeper_goal_threat(keeper).is_empty(), "rolling ball stops before goal")
		sim.ball.vel = Vector3(-dir * 22.0, 16, 0)
		runner.check(sim.keeper_goal_threat(keeper).is_empty(), "ball above crossbar")
		sim.ball.pos.z = C.GOAL_HW + 1.5
		sim.ball.vel = Vector3(-dir * 22.0, 0, 0)
		runner.check(sim.keeper_goal_threat(keeper).is_empty(), "wide shot not treated as goal")


func test_keeper_reaction_and_single_dive_per_touch() -> void:
	var sim := _sim()
	var p := sim.keeper(0)
	var goal := sim.own_goal(0)
	p.pos = goal + Vector2(C.GK_LINE_OFFSET, 0)
	sim.ball.pos = Vector3(goal.x + 5.0, C.BALL_R, 1.7)
	sim.ball.vel = Vector3(-20, 0, 0)
	sim.touch_id = 7
	sim.tick_n = 100
	sim._keeper_ai(p, C.TICK)
	runner.check(p.gk_read_tick == 100 and p.state == C.ST_RUN, "first sight starts reaction clock")
	runner.check(MatchSim.keeper_reaction_ticks(MatchSim.DIFF[0]) > MatchSim.keeper_reaction_ticks(MatchSim.DIFF[3]), "difficulty affects reaction, not hitbox")
	p.gk_read_err = 0.0
	sim.tick_n += MatchSim.keeper_reaction_ticks(sim.level(0))
	sim._keeper_ai(p, C.TICK)
	runner.check(p.state == C.ST_DIVE and p.gk_dive_touch == 7, "reacts after delay")
	p.set_state(C.ST_RUN, 0.0)
	p.vel = Vector2.ZERO
	sim._keeper_ai(p, C.TICK)
	runner.check(p.state == C.ST_RUN, "does not dive repeatedly for same ball")


func test_keeper_claim_does_not_abandon_goal_for_opponent_or_teammate() -> void:
	var sim := _sim()
	var p := sim.keeper(0)
	var goal := sim.own_goal(0)
	p.pos = goal + Vector2(1, 0)
	sim.ball.pos = Vector3(goal.x + 3.0, C.BALL_R, 0)
	sim.ball.vel = Vector3.ZERO
	sim.ball_path = sim.ball.predict(MatchSim.PATH_N, MatchSim.PATH_DT)
	runner.check(sim.keeper_should_claim(p), "uncontested loose ball can be collected")
	var opponent := sim.players[7] as SimPlayer
	opponent.pos = sim.ball_flat()
	runner.check(not sim.keeper_should_claim(p), "opponent reaches loose ball first")
	opponent.pos = Vector2.ZERO
	sim.pass_target = 2
	runner.check(not sim.keeper_should_claim(p), "does not steal own team's intended pass")


func test_cover_tracks_carrier_without_leaving_goal_side() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		for team in 2:
			var sim := _sim(field)
			var p := sim.players[team * 6 + 1] as SimPlayer
			var rival := sim.players[(1 - team) * 6 + 2] as SimPlayer
			rival.pos = Vector2.ZERO
			rival.vel = Vector2(0, 4)
			sim.ball.owner = rival.index
			sim.ball.pos = C.v3(rival.pos, C.BALL_R)
			var target := TeamAI.defensive_cover_spot(sim, p)
			runner.check(target.x * sim.attack_dir(team) < 0.0 and target.y > 0.0, "covers inside lane of advancing opponent")
			runner.check(absf(target.x) < sim.half_length() and absf(target.y) < sim.half_width(), "cover stays in play")
			if field == C.FIELD_STREET:
				runner.check(not sim.keeper(team).active and sim.keeper_goal_threat(sim.keeper(team)).is_empty(), "street does not gain goalkeepers")


func test_keeper_handling_depends_on_speed_height_and_dive() -> void:
	runner.check(MatchSim.keeper_can_hold(12.0, 0.5, 0.2, 1.0, false), "central manageable shot")
	runner.check(not MatchSim.keeper_can_hold(24.0, 1.0, 0.2, 1.0, false), "powerful shot must be parried")
	runner.check(not MatchSim.keeper_can_hold(12.0, 0.5, 0.95, 1.0, true), "extended dive cannot hold")
	runner.check(not MatchSim.keeper_can_hold(12.0, 0.5, 0.2, 2.3, false), "high contact must be parried")
	runner.check(MatchSim.keeper_can_hold(17.0, 1.0, 0.2, 1.0, false) and not MatchSim.keeper_can_hold(17.0, 0.0, 0.2, 1.0, false), "handling skill matters")


func test_keeper_dive_recovers_without_combat_knockdown() -> void:
	var sim := _sim()
	for team in 2:
		var p := sim.keeper(team)
		var side := 1 if team == 0 else -1
		p.set_state(C.ST_DIVE, C.TICK * 0.5, side)
		p.vel = Vector2(0, float(side) * 3.0)
		sim._update_state(p, C.TICK)
		runner.check(p.state == C.ST_RECOVER and p.anim == side, "keeper uses directional recovery")
		runner.check(not p.can_act() and not p.can_touch() and p.vel == Vector2.ZERO, "cannot save again while grounded")
		sim._update_state(p, C.GK_RECOVER_TIME + C.TICK)
		runner.check(p.state == C.ST_RUN and p.can_act(), "keeper returns to play")


func test_keeper_guards_shooting_angle_without_leaving_goal() -> void:
	for team in 2:
		var sim := _sim()
		var goal := sim.own_goal(team)
		var direction := sim.attack_dir(team)
		var spot := MatchSim.keeper_guard_spot(goal, goal + Vector2(direction * 6.0, 7.0), direction, C.GOAL_HW)
		runner.check((spot.x - goal.x) * direction <= 2.61 and (spot.x - goal.x) * direction >= C.GK_LINE_OFFSET, "keeper stays near line")
		runner.check(spot.y > 0.0 and spot.y <= C.GOAL_HW - 0.24, "covers near post without leaving mouth")
