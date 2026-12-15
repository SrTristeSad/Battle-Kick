extends RefCounted
var runner


func _sim(field: int, human: bool = true) -> MatchSim:
	var pair := TeamFactory.quick_pair(3184)
	var sim := MatchSim.new()
	var humans := [{"id": 0, "team": 0}] if human else []
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": humans})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(-sim.half_length() + 1.0, -sim.half_width() + 0.8)
		p.human = -1
		p.vel = Vector2.ZERO
		p.facing = Vector2(sim.attack_dir(p.team), 0)
		p.touch_cd = 0.0
		p.buf_action = C.ACT_NONE
		p.set_state(C.ST_RUN, 0.0)
	if human:
		sim.humans[0]["player"] = -1
	var passer := sim.players[1] as SimPlayer
	var receiver := sim.players[2] as SimPlayer
	passer.pos = Vector2(sim.half_length() - 7.0, sim.half_width() * 0.78)
	receiver.pos = Vector2(sim.half_length() - 5.0, 0.0)
	sim.ball.owner = passer.index
	sim.ball.pos = C.v3(passer.pos, C.BALL_R)
	sim.events.clear()
	return sim


func _event(sim: MatchSim, kind: String) -> Dictionary:
	for event in sim.events:
		if event["type"] == kind:
			return event
	return {}


func _release(sim: MatchSim, p: SimPlayer) -> void:
	for i in 6:
		sim._update_state(p, C.TICK)


func test_cross_selection_respects_width_target_and_mode() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		q.vel = Vector2(1.5, 0)
		var plan := AerialPlay.cross_plan(sim, p, q)
		runner.check(not plan.is_empty(), "wide player has an open central target")
		var spot: Vector2 = plan.get("spot", Vector2.ZERO)
		runner.check(spot.x > q.pos.x and absf(spot.y) <= sim.half_width() - 1.0, "bounded lead on moving receiver")
		runner.check(AerialPlay.best_cross(sim, p).get("index", -1) == q.index, "correct cross recipient")
		p.pos.y = 0.0
		runner.check(AerialPlay.cross_plan(sim, p, q).is_empty(), "central lob is not a cross")
		sim = _sim(field, false)
		runner.check(AerialPlay.cross_plan(sim, sim.players[1], sim.players[2]).is_empty(), "CPU only unchanged")


func test_cross_is_released_once_and_reaches_higher_than_ordinary_lob() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		var ordinary := _sim(field)
		ordinary.lob_to(ordinary.players[1], (ordinary.players[2] as SimPlayer).pos, 2)
		_release(ordinary, ordinary.players[1])
		sim.directed_lob(p, q)
		runner.check(sim.pending_cross and sim.cross_touch == -1 and _event(sim, "cross").is_empty(), "windup has no cross event")
		_release(sim, p)
		runner.check(sim.is_cross_for(q) and sim.cross_touch == sim.touch_id and sim.ball.vel.y > ordinary.ball.vel.y, "real raised arrival trajectory")
		var event := _event(sim, "cross")
		runner.check(event.get("receiver", -1) == q.index and event.get("touch_id", -1) == sim.touch_id, "cross identity tied to contact")
		sim.touch_id += 1
		runner.check(not sim.is_cross_for(q), "deflection cancels cross identity")
		sim.start_kickoff(0)
		runner.check(not sim.pending_cross and sim.cross_touch == -1, "restart clears cross")


func test_aerial_contact_selects_height_and_closest_eligible_athlete() -> void:
	runner.check(AerialPlay.technique(0.85, 1.0) == MatchSim.AER_VOLLEY, "low forward ball volley")
	runner.check(AerialPlay.technique(1.9, 1.0) == MatchSim.AER_HEADER, "high forward ball header")
	runner.check(AerialPlay.technique(1.2, -1.0) == MatchSim.AER_BICYCLE, "backwards ball bicycle")
	runner.check(AerialPlay.technique(2.6, -1.0) == -1, "unreachable bicycle not a phantom hit")
	var sim := _sim(C.FIELD_COURT)
	var a := sim.players[1] as SimPlayer
	var b := sim.players[8] as SimPlayer
	sim.ball.owner = -1
	sim.ball.pos = Vector3(12, 1.85, 0)
	a.pos = Vector2(11, 0)
	b.pos = Vector2(12.25, 0)
	a.buffer(C.ACT_AERIAL, Vector2.ZERO)
	b.buffer(C.ACT_AERIAL, Vector2.ZERO)
	runner.check(AerialPlay.choose_contact(sim) == b.index, "closer contact beats roster order")
	b.touch_cd = 0.2
	runner.check(AerialPlay.choose_contact(sim) == a.index, "cooldown excludes contact")
	b.touch_cd = 0.0
	sim._aerials()
	runner.check(sim.ball.last_touch == b.index and b.state == C.ST_AERIAL and b.anim == MatchSim.AER_HEADER, "real contest awards best contact")
	runner.check(a.state == C.ST_RUN, "no second aerial contact in tick")


func test_cross_header_credits_real_pass_once_and_no_stale_target() -> void:
	var sim := _sim(C.FIELD_COURT)
	var p := sim.players[1] as SimPlayer
	var q := sim.players[2] as SimPlayer
	sim.directed_lob(p, q)
	_release(sim, p)
	sim.ball.pos = C.v3(q.pos + Vector2(-0.25, 0), 1.83)
	sim.ball.vel = Vector3(6, -1, 0)
	q.buffer(C.ACT_AERIAL, Vector2.ZERO)
	var before := sim.touch_id
	sim._aerials()
	var event := _event(sim, "aerial")
	runner.check(event.get("kind", -1) == MatchSim.AER_HEADER and bool(event.get("cross", false)), "header from actual cross")
	runner.check(sim.touch_id == before + 1 and int(sim.stats[0]["completed_passes"]) == 1 and int(sim.stats[0]["released_shots"]) == 1, "one real completed pass and shot")
	runner.check(sim.pass_target == -1 and sim.pass_from == p.index and not sim.is_cross_for(q), "old target removed, real assist retained")
	sim._aerials()
	runner.check(int(sim.stats[0]["completed_passes"]) == 1, "no duplicate pass credit")


func test_aerial_buffer_requires_reachable_trajectory_and_real_contact() -> void:
	var sim := _sim(C.FIELD_STREET)
	var q := sim.players[2] as SimPlayer
	sim.ball.owner = -1
	sim.ball.pos = C.v3(q.pos + Vector2(-4, 0), 2.8)
	sim.ball_path = PackedVector3Array([C.v3(q.pos + Vector2(-3, 0), 2.8), C.v3(q.pos + Vector2(-2, 0), 2.6), C.v3(q.pos + Vector2(-1, 0), 1.9)])
	runner.check(AerialPlay.can_buffer(sim, q), "descending reachable prediction arms input")
	q.buffer(C.ACT_AERIAL, Vector2.ZERO)
	var touch := sim.touch_id
	sim._aerials()
	runner.check(sim.touch_id == touch and q.state == C.ST_RUN, "prediction alone cannot hit ball")
	sim.ball_path = PackedVector3Array([C.v3(q.pos + Vector2(-8, 0), 3.0)])
	runner.check(not AerialPlay.can_buffer(sim, q), "unreachable prediction excluded")
	runner.check(AerialPlay.pose_progress(C.AERIAL_TIME) == 0.0 and AerialPlay.pose_progress(0.0) == 1.0, "pose remains state-timed")


func test_cross_lead_respects_runner_stop_and_closing_defender() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		q.vel = Vector2(5.0, 0)
		var planned := q.pos + Vector2(0.65, 0)
		if field == C.FIELD_STREET:
			sim.street_support_targets[q.index] = planned
		else:
			sim.court_support_targets[q.index] = planned
		var option := AerialPlay.cross_plan(sim, p, q)
		runner.check(not option.is_empty(), "open crossing option")
		if option.is_empty():
			continue
		var spot: Vector2 = option["spot"]
		runner.check(spot.x <= planned.x + 0.001, "cross does not overshoot runner's planned stop")
		var rival := sim.players[7] as SimPlayer
		rival.pos = spot + Vector2(0, 2.2)
		rival.vel = Vector2.ZERO
		runner.check(AerialPlay.cross_plan(sim, p, q).size() > 0, "stationary defender outside target space")
		rival.vel = Vector2(0, -8)
		runner.check(AerialPlay.cross_plan(sim, p, q).is_empty(), "defender closing arrival spot rejects cross")
		q.human = 0
		rival.vel = Vector2.ZERO
		rival.pos = Vector2(-sim.half_length() + 1.0, 0)
		option = AerialPlay.cross_plan(sim, p, q)
		runner.check(not option.is_empty() and (option.get("spot", Vector2.ZERO) as Vector2).x > planned.x, "manual runner remains free")
