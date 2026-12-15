extends RefCounted
var runner


func test_kick_contact_timing_matches_motion_capture() -> void:
	var lib := CharacterLib.library()
	for clip: String in PlayerView.KICK_CONTACT:
		runner.check(lib.has_animation(clip), "timed kick uses a real clip")
		if not lib.has_animation(clip):
			continue
		var duration := lib.get_animation(clip).length
		var contact: float = PlayerView.KICK_CONTACT[clip]
		var start := PlayerView.kick_clip_time(clip, C.KICK_WINDUP + C.KICK_RECOVERY_TIME, duration)
		var strike := PlayerView.kick_clip_time(clip, C.KICK_RECOVERY_TIME, duration)
		var follow := PlayerView.kick_clip_time(clip, 0.0, duration)
		runner.check(start < strike and is_equal_approx(strike, contact), "windup reaches measured contact at release")
		runner.check(follow > strike and follow <= duration, "bounded follow-through")
		runner.check(PlayerView.kick_clip_time(clip, C.KICK_RECOVERY_TIME, duration) == strike, "same state time means same pose")
		runner.check(PlayerView.kick_clip_time(clip, -10.0, duration) == follow, "negative timer cannot advance beyond recovery")


func test_locomotion_hysteresis_and_speed() -> void:
	runner.check(PlayerView.choose_locomotion(0.45, "Idle") == "Idle", "idle resists tiny input")
	runner.check(PlayerView.choose_locomotion(0.45, "Jog_Fwd") == "Jog_Fwd", "jog does not flicker on braking")
	runner.check(PlayerView.choose_locomotion(0.2, "Jog_Fwd") == "Idle", "comes to a stop")
	runner.check(PlayerView.choose_locomotion(4.3, "Jog_Fwd") == "Jog_Fwd", "jog stable near sprint threshold")
	runner.check(PlayerView.choose_locomotion(4.3, "Sprint") == "Sprint", "sprint stable near threshold")
	runner.check(PlayerView.choose_locomotion(5.0, "Jog_Fwd") == "Sprint", "accelerates to sprint")
	runner.check(PlayerView.choose_locomotion(3.5, "Sprint") == "Jog_Fwd", "slows to jog")
	runner.check(PlayerView.locomotion_rate(0.7, "Jog_Fwd") < 0.3, "slow movement uses slow foot cycle")
	runner.check(is_equal_approx(PlayerView.locomotion_rate(PlayerView.SPRINT_SPEED, "Sprint"), 1.0), "native sprint matches native speed")


func test_player_uses_manual_presentation_clock() -> void:
	var data := PlayerData.new()
	data.hair = 1
	data.number = 8
	var first := PlayerView.new()
	first.build(Color.RED, Color.WHITE, data)
	runner.check(first.anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL, "only pose advances animation")
	runner.check(first.shot_clip == "Kick_Shot", "stable kick variant")
	first.free()
	data.number = 9
	var second := PlayerView.new()
	second.build(Color.RED, Color.WHITE, data)
	runner.check(second.shot_clip == "Kick_Shot2", "alternate kick is reproducible")
	second.free()


func test_keeper_recovery_pose_is_bounded_and_mirrored() -> void:
	runner.check(is_equal_approx(PlayerView.keeper_recovery_weight(C.GK_RECOVER_TIME), 1.0), "landing starts fully tilted")
	runner.check(is_zero_approx(PlayerView.keeper_recovery_weight(0.0)), "recovery finishes upright")
	runner.check(is_equal_approx(PlayerView.keeper_recovery_weight(C.GK_RECOVER_TIME * 0.5), 0.5), "continuous recovery")
	runner.check(PlayerView.keeper_dive_roll(1.0, 0.0) == -PlayerView.keeper_dive_roll(1.0, PI), "opposite goals mirror the roll")
	runner.check(PlayerView.keeper_dive_roll(-1.0, 0.0) == -PlayerView.keeper_dive_roll(1.0, 0.0), "both sides mirror correctly")


func test_compact_idle_samples_preserve_elapsed_time() -> void:
	var view := PlayerView.new()
	view.compact_animation = true
	runner.check(is_equal_approx(view.animation_delta(C.TICK, true), C.TICK), "first idle sample immediate")
	runner.check(view.animation_delta(C.TICK, true) < 0.0, "skip alternate idle sample")
	runner.check(is_equal_approx(view.animation_delta(C.TICK, true), C.TICK * 2.0), "idle cadence accumulates elapsed time")
	runner.check(view.animation_delta(0.0, true) < 0.0, "frozen idle requires no animation evaluation")
	view.animation_delta(C.TICK, true)
	runner.check(is_equal_approx(view.animation_delta(C.TICK, false), C.TICK) and view.idle_animation_elapsed == 0.0, "action bypasses idle budget")
	view.compact_animation = false
	runner.check(is_equal_approx(view.animation_delta(C.TICK, true), C.TICK), "full graphics preserve every sample")
	view.reset_presentation()
	runner.check(not view.idle_sample_ready and view.marker_clock == 0.0, "replay cut resets clocks")
	view.free()


func test_locomotion_rate_eases_without_delaying_new_clips() -> void:
	var next := PlayerView.smooth_locomotion_rate(0.5, 1.3, C.TICK, false)
	runner.check(next > 0.5 and next < 1.3, "smooth cadence inside a clip")
	runner.check(PlayerView.smooth_locomotion_rate(0.5, 1.3, C.TICK, true) == 1.3, "new clip immediately uses target")
	runner.check(is_equal_approx(PlayerView.smooth_locomotion_rate(1.3, 0.5, 1.0, false), 0.5), "settles after speed change")


func test_reception_pose_uses_actual_contact_and_preserves_running_cycle() -> void:
	var foot := PlayerView.reception_profile(0.88, 10.0, -1.0, 1.0, 0)
	var chest := PlayerView.reception_profile(1.3, 10.0, 1.0, 1.0, 1)
	runner.check(not foot["chest"] and foot["duration"] == PlayerView.RECEIVE_FOOT_TIME, "high foot contact does not become a chest animation")
	runner.check(chest["chest"] and chest["duration"] == PlayerView.RECEIVE_CHEST_TIME, "verified chest contact uses its real pose")
	var duration := PlayerView.RECEIVE_FOOT_TIME
	var stationary := PlayerView.receive_pose_amount(duration, duration, 1.0, 0.0, false)
	var running := PlayerView.receive_pose_amount(duration, duration, 1.0, 6.0, false)
	runner.check(stationary == 1.0 and running > 0.0 and running < stationary, "running receive preserves more locomotion")
	runner.check(PlayerView.receive_pose_amount(0.0, duration, 1.0, 6.0, false) == 0.0, "contact pose releases fully")
	runner.check(PlayerView.receive_pose_amount(duration * 0.5, duration, 1.0, 6.0, false) < running, "reception fades smoothly")
