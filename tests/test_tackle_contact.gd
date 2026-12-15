extends RefCounted
var runner


func _sim(field: int, fouls: bool = false) -> MatchSim:
	var teams := TeamFactory.quick_pair(214)
	var sim := MatchSim.new()
	sim.setup(teams[0], teams[1], {"field_type": field, "street_combat": true, "traffic": false,
		"humans": [{"id": 0, "team": 0}], "fouls": fouls})
	sim.phase = C.PH_PLAY
	sim.fouls_on = fouls
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(-10, -3)
		p.vel = Vector2.ZERO
		p.set_state(C.ST_RUN, 0.0)
		p.combat_guard_t = 0.0
		p.touch_cd = 0.0
		p.steal_guard = 0.0
	sim.events.clear()
	return sim


func _event(sim: MatchSim, kind: String) -> Dictionary:
	for event in sim.events:
		if event["type"] == kind:
			return event
	return {}


func test_swept_contact_uses_relative_motion_and_entry_order() -> void:
	var a := TackleContact.first_contact(Vector2.ZERO, Vector2(2, 0), Vector2(1, 0), Vector2(1, 0), 0.25)
	runner.check(is_equal_approx(a, 0.375), "crossing between endpoints detected")
	var b := TackleContact.first_contact(Vector2.ZERO, Vector2(1, 0), Vector2(1, 0), Vector2(2, 0), 0.25)
	runner.check(b < 0.0, "target moving away never contacted")
	runner.check(not TackleContact.ball_first(0.7, 0.2, true) and TackleContact.ball_first(0.2, 0.7, true), "actual order decides")
	runner.check(TackleContact.ball_first(0.31, 0.29, true) and not TackleContact.ball_first(0.31, 0.29, false), "small tie tolerance only for carrier")
	runner.check(TackleContact.continuous(Vector2(-20, 0), Vector2.ZERO) == Vector2.ZERO, "teleport not swept")


func test_clean_slide_releases_ball_without_remote_knockdown() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var tackler := sim.players[1] as SimPlayer
		var carrier := sim.players[7] as SimPlayer
		tackler.pos = Vector2.ZERO
		carrier.pos = Vector2(1.65, 0)
		carrier.facing = Vector2.LEFT
		sim.ball.owner = carrier.index
		sim.ball.last_touch = carrier.index
		sim.ball.pos = Vector3(1.0, C.BALL_R, 0)
		sim.pass_target = carrier.index
		sim.visual_pass_touch = sim.touch_id
		var touch := sim.touch_id
		var power := tackler.power_energy
		sim.start_slide(tackler, Vector2.RIGHT)
		sim._slides()
		runner.check(sim.ball.owner == -1 and sim.ball.last_touch == tackler.index and carrier.state == C.ST_RUN, "ball-only contact does not knock down distant carrier")
		runner.check(int(sim.stats[0]["tackles"]) == 1 and int(sim.pstats[tackler.index]["tackles"]) == 1, "exactly one tackle credited")
		runner.check(tackler.power_energy >= power and sim.touch_id == touch + 1 and sim.pass_target == -1 and sim.visual_pass_touch == -1, "reward and trajectory updated")
		var event := _event(sim, "tackle")
		runner.check(bool(event.get("won_ball", false)) and event.get("position") == Vector3(1.0, C.BALL_R, 0), "actual contact metadata")
		sim._slides()
		runner.check(int(sim.stats[0]["tackles"]) == 1 and sim.touch_id == touch + 1, "no duplicate reward")


func test_body_first_is_not_a_clean_tackle() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field, field == C.FIELD_COURT)
		var tackler := sim.players[1] as SimPlayer
		var carrier := sim.players[7] as SimPlayer
		tackler.pos = Vector2.ZERO
		carrier.pos = Vector2(0.9, 0)
		carrier.facing = Vector2.RIGHT
		sim.ball.owner = carrier.index
		sim.ball.last_touch = carrier.index
		sim.ball.pos = Vector3(1.5, C.BALL_R, 0)
		var power := tackler.power_energy
		sim.start_slide(tackler, Vector2.RIGHT)
		sim._slides()
		runner.check(not _event(sim, "trip").is_empty() and _event(sim, "tackle").is_empty(), "body hit is not tackle")
		runner.check(int(sim.stats[0]["tackles"]) == 0 and tackler.power_energy == power, "no false statistic or power")
		if field == C.FIELD_COURT:
			runner.check(sim.phase == C.PH_SETPIECE and not _event(sim, "foul").is_empty(), "court whistle")
		else:
			runner.check(sim.phase == C.PH_PLAY and sim.ball.owner == -1 and sim.ball.last_touch == carrier.index, "street collision preserves actual last touch")


func test_slide_respects_height_inactive_players_and_protected_keeper() -> void:
	var sim := _sim(C.FIELD_COURT)
	var tackler := sim.players[1] as SimPlayer
	tackler.pos = Vector2.ZERO
	sim.ball.owner = -1
	sim.ball.pos = Vector3(0.6, 1.2, 0)
	sim.start_slide(tackler, Vector2.RIGHT)
	sim._slides()
	runner.check(not tackler.slide_done and _event(sim, "tackle").is_empty(), "cannot tackle airborne ball")
	sim.ball.pos.y = C.BALL_R
	tackler.active = false
	sim._slides()
	runner.check(_event(sim, "tackle").is_empty(), "inactive player cannot tackle")
	tackler.active = true
	var keeper := sim.players[6] as SimPlayer
	keeper.pos = Vector2(0.6, 0)
	keeper.set_state(C.ST_HOLD, 1.0)
	sim.ball.owner = keeper.index
	sim._slides()
	runner.check(sim.ball.owner == keeper.index and keeper.state == C.ST_HOLD, "held ball protected")


func test_steal_opportunities_are_bounded_and_reward_once() -> void:
	var sim := _sim(C.FIELD_STREET)
	var a := sim.players[1] as SimPlayer
	a.pos = Vector2.ZERO
	a.facing = Vector2.RIGHT
	var at := Vector2(0.4, 0)
	var exposed := TackleContact.access(a, at)
	a.facing = Vector2.LEFT
	var back := TackleContact.access(a, at)
	runner.check(is_equal_approx(exposed, 1.0) and is_equal_approx(back, 0.65) and back < exposed, "facing is a soft modifier")
	runner.check(TackleContact.access(a, Vector2(3, 0)) == 0.0, "no increased reach")
	a.facing = Vector2.RIGHT
	var rival := sim.players[7] as SimPlayer
	rival.pos = Vector2(1.0, 0)
	sim.ball.owner = rival.index
	sim.ball.last_touch = rival.index
	sim.ball.pos = C.v3(at, C.BALL_R)
	sim.pass_target = rival.index
	var before := sim.touch_id
	# A deliberately long direct call makes the existing stochastic rate
	# effectively certain without introducing a simulation cheat.
	sim._steals(100.0)
	runner.check(sim.ball.owner == a.index and sim.touch_id == before + 1 and sim.pass_target == -1, "real steal invalidates old trajectory")
	runner.check(int(sim.stats[0]["tackles"]) == 1 and rival.state == C.ST_RUN, "standing steal not a knockdown")
	sim._steals(100.0)
	runner.check(int(sim.stats[0]["tackles"]) == 1 and sim.touch_id == before + 1, "fresh possession protected as before")


func _set_shot(sim: MatchSim) -> Array[Vector2]:
	var shooter := sim.players[7] as SimPlayer
	var defender := sim.players[1] as SimPlayer
	shooter.pos = Vector2(5, 0)
	defender.pos = Vector2.ZERO
	sim.ball.owner = -1
	sim.ball.pos = Vector3(0.3, 0.5, 0)
	sim.ball.vel = Vector3(-24, 0, 0)
	sim.ball.last_touch = shooter.index
	sim.shot_by = shooter.index
	sim.shot_live = true
	sim.report_shooter = shooter.index
	sim.report_shot_touch = sim.touch_id
	var previous: Array[Vector2] = []
	for obj in sim.players:
		previous.append((obj as SimPlayer).pos)
	return previous


func test_shot_block_uses_actual_contact_and_free_rebound() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var previous := _set_shot(sim)
		var before := sim.touch_id
		sim._shot_blocks(previous, Vector3(0.7, 0.5, 0))
		var event := _event(sim, "shot_block")
		runner.check(event.get("by", -1) == 1 and sim.ball.last_touch == 1, "standing opponent physically blocks shot")
		runner.check(sim.ball.owner == -1 and sim.ball.vel.x > 0.0 and sim.ball.ground_speed() < 24.0, "damped loose rebound")
		runner.check(sim.touch_id == before + 1 and not sim.shot_live and sim.report_shot_touch == -1, "old shot token invalidated")
		runner.check(int(sim.stats[0]["tackles"]) == 0 and int(sim.stats[0]["saves"]) == 0, "not a tackle or keeper save")
		sim._shot_blocks(previous, Vector3(0.7, 0.5, 0))
		runner.check(sim.touch_id == before + 1, "no repeated block")


func test_shot_block_excludes_high_ball_power_and_stale_shot() -> void:
	var sim := _sim(C.FIELD_COURT)
	var previous := _set_shot(sim)
	sim.ball.pos.y = 2.0
	sim._shot_blocks(previous, Vector3(0.7, 2.0, 0))
	runner.check(_event(sim, "shot_block").is_empty(), "cannot block above body")
	sim = _sim(C.FIELD_STREET)
	previous = _set_shot(sim)
	sim.replay_fire_touch = sim.touch_id
	sim._shot_blocks(previous, Vector3(0.7, 0.5, 0))
	runner.check(_event(sim, "shot_block").is_empty(), "special shot rules unchanged")
	sim.replay_fire_touch = -1
	sim.report_shot_touch = -1
	sim._shot_blocks(previous, Vector3(0.7, 0.5, 0))
	runner.check(_event(sim, "shot_block").is_empty(), "stale shot cannot block")
	runner.check(TackleContact.shot_contact(Vector3(0.3, 0.5, 0), Vector3(0.7, 0.5, 0), Vector2.ZERO, Vector2.ZERO) < 0.0, "outgoing ball not blocked again")


func test_standing_contest_respects_relative_momentum() -> void:
	var sim := _sim(C.FIELD_STREET)
	var defender := sim.players[1] as SimPlayer
	var carrier := sim.players[7] as SimPlayer
	defender.pos = Vector2.ZERO
	var at := Vector2(0.5, 0)
	carrier.vel = Vector2.RIGHT * 5.0
	defender.vel = Vector2.ZERO
	var escaping := TackleContact.approach_factor(defender, carrier, at)
	defender.vel = Vector2.RIGHT * 6.0
	runner.check(escaping < TackleContact.approach_factor(defender, carrier, at), "closing defender has better access")
	runner.check(escaping >= 0.78 and TackleContact.approach_factor(defender, carrier, at) <= 1.0, "bounded modifier without new reach")


func test_contested_ground_reception_prefers_body_orientation_only_within_close_contact() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var a := sim.players[1] as SimPlayer
		var b := sim.players[7] as SimPlayer
		a.pos = Vector2(-0.40, 0)
		b.pos = Vector2(0.41, 0)
		a.facing = Vector2.LEFT
		b.facing = Vector2.LEFT
		sim.ball.owner = -1
		sim.ball.pos = Vector3(0, C.BALL_R, 0)
		sim.ball.vel = Vector3(5, 0, 0)
		sim.ball.last_touch = -1
		sim.pass_target = -1
		sim.shot_live = false
		runner.check(TackleContact.reception_cost(b, Vector2.ZERO, Vector2(5, 0)) < TackleContact.reception_cost(a, Vector2.ZERO, Vector2(5, 0)), "almost equal contact prefers facing ball")
		sim._acquire()
		runner.check(sim.ball.owner == b.index, "contested trap follows actual foot orientation, regardless of team")
		a.pos = Vector2(-0.20, 0)
		b.pos = Vector2(0.50, 0)
		runner.check(TackleContact.reception_cost(a, Vector2.ZERO, Vector2(5, 0)) < TackleContact.reception_cost(b, Vector2.ZERO, Vector2(5, 0)), "materially closer contact always dominates")
		runner.check(is_equal_approx(TackleContact.reception_cost(a, Vector2.ZERO, Vector2.ZERO), 0.20), "stationary pickup retains nearest rule")


func test_standing_contest_quality_includes_relative_velocity_without_more_reach() -> void:
	var sim := _sim(C.FIELD_STREET)
	var carrier := sim.players[1] as SimPlayer
	var a := sim.players[7] as SimPlayer
	var b := sim.players[8] as SimPlayer
	carrier.pos = Vector2(0.9, 0)
	carrier.vel = Vector2.RIGHT * 4.0
	a.pos = Vector2.ZERO
	b.pos = Vector2.ZERO
	a.facing = Vector2.RIGHT
	b.facing = Vector2.RIGHT
	a.vel = Vector2.ZERO
	b.vel = Vector2.RIGHT * 5.0
	var at := Vector2(0.4, 0)
	runner.check(TackleContact.standing_quality(b, carrier, at) > TackleContact.standing_quality(a, carrier, at), "closing athlete wins physical ordering")
	runner.check(TackleContact.standing_quality(b, carrier, Vector2(3, 0)) == 0.0, "no reach extension")
