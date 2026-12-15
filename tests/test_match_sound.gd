extends RefCounted
var runner


func _cue_names(cues: Array[Dictionary]) -> Array[String]:
	var result: Array[String] = []
	for cue in cues:
		result.append(str(cue["name"]))
	return result


func test_sound_bank_is_cached_and_bounded() -> void:
	for key in MatchSoundBank.names():
		var audio := MatchSoundBank.stream(key)
		runner.check(audio != null and audio == MatchSoundBank.stream(key), "each effect generated only once")
		if audio == null:
			continue
		runner.check(audio.mix_rate == MatchSoundBank.RATE and not audio.stereo, "compact mono sample")
		runner.check(audio.get_length() > 0.0 and audio.get_length() <= 4.01, "short original sound")
		runner.check((audio.loop_mode == AudioStreamWAV.LOOP_FORWARD) == (key in MatchSoundBank.LOOPS), "only ambient tracks loop")
		if key in MatchSoundBank.LOOPS:
			runner.check(audio.loop_end == audio.data.size() / 2, "loop spans the sample frames")
	runner.check(MatchSoundBank.stream("unknown") == null, "unknown effect is harmless")


func test_event_audio_deduplicates_and_distinguishes_modes() -> void:
	var save := Sfx.plan_events([{"type": "catch"}, {"type": "save", "catch": true}], C.FIELD_COURT, C.SURFACE_ASPHALT)
	runner.check(save.size() == 1 and save[0]["name"] == "catch", "no doubled keeper catch")
	var tackle := Sfx.plan_events([{"type": "tackle"}, {"type": "trip"}], C.FIELD_COURT, C.SURFACE_ASPHALT)
	runner.check(tackle.size() == 1, "no doubled tackle")
	var shot := _cue_names(Sfx.plan_events([{"type": "kick", "power": 28.0}, {"type": "fire_shot"}], C.FIELD_COURT, C.SURFACE_ASPHALT))
	runner.check(shot.has("kick_hard") and shot.has("fire"), "fire overlays actual ball impact")
	var court := _cue_names(Sfx.plan_events([{"type": "goal"}, {"type": "traffic_begin"}, {"type": "bounce", "speed": 5}], C.FIELD_COURT, C.SURFACE_ASPHALT))
	var street := _cue_names(Sfx.plan_events([{"type": "goal"}, {"type": "traffic_begin"}, {"type": "bounce", "speed": 5}], C.FIELD_STREET, C.SURFACE_DIRT))
	runner.check(court.has("cheer") and court.has("net") and not court.has("car_horn"), "court identity")
	runner.check(street.has("street_cheer") and street.has("car_horn") and street.has("bounce_dirt") and not street.has("net"), "street identity")
	runner.check(Sfx.floor_sound(C.FIELD_STREET, C.SURFACE_ASPHALT, true) != Sfx.floor_sound(C.FIELD_STREET, C.SURFACE_DIRT, true), "separate surfaces")


func test_priority_pool_protects_critical_sounds() -> void:
	var priorities := PackedInt32Array([5, 90, 60])
	runner.check(Sfx.select_voice([true, false, true], priorities, 5) == 1, "free channel preferred")
	runner.check(Sfx.select_voice([true, true, true], priorities, 95) == 0, "goal can replace weakest channel")
	runner.check(Sfx.select_voice([true, true, true], priorities, 5) == -1, "footsteps cannot interrupt gameplay cues")
	runner.check(Sfx.select_voice([true, true, true], PackedInt32Array([90, 96, 100]), 60) == -1, "important whistles and goals protected")


func test_vehicle_profile_and_footstep_cadence() -> void:
	var start := Sfx.motor_profile(0.0)
	var middle := Sfx.motor_profile(0.5)
	var finish := Sfx.motor_profile(1.0)
	runner.check(is_zero_approx(start.x) and is_equal_approx(middle.x, 1.0) and is_zero_approx(finish.x), "engine fades in and out with driving phase")
	runner.check(start.y > finish.y and Sfx.motor_profile(0.5, 1).y > middle.y, "pitch variation for passing cars")
	runner.check(Sfx.step_stride(6.0) > Sfx.step_stride(2.0) and Sfx.step_stride(6.0) / 6.0 < Sfx.step_stride(2.0) / 2.0, "running cadence faster than walking")


func test_late_goal_metadata_regression() -> void:
	var pair := TeamFactory.quick_pair(317)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"length": 180.0})
	sim.clock = 12.0
	sim.score = [1, 1]
	sim.ball.last_touch = 1
	sim._goal_scored(0)
	var event: Dictionary = sim.events.back()
	runner.check(event.get("type", "") == "goal" and bool(event.get("late_lead", false)), "late go-ahead goal carries boolean metadata")
	runner.check(CommentaryCatalog.category_for(event, C.FIELD_COURT, sim.score) == "late_lead", "commentary receives real match context")
