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


func test_contact_clips_use_recorded_state_time_and_real_assets() -> void:
	var lib := CharacterLib.library()
	for clip: String in ["Slide", "Slide_Exit", "Hit_Knockback", "GetUp", "Stumble"]:
		runner.check(lib.has_animation(clip), "contact uses existing asset: " + clip)
		if not lib.has_animation(clip):
			return
	var slide_length := lib.get_animation("Slide").length
	var start := PlayerView.contact_clip_time(C.ST_SLIDE, 0, C.SLIDE_TIME, slide_length)
	var middle := PlayerView.contact_clip_time(C.ST_SLIDE, 0, C.SLIDE_TIME * 0.5, slide_length)
	var end := PlayerView.contact_clip_time(C.ST_SLIDE, 0, 0.0, slide_length)
	runner.check(PlayerView.contact_clip(C.ST_SLIDE, 0, C.SLIDE_TIME) == "Slide" and start == 0.0 and middle > start and end > middle and end < slide_length, "slide traverses one cycle without wrapping")
	var exit_length := lib.get_animation("Slide_Exit").length
	runner.check(PlayerView.contact_clip(C.ST_RECOVER, 0, C.SLIDE_RECOVER) == "Slide_Exit" and PlayerView.contact_clip(C.ST_RECOVER, 1, C.GK_RECOVER_TIME) == "", "outfield and keeper recovery stay separate")
	runner.check(PlayerView.contact_clip_time(C.ST_RECOVER, 0, C.SLIDE_RECOVER, exit_length) == 0.0 and PlayerView.contact_clip_time(C.ST_RECOVER, 0, 0.0, exit_length) > exit_length * 0.99, "rise completes within actual recovery")
	runner.check(PlayerView.contact_clip(C.ST_DOWN, 0, C.DOWN_TIME) == "Hit_Knockback" and PlayerView.contact_clip(C.ST_DOWN, 0, C.DOWN_TIME - PlayerView.FALL_TIME) == "GetUp", "fall switches to rise by recorded state time")
	var rise_length := lib.get_animation("GetUp").length
	runner.check(PlayerView.contact_clip_time(C.ST_DOWN, 0, C.DOWN_TIME - PlayerView.FALL_TIME, rise_length) == 0.0, "normal rise begins at boundary")
	runner.check(PlayerView.contact_clip(C.ST_DOWN, C.DOWN_BICYCLE, C.BICYCLE_LANDING_TIME) == "GetUp" and PlayerView.contact_clip_time(C.ST_DOWN, C.DOWN_BICYCLE, C.BICYCLE_LANDING_TIME, rise_length) > rise_length * 0.5, "bicycle landing uses shorter rising section")
	runner.check(PlayerView.contact_clip_time(C.ST_DOWN, C.DOWN_BICYCLE, 0.0, rise_length) > rise_length * 0.99, "short landing reaches upright endpoint")


func test_contact_state_metadata_preserves_original_simulation_durations() -> void:
	var pair := TeamFactory.quick_pair(616)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": C.FIELD_STREET, "street_combat": true})
	var p := sim.players[1] as SimPlayer
	p.set_state(C.ST_RUN, 0.0)
	runner.check(p.stagger_from_hit(Vector2.RIGHT, false) and p.anim == 0 and is_equal_approx(p.state_t, C.COMBAT_STAGGER_TIME), "normal hit metadata and duration")
	p.set_state(C.ST_RUN, 0.0)
	runner.check(p.stagger_from_hit(Vector2.RIGHT, true) and p.anim == C.STAGGER_EMPOWERED and is_equal_approx(p.state_t, C.COMBAT_STRONG_STAGGER_TIME), "empowered hit metadata and duration")
	var lib := CharacterLib.library()
	var duration := lib.get_animation("Stumble").length
	runner.check(PlayerView.contact_clip_time(C.ST_STAGGER, 0, C.COMBAT_STAGGER_TIME, duration) == 0.0 and PlayerView.contact_clip_time(C.ST_STAGGER, C.STAGGER_EMPOWERED, C.COMBAT_STRONG_STAGGER_TIME, duration) == 0.0, "both reactions begin at source frame zero")
	p.set_state(C.ST_AERIAL, C.TICK * 0.5, MatchSim.AER_BICYCLE)
	sim._update_state(p, C.TICK)
	runner.check(p.state == C.ST_DOWN and p.anim == C.DOWN_BICYCLE and is_equal_approx(p.state_t, C.BICYCLE_LANDING_TIME), "bicycle records short landing, unchanged duration")
	p.knock_down()
	runner.check(p.anim == 0 and is_equal_approx(p.state_t, C.DOWN_TIME), "normal knockdown remains independent")
	sim._update_state(p, C.DOWN_TIME + C.TICK)
	runner.check(p.state == C.ST_RUN, "presentation metadata does not extend physics lock")


func test_run_balance_responds_to_acceleration_braking_and_side_drift() -> void:
	var accelerating := PlayerView.motion_targets(1.0, 5.0, Vector2(0.1, 0), 0.0, C.TICK)
	var braking := PlayerView.motion_targets(5.0, 1.0, Vector2(0.02, 0), 0.0, C.TICK)
	runner.check(accelerating.x > 0.0 and braking.x < 0.0 and absf(accelerating.x) <= PlayerView.RUN_PITCH_MAX and absf(braking.x) <= PlayerView.RUN_PITCH_MAX, "bounded opposite pitch for acceleration and braking")
	var left := PlayerView.motion_targets(4.0, 4.0, Vector2(0, 0.06), 0.0, C.TICK)
	var right := PlayerView.motion_targets(4.0, 4.0, Vector2(0, -0.06), 0.0, C.TICK)
	runner.check(left.y > 0.0 and is_equal_approx(left.y, -right.y) and left.y <= PlayerView.RUN_DRIFT_MAX + 0.000001, "lateral body bank mirrors travel")
	runner.check(PlayerView.motion_targets(4.0, 4.0, Vector2(0.06, 0), 0.0, C.TICK).is_zero_approx(), "straight steady stride unchanged")
	runner.check(PlayerView.motion_targets(0.0, 5.0, Vector2(12, 0), 0.0, C.TICK).is_zero_approx(), "teleport does not create a false acceleration")
	runner.check(PlayerView.motion_targets(0.0, 5.0, Vector2.ZERO, 0.0, 0.0).is_zero_approx(), "pause cannot divide by zero")


func test_body_motion_is_frozen_and_reset_at_timeline_boundaries() -> void:
	var view := PlayerView.new()
	view.update_body_motion(Vector2.ZERO, 0.0, 1.0, C.TICK, true, true)
	view.update_body_motion(Vector2(0.08, 0), 0.0, 4.0, C.TICK, true, false)
	var pitch := view.run_pitch
	runner.check(pitch > 0.0 and pitch < PlayerView.RUN_PITCH_MAX, "body transition is eased")
	view.update_body_motion(Vector2.ZERO, PI, 0.0, 0.0, true, false)
	runner.check(view.run_pitch == pitch and view.previous_speed == 4.0 and view.previous_facing == 0.0, "pause does not advance balance or sample")
	view.update_body_motion(Vector2(10, 0), 0.0, 4.0, C.TICK, true, false)
	runner.check(view.run_pitch == 0.0 and view.run_drift == 0.0 and view.run_lean == 0.0, "restart cut clears motion")
	view.update_body_motion(Vector2(0.1, 0), 0.0, 6.0, C.TICK, true, false)
	view.update_body_motion(Vector2.ZERO, 0.0, 0.0, C.TICK, false, true)
	runner.check(view.run_pitch == 0.0 and not view.facing_sample_valid, "contact action does not inherit running pose")
	view.reset_presentation()
	runner.check(view.previous_speed == 0.0 and view.run_pitch == 0.0 and view.run_drift == 0.0, "replay cut clears presentation history")
	view.free()


func test_directional_feints_have_distinct_timing_and_mirrored_steps() -> void:
	var early := C.SKILL_TIME * 0.7
	var burst := PlayerView.feint_timing(SkillTechnique.BURST, early)
	var turn := PlayerView.feint_timing(SkillTechnique.TURN, early)
	runner.check(burst.x > turn.x and is_equal_approx(burst.x, 1.0), "burst drives early while return turn develops later")
	var first := PlayerView.feint_timing(SkillTechnique.STEP_OVER, C.SKILL_TIME * 0.75)
	var second := PlayerView.feint_timing(SkillTechnique.STEP_OVER, C.SKILL_TIME * 0.25)
	runner.check(first.y > 0.0 and second.y < 0.0, "two alternating leg phases")
	for kind in range(SkillTechnique.STEP_OVER + 1):
		runner.check(PlayerView.feint_timing(kind, C.SKILL_TIME).is_zero_approx() and PlayerView.feint_timing(kind, 0.0).is_zero_approx(), "no abrupt pose at start or end")
