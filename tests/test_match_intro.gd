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
	runner.check(MatchIntroPlan.feature({}) == "PARTIDA" and MatchIntroPlan.duration({}) == 6.4, "regular match duration")
	runner.check(MatchIntroPlan.feature({"career_rivalry": true}) == "DUELO DE RIVAIS", "rival presentation")
	runner.check(MatchIntroPlan.feature({"career_final": true, "career_rivalry": true}) == "GRANDE FINAL", "final takes precedence")
	runner.check(MatchIntroPlan.feature({"needs_winner": true}) == "MATA-MATA", "knockout label")
	runner.check(MatchIntroPlan.duration({"career_final": true}) == 7.4, "featured duration")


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
	for seconds: float in [6.4, 7.4]:
		runner.check(MatchIntroPlan.shot_team(0.0, seconds) == -1, "overview first")
		runner.check(MatchIntroPlan.shot_team(1.0, seconds) == 0, "home second")
		runner.check(MatchIntroPlan.shot_team(seconds - 1.0, seconds) == 1, "visitors second lineup")
		runner.check(MatchIntroPlan.shot_team(seconds - 0.2, seconds) == -1 and MatchIntroPlan.ready_stage(seconds - 0.2, seconds), "field overview before kickoff")
	var sim := _sim(C.FIELD_COURT)
	var intro := MatchIntro.new()
	intro.build(sim, {}, [Color.RED, Color.BLUE])
	runner.check(not intro.step(3.0) and is_equal_approx(intro.elapsed, 0.1), "long load frame does not skip presentation")
	for i in 64:
		intro.step(0.1)
	runner.check(is_equal_approx(intro.elapsed, intro.duration) and intro.step(0.1), "auto finish bounded by duration")
	intro.free()


func test_lineup_represents_active_players_and_actual_roles_without_rng() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var before := sim.rng.state
		for team in 2:
			var rows := MatchIntroPlan.lineup(sim, team)
			runner.check(rows.size() == (3 if field == C.FIELD_STREET else 6), "only actual starters shown")
			var seen := {}
			for row in rows:
				var p := sim.players[int(row["index"])] as SimPlayer
				runner.check(p.team == team and p.active and row["name"] == p.data.name and row["number"] == p.data.number, "lineup identity comes from actual starter")
				runner.check(row["role"] == MatchIntroPlan.role_label(p.role) and bool(row["controlled"]) == (p.human >= 0), "real role and current human assignment")
				runner.check(not seen.has(p.index) and (field != C.FIELD_STREET or row["role"] != "GOL"), "unique starters and no street keeper")
				seen[p.index] = true
				var point: Vector2 = row["point"]
				runner.check(absf(point.x) <= 1.0 and absf(point.y) <= 1.0, "normalized tactics diagram")
		runner.check(MatchIntroPlan.control_label(sim, 0) == "1 controle" and MatchIntroPlan.control_label(sim, 1) == "CPU", "actual controller counts")
		runner.check(sim.rng.state == before and sim.tick_n == 0, "presentation is read only")


func test_entry_offsets_preserve_outfield_spacing_and_final_kickoff() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var offsets := MatchIntroPlan.entry_offsets(sim)
		var duration := MatchIntroPlan.duration({})
		for team in 2:
			var outfield := sim.team_players(team, true)
			var expected: Vector2 = offsets[(outfield[0] as SimPlayer).index]
			runner.check(expected.x * sim.attack_dir(team) <= 0.0, "entry from own half")
			for obj in outfield:
				var p := obj as SimPlayer
				runner.check(offsets[p.index] == expected, "outfield formation maintains common translation")
			for obj in sim.team_players(team):
				var p := obj as SimPlayer
				var before := MatchIntroPlan.entry_sample(p.pos, offsets[p.index], 0.0, duration)
				var after := MatchIntroPlan.entry_sample(p.pos, offsets[p.index], duration - MatchIntroPlan.READY_SECONDS, duration)
				runner.check(absf(before.x) <= sim.half_length() - C.PLAYER_R + 0.001 and absf(before.y) <= sim.half_width(), "legal starting positions")
				runner.check(Vector2(after.x, after.y).is_equal_approx(p.pos) and after.z == 0.0, "last overview shows exact formation")
		runner.check(sim.tick_n == 0, "entry does not tick the game")


func test_loading_cover_and_intro_roster_layout_have_bounded_stages() -> void:
	runner.check(MatchIntroPlan.covered(true, 1) and MatchIntroPlan.covered(true, 2) and not MatchIntroPlan.covered(true, 3) and not MatchIntroPlan.covered(false, 0), "freeze only while staged cover is visible")
	var sim := _sim(C.FIELD_STREET)
	var cfg := {"teams": sim.teams, "field_type": C.FIELD_STREET, "career_final": true}
	runner.check(MatchIntroPlan.loading_title(cfg) == "Gozinho · GRANDE FINAL" and MatchIntroPlan.loading_matchup(cfg).contains((sim.teams[0] as TeamData).name), "loading card uses actual matchup")
	var intro := MatchIntro.new()
	intro.build(sim, cfg, [Color.RED, Color.BLUE])
	intro.step(0.0)
	runner.check(not intro.lineup_board.visible, "overview does not cover the pitch diagram")
	intro.elapsed = MatchIntroPlan.OVERVIEW_SECONDS
	intro.step(0.0)
	intro.layout(Rect2(14, 10, 960, 540))
	runner.check(intro.lineup_board.visible and intro.lineup_board.pitch.visible and intro.lineup_board.pitch.rows.size() == 3, "wide lineup includes three real starters and diagram")
	intro.layout(Rect2(14, 10, 420, 300))
	runner.check(intro.lineup_board.visible and not intro.lineup_board.pitch.visible, "compact view retains roster text")
	intro.layout(Rect2(14, 10, 420, 180))
	runner.check(not intro.lineup_board.visible, "very short view prioritizes field and skip")
	intro.elapsed = intro.duration - MatchIntroPlan.READY_SECONDS * 0.5
	intro.step(0.0)
	runner.check(not intro.lineup_board.visible and intro.shown_ready, "ready overview closes lineup")
	intro.free()
