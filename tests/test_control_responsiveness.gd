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
