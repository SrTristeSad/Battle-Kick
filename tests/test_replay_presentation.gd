extends RefCounted
var runner


func _sim(field: int = C.FIELD_COURT) -> MatchSim:
	var pair := TeamFactory.quick_pair(928)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false})
	sim.phase = C.PH_PLAY
	return sim


func test_replay_snapshot_records_actual_power_and_visibility() -> void:
	var sim := _sim(C.FIELD_STREET)
	var p := sim.players[2] as SimPlayer
	p.power_t = 1.0
	p.blocking = true
	sim.ball.owner = -1
	sim.ball.vel = Vector3(10, 2, -1)
	sim.shot_live = true
	sim.touch_id = 18
	sim.replay_fire_touch = 18
	sim._record()
	var frame: PackedFloat32Array = sim.replay_frames(1.0)[0]
	var offset := MatchSim.replay_effect_offset(sim.players.size())
	var e := offset + MatchSim.REPLAY_EFFECT_HEADER + p.index * MatchSim.REPLAY_EFFECT_STRIDE
	runner.check(MatchSim.replay_has_effects(frame, sim.players.size()), "extended snapshot layout")
	runner.check(frame[offset] == 1.0 and frame[offset + 1] == -1.0, "fire shot recorded only while loose")
	runner.check(Vector3(frame[offset + 2], frame[offset + 3], frame[offset + 4]) == sim.ball.vel, "original ball velocity recorded")
	runner.check(frame[e] == 1.0 and frame[e + 1] == 1.0 and frame[e + 2] == 1.0, "power and guard state recorded")
	runner.check(frame[offset + MatchSim.REPLAY_EFFECT_HEADER] == 0.0, "inactive street keeper omitted")
	sim.touch_id += 1
	sim._record()
	frame = sim.replay_frames(1.0).back()
	runner.check(frame[offset] == 0.0, "deflection clears fire trail")


func test_replay_interpolates_positions_angles_and_timers() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	p.pos = Vector2.ZERO
	p.facing = Vector2.from_angle(deg_to_rad(179.0))
	p.vel = Vector2(2, 0)
	p.set_state(C.ST_KICK, 0.3)
	sim.ball.pos = Vector3(0, C.BALL_R, 0)
	sim._record()
	p.pos = Vector2(0.2, 0.1)
	p.facing = Vector2.from_angle(deg_to_rad(-179.0))
	p.vel = Vector2(4, 0)
	p.state_t = 0.2
	sim.ball.pos = Vector3(0.4, C.BALL_R, 0)
	sim._record()
	var frames := sim.replay_frames(1.0)
	var first: PackedFloat32Array = frames[0]
	var second: PackedFloat32Array = frames[1]
	var mid := MatchSim.interpolate_replay(first, second, 0.5, sim.players.size())
	var i := MatchSim.REPLAY_HEADER + p.index * MatchSim.REPLAY_PLAYER_STRIDE
	runner.check(is_equal_approx(mid[0], 0.2) and is_equal_approx(mid[i], 0.1), "continuous ball and athlete position")
	runner.check(absf(absf(mid[i + 2]) - PI) < 0.01, "rotation takes short path across wrap")
	runner.check(int(mid[i + 3]) == C.ST_KICK and is_equal_approx(mid[i + 5], 3.0) and is_equal_approx(mid[i + 6], 0.25), "speed and matching state timer interpolate")
	runner.check(first[0] == 0.0 and is_equal_approx(second[0], 0.4), "original snapshots immutable")
	runner.check(MatchSim.interpolate_replay(first, second, 1.0, sim.players.size()) == second, "exact final frame")


func test_replay_does_not_blend_teleport_or_discrete_actions() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	p.pos = Vector2.ZERO
	p.set_state(C.ST_RUN, 0.0)
	sim.ball.pos = Vector3(0, C.BALL_R, 0)
	sim._record()
	p.pos = Vector2(8, 0)
	p.set_state(C.ST_DOWN, 1.0)
	sim.ball.pos.x = 9.0
	sim._record()
	var frames := sim.replay_frames(1.0)
	var first: PackedFloat32Array = frames[0]
	var second: PackedFloat32Array = frames[1]
	var mid := MatchSim.interpolate_replay(first, second, 0.5, sim.players.size())
	var i := MatchSim.REPLAY_HEADER + p.index * MatchSim.REPLAY_PLAYER_STRIDE
	runner.check(mid[0] == first[0] and mid[i] == first[i], "teleports not interpolated")
	runner.check(int(mid[i + 3]) == C.ST_RUN and mid[i + 6] == 0.0, "state never averaged")
	second[4] = C.PH_KICKOFF
	runner.check(MatchSim.interpolate_replay(first, second, 0.9, sim.players.size()) == first, "phase boundary is a cut")


func test_camera_protects_frame_and_delays_zoom_in() -> void:
	var zoom := CameraRig.advance_zoom(12.0, 15.0, 18.0, C.TICK, 0.0)
	runner.check(zoom.x >= 18.0 and zoom.y > 0.0, "widen immediately for safety")
	var held := CameraRig.advance_zoom(zoom.x, 12.0, 13.0, 0.1, zoom.y)
	runner.check(held.x == zoom.x and held.y < zoom.y, "holds wide frame through brief change")
	var after := CameraRig.advance_zoom(held.x, 12.0, 13.0, 0.3, held.y)
	runner.check(after.x < held.x and after.x >= 13.0, "narrows smoothly without clipping")
	var stable := CameraRig.advance_zoom(12.1, 12.0, 12.0, 0.1, 0.0)
	runner.check(is_equal_approx(stable.x, 12.1), "tiny zoom changes suppressed")
	var paused := CameraRig.tracking_center(Vector3.ZERO, Vector3(20, 0, 0), 0.0)
	runner.check(paused == Vector3.ZERO, "paused camera does not drift")
	var normal := CameraRig.tracking_center(Vector3.ZERO, Vector3(1, 0, 0), C.TICK).x
	var long_pass := CameraRig.tracking_center(Vector3.ZERO, Vector3(20, 0, 0), C.TICK).x / 20.0
	runner.check(long_pass > normal, "large displacement catches up faster")


func test_replay_reset_removes_live_transients() -> void:
	var view := PlayerView.new()
	view.begin_receive(1.1, 10.0, 1.0)
	view.begin_combat_swing(true)
	view.last_state = C.ST_CELEBRATE
	view.oneshot = "Dance"
	view.skill_visual = 0.1
	view.reset_presentation()
	runner.check(view.last_state == -1 and view.oneshot.is_empty() and view.combat_swing_t == 0.0 and view.skill_visual == 0.0, "new timeline starts clean")
	view.free()
