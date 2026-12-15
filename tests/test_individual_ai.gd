extends RefCounted
var runner


func _sim(field: int) -> MatchSim:
	var pair := TeamFactory.quick_pair(763)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": [{"id": 0, "team": 0}], "difficulty": [1, 1]})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.human = -1
		p.pos = Vector2(-sim.half_length() + 2.0, -sim.half_width() + 0.7) if p.team == 0 else Vector2(sim.half_length() - 1.0, sim.half_width() - 0.7)
		p.vel = Vector2.ZERO
		p.set_state(C.ST_RUN, 0.0)
		p.facing = Vector2(sim.attack_dir(p.team), 0)
		p.touch_cd = 0.0
	sim.humans[0]["player"] = -1
	var carrier := sim.players[1] as SimPlayer
	carrier.pos = Vector2.ZERO
	sim.ball.owner = carrier.index
	sim.ball.pos = C.v3(carrier.pos, C.BALL_R)
	return sim


func test_individual_pass_avoids_blocked_lane() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var forward := sim.players[2] as SimPlayer
		var safe := sim.players[3] as SimPlayer
		forward.pos = Vector2(5, 0)
		safe.pos = Vector2(-3, 2.4)
		(sim.players[7] as SimPlayer).pos = Vector2(2, 0)
		(sim.players[8] as SimPlayer).pos = Vector2(0.8, -0.5)
		var option := TeamAI.individual_pass_option(sim, p, 1.0)
		runner.check(option.get("index", -1) == safe.index, "safe support chosen over blocked forward pass")
		safe.knock_down()
		option = TeamAI.individual_pass_option(sim, p, 1.0)
		runner.check(option.get("index", -1) != safe.index, "fallen teammate excluded")


func test_ai_uses_same_lead_for_decision_and_pass() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		q.pos = Vector2(5, 0)
		q.vel = Vector2(0, 3)
		for obj in sim.team_players(0, true):
			var mate := obj as SimPlayer
			if mate.index != p.index and mate.index != q.index:
				mate.knock_down()
		var option := TeamAI.individual_pass_option(sim, p, 3.0)
		var expected := sim.controlled_pass_aim(sim.ball_flat(), q.pos, q.vel, C.KICK_WINDUP)
		var aim: Vector2 = option.get("aim", Vector2.ZERO)
		runner.check(option.get("index", -1) == q.index and aim.is_equal_approx(expected), "planned target anticipates motion")
		runner.check(sim.pass_aim(p, q).is_equal_approx(aim), "execution uses planned aim")
		sim.pass_to(p, q)
		runner.check(p.pending_kind == "pass" and sim.pass_target == q.index, "real pass committed")


func test_individual_shot_prefers_uncovered_side() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		p.pos = Vector2(sim.half_length() - 5.0, 0)
		sim.ball.pos = C.v3(p.pos, C.BALL_R)
		var rival := sim.players[7] as SimPlayer
		var width := C.goal_half_width(field)
		rival.pos = Vector2(sim.half_length() - 0.6, width * 0.45)
		if field == C.FIELD_COURT:
			sim.keeper(1).pos = Vector2(sim.half_length() - 0.6, width * 0.45)
		var shot := TeamAI.individual_shot_option(sim, p)
		runner.check(float(shot["aim"]) < 0.0, "selects less defended side of goal")
		runner.check(absf(float(shot["aim"])) < width, "aim within goal posts")


func test_dribble_avoids_blocker_and_respects_skill_resources() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		(sim.players[7] as SimPlayer).pos = Vector2(1.8, 0)
		(sim.players[8] as SimPlayer).pos = Vector2(1.8, -1.0)
		var direction := TeamAI.individual_dribble_direction(sim, p)
		runner.check(direction.y > 0.3 and direction.x > 0.0, "carrier cuts away from blocked corridor")
		var before := p.resistance
		runner.check(TeamAI._individual_skill(sim, p, direction, 1.8, sim.level(0)), "valid cut uses real skill")
		runner.check(p.skill_t > 0.0 and is_equal_approx(p.resistance, before - C.SKILL_COST), "normal resistance cost")
		runner.check(not TeamAI._individual_skill(sim, p, direction, 1.8, sim.level(0)), "cooldown prevents spam")
		p.skill_t = 0.0
		p.skill_cd = 0.0
		p.resistance = C.SKILL_COST
		runner.check(not TeamAI._individual_skill(sim, p, direction, 1.8, sim.level(0)), "keeps defensive resistance reserve")
		p.pos = Vector2(sim.half_length() - 0.4, sim.half_width() - 0.4)
		direction = TeamAI.individual_dribble_direction(sim, p)
		runner.check(direction.y < 0.0, "turns inward at corner")


func test_interactive_carrier_recycles_ball_under_pressure() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		q.pos = Vector2(-3.5, 2.4)
		(sim.players[3] as SimPlayer).knock_down()
		(sim.players[7] as SimPlayer).pos = Vector2(1.2, 0.0)
		p.think_t = 0.0
		TeamAI.think(sim, p, C.TICK)
		runner.check(p.pending_kind == "pass" and sim.pass_target == q.index, "real AI chooses safe backward outlet")
		runner.check(p.state == C.ST_KICK and sim.ball.owner == p.index, "original kick timing preserved")
