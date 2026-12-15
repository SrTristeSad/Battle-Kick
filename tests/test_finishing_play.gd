extends RefCounted
var runner


func _sim(field: int) -> MatchSim:
	var pair := TeamFactory.quick_pair(640)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": [{"id": 0, "team": 0}]})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(-sim.half_length() + 1.0, -sim.half_width() + 0.85)
		p.vel = Vector2.ZERO
		p.facing = Vector2.RIGHT
		p.human = -1
		p.touch_cd = 0.0
		p.set_state(C.ST_RUN, 0.0)
		p.clear_buffer()
	sim.humans[0]["player"] = -1
	var shooter := sim.players[1] as SimPlayer
	shooter.pos = sim.goal_pos(0) - Vector2(5, 0)
	sim.ball.owner = shooter.index
	sim.ball.pos = C.v3(shooter.pos, C.BALL_R)
	sim.events.clear()
	return sim


func test_placed_finish_trades_force_for_accuracy_and_height() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var placed := FinishingPlay.profile(sim, p, 0.2, 5.0, Vector2.RIGHT)
		var strong := FinishingPlay.profile(sim, p, 1.0, 5.0, Vector2.RIGHT)
		runner.check(placed["placed"] and placed["sigma_scale"] < strong["sigma_scale"], "short balanced shot is more precise")
		runner.check(placed["height_high"] < strong["height_high"], "placed shot has lower arrival height")
		var distant := FinishingPlay.profile(sim, p, 0.2, 25.0, Vector2.RIGHT)
		runner.check(not distant["placed"] and distant["sigma_scale"] > placed["sigma_scale"], "placement assistance fades at distance")
		var defender := sim.players[7] as SimPlayer
		defender.pos = p.pos + Vector2(0, 0.7)
		var crowded := FinishingPlay.profile(sim, p, 0.2, 5.0, Vector2.RIGHT)
		runner.check(crowded["sigma_scale"] > placed["sigma_scale"], "pressure reduces precision benefit")
		defender.pos = Vector2(-10, -3)
		sim.shoot(p, Vector2.RIGHT, 0.2, 0.0)
		var low_speed := Vector2(p.pending_v.x, p.pending_v.z).length()
		var other := _sim(field)
		var q := other.players[1] as SimPlayer
		other.shoot(q, Vector2.RIGHT, 1.0, 0.0)
		var full_speed := Vector2(q.pending_v.x, q.pending_v.z).length()
		runner.check(low_speed < full_speed and p.state == C.ST_KICK and sim.ball.owner == p.index, "strength and normal windup preserved")


func test_finishing_reads_keeper_depth_and_outfield_blockers() -> void:
	var sim := _sim(C.FIELD_COURT)
	var p := sim.players[1] as SimPlayer
	var goal := sim.goal_pos(0)
	var keeper := sim.keeper(1)
	keeper.pos = goal + Vector2(-0.7, 1.2)
	var option := FinishingPlay.option_at(sim, p, sim.ball_flat())
	runner.check(option["aim"] < 0.0 and option["lane"] > 2.0, "keeper's occupied flank not mistaken for outfield wall")
	keeper.pos.y = -1.2
	option = FinishingPlay.option_at(sim, p, sim.ball_flat())
	runner.check(option["aim"] > 0.0, "aim changes with keeper position")
	var blocker := sim.players[7] as SimPlayer
	blocker.pos = sim.ball_flat() + Vector2(1.0, 0)
	runner.check(FinishingPlay.outfield_lane(sim, 0, sim.ball_flat(), goal) < 0.1, "real defender blocks central lane")
	runner.check(FinishingPlay.goal_opening(sim, 0, goal + Vector2(0.5, 0)) == 0.0, "no angle from behind goal plane")
	var street := _sim(C.FIELD_STREET)
	runner.check(not street.keeper(1).active and FinishingPlay.keeper_gap(street, 0, street.ball_flat(), street.goal_pos(0)) == 2.0, "street has no invented keeper")


func test_rebound_requires_released_shot_and_expires_with_contact() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		sim.shoot(p, Vector2.RIGHT, 0.85, 0.0)
		sim._mark_rebound(sim._released_shot_team())
		runner.check(not sim.rebound_active(0), "windup is not a released shot")
		for i in 6:
			sim._update_state(p, C.TICK)
		runner.check(sim._released_shot_team() == 0, "real release identified")
		sim._mark_rebound(sim._released_shot_team())
		runner.check(sim.rebound_active(0) and not sim.rebound_active(1), "only attacking team owns rebound opportunity")
		sim._update_rebound(0.5)
		var time := sim.rebound_remaining
		sim._mark_rebound(0)
		runner.check(is_equal_approx(sim.rebound_remaining, time), "repeated post cannot renew same contact")
		sim.touch_id += 1
		sim._update_rebound(C.TICK)
		runner.check(not sim.rebound_active(0) and sim.rebound_touch == -1, "new unrelated contact invalidates rebound")
		sim._mark_rebound(0)
		sim._update_rebound(FinishingPlay.REBOUND_WINDOW + 0.1)
		runner.check(not sim.rebound_active(0), "window expires")
		sim.touch_id += 1
		sim._mark_rebound(0)
		sim.start_kickoff(1)
		runner.check(not sim.rebound_active(0) and sim.rebound_team == -1, "restart clears rebound")


func test_only_reachable_low_rebound_arms_assigned_ai_finisher() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[2] as SimPlayer
		var q := sim.players[3] as SimPlayer
		p.pos = sim.goal_pos(0) - Vector2(4, 0)
		q.pos = p.pos
		sim.ball.owner = -1
		sim.ball.pos = C.v3(p.pos + Vector2(0.3, 0), C.BALL_R)
		sim.ball.vel = Vector3(-3.0, 0, 0)
		sim.ball_path = PackedVector3Array()
		sim.presser[0] = p.index
		sim._mark_rebound(0)
		runner.check(not FinishingPlay.rebound_contact(sim, p).is_empty(), "assigned AI can prepare reachable second ball")
		runner.check(FinishingPlay.rebound_contact(sim, q).is_empty(), "other teammate keeps shape")
		p.human = 0
		runner.check(FinishingPlay.rebound_contact(sim, p).is_empty(), "human never auto shoots")
		p.human = -1
		sim.ball.pos.y = 1.5
		runner.check(FinishingPlay.rebound_contact(sim, p).is_empty(), "high rebound uses aerial rules instead")
		sim.ball.pos.y = C.BALL_R
		sim.ball.vel = Vector3(-20, 0, 0)
		runner.check(FinishingPlay.rebound_contact(sim, p).is_empty(), "hard rebound not forced into immediate shot")
		sim.ball.vel = Vector3(-3, 0, 0)
		var before := sim.touch_id
		TeamAI.think(sim, p, C.TICK)
		runner.check(p.buf_action == C.ACT_SHOOT and p.buf_touch == before and sim.ball.owner < 0, "AI buffers but does not acquire ball")
		sim.touch_id += 1
		runner.check(not p.buffer_valid(sim.touch_id, sim.ball.owner), "rebound shot buffer bound to actual contact")
