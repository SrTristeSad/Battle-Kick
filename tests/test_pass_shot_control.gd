extends RefCounted
var runner


func _sim(field: int) -> MatchSim:
	var pair := TeamFactory.quick_pair(619)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": [{"id": 0, "team": 0}]})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(-8, -3)
		p.vel = Vector2.ZERO
		p.human = -1
		p.set_state(C.ST_RUN, 0.0)
		p.touch_cd = 0.0
		p.facing = Vector2.RIGHT
	sim.humans[0]["player"] = -1
	sim._give_control(sim.humans[0], sim.players[1])
	(sim.players[1] as SimPlayer).pos = Vector2.ZERO
	(sim.players[2] as SimPlayer).pos = Vector2(4, 0)
	return sim


func test_charge_holds_at_maximum_until_release() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var h: Dictionary = sim.humans[0]
		sim.ball.owner = p.index
		sim.ball.pos = C.v3(Vector2(0.5, 0), C.BALL_R)
		var inp := InputFrame.new()
		inp.shoot_pressed = true
		inp.shoot_held = true
		h["input"] = inp
		for i in 60:
			sim._human_control(h, C.TICK)
			inp.shoot_pressed = false
		runner.check(p.state == C.ST_RUN and is_equal_approx(p.charge_t, C.SHOT_CHARGE_TIME), "full charge remains held")
		runner.check(sim.ball.owner == p.index and sim.stats[p.team]["shots"] == 0, "no premature shot")
		inp.shoot_held = false
		inp.shoot_released = true
		sim._human_control(h, C.TICK)
		runner.check(p.state == C.ST_KICK and p.pending_kind == "shot" and p.charge_t < 0.0, "release starts shot windup")
		sim._human_control(h, C.TICK)
		runner.check(sim.stats[p.team]["shots"] == 1, "single shot only")


func test_tap_shoot_and_pass_cancels_charge() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var h: Dictionary = sim.humans[0]
		sim.ball.owner = p.index
		sim.ball.pos = C.v3(Vector2(0.5, 0), C.BALL_R)
		var inp := InputFrame.new()
		inp.shoot_pressed = true
		inp.shoot_released = true
		h["input"] = inp
		sim._human_control(h, C.TICK)
		runner.check(p.pending_kind == "shot", "tap still shoots")
		p.set_state(C.ST_RUN, 0.0)
		p.charge_t = 0.4
		inp = InputFrame.new()
		inp.pass_pressed = true
		inp.shoot_released = true
		h["input"] = inp
		sim._human_control(h, C.TICK)
		runner.check(p.pending_kind == "pass" and p.charge_t < 0.0, "pass wins over release of old charge")
		runner.check(sim.stats[p.team]["shots"] == 1, "cancelled charge does not count as shot")


func test_pass_prediction_uses_surface_and_limits_lead() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var receiver := Vector2(4, 0)
		runner.check(sim.controlled_pass_aim(Vector2.ZERO, receiver, Vector2.ZERO).is_equal_approx(receiver), "stationary receiver keeps aim")
		var aim := sim.controlled_pass_aim(Vector2.ZERO, receiver, Vector2(0, 3), C.KICK_WINDUP)
		runner.check(aim.y > 0.0, "moving receiver gets lead")
		var limit := C.CONTROL_PASS_LEAD_STREET if field == C.FIELD_STREET else C.CONTROL_PASS_LEAD_COURT
		runner.check(sim.controlled_pass_aim(Vector2.ZERO, receiver, Vector2(0, 100)).distance_to(receiver) <= limit + 0.001, "lead bounded")
		aim = sim.controlled_pass_aim(Vector2.ZERO, Vector2(4, sim.half_width() - 0.7), Vector2(0, 8))
		runner.check(aim.y <= sim.half_width() - 0.6 + 0.001, "pass stays in play")
	var street := _sim(C.FIELD_STREET)
	street.ball.surface_type = C.SURFACE_ASPHALT
	var asphalt := street.controlled_pass_aim(Vector2.ZERO, Vector2(4, 0), Vector2(0, 2))
	street.ball.surface_type = C.SURFACE_DIRT
	var dirt := street.controlled_pass_aim(Vector2.ZERO, Vector2(4, 0), Vector2(0, 2))
	runner.check(dirt.y > asphalt.y, "slower surface predicts longer arrival")


func _incoming(field: int) -> MatchSim:
	var sim := _sim(field)
	var q := sim.players[2] as SimPlayer
	sim._give_control(sim.humans[0], q)
	q.pos = Vector2.ZERO
	sim.ball.owner = -1
	sim.ball.last_touch = 1
	sim.ball.pos = C.v3(Vector2(C.CONTROL_DIST + 0.05, 0), C.BALL_R)
	sim.ball.vel = Vector3(-5, 0, 0)
	sim.pass_from = 1
	sim.pass_target = q.index
	sim.pass_t = 2.0
	sim.visual_pass_from = 1
	sim.visual_pass_target = q.index
	sim.visual_pass_touch = sim.touch_id
	sim.shot_live = false
	return sim


func test_reception_assist_and_interception_priority() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _incoming(field)
		sim._acquire()
		runner.check(sim.ball.owner == 2, "small margin helps intended human receiver")
		sim = _incoming(field)
		var rival := sim.players[7] as SimPlayer
		rival.pos = sim.ball_flat()
		sim._acquire()
		runner.check(sim.ball.owner == rival.index, "ordinary defender contact takes precedence")
		sim = _incoming(field)
		sim.touch_id += 1
		sim._acquire()
		runner.check(sim.ball.owner < 0, "stale pass cannot trigger assist")
		sim = _incoming(field)
		sim.shot_live = true
		sim._acquire()
		runner.check(sim.ball.owner < 0, "shots cannot use reception assist")
		sim = _incoming(field)
		sim.ball.pos.x = C.CONTROL_DIST + C.CONTROL_PASS_RECEIVE_MARGIN + 0.03
		sim._acquire()
		runner.check(sim.ball.owner < 0, "cannot attract a distant ball")


func test_human_court_pass_ignores_down_player() -> void:
	var sim := _sim(C.FIELD_COURT)
	var p := sim.players[1] as SimPlayer
	var q := sim.players[2] as SimPlayer
	runner.check(sim.choose_pass_target(p, Vector2.RIGHT) == q.index, "standing teammate eligible")
	q.set_state(C.ST_DOWN, 1.0)
	runner.check(sim.choose_pass_target(p, Vector2.RIGHT) == -1, "unavailable teammate excluded")


func test_running_lob_prediction_respects_mode_and_boundary() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		sim.ball.owner = p.index
		sim.ball.pos = C.v3(p.pos, C.BALL_R)
		runner.check(sim.moving_lob_aim(q).is_equal_approx(q.pos), "stationary receiver unchanged")
		q.vel = Vector2(3, 0)
		var aim := sim.moving_lob_aim(q, C.KICK_WINDUP)
		runner.check(aim.x > q.pos.x and aim.distance_to(q.pos) <= (2.201 if field == C.FIELD_STREET else 3.801), "running lead is bounded")
		q.pos.y = sim.half_width() - 1.1
		q.vel = Vector2(0, 8)
		runner.check(sim.moving_lob_aim(q).y <= sim.half_width() - 1.0 + 0.001, "landing stays inside field")


func test_coordinated_receiver_does_not_get_pass_beyond_run() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		sim.ball.owner = p.index
		sim.ball.pos = C.v3(p.pos, C.BALL_R)
		q.vel = Vector2(6, 0)
		var destination := q.pos + Vector2(0.5, 0)
		if field == C.FIELD_STREET:
			sim.street_support_targets[q.index] = destination
		else:
			sim.court_support_targets[q.index] = destination
		runner.check(sim.pass_aim(p, q).x <= destination.x + 0.001, "ground pass respects stopping point")
		runner.check(sim.moving_lob_aim(q).x <= destination.x + 0.001, "lob respects stopping point")
		q.human = 0
		runner.check(sim.moving_lob_aim(q).x > destination.x, "manual runner remains unrestricted by AI plan")


func test_lob_option_requires_blocked_ground_lane_and_open_arrival() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		sim.ball.owner = p.index
		sim.ball.pos = C.v3(p.pos, C.BALL_R)
		q.pos = Vector2(7.0 if field == C.FIELD_STREET else 10.0, 0)
		q.vel = Vector2(2, 0)
		var blocker := sim.players[7] as SimPlayer
		blocker.pos = Vector2(3, 0)
		var plan := TeamAI.individual_lob_option(sim, p)
		runner.check(plan.get("index", -1) == q.index, "open runner beyond blocked lane")
		blocker.pos = sim.moving_lob_aim(q)
		runner.check(TeamAI.individual_lob_option(sim, p).is_empty(), "marked landing rejected")
		blocker.pos = Vector2(-8, -3)
		runner.check(TeamAI.individual_lob_option(sim, p).is_empty(), "clear ground lane does not require lob")


func test_chest_control_cushions_verified_pass_without_input_lock() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _incoming(field)
		var p := sim.players[2] as SimPlayer
		p.vel = Vector2.RIGHT * 2.0
		sim.ball.pos = Vector3(0.25, 1.30, 0.0)
		sim.ball.vel = Vector3(-5.0, -2.0, 0.0)
		sim._acquire()
		runner.check(sim.ball.owner == p.index and sim.chest_control_owner == p.index and p.can_act(), "verified chest trap retains control")
		runner.check(p.vel == Vector2.RIGHT * 2.0, "running momentum preserved")
		sim._keep_ball_with_owner()
		runner.check(sim.ball.pos.y < 1.30 and sim.ball.pos.y > C.BALL_R, "progressive chest descent")
		for i in 20:
			sim._keep_ball_with_owner()
		runner.check(is_equal_approx(sim.ball.pos.y, C.BALL_R) and sim.chest_control_owner == -1, "descent finishes at the feet")
		runner.check(int(sim.stats[p.team]["completed_passes"]) == 1, "one credited reception")


func test_chest_control_rejects_stale_pass_and_fast_back_contact() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _incoming(field)
		sim.ball.pos = Vector3(0.2, 1.3, 0)
		sim.ball.vel = Vector3(-5, -2, 0)
		sim.touch_id += 1
		sim._acquire()
		runner.check(sim.ball.owner < 0 and sim.chest_control_owner == -1, "stale pass cannot grant chest control")
		sim = _incoming(field)
		var p := sim.players[2] as SimPlayer
		sim.ball.pos = Vector3(-0.2, 1.3, 0)
		sim.ball.vel = Vector3(22, -8, 0)
		sim._acquire()
		runner.check(sim.ball.owner < 0 and sim.pass_target == -1 and sim.chest_control_owner == -1, "hard contact deflects and clears stale pass")
		runner.check(int(sim.stats[p.team]["completed_passes"]) == 0, "deflection not completed")
		runner.check(DribbleControl.chest_control_limit(20.0, 1.0) > DribbleControl.chest_control_limit(20.0, -1.0), "front contact is easier")


func test_chest_control_can_immediately_start_new_pass() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _incoming(field)
		var p := sim.players[2] as SimPlayer
		var q := sim.players[3] as SimPlayer
		q.pos = Vector2(4, 0)
		sim.ball.pos = Vector3(0.2, 1.3, 0)
		sim.ball.vel = Vector3(-5, -2, 0)
		sim._acquire()
		sim.pass_to(p, q)
		runner.check(p.state == C.ST_KICK and sim.chest_control_owner == -1 and is_equal_approx(sim.ball.pos.y, C.BALL_R), "pass starts normal windup with grounded origin")
		runner.check(DribbleControl.reception_phase(0.2) < DribbleControl.reception_phase(-0.2), "first touch follows the contact side")


# Directional street kicks must be allowed to miss: the goal is not
# an input target. Use actual windup, release and free-ball integration.
func _street_manual(side: int = 0) -> MatchSim:
	var sim := _sim(C.FIELD_STREET)
	var p := sim.players[side * 6 + 1] as SimPlayer
	sim.humans[0]["team"] = side
	sim._give_control(sim.humans[0], p)
	p.pos = Vector2.ZERO
	p.vel = Vector2.ZERO
	p.facing = Vector2(sim.attack_dir(side), 0)
	sim.ball.owner = p.index
	sim.ball.pos = C.v3(p.pos, C.BALL_R)
	return sim


func _horizontal(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z).normalized()


func test_street_shoot_respects_eight_directions_on_both_sides() -> void:
	for side in 2:
		for i in 8:
			var sim := _street_manual(side)
			var p := sim.players[side * 6 + 1] as SimPlayer
			var direction := Vector2.RIGHT.rotated(float(i) * TAU / 8.0)
			var h: Dictionary = sim.humans[0]
			var inp := InputFrame.new()
			inp.move = direction
			inp.shoot_pressed = true
			inp.shoot_held = false
			h["input"] = inp
			sim._human_control(h, C.TICK)
			runner.check(p.pending_kind == "shot" and _horizontal(p.pending_v).dot(direction) > 0.92, "direction respected on tap: %d/%d" % [side, i])
			sim._release_kick(p, p.pending_v, p.pending_kind)
			runner.check(_horizontal(sim.ball.vel).dot(direction) > 0.92, "actual release keeps direction")
		var still := _street_manual(side)
		var player := still.players[side * 6 + 1] as SimPlayer
		player.facing = Vector2.UP
		still.shoot(player, Vector2.ZERO, 0.5)
		runner.check(_horizontal(player.pending_v).dot(Vector2.UP) > 0.92, "no direction uses facing, not goal")


func test_street_shot_can_miss_goal_and_leave_sideline() -> void:
	var sim := _street_manual()
	var p := sim.players[1] as SimPlayer
	sim.shoot(p, Vector2.DOWN, 0.7)
	sim._release_kick(p, p.pending_v, p.pending_kind)
	for i in 240:
		sim.ball.step(C.TICK)
		if sim.ball.out_of_play or sim.ball.in_goal != 0:
			break
	runner.check(sim.ball.out_of_play and sim.ball.exit_axis == C.EXIT_SIDE and sim.ball.in_goal == 0, "sideways shot exits instead of curving to goal")
	var off := _street_manual()
	p = off.players[1] as SimPlayer
	p.pos = Vector2(off.half_length() - 4.0, 3.0)
	off.ball.pos = C.v3(p.pos, C.BALL_R)
	off.shoot(p, Vector2.RIGHT, 0.5)
	off._release_kick(p, p.pending_v, p.pending_kind)
	for i in 240:
		off.ball.step(C.TICK)
		if off.ball.out_of_play or off.ball.in_goal != 0:
			break
	runner.check(off.ball.out_of_play and off.ball.in_goal == 0, "forward but off-axis shot can miss")
	var court := _sim(C.FIELD_COURT)
	var cp := court.players[1] as SimPlayer
	court.ball.owner = cp.index
	court.ball.pos = C.v3(cp.pos, C.BALL_R)
	court.shoot(cp, Vector2.LEFT, 0.5)
	runner.check(cp.pending_v.x > 0.0, "Fut Fight preserves its existing aim policy")


func test_street_manual_pass_and_lob_can_play_into_empty_space() -> void:
	for side in 2:
		var sim := _street_manual(side)
		var p := sim.players[side * 6 + 1] as SimPlayer
		var q := sim.players[side * 6 + 2] as SimPlayer
		var third := sim.players[side * 6 + 3] as SimPlayer
		var forward := Vector2(sim.attack_dir(side), 0)
		q.pos = forward * 4.0 + Vector2(0, 1.5)
		third.pos = forward * 3.0
		runner.check(sim.choose_pass_target(p, Vector2.DOWN) == -1 and sim.choose_pass_target(p, -forward, true) == -1, "no recipient outside input cone")
		q.pos = -forward * 3.0
		runner.check(sim.choose_pass_target(p, -forward, true) == q.index, "backward teammate selected even on lob")
		q.pos = forward * 4.0
		sim.pass_target = third.index
		sim.pass_t = 1.0
		sim._execute_carrier_command(p, C.ACT_PASS, Vector2.DOWN, false, C.TICK)
		runner.check(p.pending_kind == "pass" and _horizontal(p.pending_v).dot(Vector2.DOWN) > 0.99 and sim.pass_target == -1, "empty lateral pass does not snap to forward teammate")
		sim = _street_manual(side)
		p = sim.players[side * 6 + 1] as SimPlayer
		p.pos = Vector2(0, sim.half_width() - 0.8)
		sim.ball.pos = C.v3(p.pos, C.BALL_R)
		(sim.players[side * 6 + 2] as SimPlayer).pos = p.pos + forward * 3
		(sim.players[side * 6 + 3] as SimPlayer).pos = p.pos - forward * 3
		sim._execute_carrier_command(p, C.ACT_LOB, Vector2.DOWN, false, C.TICK)
		runner.check(p.pending_kind == "lob" and _horizontal(p.pending_v).dot(Vector2.DOWN) > 0.90 and sim.pass_target == -1, "free lob preserves lateral trajectory at boundary")


func test_street_first_time_fire_and_aerial_follow_manual_direction() -> void:
	var sim := _street_manual()
	var p := sim.players[1] as SimPlayer
	sim.ball.owner = -1
	p.buffer(C.ACT_SHOOT, Vector2.LEFT, sim.touch_id)
	sim._instant_kick = true
	runner.check(sim._first_time(p) and _horizontal(sim.ball.vel).dot(Vector2.LEFT) > 0.92, "first-time kick may go backwards")
	sim = _street_manual()
	p = sim.players[1] as SimPlayer
	p.power_kind = C.POWER_FIRE
	p.power_energy = C.POWER_START
	runner.check(sim.try_power(p, Vector2.UP) and p.pending_kind == "fire_shot" and _horizontal(p.pending_v).dot(Vector2.UP) > 0.92, "fire power follows direction")
	sim = _street_manual()
	p = sim.players[1] as SimPlayer
	p.facing = Vector2.DOWN
	sim.ball.owner = -1
	sim.ball.pos = C.v3(p.pos, 1.0)
	p.buffer(C.ACT_AERIAL, Vector2.DOWN, sim.touch_id)
	sim._aerials()
	runner.check(sim.ball.last_touch == p.index and p.state == C.ST_AERIAL and _horizontal(sim.ball.vel).dot(Vector2.DOWN) > 0.70, "volley uses manual direction and actual contact")
