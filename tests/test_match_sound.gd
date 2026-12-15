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


func test_crowd_reactions_are_contextual_and_bounded() -> void:
	runner.check(Sfx.reaction_for([{"type": "goal"}, {"type": "post"}, {"type": "goal"}]) == 1.0, "strongest event, no stacking")
	runner.check(Sfx.reaction_for([{"type": "shot_block"}]) > Sfx.reaction_for([{"type": "combination"}]), "dangerous contact stronger than build-up")
	runner.check(Sfx.reaction_for([{"type": "aerial", "shot": false}]) == 0.0, "clearance not announced as a shot")
	var rising := Sfx.crowd_step(0.0, 1.0, Sfx.CROWD_ATTACK * 0.5)
	runner.check(is_equal_approx(rising, 0.5), "smooth crowd attack")
	runner.check(Sfx.crowd_step(1.0, 0.0, 0.1) > 0.8 and Sfx.crowd_step(1.0, 0.0, 10.0) == 0.0, "slower release and bounded result")


func test_crowd_volume_and_live_duck_routing() -> void:
	runner.check(Sfx.is_crowd_cue("cheer") and Sfx.is_crowd_cue("street_cheer") and Sfx.is_crowd_cue("groan"), "audience cues share crowd volume")
	runner.check(not Sfx.is_crowd_cue("kick") and not Sfx.is_crowd_cue("goal_jingle"), "gameplay and jingle retain effects volume")
	runner.check(is_equal_approx(Sfx.voice_gain_db(-4.0, 96, true, -20.0, -6.0, 1.0), -17.0), "crowd cheer ducks despite priority")
	runner.check(is_equal_approx(Sfx.voice_gain_db(-4.0, 60, false, -20.0, -6.0, 1.0), -26.5), "ordinary effect ducks")
	runner.check(is_equal_approx(Sfx.voice_gain_db(-4.0, 90, false, -20.0, -6.0, 1.0), -24.0), "critical whistle preserved")
	var parry := _cue_names(Sfx.plan_events([{"type": "save", "catch": false}], C.FIELD_COURT, C.SURFACE_ASPHALT))
	runner.check(parry.has("parry_hit") and parry.has("groan") and not parry.has("tackle") and not parry.has("catch"), "parry has separate contact and crowd cues")


func test_crowd_anticipates_real_danger_without_mutating_simulation() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var pair := TeamFactory.quick_pair(742)
		var sim := MatchSim.new()
		sim.setup(pair[0], pair[1], {"field_type": field})
		sim.phase = C.PH_PLAY
		var p := sim.players[1] as SimPlayer
		sim.ball.owner = p.index
		sim.ball.pos = C.v3(sim.goal_pos(p.team) - Vector2(sim.attack_dir(p.team) * 3.0, 0), C.BALL_R)
		var before := sim.rng.state
		runner.check(Sfx.danger_level(sim) > 0.0, "carrier close to opponent goal")
		sim.ball.pos = C.v3(sim.own_goal(p.team), C.BALL_R)
		runner.check(Sfx.danger_level(sim) == 0.0, "no suspense at own goal")
		sim.ball.owner = -1
		sim.ball.pos = C.v3(sim.goal_pos(p.team) - Vector2(sim.attack_dir(p.team) * 3.0, 0), C.BALL_R)
		sim.ball.vel = Vector3(sim.attack_dir(p.team) * 20.0, 0, 0)
		sim.shot_live = true
		sim.shot_by = p.index
		runner.check(Sfx.danger_level(sim) > 0.5, "actual shot toward goal")
		sim.ball.vel = -sim.ball.vel
		runner.check(Sfx.danger_level(sim) == 0.0, "outgoing shot not dangerous")
		sim.phase = C.PH_TRAFFIC
		runner.check(Sfx.danger_level(sim) == 0.0 and sim.rng.state == before, "stoppage and presentation RNG independence")


func test_special_crowd_reaction_requires_executed_dribble() -> void:
	runner.check(Sfx.reaction_for([{"type": "skill", "dribble": true}]) > 0.0, "dribble gets subtle audience response")
	runner.check(Sfx.reaction_for([{"type": "skill", "dribble": false}]) == 0.0, "off-ball acceleration is not a dribble reaction")
	var ordinary := Sfx.plan_events([{"type": "goal"}], C.FIELD_COURT, C.SURFACE_ASPHALT)
	var decisive := Sfx.plan_events([{"type": "goal", "late_lead": true}], C.FIELD_COURT, C.SURFACE_ASPHALT)
	runner.check(ordinary.size() == decisive.size(), "decisive goal does not allocate extra sounds")
	var normal_gain := 0.0
	var decisive_gain := 0.0
	for cue in ordinary:
		if cue["name"] == "cheer":
			normal_gain = float(cue["gain"])
	for cue in decisive:
		if cue["name"] == "cheer":
			decisive_gain = float(cue["gain"])
	runner.check(decisive_gain > normal_gain and decisive_gain <= 0.0, "small bounded extra crowd gain")


func test_surface_bank_loads_only_relevant_ground_and_ambient_layers() -> void:
	var court := MatchSoundBank.names_for(C.FIELD_COURT, C.SURFACE_ASPHALT)
	var street := MatchSoundBank.names_for(C.FIELD_STREET, C.SURFACE_ASPHALT)
	var dirt := MatchSoundBank.names_for(C.FIELD_STREET, C.SURFACE_DIRT)
	runner.check(court.has("step_court") and court.has("slide_court") and not court.has("street_crowd") and not court.has("slide_dirt"), "arena does not load street textures")
	runner.check(street.has("step_asphalt") and street.has("slide_asphalt") and street.has("bounce_asphalt") and not street.has("step_dirt"), "asphalt uses its own surface set")
	runner.check(dirt.has("step_dirt") and dirt.has("slide_dirt") and dirt.has("bounce_dirt") and not dirt.has("slide_asphalt"), "dirt uses its own surface set")
	runner.check(dirt.has("street_crowd") and dirt.has("street_bed") and dirt.has("car_engine"), "street retains independent environment and crowd")
	runner.check(MatchSoundBank.stream("street_crowd").data != MatchSoundBank.stream("street_bed").data, "separate procedural layers")


func test_special_contact_sounds_follow_real_action_and_do_not_double_header() -> void:
	for field: int in [C.FIELD_COURT, C.FIELD_STREET]:
		var names := _cue_names(Sfx.plan_events([
			{"type": "kick", "kind": "aerial", "power": 16.0, "touch_id": 5},
			{"type": "aerial", "kind": MatchSim.AER_HEADER, "touch_id": 5, "shot": true}
		], field, C.SURFACE_ASPHALT))
		runner.check(names.size() == 1 and names[0] == "header_hit", "one physical headed contact")
		names = _cue_names(Sfx.plan_events([{"type": "kick", "kind": "lob", "power": 22.0}], field, C.SURFACE_ASPHALT))
		runner.check(names == ["ball_lift"], "loft sounds different from a forceful shot")
		names = _cue_names(Sfx.plan_events([{"type": "receive", "chest": true, "speed": 10.0}], field, C.SURFACE_ASPHALT))
		runner.check(names == ["chest_trap"], "actual chest reception")
		names = _cue_names(Sfx.plan_events([{"type": "combat_hit", "empowered": true, "blocked": false}], field, C.SURFACE_ASPHALT))
		runner.check(names == ["heavy_hit"], "actual powered impact")
		names = _cue_names(Sfx.plan_events([{"type": "combat_hit", "empowered": true, "blocked": true}], field, C.SURFACE_ASPHALT))
		runner.check(names == ["guard_hit"], "guard takes precedence")
		names = _cue_names(Sfx.plan_events([{"type": "shot_block"}], field, C.SURFACE_ASPHALT))
		runner.check(names == ["shot_block_hit"], "football block not ordinary tackle")
		runner.check(_cue_names(Sfx.plan_events([{"type": "slide"}], field, C.SURFACE_DIRT)) == [Sfx.slide_sound(field, C.SURFACE_DIRT)], "scrape follows surface even without a successful tackle")


func test_proximity_mix_and_pitch_are_bounded_and_preserve_whistle() -> void:
	var points := PackedVector2Array([Vector2.ZERO, Vector2(10, 0)])
	runner.check(Sfx.proximity_db(Vector3(10, 0, 0), points) == 0.0, "near either focus remains audible")
	runner.check(is_equal_approx(Sfx.proximity_db(Vector3(-20, 0, 0), points), Sfx.PROXIMITY_FAR_DB), "far impact bounded")
	runner.check(Sfx.proximity_db(Vector3.INF, points) == 0.0, "missing metadata preserves prior gain")
	var events := [{"type": "combat_hit", "by": 7, "position": Vector3(-20, 0, 0)}, {"type": "whistle"}]
	var near := Sfx.plan_events(events, C.FIELD_COURT, C.SURFACE_ASPHALT)
	var far := Sfx.plan_events(events, C.FIELD_COURT, C.SURFACE_ASPHALT, points)
	runner.check(near[0]["name"] == "whistle" and near[0]["gain"] == far[0]["gain"], "critical whistle independent of location")
	runner.check(is_equal_approx(float(far[1]["gain"]) - float(near[1]["gain"]), Sfx.PROXIMITY_FAR_DB), "only physical impact attenuated")
	for touch in 15:
		var event := {"by": 2, "touch_id": touch}
		var pitch := Sfx.cue_pitch(event)
		runner.check(pitch >= 0.9499 and pitch <= 1.0501 and pitch == Sfx.cue_pitch(event), "bounded deterministic variation")


func test_footsteps_follow_measured_displacement_and_reset_on_cuts() -> void:
	runner.check(Sfx.travelled_step(Vector2.ZERO, Vector2.ZERO, 6.0, C.TICK) == 0.0, "blocked athlete has no fake footsteps")
	runner.check(Sfx.travelled_step(Vector2.ZERO, Vector2(9, 0), 6.0, C.TICK) == 0.0, "teleport ignored")
	runner.check(is_equal_approx(Sfx.travelled_step(Vector2.ZERO, Vector2(0.10, 0), 6.0, C.TICK), 0.10), "normal run contributes actual travel")
	runner.check(Sfx.foot_rank(1.5, 1.5, 0.0, true) > Sfx.foot_rank(1.5, 1.5, 0.0, false), "local player's stride preferred")
	var pair := TeamFactory.quick_pair(733)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "field_type": C.FIELD_STREET})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		(obj as SimPlayer).vel = Vector2.ZERO
	var p := sim.players[1] as SimPlayer
	p.human = 0
	p.set_state(C.ST_RUN, 0.0)
	p.pos = Vector2.ZERO
	p.vel = Vector2.RIGHT * 6.0
	var sfx := Sfx.new()
	sfx.update_footsteps(sim, C.TICK)
	for i in 30:
		sfx.update_footsteps(sim, C.TICK)
	runner.check(sfx._foot_gap == 0.0 and not sfx._foot_distance.has(p.index), "stationary player never emits cadence even with velocity")
	for i in 18:
		p.pos += Vector2.RIGHT * 0.10
		sfx.update_footsteps(sim, C.TICK)
	runner.check(sfx._foot_gap > 0.0 and float(sfx._foot_distance[p.index]) < 0.40, "actual running distance produces a single stride")
	sfx.reset_footsteps()
	runner.check(sfx._foot_positions.is_empty() and sfx._foot_distance.is_empty() and sfx._foot_gap == 0.0, "replay/reset discards history")
	sfx.update_footsteps(sim, C.TICK)
	p.pos += Vector2(9, 0)
	sfx.update_footsteps(sim, C.TICK)
	runner.check(sfx._foot_gap == 0.0 and not sfx._foot_distance.has(p.index), "no catch-up footstep on discontinuity")
	sim.phase = C.PH_TRAFFIC
	sfx.update_footsteps(sim, C.TICK)
	runner.check(sfx._foot_positions.is_empty(), "stoppage clears tracking")
	sfx.free()
