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


func _street_sim(last: int, practice: bool = false) -> MatchSim:
	var pair := TeamFactory.quick_pair(89)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": C.FIELD_STREET, "street_combat": true, "traffic": false, "practice": practice})
	sim.phase = C.PH_PLAY
	sim.ball.owner = -1
	sim.ball.last_touch = last
	return sim


func test_street_lateral_restart_and_protected_space() -> void:
	var sim := _street_sim(1)
	sim.ball.pos = Vector3(5.0, C.BALL_R, C.STREET_HZ + C.BALL_R)
	sim.ball.exit_axis = C.EXIT_SIDE
	sim.ball.out_of_play = true
	var opponent := sim.players[1] as SimPlayer
	opponent.pos = Vector2(5.0, 3.1)
	sim._start_street_restart()
	runner.check(sim.sp_street_kind == C.RESTART_SIDE and sim.sp_team == 1 and sim.ball.owner >= 0, "side kick goes to other team")
	runner.check(is_equal_approx(sim.sp_street_spot.x, 5.0) and sim.sp_street_spot.y > 2.5, "restart near original exit")
	runner.check(opponent.pos.distance_to(sim.sp_street_spot) >= C.STREET_RESTART_CLEARANCE - 0.001, "opponent moves out of restart radius")
	var spot := sim.ball.pos
	var clock := sim.clock
	sim.tick()
	runner.check(sim.ball.pos == spot and sim.clock == clock, "ball and clock stay still while restarting")


func test_street_end_line_awards_clearance_or_corner() -> void:
	for direction in [-1.0, 1.0]:
		var defender := 1 if direction > 0.0 else 0
		for last_team in 2:
			var sim := _street_sim(last_team * 6 + 1)
			sim.ball.pos = Vector3(direction * (C.STREET_HX + C.BALL_R), C.BALL_R, 2.5)
			sim.ball.exit_axis = C.EXIT_END
			sim.ball.out_of_play = true
			sim._start_street_restart()
			var is_corner := last_team == defender
			runner.check(sim.sp_street_kind == (C.RESTART_CORNER if is_corner else C.RESTART_CLEARANCE), "end line correctly classified")
			runner.check(sim.sp_team == (1 - defender if is_corner else defender), "correct restart team")
			var taker := sim.players[sim.sp_taker] as SimPlayer
			runner.check(taker.active and not taker.is_gk(), "only outfield player restarts")
			runner.check(absf(taker.pos.x) <= C.STREET_HX - C.PLAYER_R + 0.001 and absf(taker.pos.y) <= C.STREET_HZ - C.PLAYER_R + 0.001, "taker remains in bounds")
			if is_corner:
				runner.check(absf(sim.sp_street_spot.x) > 12.0 and sim.sp_street_spot.y > 2.5, "corner near both edges")
			else:
				runner.check(absf(sim.sp_street_spot.y) <= 1.0, "clearance near goal centre")
			runner.check(sim.ball.in_goal == 0 and not sim.ball.out_of_play, "restart is not a goal")
			sim.phase_t = 0.001
			sim.tick()
			runner.check(sim.phase == C.PH_PLAY and sim.sp_street_kind == C.RESTART_NONE, "restart returns to play")


func test_street_training_always_has_a_restart_taker() -> void:
	var sim := _street_sim(1, true)
	sim.ball.pos = Vector3(C.STREET_HX + C.BALL_R, C.BALL_R, 3.0)
	sim.ball.exit_axis = C.EXIT_END
	sim._start_street_restart()
	runner.check(sim.sp_team == 0 and sim.sp_taker >= 0 and sim.ball.owner == sim.sp_taker, "solo practice returns the ball")


func test_ball_exit_metadata_first_boundary_and_reset() -> void:
	var b := SimBall.new()
	b.field_type = C.FIELD_STREET
	b.reset(Vector2(C.STREET_HX - 0.05, C.STREET_HZ - 0.4))
	b.vel = Vector3(18, 0, 3)
	for i in 20:
		b.step(C.TICK)
		if b.out_of_play:
			break
	runner.check(b.exit_axis == C.EXIT_END and b.out_of_play, "first boundary is goal line")
	b.reset(Vector2(0, -C.STREET_HZ + 0.05))
	runner.check(b.exit_axis == C.EXIT_NONE, "reset clears boundary metadata")
	b.vel = Vector3(0, 0, -20)
	for i in 20:
		b.step(C.TICK)
		if b.out_of_play:
			break
	runner.check(b.exit_axis == C.EXIT_SIDE and b.out_of_play, "negative sideline recorded")


func test_player_separation_cannot_push_through_field_boundary() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var pair := TeamFactory.quick_pair(415)
		var sim := MatchSim.new()
		sim.setup(pair[0], pair[1], {"field_type": field})
		var a := sim.players[1] as SimPlayer
		var b := sim.players[7] as SimPlayer
		for obj in sim.players:
			var p := obj as SimPlayer
			p.active = p == a or p == b
			p.vel = Vector2.ZERO
		a.pos = Vector2(0, sim.half_width() - C.PLAYER_R)
		b.pos = a.pos - Vector2(0, 0.15)
		sim._integrate_players(C.TICK)
		runner.check(a.pos.y <= sim.half_width() - C.PLAYER_R + 0.0001 and b.pos.y <= sim.half_width() - C.PLAYER_R + 0.0001, "separation remains inside sideline")
		runner.check(a.pos.distance_to(b.pos) > 0.15, "separation still moves colliding athletes apart")
		if field == C.FIELD_COURT:
			var center := Vector2(sim.half_length() - C.CORNER_R, sim.half_width() - C.CORNER_R)
			var normal := Vector2(1, 1).normalized()
			var radius := C.CORNER_R - C.PLAYER_R
			a.pos = center + normal * radius
			b.pos = center + normal * (radius - 0.15)
			sim._integrate_players(C.TICK)
			runner.check(a.pos.distance_to(center) <= radius + 0.0001 and b.pos.distance_to(center) <= radius + 0.0001, "rounded corner cannot be crossed by separation")
