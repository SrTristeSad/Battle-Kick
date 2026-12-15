extends RefCounted
var runner


func _sim(field: int, practice: bool = false, human: bool = true) -> MatchSim:
	var pair := TeamFactory.quick_pair(642)
	var sim := MatchSim.new()
	var humans := [{"id": 0, "team": 0}] if human else []
	sim.setup(pair[0], pair[1], {"field_type": field, "practice": practice, "humans": humans})
	return sim


func test_intro_is_optional_and_excludes_practice_and_cpu_only() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		runner.check(MatchIntroPlan.enabled(sim, {}), "normal interactive match gets opening")
		runner.check(not MatchIntroPlan.enabled(sim, {"match_intro": false}), "settings disable opening")
		runner.check(not MatchIntroPlan.enabled(sim, {}, {"intro": false}), "explicit override")
		runner.check(not MatchIntroPlan.enabled(_sim(field, true), {}), "practice immediately begins")
		runner.check(not MatchIntroPlan.enabled(_sim(field, false, false), {}), "CPU only skips cinematic")


func test_intro_distinguishes_final_rival_and_knockout() -> void:
	runner.check(MatchIntroPlan.feature({}) == "PARTIDA" and MatchIntroPlan.duration({}) == 4.4, "regular match duration")
	runner.check(MatchIntroPlan.feature({"career_rivalry": true}) == "DUELO DE RIVAIS", "rival presentation")
	runner.check(MatchIntroPlan.feature({"career_final": true, "career_rivalry": true}) == "GRANDE FINAL", "final takes precedence")
	runner.check(MatchIntroPlan.feature({"needs_winner": true}) == "MATA-MATA", "knockout label")
	runner.check(MatchIntroPlan.duration({"career_final": true}) == 5.4, "featured duration")


func test_intro_entry_positions_remain_in_field_and_restore_exact_formation() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var rng_before := sim.rng.state
		for obj in sim.players:
			var p := obj as SimPlayer
			if not p.active:
				continue
			var final_position := p.pos
			var offset := MatchIntroPlan.entry_offset(final_position, sim.attack_dir(p.team), sim.half_length())
			var before := MatchIntroPlan.entry_sample(final_position, offset, 0.0, 4.4)
			runner.check(absf(before.x) <= sim.half_length() and absf(before.y) <= sim.half_width(), "entry remains in pitch")
			runner.check(offset.x * sim.attack_dir(p.team) <= 0.0, "entry from own side")
			var mid := MatchIntroPlan.entry_sample(final_position, offset, 2.0, 4.4)
			runner.check(mid.z >= 0.0 and mid.z <= 3.0, "animation uses modest actual entry speed")
			var after := MatchIntroPlan.entry_sample(final_position, offset, 4.4, 4.4)
			runner.check(Vector2(after.x, after.y).is_equal_approx(final_position) and after.z == 0.0, "exact final pose")
			runner.check(p.pos == final_position, "visual plan never modifies simulation")
		runner.check(sim.tick_n == 0 and sim.rng.state == rng_before, "no gameplay or randomness")


func test_intro_camera_sequence_and_frame_spike_bound() -> void:
	for seconds: float in [4.4, 5.4]:
		runner.check(MatchIntroPlan.shot_team(0.0, seconds) == -1, "overview first")
		runner.check(MatchIntroPlan.shot_team(1.0, seconds) == 0, "home second")
		runner.check(MatchIntroPlan.shot_team(seconds - 0.2, seconds) == 1, "visitors last")
	var sim := _sim(C.FIELD_COURT)
	var intro := MatchIntro.new()
	intro.build(sim, {}, [Color.RED, Color.BLUE])
	runner.check(not intro.step(3.0) and is_equal_approx(intro.elapsed, 0.1), "long load frame does not skip presentation")
	for i in 44:
		intro.step(0.1)
	runner.check(is_equal_approx(intro.elapsed, intro.duration) and intro.step(0.1), "auto finish bounded by duration")
	intro.free()
