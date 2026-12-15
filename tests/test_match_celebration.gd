extends RefCounted
var runner


func _sim(field: int = C.FIELD_COURT, practice: bool = false, human: bool = true) -> MatchSim:
	var pair := TeamFactory.quick_pair(813)
	var sim := MatchSim.new()
	var humans := [{"id": 0, "team": 0}] if human else []
	sim.setup(pair[0], pair[1], {"field_type": field, "practice": practice, "humans": humans})
	sim.phase = C.PH_PLAY
	return sim


func test_goal_collective_reactions_preserve_score_and_kickoff() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var scorer := sim.players[1] as SimPlayer
		sim.ball.last_touch = scorer.index
		var clock := sim.clock
		sim._goal_scored(0)
		runner.check(sim.score == [1, 0] and sim.goal_celebrant == scorer.index, "normal goal leader")
		for obj in sim.players:
			var p := obj as SimPlayer
			if not p.active:
				runner.check(p.state != C.ST_CELEBRATE, "inactive athletes excluded")
			elif p.index != scorer.index:
				runner.check(p.anim == (C.CELEBRATE_SUPPORT if p.team == 0 else C.CELEBRATE_DISAPPOINT), "correct team reaction")
		sim.set_celebration(2)
		runner.check(scorer.anim == 2, "original manual choice")
		for i in 20:
			sim.tick()
		runner.check(sim.clock == clock and sim.score == [1, 0], "stoppage does not advance match")
		sim.start_kickoff(1)
		runner.check(sim.goal_celebrant == -1 and sim.kickoff_team == 1, "leader cleared")
		for obj in sim.players:
			var p := obj as SimPlayer
			if p.active:
				runner.check(p.state == C.ST_RUN, "normal formation restored")


func test_own_goal_never_celebrates_for_conceding_team() -> void:
	var sim := _sim()
	var author := sim.players[7] as SimPlayer
	sim.ball.last_touch = author.index
	sim._goal_scored(0)
	runner.check(bool(sim.goals_log.back()["own"]) and author.anim == C.CELEBRATE_OWN_GOAL, "own goal author disappointed")
	var selected := sim.players[sim.goal_celebrant] as SimPlayer
	runner.check(selected.team == 0 and selected.active, "beneficiary celebrates")
	sim.set_celebration(1)
	runner.check(author.anim == C.CELEBRATE_OWN_GOAL and selected.anim == 1, "selection only affects beneficiary")


func test_celebration_slots_and_downed_athletes() -> void:
	var sim := _sim(C.FIELD_STREET)
	var down := sim.players[1] as SimPlayer
	down.set_state(C.ST_DOWN, 0.9)
	sim.ball.last_touch = down.index
	sim._goal_scored(0)
	runner.check(down.state == C.ST_DOWN and sim.goal_celebrant != down.index, "do not force injured pose")
	var a := sim.players[2] as SimPlayer
	var b := sim.players[3] as SimPlayer
	var spot := Vector2(sim.half_length(), sim.half_width())
	var first := MatchCelebration.support_target(sim, a, spot)
	var second := MatchCelebration.support_target(sim, b, spot)
	runner.check(first != second and absf(first.x) <= sim.half_length() and absf(second.y) <= sim.half_width(), "distinct bounded supporting targets")
	runner.check(MatchCelebration.reaction_strength(C.GOAL_PAUSE) == 0.0 and MatchCelebration.reaction_strength(0.0) == 1.0, "pose ramps in")


func test_goal_reactions_are_preserved_by_replay_snapshots() -> void:
	var sim := _sim()
	sim.ball.last_touch = 1
	sim._goal_scored(0)
	sim.tick()
	var frames := sim.replay_frames(1.0)
	runner.check(not frames.is_empty(), "goal frame available")
	var frame: PackedFloat32Array = frames.back()
	var support := MatchSim.REPLAY_HEADER + 2 * MatchSim.REPLAY_PLAYER_STRIDE
	var rival := MatchSim.REPLAY_HEADER + 7 * MatchSim.REPLAY_PLAYER_STRIDE
	runner.check(int(frame[support + 3]) == C.ST_CELEBRATE and int(frame[support + 4]) == C.CELEBRATE_SUPPORT, "teammate subtype recorded")
	runner.check(int(frame[rival + 4]) == C.CELEBRATE_DISAPPOINT, "rival subtype recorded")


func test_finale_title_requires_real_completed_final() -> void:
	var sim := _sim()
	sim.score = [3, 1]
	var cfg := {"career_final": true, "career_cup_final": true}
	runner.check(not MatchCelebration.champion(sim, cfg), "not crowned before full time")
	sim.phase = C.PH_FULLTIME
	runner.check(MatchCelebration.champion(sim, cfg) and MatchCelebration.finale_title(sim, cfg) == "CAMPEÃO DA COPA PITCHBOX", "actual cup champion")
	runner.check(MatchCelebration.finale_title(sim, {"career_final": true}) == "CAMPEÃO DA DIVISÃO", "lower division title")
	runner.check(MatchCelebration.finale_duration(sim, cfg) == 4.2 and MatchCelebration.finale_duration(sim, {}) == 2.6, "distinct duration")
	sim.score = [1, 1]
	runner.check(not MatchCelebration.champion(sim, cfg) and MatchCelebration.finale_title(sim, cfg) == "EMPATE", "draw has no champion")
	runner.check(MatchCelebration.finale_reaction(sim.players[1], -1) == -1, "draw neutral")
	runner.check(not MatchCelebration.finale_enabled(sim, {"match_finale": false}), "optional")
	runner.check(not MatchCelebration.finale_enabled(_sim(C.FIELD_COURT, true), {}) and not MatchCelebration.finale_enabled(_sim(C.FIELD_STREET, false, false), {}), "practice and CPU only skip")
