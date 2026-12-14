extends RefCounted
var runner


func _sim() -> MatchSim:
	var pair := TeamFactory.quick_pair(88)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": C.FIELD_STREET, "street_combat": true, "traffic": false})
	return sim


func test_radar_uses_street_proportions_and_limits() -> void:
	var sim := _sim()
	var radar := MatchRadar.new()
	radar.configure(sim.field_type, [Color.BLUE, Color.RED], sim.goal_marker_types)
	var pitch := radar.pitch_rect()
	runner.check(is_equal_approx(pitch.size.x / pitch.size.y, C.STREET_HX / C.STREET_HZ), "radar preserves road proportions")
	runner.check(radar.map_point(Vector2.ZERO).distance_to(pitch.get_center()) < 0.01, "centre is correct")
	runner.check(radar.map_point(Vector2(-C.STREET_HX, -C.STREET_HZ)).distance_to(pitch.position) < 0.01, "near corner projects correctly")
	runner.check(radar.map_point(Vector2(99, 99)).distance_to(pitch.end) < 0.01, "out of bounds positions clamp")
	runner.check(radar.goal_types == sim.goal_marker_types, "actual marker types retained")
	runner.check(radar.mouse_filter == Control.MOUSE_FILTER_IGNORE, "radar cannot consume touch or mouse input")
	radar.free()


func test_radar_shows_only_active_roster_and_current_positions() -> void:
	var sim := _sim()
	var radar := MatchRadar.new()
	radar.configure(sim.field_type, [Color.BLUE, Color.RED], sim.goal_marker_types)
	var player := sim.players[1] as SimPlayer
	player.pos = Vector2(2.3, -1.8)
	player.human = 0
	sim.ball.pos = Vector3(2.7, C.BALL_R, -1.8)
	radar.present(sim, true, 0.0)
	runner.check(radar.visible and radar.marks.size() == 6, "three versus three shown without reserves")
	var mark_found := false
	for mark in radar.marks:
		if int(mark["index"]) == player.index:
			mark_found = bool(mark["controlled"]) and mark["at"] == player.pos
	runner.check(mark_found and radar.ball_at.is_equal_approx(sim.ball_flat()), "actual ball and human position")
	player.knock_down()
	radar.present(sim, true, MatchRadar.REFRESH_INTERVAL + 0.01)
	var down := false
	for mark in radar.marks:
		if int(mark["index"]) == player.index:
			down = bool(mark["unavailable"])
	runner.check(down, "unavailable player retained but marked")
	radar.present(sim, false, 0.0)
	runner.check(not radar.visible, "hidden during interruptions")
	player.pos = Vector2(7, 1)
	radar.present(sim, true, 0.0)
	var fresh := false
	for mark in radar.marks:
		if int(mark["index"]) == player.index:
			fresh = mark["at"] == player.pos
	runner.check(fresh, "resumes with fresh position")
	radar.free()
