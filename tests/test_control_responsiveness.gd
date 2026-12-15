extends RefCounted
var runner


func _sim(field: int = C.FIELD_STREET, individual: bool = false, two_humans: bool = false) -> MatchSim:
	var pair := TeamFactory.quick_pair(171)
	var sim := MatchSim.new()
	var humans := [{"id": 0, "team": 0}]
	if two_humans:
		humans.append({"id": 1, "team": 0})
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": humans, "roleplay": individual})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.human = -1
		p.pos = Vector2(-6, -2)
		p.set_state(C.ST_RUN, 0.0)
	for h in sim.humans:
		h["player"] = -1
		h["switch_cd"] = 0.0
	var carrier := sim.players[1] as SimPlayer
	sim._give_control(sim.humans[0], carrier)
	carrier.pos = Vector2.ZERO
	carrier.facing = Vector2.RIGHT
	(sim.players[2] as SimPlayer).pos = Vector2(4, 0)
	(sim.players[3] as SimPlayer).pos = Vector2(-4, 0)
	sim.ball.owner = carrier.index
	sim.ball.pos = C.v3(carrier.pos, C.BALL_R)
	return sim


func test_pass_control_moves_after_release_not_during_windup() -> void:
	for field in [C.FIELD_STREET, C.FIELD_COURT]:
		var sim := _sim(field)
		var h: Dictionary = sim.humans[0]
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		sim.pass_to(p, q)
		sim._auto_switch()
		runner.check(h["player"] == p.index, "retain passer during windup")
		sim._release_kick(p, p.pending_v, p.pending_kind)
		sim._auto_switch()
		runner.check(h["player"] == q.index and q.human == 0 and p.human == -1, "control follows released pass")
		h["switch_cd"] = 0.0
		sim._compute_chase_order()
		sim._auto_switch()
		runner.check(h["player"] == q.index, "receiver retains control during pass")


func test_manual_switch_available_while_downed() -> void:
	var sim := _sim()
	var h: Dictionary = sim.humans[0]
	var p := sim.players[1] as SimPlayer
	var q := sim.players[2] as SimPlayer
	var r := sim.players[3] as SimPlayer
	sim.ball.owner = -1
	p.set_state(C.ST_DOWN, 1.0)
	q.set_state(C.ST_STAGGER, 0.2)
	var inp: InputFrame = h["input"]
	inp.switch_pressed = true
	sim._human_control(h, C.TICK)
	runner.check(h["player"] == r.index and r.human == 0, "manual switch selects standing athlete")
	runner.check(p.human == -1 and q.human == -1, "no control remains on downed or staggered teammate")


func test_switch_respects_individual_and_second_controller() -> void:
	var individual := _sim(C.FIELD_STREET, true)
	var p := individual.players[1] as SimPlayer
	individual.pass_to(p, individual.players[2])
	individual._release_kick(p, p.pending_v, p.pending_kind)
	individual._auto_switch()
	runner.check(individual.humans[0]["player"] == 1, "individual keeps assigned athlete")
	var coop := _sim(C.FIELD_STREET, false, true)
	var q := coop.players[2] as SimPlayer
	coop._give_control(coop.humans[1], q)
	var passer := coop.players[1] as SimPlayer
	coop.pass_to(passer, q)
	coop._release_kick(passer, passer.pending_v, passer.pending_kind)
	coop._auto_switch()
	runner.check(q.human == 1 and coop.humans[1]["player"] == q.index, "cannot steal another controller")


func test_tap_between_frames_is_preserved_once() -> void:
	var router := InputRouter.new()
	var convert := func(v: Vector2) -> Vector2: return v
	VirtualPads.release_all("touch")
	VirtualPads.set_button("touch", "shoot", true)
	VirtualPads.set_button("touch", "shoot", false)
	router.poll(["touch"])
	var first := router.consume("touch", convert)
	runner.check(first.shoot_pressed and first.shoot_released and not first.shoot_held, "rapid tap survives both edges")
	router.poll(["touch"])
	var second := router.consume("touch", convert)
	runner.check(not second.shoot_pressed and not second.shoot_released, "tap not repeated")
	VirtualPads.release_all("touch")


func test_pause_discards_commands_and_requires_release() -> void:
	var router := InputRouter.new()
	var convert := func(v: Vector2) -> Vector2: return v
	VirtualPads.release_all("touch")
	VirtualPads.set_button("touch", "shoot", true)
	VirtualPads.set_button("touch", "block", true)
	router.poll(["touch"])
	router.discard_actions(["touch"])
	router.poll(["touch"])
	var f := router.consume("touch", convert)
	runner.check(not f.shoot_pressed and not f.shoot_held and not f.block_held, "held commands suppressed")
	VirtualPads.set_button("touch", "shoot", false)
	router.poll(["touch"])
	f = router.consume("touch", convert)
	runner.check(not f.shoot_released, "release of cancelled charge cannot fire")
	VirtualPads.set_button("touch", "shoot", true)
	router.poll(["touch"])
	f = router.consume("touch", convert)
	runner.check(f.shoot_pressed and f.shoot_held, "new intentional press restored")
	VirtualPads.release_all("touch")
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	p.charge_t = 0.4
	p.buffer(C.ACT_SHOOT, Vector2.RIGHT)
	p.blocking = true
	sim.clear_human_commands()
	runner.check(p.charge_t < 0.0 and p.buf_action == C.ACT_NONE and not p.blocking, "old athlete commands cleared")


func test_restart_preserves_two_same_team_controllers() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field, false, true)
		var h0: Dictionary = sim.humans[0]
		var h1: Dictionary = sim.humans[1]
		var p := sim.players[1] as SimPlayer
		var q := sim.players[2] as SimPlayer
		var free := sim.players[3] as SimPlayer
		sim._give_control(h1, q)
		p.pos = Vector2(-4, 0)
		q.pos = Vector2(2, 0)
		free.pos = Vector2(-2, 2)
		if field == C.FIELD_COURT:
			sim.start_setpiece(0, q.pos, false)
		else:
			sim._start_street_setpiece(0, q.pos, Vector2.RIGHT, C.RESTART_SIDE, q.pos)
		runner.check(sim.sp_taker == q.index and sim.ball.owner == q.index, "nearest teammate takes restart")
		runner.check(h0["player"] == p.index and p.human == 0 and h1["player"] == q.index and q.human == 1, "restart cannot steal second controller")
		sim._give_control(h0, q)
		runner.check(h0["player"] == p.index and q.human == 1, "direct occupied assignment rejected")
		sim._assign_restart_controller(free)
		runner.check(h0["player"] == free.index and free.human == 0 and p.human == -1 and q.human == 1, "uncontrolled taker assigned without disrupting teammate")


func test_restart_does_not_switch_from_already_controlled_first_taker() -> void:
	var sim := _sim(C.FIELD_STREET, false, true)
	var p := sim.players[1] as SimPlayer
	var q := sim.players[2] as SimPlayer
	sim._give_control(sim.humans[1], q)
	sim._assign_restart_controller(p)
	runner.check(sim.humans[0]["player"] == p.index and sim.humans[1]["player"] == q.index and p.human == 0, "first taker keeps controller")


func test_recovery_buffers_pass_and_releases_only_after_animation() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		var h: Dictionary = sim.humans[0]
		p.set_state(C.ST_RECOVER, 0.10)
		var inp := InputFrame.new()
		inp.pass_pressed = true
		inp.move = Vector2.RIGHT
		h["input"] = inp
		sim._human_control(h, C.TICK)
		runner.check(p.buf_action == C.ACT_PASS and p.buf_possession and p.buf_touch == sim.touch_id, "carrier remembers recovery command")
		runner.check(p.state == C.ST_RECOVER and sim.ball.owner == p.index, "does not skip recovery or release possession")
		h["input"] = InputFrame.new()
		sim._update_state(p, 0.11)
		sim._human_control(h, C.TICK)
		runner.check(p.state == C.ST_KICK and p.pending_kind == "pass" and p.buf_action == C.ACT_NONE, "stored aim becomes ordinary pass windup")
		runner.check(sim.ball.owner == p.index and p.kick_t > 0.0, "normal kick timing preserved")
		sim._human_control(h, C.TICK)
		runner.check(p.buf_action == C.ACT_NONE, "command consumed once")


func test_buffered_recovery_shot_holds_or_taps_and_new_input_wins() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	var h: Dictionary = sim.humans[0]
	p.set_state(C.ST_RECOVER, 0.1)
	var inp := InputFrame.new()
	inp.shoot_pressed = true
	inp.shoot_held = true
	h["input"] = inp
	sim._human_control(h, C.TICK)
	sim._update_state(p, 0.11)
	inp.shoot_pressed = false
	sim._human_control(h, C.TICK)
	runner.check(p.charge_t > 0.0 and p.state == C.ST_RUN, "held shot charges after recovery")
	inp.shoot_held = false
	inp.shoot_released = true
	sim._human_control(h, C.TICK)
	runner.check(p.pending_kind == "shot" and p.state == C.ST_KICK, "release shoots normally")
	sim = _sim()
	p = sim.players[1] as SimPlayer
	h = sim.humans[0]
	p.set_state(C.ST_RECOVER, 0.1)
	inp = InputFrame.new()
	inp.shoot_pressed = true
	inp.shoot_released = true
	h["input"] = inp
	sim._human_control(h, C.TICK)
	sim._update_state(p, 0.11)
	h["input"] = InputFrame.new()
	sim._human_control(h, C.TICK)
	runner.check(p.pending_kind == "shot" and p.state == C.ST_KICK, "brief tap survives recovery without requiring release again")
	sim = _sim()
	p = sim.players[1] as SimPlayer
	h = sim.humans[0]
	p.set_state(C.ST_RECOVER, 0.1)
	h["input"] = inp
	sim._human_control(h, C.TICK)
	sim._update_state(p, 0.11)
	inp = InputFrame.new()
	inp.pass_pressed = true
	inp.move = Vector2.RIGHT
	h["input"] = inp
	sim._human_control(h, C.TICK)
	runner.check(p.pending_kind == "pass" and p.charge_t < 0.0, "new command replaces queued shot")


func test_recovery_incoming_ball_buffer_is_bound_to_contact() -> void:
	var sim := _sim(C.FIELD_STREET)
	var p := sim.players[1] as SimPlayer
	var h: Dictionary = sim.humans[0]
	sim.ball.owner = -1
	sim.ball.pos = Vector3(0.4, C.BALL_R, 0)
	sim.ball.vel = Vector3(-4, 0, 0)
	p.set_state(C.ST_KICK, 0.10)
	p.kick_t = 0.0
	var inp := InputFrame.new()
	inp.pass_pressed = true
	inp.move = Vector2.RIGHT
	h["input"] = inp
	sim._human_control(h, C.TICK)
	runner.check(p.buf_action == C.ACT_PASS and not p.buf_possession and p.buf_touch == sim.touch_id, "incoming pass armed during follow-through")
	sim._update_state(p, 0.11)
	sim._acquire()
	runner.check(sim.ball.owner < 0 and p.buf_action == C.ACT_NONE and sim.events.any(func(e): return e.get("type") == "kick" and e.get("kind") == "pass"), "genuine contact executes first-time pass")
	sim = _sim(C.FIELD_STREET)
	p = sim.players[1] as SimPlayer
	h = sim.humans[0]
	sim.ball.owner = -1
	sim.ball.pos = Vector3(0.4, C.BALL_R, 0)
	sim.ball.vel = Vector3(-4, 0, 0)
	p.set_state(C.ST_RECOVER, 0.1)
	h["input"] = inp
	sim._human_control(h, C.TICK)
	sim._invalidate_tackle_path()
	sim._update_state(p, 0.11)
	sim._acquire()
	runner.check(sim.ball.owner == p.index and p.buf_action == C.ACT_NONE, "new contact cancels previous intent, ordinary trap remains")


func test_recovery_buffer_never_bypasses_hits_switch_or_interruptions() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	var h: Dictionary = sim.humans[0]
	var inp := InputFrame.new()
	inp.pass_pressed = true
	h["input"] = inp
	for state in [C.ST_DOWN, C.ST_STAGGER, C.ST_SLIDE, C.ST_AERIAL]:
		p.set_state(state, 0.1)
		sim._human_control(h, C.TICK)
		runner.check(p.buf_action == C.ACT_NONE, "locked state cannot arm a recovery kick")
	p.set_state(C.ST_KICK, 0.2)
	p.kick_t = 0.1
	sim._human_control(h, C.TICK)
	runner.check(p.buf_action == C.ACT_NONE, "windup cannot queue extra kick")
	p.set_state(C.ST_RECOVER, C.BUFFER_TIME + 0.1)
	sim._human_control(h, C.TICK)
	runner.check(p.buf_action == C.ACT_NONE, "long recovery does not retain stale press")
	p.set_state(C.ST_RECOVER, 0.1)
	sim._human_control(h, C.TICK)
	sim._begin_traffic()
	runner.check(p.buf_action == C.ACT_NONE and p.buf_touch == -1, "traffic clears queued human action")
	var q := sim.players[2] as SimPlayer
	q.buffer(C.ACT_SHOOT, Vector2.ZERO)
	sim._give_control(h, q)
	runner.check(q.buf_action == C.ACT_NONE and q.buf_touch == -1, "control transfer discards AI intent")
