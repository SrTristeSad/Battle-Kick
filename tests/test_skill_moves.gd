extends RefCounted
var runner


func _sim(field: int) -> MatchSim:
	var pair := TeamFactory.quick_pair(271)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false})
	sim.phase = C.PH_PLAY
	return sim


func test_directional_skill_costs_resistance_and_keeps_ball() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		p.pos = Vector2.ZERO
		p.set_state(C.ST_RUN, 0.0)
		sim.ball.owner = p.index
		sim.ball.pos = C.v3(p.pos, C.BALL_R)
		runner.check(sim.try_skill(p, Vector2.DOWN), "valid directional dribble")
		runner.check(p.resistance == C.COMBAT_MAX - C.SKILL_COST and p.skill_t > 0.0, "real resource cost")
		runner.check(p.vel.normalized().dot(Vector2.DOWN) > 0.99, "input selects direction")
		runner.check(not sim.try_skill(p, Vector2.RIGHT), "cooldown prevents spam")
		sim._keep_ball_with_owner()
		runner.check(sim.ball.owner == p.index and sim.ball_flat().distance_to(p.pos) <= 0.7, "close controlled touch")
		p.set_state(C.ST_STAGGER, 0.2)
		runner.check(p.skill_t == 0.0, "hit interrupts feint")


func test_skill_respects_boundary_and_mode_strength() -> void:
	var speeds: Array[float] = []
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		p.set_state(C.ST_RUN, 0.0)
		p.pos = Vector2(sim.half_length() - C.PLAYER_R, 0)
		runner.check(not sim.try_skill(p, Vector2.RIGHT), "cannot dash past the field")
		p.pos = Vector2.ZERO
		p.blocking = true
		runner.check(not sim.try_skill(p, Vector2.RIGHT), "guard prevents burst")
		p.blocking = false
		sim.ball.owner = -1
		runner.check(sim.try_skill(p, Vector2.RIGHT), "off-ball acceleration")
		speeds.append(p.vel.length() / p.max_speed())
	runner.check(speeds[0] > speeds[1], "court burst stronger than street")


func test_skill_touch_edges_and_pause() -> void:
	var router := InputRouter.new()
	var convert := func(v: Vector2) -> Vector2: return v
	VirtualPads.release_all("touch")
	VirtualPads.set_button("touch", "skill", true)
	VirtualPads.set_button("touch", "skill", false)
	router.poll(["touch"])
	var frame := router.consume("touch", convert)
	runner.check(frame.skill_pressed, "short touch registers")
	router.poll(["touch"])
	frame = router.consume("touch", convert)
	runner.check(not frame.skill_pressed, "one edge only")
	VirtualPads.set_button("touch", "skill", true)
	router.discard_actions(["touch"])
	router.poll(["touch"])
	frame = router.consume("touch", convert)
	runner.check(not frame.skill_pressed, "pause clears skill")
	VirtualPads.release_all("touch")
