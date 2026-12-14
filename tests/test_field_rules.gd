extends RefCounted
var runner

func _shot(field: int, z: float, y: float, dir: float = 1.0) -> SimBall:
	var b := SimBall.new()
	b.field_type = field
	b.reset(Vector2(dir * (C.field_half_length(field) - 0.3), z))
	b.pos.y = y
	b.vel = Vector3(dir * 25.0, 0, 0)
	for i in 30:
		b.step(C.TICK)
		if b.in_goal != 0 or b.out_of_play:
			break
	return b

func test_improvised_goals_both_ends() -> void:
	for field in [C.FIELD_STREET, C.FIELD_STONES]:
		for direction in [-1.0, 1.0]:
			var b := _shot(field, 0.0, C.BALL_R, direction)
			runner.check(b.in_goal == int(direction) and not b.out_of_play, "low shot between markers scores")

func test_high_and_wide_shots_are_out() -> void:
	for field in [C.FIELD_STREET, C.FIELD_STONES]:
		var wide := _shot(field, C.IMPROVISED_GOAL_HW + 0.4, C.BALL_R)
		var high := _shot(field, 0.0, C.IMPROVISED_GOAL_H + 0.45)
		runner.check(wide.in_goal == 0 and wide.out_of_play, "wide shot out")
		runner.check(high.in_goal == 0 and high.out_of_play, "above virtual height out")

func test_open_sideline_and_surface_friction() -> void:
	var b := SimBall.new()
	b.field_type = C.FIELD_STREET
	b.reset(Vector2(0, C.STREET_HZ - 0.2))
	b.vel = Vector3(0, 0, 15.0)
	for i in 30:
		b.step(C.TICK)
	runner.check(b.out_of_play and b.in_goal == 0, "street side has no invisible rebound")
	var asphalt := SimBall.new()
	var dirt := SimBall.new()
	asphalt.field_type = C.FIELD_STREET
	dirt.field_type = C.FIELD_STREET
	dirt.surface_type = C.SURFACE_DIRT
	asphalt.vel = Vector3(8, 0, 0)
	dirt.vel = asphalt.vel
	for i in 120:
		asphalt.step(C.TICK)
		dirt.step(C.TICK)
	runner.check(asphalt.pos.x > dirt.pos.x + 0.5, "dirt slows ball more than asphalt")

func test_restart_after_exit_preserves_mode_and_combat() -> void:
	var pair := TeamFactory.quick_pair(88)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": C.FIELD_STONES, "street_combat": true})
	sim.phase = C.PH_PLAY
	sim.ball.owner = -1
	sim.ball.last_touch = 1
	sim.ball.pos = Vector3(0, C.BALL_R, C.STREET_HZ - 0.02)
	sim.ball.vel = Vector3(0, 0, 30)
	sim.tick()
	runner.check(sim.phase == C.PH_SETPIECE and sim.sp_team == 1, "other team restarts")
	runner.check(sim.ball.field_type == C.FIELD_STREET and sim.ball.surface_type == C.SURFACE_DIRT and not sim.ball.out_of_play and sim.street_combat, "field and combat preserved")
