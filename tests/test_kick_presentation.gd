extends RefCounted
var runner


func _sim(field: int) -> MatchSim:
	var pair := TeamFactory.quick_pair(1739)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false})
	sim.phase = C.PH_PLAY
	sim.events.clear()
	return sim


func test_contact_occurs_on_exact_sixth_tick_without_pre_release() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		p.pos = Vector2.ZERO
		p.set_state(C.ST_RUN, 0.0)
		sim.ball.owner = p.index
		sim.ball.pos = Vector3(0.5, C.BALL_R, 0)
		sim.kick(p, Vector3(20, 1, 0), "shot")
		var touch := sim.touch_id
		for i in 5:
			sim._update_state(p, C.TICK)
			runner.check(sim.ball.owner == p.index and sim.touch_id == touch, "ball stays with kicker until contact")
		sim._update_state(p, C.TICK)
		runner.check(sim.ball.owner == -1 and sim.touch_id == touch + 1 and p.kick_t == 0.0, "release after exactly six ticks")
		runner.check(is_equal_approx(p.state_t, C.KICK_RECOVERY_TIME), "animation starts recovery at exact contact")
		for i in 4:
			sim._update_state(p, C.TICK)
		runner.check(sim.touch_id == touch + 1, "no duplicate release")


func test_interrupted_contact_does_not_release_or_trigger_impact() -> void:
	var sim := _sim(C.FIELD_STREET)
	var p := sim.players[1] as SimPlayer
	p.set_state(C.ST_RUN, 0.0)
	sim.ball.owner = p.index
	sim.kick(p, Vector3(20, 1, 0), "shot")
	for i in 3:
		sim._update_state(p, C.TICK)
	sim.ball.owner = 7
	var touch := sim.touch_id
	for i in 6:
		sim._update_state(p, C.TICK)
	runner.check(sim.ball.owner == 7 and sim.touch_id == touch, "lost ball cannot be kicked")
	for event in sim.events:
		runner.check(event["type"] != "kick" and event["type"] != "fire_shot", "no fictional contact event")


func test_contact_metadata_survives_ball_motion_and_drives_fx() -> void:
	var sim := _sim(C.FIELD_COURT)
	var p := sim.players[1] as SimPlayer
	var at := Vector3(0.5, C.BALL_R, 0.2)
	sim.ball.owner = p.index
	sim.ball.pos = at
	sim._release_kick(p, Vector3(50, 0, 0), "fire_shot")
	var events := sim.events.duplicate(true)
	sim.ball.pos = Vector3(5, C.BALL_R, 3)
	sim.ball.vel = Vector3.ZERO
	var fx := MatchFx.new()
	fx.build(MatchFx.FULL)
	fx.present_events(events, sim)
	runner.check(fx.particles.size() == 18, "one fire burst")
	for row in fx.particles:
		runner.check(row["pos"] == at, "burst stays at actual strike")
	var kick: Dictionary = events[events.size() - 2]
	var velocity: Vector3 = kick["velocity"]
	runner.check(kick["position"] == at and is_equal_approx(velocity.length(), C.BALL_MAX_SPEED), "real clamped release vector captured")
	runner.check(sim.ball.pos == Vector3(5, C.BALL_R, 3), "fx never edits gameplay")
	fx.free()


func test_ball_rotation_uses_displacement_and_correct_rolling_direction() -> void:
	var start := Vector3(0, C.BALL_R, 0)
	var quarter := KickPresentation.VISUAL_BALL_RADIUS * PI * 0.5
	var finish := start + Vector3.RIGHT * quarter
	var turn := KickPresentation.ball_rotation(start, finish, 0.03)
	runner.check((turn * Vector3.DOWN).is_equal_approx(Vector3.LEFT), "bottom rotates against travel")
	runner.check(KickPresentation.ball_rotation(start, start, 0.03).is_equal_approx(Quaternion.IDENTITY), "stationary ball never rotates")
	runner.check(KickPresentation.ball_rotation(start, finish, 0.0).is_equal_approx(Quaternion.IDENTITY), "paused ball never rotates")
	runner.check(KickPresentation.ball_rotation(start, finish, 0.03, true).is_equal_approx(Quaternion.IDENTITY), "held ball never rolls")
	runner.check(KickPresentation.ball_rotation(start, start + Vector3.RIGHT * 10.0, 0.03).is_equal_approx(Quaternion.IDENTITY), "teleport not a roll")
	var air := KickPresentation.ball_rotation(start + Vector3.UP, finish + Vector3.UP, 0.03)
	runner.check(air.get_angle() < turn.get_angle(), "flight has slower visual spin")
	var ball := BallView.new()
	ball.build()
	ball.show_at(start, Vector3.RIGHT * 20.0, 0.0)
	ball.show_at(finish, Vector3.ZERO, 0.03)
	runner.check((ball.mesh.quaternion * Vector3.DOWN).is_equal_approx(Vector3.LEFT), "actual mesh follows rendered travel")
	ball.reset_motion()
	var before := ball.mesh.quaternion
	ball.show_at(start, Vector3.RIGHT, 0.03)
	runner.check(ball.mesh.quaternion.is_equal_approx(before), "timeline reset cannot inherit displacement")
	ball.free()


func test_feedback_scales_per_field_and_contact_pose_never_lags_release() -> void:
	runner.check(KickPresentation.feedback_strength(C.FIELD_COURT, C.SHOT_MIN) == 0.0 and KickPresentation.feedback_strength(C.FIELD_COURT, C.SHOT_MAX) == 1.0, "court charge range")
	runner.check(KickPresentation.feedback_strength(C.FIELD_STREET, C.STREET_SHOT_MIN) == 0.0 and KickPresentation.feedback_strength(C.FIELD_STREET, C.STREET_SHOT_MAX) == 1.0, "street charge range")
	var previous := Vector4(0, 0, C.KICK_RECOVERY_TIME + C.TICK, C.ST_KICK)
	var sample := KickPresentation.state_time(previous, C.ST_KICK, C.KICK_RECOVERY_TIME, 0.2)
	runner.check(is_equal_approx(sample, C.KICK_RECOVERY_TIME), "released shot samples contact, not backswing")
	var recovery := Vector4(0, 0, C.KICK_RECOVERY_TIME, C.ST_KICK)
	var next := KickPresentation.state_time(recovery, C.ST_KICK, C.KICK_RECOVERY_TIME - C.TICK, 0.5)
	runner.check(is_equal_approx(next, C.KICK_RECOVERY_TIME - C.TICK * 0.5), "follow-through still interpolates")


func test_kick_styles_survive_windup_release_and_replay_without_physical_changes() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		for data in [["pass", false, -1, KickPresentation.STYLE_PASS],
				["lob", false, -1, KickPresentation.STYLE_LOB],
				["lob", true, -1, KickPresentation.STYLE_CROSS],
				["shot", false, KickPresentation.STYLE_PLACED, KickPresentation.STYLE_PLACED],
				["fire_shot", false, -1, KickPresentation.STYLE_FIRE]]:
			var sim := _sim(field)
			var p := sim.players[1] as SimPlayer
			p.set_state(C.ST_RUN, 0.0)
			sim.ball.owner = p.index
			sim.ball.pos = Vector3(0.5, C.BALL_R, 0)
			var v := Vector3(18, 2, 1)
			var touch := sim.touch_id
			sim.kick(p, v, data[0], 2, data[1], data[2])
			runner.check(p.anim == data[3] and p.state == C.ST_KICK and p.pending_v == v, "style recorded without changing velocity")
			for i in 5:
				sim._update_state(p, C.TICK)
			runner.check(sim.ball.owner == p.index and sim.touch_id == touch, "same windup duration")
			sim._update_state(p, C.TICK)
			runner.check(p.anim == data[3] and sim.ball.owner == -1 and sim.ball.vel == v and sim.touch_id == touch + 1, "same contact, recorded style retained")
			sim._record()
			var frame: PackedFloat32Array = sim.replay_frames(1.0).back()
			var i := MatchSim.REPLAY_HEADER + p.index * MatchSim.REPLAY_PLAYER_STRIDE
			runner.check(int(frame[i + 4]) == data[3], "replay carries subtype")


func test_kick_visual_profiles_use_real_clips_and_contact_frame() -> void:
	var lib := CharacterLib.library()
	for style in range(KickPresentation.STYLE_KEEPER_THROW + 1):
		var clip := KickPresentation.clip_for_style(style, "Kick_Shot")
		runner.check(lib.has_animation(clip), "all styles reuse available original animations")
		if not lib.has_animation(clip):
			continue
		var length := lib.get_animation(clip).length
		var expected := float(PlayerView.KICK_CONTACT[clip])
		runner.check(is_equal_approx(PlayerView.kick_clip_time(clip, C.KICK_RECOVERY_TIME, length), expected), "original clip strike preserved")
	runner.check(KickPresentation.style_pose(KickPresentation.STYLE_LOB) != KickPresentation.style_pose(KickPresentation.STYLE_PLACED), "lift and placed finish have distinct torso poses")
	runner.check(KickPresentation.style_weight(C.KICK_WINDUP + C.KICK_RECOVERY_TIME) <= 0.000001 and KickPresentation.style_weight(C.KICK_RECOVERY_TIME) == 1.0 and KickPresentation.style_weight(0.0) == 0.0, "style follows physical timeline")
	runner.check(KickPresentation.kick_style("shot", false, true, true) == KickPresentation.STYLE_FIRST_SHOT and KickPresentation.kick_style("pass", false, false, false, true) == KickPresentation.STYLE_KEEPER_THROW, "instant finish and held distribution have distinct subtype")
	var sim := _sim(C.FIELD_STREET)
	var p := sim.players[1] as SimPlayer
	p.set_state(C.ST_RUN, 0.0)
	sim.ball.owner = p.index
	var touch := sim.touch_id
	sim.flick_up(p, Vector2.RIGHT)
	runner.check(p.anim == KickPresentation.STYLE_FLICK and sim.ball.owner == -1 and sim.touch_id == touch + 1, "flick remains immediate")
