extends RefCounted
var runner


func _sim(field: int) -> MatchSim:
	var pair := TeamFactory.quick_pair(2193)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": [{"id": 0, "team": 0}]})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(-8, -3)
		p.human = -1
		p.vel = Vector2.ZERO
		p.set_state(C.ST_RUN, 0.0)
	sim.humans[0]["player"] = -1
	var athlete := sim.players[1] as SimPlayer
	sim._give_control(sim.humans[0], athlete)
	athlete.pos = Vector2.ZERO
	athlete.facing = Vector2.RIGHT
	sim.ball.owner = athlete.index
	sim.ball.pos = Vector3(0.48, C.BALL_R, 0)
	return sim


func test_direction_selects_four_techniques_without_new_buttons() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		for item in [[Vector2.RIGHT, SkillTechnique.BURST], [Vector2.DOWN, SkillTechnique.CUT], [Vector2.LEFT, SkillTechnique.TURN], [Vector2.ZERO, SkillTechnique.STEP_OVER]]:
			var sim := _sim(field)
			var p := sim.players[1] as SimPlayer
			var movement: Vector2 = item[0]
			var kind: int = item[1]
			var rng_before := sim.rng.state
			var input := InputFrame.new()
			input.move = movement
			input.skill_pressed = true
			sim.humans[0]["input"] = input
			sim._human_control(sim.humans[0], C.TICK)
			runner.check(p.skill_kind == kind and p.skill_dribble, "direction selects expected technique")
			runner.check(is_equal_approx(p.resistance, C.COMBAT_MAX - C.SKILL_COST) and is_equal_approx(p.skill_cd, C.SKILL_COOLDOWN) and is_equal_approx(p.skill_t, C.SKILL_TIME), "same cost and timers")
			runner.check(int(sim.stats[0]["skills"]) == 1 and sim.rng.state == rng_before, "one skill event without RNG")
			runner.check(not sim.try_skill(p, movement), "shared cooldown prevents spam")
			var maximum := p.max_speed() * C.CARRY_SPEED_MUL * (C.STREET_SKILL_SPEED_MUL if field == C.FIELD_STREET else C.SKILL_SPEED_MUL)
			runner.check(p.vel.length() <= maximum + 0.001, "no extra top speed")


func test_technique_paths_and_acceleration_are_distinct_and_bounded() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _sim(field)
		var p := sim.players[1] as SimPlayer
		runner.check(sim.try_skill(p, Vector2.LEFT), "reverse turn starts")
		var at_start := SkillTechnique.target(p)
		runner.check(at_start.x > 0.0, "turn starts at original foot")
		p.skill_t = C.SKILL_TIME * 0.5
		var at_mid := SkillTechnique.target(p)
		runner.check(absf(at_mid.y) > 0.4 and absf(at_mid.x) < 0.02, "turn takes side arc")
		p.skill_t = 0.0
		runner.check(SkillTechnique.target(p).x < -0.4, "turn finishes on opposite side")
		p.skill_kind = SkillTechnique.STEP_OVER
		p.skill_dir = Vector2.RIGHT
		p.skill_t = C.SKILL_TIME * 0.75
		var first := SkillTechnique.target(p)
		p.skill_t = C.SKILL_TIME * 0.25
		var second := SkillTechnique.target(p)
		runner.check(first.y * second.y < 0.0, "step-over alternates sides")
		for kind in [SkillTechnique.BURST, SkillTechnique.CUT, SkillTechnique.TURN, SkillTechnique.STEP_OVER]:
			var initial := SkillTechnique.speed_factor(kind, C.SKILL_TIME)
			runner.check(initial > 0.0 and initial <= 1.0 and is_equal_approx(SkillTechnique.speed_factor(kind, 0.0), 1.0), "bounded movement profile")


func test_legacy_ai_offball_and_boundary_guards() -> void:
	var sim := _sim(C.FIELD_STREET)
	var p := sim.players[1] as SimPlayer
	p.human = -1
	runner.check(sim.try_skill(p, Vector2.LEFT) and p.skill_kind == SkillTechnique.LEGACY, "AI uses unchanged skill")
	runner.check(p.vel.normalized().is_equal_approx(Vector2.LEFT) and SkillTechnique.target(p).is_equal_approx(p.pos + Vector2.LEFT * 0.43), "legacy speed and ball target")
	sim = _sim(C.FIELD_STREET)
	p = sim.players[1] as SimPlayer
	sim.ball.owner = -1
	runner.check(sim.try_skill(p, Vector2.ZERO) and p.skill_kind == SkillTechnique.BURST and not p.skill_dribble, "off-ball sprint not fake pedalada")
	sim = _sim(C.FIELD_STREET)
	p = sim.players[1] as SimPlayer
	p.pos.x = sim.half_length() - C.PLAYER_R
	runner.check(not sim.try_skill(p, Vector2.RIGHT) and p.resistance == C.COMBAT_MAX, "boundary blocks spending")


func test_technique_interruption_and_close_control() -> void:
	var sim := _sim(C.FIELD_STREET)
	var p := sim.players[1] as SimPlayer
	runner.check(sim.try_skill(p, Vector2.ZERO), "step-over starts")
	for i in 8:
		p.combat_tick(C.TICK)
		sim._keep_ball_with_owner()
		runner.check(sim.ball_flat().distance_to(p.pos) <= C.CONTROL_BALL_MAX_REACH + 0.001 and sim.ball.owner == p.index, "bounded close touch")
	var rival := sim.players[7] as SimPlayer
	sim._gain(rival)
	runner.check(p.skill_t == 0.0 and not p.skill_dribble and sim.ball.owner == rival.index, "losing possession ends technique")
	sim = _sim(C.FIELD_COURT)
	p = sim.players[1] as SimPlayer
	sim.try_skill(p, Vector2.DOWN)
	var input := InputFrame.new()
	input.pass_pressed = true
	input.move = Vector2.RIGHT
	sim.humans[0]["input"] = input
	sim._human_control(sim.humans[0], C.TICK)
	runner.check(p.skill_t == 0.0 and p.state == C.ST_KICK and p.pending_kind == "pass", "pass interrupts skill")
	runner.check(is_equal_approx(p.resistance, C.COMBAT_MAX - C.SKILL_COST), "no second resource debit")


func test_technique_replay_tail_preserves_old_snapshots_and_samples() -> void:
	var sim := _sim(C.FIELD_COURT)
	var p := sim.players[1] as SimPlayer
	sim.try_skill(p, Vector2.DOWN)
	sim._record()
	p.skill_t = C.SKILL_TIME * 0.5
	sim._record()
	var frames := sim.replay_frames(1.0)
	var first: PackedFloat32Array = frames[0]
	var second: PackedFloat32Array = frames[1]
	var n := sim.players.size()
	var offset := MatchSim.replay_skill_offset(n) + p.index * MatchSim.REPLAY_SKILL_STRIDE
	runner.check(MatchSim.replay_has_effects(first, n) and MatchSim.replay_has_skills(first, n), "optional replay tail present")
	runner.check(int(first[offset + 1]) == SkillTechnique.CUT and first[offset + 3] == 1.0, "variant and ball flag recorded")
	var mid := MatchSim.interpolate_replay(first, second, 0.5, n)
	runner.check(is_equal_approx(mid[offset], C.SKILL_TIME * 0.75) and mid[offset + 1] == first[offset + 1], "only matching timer interpolates")
	var old := first.slice(0, MatchSim.replay_skill_offset(n))
	runner.check(MatchSim.replay_has_effects(old, n) and not MatchSim.replay_has_skills(old, n), "prior snapshot layout still accepted")
	var view := PlayerView.new()
	view.set_feint_sample(mid[offset], int(mid[offset + 1]), mid[offset + 2], true)
	runner.check(view.feint_kind == SkillTechnique.CUT and view.skill_visual > 0.0, "replay drives the technique pose")
	view.reset_presentation()
	runner.check(view.skill_visual == 0.0 and view.feint_kind == SkillTechnique.LEGACY and not view.feint_dribble, "no residual pose")
	view.free()
