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


func test_radar_camera_heading_matches_controls_without_rotating_map() -> void:
	for field: int in [C.FIELD_STREET, C.FIELD_COURT]:
		for side: int in [0, 1]:
			var pair := TeamFactory.quick_pair(89)
			var sim := MatchSim.new()
			sim.setup(pair[0], pair[1], {"field_type": field, "traffic": false, "humans": [{"id": 0, "team": side}]})
			var player: SimPlayer = null
			for obj in sim.players:
				var candidate := obj as SimPlayer
				if candidate.active and candidate.team == side and not candidate.is_gk():
					player = candidate
					break
			runner.check(player != null, "active subject in both modes")
			if player == null:
				continue
			sim._give_control(sim.humans[0], player)
			player.pos = Vector2(2.0, -1.0)
			sim.ball.owner = player.index
			sim.ball.pos = C.v3(player.pos + Vector2(0.4, 0.0), C.BALL_R)
			var radar := MatchRadar.new()
			radar.configure(field, [Color.BLUE, Color.RED], sim.goal_marker_types)
			var mapped := radar.map_point(player.pos)
			var ball_mapped := radar.map_point(sim.ball_flat())
			var attack := sim.attack_dir(side)
			for yaw: float in [0.0, PI / 2.0, PI, -PI / 2.0]:
				var layout := CameraRig.personal_layout(CameraRig.CAM_ORBIT, C.v3(player.pos), attack, field, yaw)
				var axes: Basis = layout["basis"]
				var forward := CameraRig.world_stick(axes, Vector2.UP)
				radar.present(sim, true, 0.0, player.index, forward)
				runner.check(radar.camera_subject == player.index and radar.camera_heading.is_equal_approx(forward), "cue agrees with actual movement axes")
				runner.check(radar.map_point(player.pos) == mapped and radar.map_point(radar.ball_at) == ball_mapped, "map and ball remain stable during orbital turn")
				runner.check(radar.ball_owned and radar.ball_owner == player.index, "confirmed possession identified")
			var before := radar.refresh_left
			radar.present(sim, true, 0.0, player.index, Vector2.DOWN)
			runner.check(radar.refresh_left == before, "camera-only update does not resample positions")
			radar.present(sim, true, 0.0)
			runner.check(radar.camera_subject == -1 and radar.camera_heading == Vector2.ZERO, "shared views clear personal heading")
			radar.free()


func test_radar_heading_triangle_preserves_bearing_and_panel_bounds() -> void:
	for extent: Vector2 in [Vector2(224, 84), Vector2(120, 45), Vector2(100, 38)]:
		var area := Rect2(Vector2.ZERO, extent)
		for at: Vector2 in [area.get_center(), Vector2(13, 10), Vector2(extent.x - 13, extent.y - 10), Vector2(13, extent.y - 10), Vector2(extent.x - 13, 10)]:
			for i in 8:
				var forward := Vector2.RIGHT.rotated(float(i) * TAU / 8.0)
				var triangle := MatchRadar.heading_triangle(area, at, forward)
				runner.check(triangle.size() == 3, "valid arrow")
				if triangle.size() != 3:
					continue
				var tip_dir := (triangle[0] - (triangle[1] + triangle[2]) * 0.5).normalized()
				runner.check(tip_dir.dot(forward) > 0.999, "arrow preserves world bearing")
				for point in triangle:
					runner.check(area.has_point(point), "arrow does not overflow compact radar")
	runner.check(MatchRadar.heading_triangle(Rect2(0, 0, 224, 84), Vector2.ZERO, Vector2.ZERO).is_empty(), "no arrow without heading")
	runner.check(MatchRadar.heading_triangle(Rect2(0, 0, 224, 84), Vector2.ZERO, Vector2.INF).is_empty(), "invalid direction ignored")


func test_radar_possession_and_camera_subject_clear_on_actual_changes() -> void:
	var sim := _sim()
	var radar := MatchRadar.new()
	radar.configure(sim.field_type, [Color.BLUE, Color.RED], sim.goal_marker_types)
	var player := sim.players[1] as SimPlayer
	player.human = 0
	sim.ball.owner = player.index
	radar.present(sim, true, 0.0, player.index, Vector2.RIGHT)
	runner.check(radar.ball_owner == player.index and radar.camera_subject == player.index, "human carrier and viewpoint identified")
	var rival: SimPlayer = null
	for obj in sim.players:
		var candidate := obj as SimPlayer
		if candidate.active and candidate.team != player.team:
			rival = candidate
			break
	runner.check(rival != null, "opponent exists")
	if rival != null:
		rival.pos = Vector2(-5, 0)
		sim.ball.owner = rival.index
		sim.ball.pos = C.v3(rival.pos, C.BALL_R)
		radar.present(sim, true, 0.0, player.index, Vector2.RIGHT)
		runner.check(radar.ball_owner == rival.index and radar.ball_at == rival.pos and radar.camera_subject == player.index, "turnover immediately updates possession but not view subject")
	sim.ball.owner = -1
	radar.present(sim, true, 0.0, player.index, Vector2.RIGHT)
	runner.check(not radar.ball_owned and radar.ball_owner == -1, "loose ball has no possessor")
	player.human = -1
	radar.present(sim, true, 0.0, player.index, Vector2.RIGHT)
	runner.check(radar.camera_subject == -1 and radar.camera_heading == Vector2.ZERO, "uncontrolled player cannot retain heading cue")
	radar.present(sim, true, 0.0, 999, Vector2.RIGHT)
	runner.check(radar.camera_subject == -1, "invalid subject safely rejected")
	radar.present(sim, false, 0.0)
	runner.check(not radar.visible and radar.camera_subject == -1 and radar.ball_owner == -1, "interruption clears temporary markers")
	radar.free()
