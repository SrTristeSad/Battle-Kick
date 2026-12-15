extends RefCounted
var runner


func test_career_drill_slot_and_simulated_actions() -> void:
	var pair := TeamFactory.quick_pair(418)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 2, "length": CareerDrill.DURATION})
	runner.check(int(sim.humans[0]["player"]) == 2, "selected outfield athlete")
	var drill := CareerDrill.new()
	runner.check(drill.configure(sim, {"slot": 2, "key": "pas"}), "valid isolated drill")
	sim.phase = C.PH_PLAY
	drill.before_tick(sim)
	sim.pstats[3]["completed_passes"] = 10
	drill.after_tick(sim)
	runner.check(drill.progress == 0.0, "other athlete actions ignored")
	for i in 4:
		drill.before_tick(sim)
		sim.pstats[2]["completed_passes"] += 1
		drill.after_tick(sim)
	runner.check(drill.completed() and CareerDrill.passed(drill.result()), "selected athlete completed passes")
	sim.start_kickoff(1)
	runner.check(int(sim.humans[0]["player"]) == 2, "selected athlete retained after kickoff")


func test_career_drill_award_and_no_fixture_progress() -> void:
	var c := Career.create(418)
	var pd: PlayerData = c.user().players[1]
	for i in 6:
		pd.record_rating(7.0)
	var fixture := c.fixture_token()
	var key := "spd"
	var token := c.begin_training_drill(1, key)
	var report := {"slot": 1, "key": key, "agility": true, "difficulty": int(c.opts.get("difficulty", 1)), "progress": 5.0, "elapsed_ticks": 300, "cone_contacts": 0, "reason": "complete", "completed": true}
	var result := {"aborted": false, "drill": report}
	var before := pd.stat(key)
	runner.check(not c.finish_training_drill(1, key, token, {"aborted": true, "drill": report})["recorded"], "abandoned challenge cannot reward")
	runner.check(not c.finish_training_drill(1, key, token, result)["recorded"], "aborted launch consumed")
	token = c.begin_training_drill(1, key)
	runner.check(not c.finish_training_drill(1, key, "old", result)["recorded"], "stale launch rejected")
	runner.check(c.finish_training_drill(1, key, token, result)["awarded"], "valid challenge spends earned session")
	runner.check(pd.stat(key) == before + 1 and c.fixture_token() == fixture and c.matchday == 0, "no official match recorded")
	runner.check(c.training_available(1) == 1 and not c.finish_training_drill(1, key, token, result)["awarded"], "replayed callback cannot spend second credit")
	runner.check(not CareerDrill.passed({"slot": 0, "key": "kep", "progress": 2, "manual_keeper": false, "completed": true}), "keeper AI alone insufficient")


func test_manual_keeper_drill_movement_dive_and_distribution() -> void:
	var pair := TeamFactory.quick_pair(418)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 0, "length": CareerDrill.DURATION})
	var p := sim.keeper(0)
	runner.check(int(sim.humans[0]["player"]) == 0 and sim.manual_drill_keeper(p), "keeper receives controller")
	sim.start_kickoff(1)
	runner.check(int(sim.humans[0]["player"]) == 0, "keeper retains controller after restart")
	sim._give_control(sim.humans[0], sim.players[2])
	runner.check(int(sim.humans[0]["player"]) == 0, "fixed keeper cannot switch to outfield")
	var input := InputFrame.new()
	input.move = Vector2(0.0, 1.0)
	sim._manual_keeper_control(p, input, C.TICK)
	runner.check(p.vel.y > 0.0 and p.control_move.y > 0.0, "manual lateral steering")
	input.shoot_pressed = true
	sim._manual_keeper_control(p, input, C.TICK)
	runner.check(p.state == C.ST_DIVE and p.vel.y > 0.0, "manual lateral dive")
	p.pos = sim.own_goal(0) + Vector2(C.BOX_DEPTH + 10.0, C.BOX_HW + 10.0)
	sim._clamp_player(p)
	runner.check(p.pos.x - sim.own_goal(0).x <= C.BOX_DEPTH and absf(p.pos.y) <= C.BOX_HW, "manual keeper remains in box")
	p.pos = sim.formation_spot(p, false)
	sim._catch(p)
	input.shoot_pressed = false
	input.move = Vector2.RIGHT
	input.pass_pressed = true
	sim._manual_keeper_control(p, input, C.TICK)
	runner.check(sim.ball.owner == -1 and p.state == C.ST_KICK, "manual distribution releases held ball")
	var ordinary := MatchSim.new()
	ordinary.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}]})
	runner.check(int(ordinary.humans[0]["player"]) != 0, "ordinary match still assigns outfield")
	ordinary._give_control(ordinary.humans[0], ordinary.keeper(0))
	runner.check(int(ordinary.humans[0]["player"]) != 0, "ordinary match cannot take keeper")


func test_manual_keeper_drill_counts_opponent_shot_save() -> void:
	var pair := TeamFactory.quick_pair(419)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 0})
	var drill := CareerDrill.new()
	runner.check(drill.configure(sim, {"slot": 0, "key": "kep"}), "manual save drill configured")
	sim.phase = C.PH_PLAY
	var p := sim.keeper(0)
	drill.before_tick(sim)
	sim.events = [{"type": "save", "by": 6, "attacking_team": 0}]
	drill.after_tick(sim)
	runner.check(drill.progress == 0.0, "opponent keeper not credited")
	drill.before_tick(sim)
	sim.events = [{"type": "save", "by": 0, "attacking_team": -1}]
	drill.after_tick(sim)
	runner.check(drill.progress == 0.0, "ordinary ball collection not credited")
	drill.before_tick(sim)
	sim.events.clear()
	sim.ball.owner = -1
	sim.ball.pos = Vector3(p.pos.x + 0.2, C.BALL_R, p.pos.y)
	sim.ball.vel = Vector3(-12.0, 0.0, 0.0)
	sim.shot_live = true
	sim.shot_by = 7
	sim.touch_id += 1
	sim._keeper_saves()
	drill.after_tick(sim)
	runner.check(drill.completed() and CareerDrill.passed(drill.result()), "real shot save credited to controlled keeper")


func test_keeper_sequence_prepares_real_shots_and_progressive_difficulty() -> void:
	var pair := TeamFactory.quick_pair(420)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 0, "length": CareerDrill.DURATION})
	var drill := CareerDrill.new()
	runner.check(drill.configure(sim, {"slot": 0, "key": "kep", "keeper_sequence": true, "difficulty": 1}), "series configured")
	runner.check(sim.keeper_shot_drill and CareerDrill.required_saves(0) == 2 and CareerDrill.required_saves(3) == 4, "series difficulty")
	var easy := CareerDrill.shot_profile(4, 0)
	var hard := CareerDrill.shot_profile(4, 3)
	runner.check(float(hard["speed"]) > float(easy["speed"]) and absf(float(hard["target_z"])) > absf(float(easy["target_z"])), "harder speed and angle")
	sim.phase = C.PH_PLAY
	drill.prepare_tick(sim)
	runner.check(sim.ball.owner == 11 and int(sim.humans[0]["player"]) == 0 and drill.prepared, "isolated shooter owns ball")
	drill.ready_time = 0.0
	drill.prepare_tick(sim)
	runner.check(drill.launched and sim.shot_live, "shot enters real kick pipeline")
	for i in 25:
		sim.tick()
		if sim.ball.owner < 0:
			break
	runner.check(sim.ball.owner < 0 and int(sim.pstats[11]["released_shots"]) == 1, "real shot physically released")


func test_keeper_sequence_resolves_once_and_requires_all_attempts() -> void:
	var pair := TeamFactory.quick_pair(421)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 0})
	var drill := CareerDrill.new()
	drill.configure(sim, {"slot": 0, "key": "kep", "keeper_sequence": true, "difficulty": 1})
	sim.phase = C.PH_PLAY
	for i in 5:
		drill.prepare_tick(sim)
		drill.ready_time = 0.0
		drill.prepare_tick(sim)
		sim.events = [{"type": "kick", "kind": "shot", "by": 11}, {"type": "save", "by": 0, "attacking_team": 1, "diving": true}] if i < 3 else [{"type": "kick", "kind": "shot", "by": 11}, {"type": "goal", "team": 1}]
		drill.after_tick(sim)
		drill.after_tick(sim)
		runner.check(drill.outcomes.size() == i + 1, "one result per launched shot")
		if i < 4:
			runner.check(not drill.completed(), "must finish five attempts")
	runner.check(drill.completed() and sim.phase == C.PH_FULLTIME and drill.dive_saves == 3, "series ends after five")
	runner.check(CareerDrill.passed(drill.result()), "valid completed series")
	var wrong := drill.result()
	wrong["progress"] = 5
	runner.check(not CareerDrill.passed(wrong), "inconsistent series cannot reward")
	wrong = drill.result()
	wrong["difficulty"] = 3
	runner.check(not CareerDrill.passed(wrong), "expert needs four saves")


func test_keeper_series_career_reward_uses_difficulty_and_earned_session() -> void:
	var c := Career.create(422)
	var p: PlayerData = c.user().players[0]
	for i in 3:
		p.record_rating(7.0)
	var fixture := c.fixture_token()
	var report := {"slot": 0, "key": "kep", "manual_keeper": true, "sequence": true, "difficulty": 1, "progress": 3, "completed": true, "outcomes": ["save", "save", "goal", "miss", "save"]}
	var before := p.stat("kep")
	c.opts["difficulty"] = 3
	var token := c.begin_training_drill(0, "kep")
	runner.check(not c.finish_training_drill(0, "kep", token, {"aborted": false, "drill": report})["recorded"], "difficulty mismatch")
	c.opts["difficulty"] = 1
	token = c.begin_training_drill(0, "kep")
	runner.check(c.finish_training_drill(0, "kep", token, {"aborted": false, "drill": report})["awarded"], "series spends one session")
	runner.check(p.stat("kep") == before + 1 and c.fixture_token() == fixture and not c.finish_training_drill(0, "kep", token, {"aborted": false, "drill": report})["awarded"], "isolated reward only once")


func test_keeper_dive_input_buffer_and_expiration() -> void:
	var pair := TeamFactory.quick_pair(423)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 0})
	var p := sim.keeper(0)
	var input := InputFrame.new()
	input.shoot_pressed = true
	sim._manual_keeper_control(p, input, C.TICK)
	runner.check(p.state == C.ST_RUN and p.gk_manual_buffer > 0.0, "wait for lateral direction")
	input.shoot_pressed = false
	input.move = Vector2(0.0, -1.0)
	sim._manual_keeper_control(p, input, C.TICK)
	runner.check(p.state == C.ST_DIVE and p.vel.y < 0.0 and p.gk_manual_buffer == 0.0, "late direction consumes one dive")
	p.set_state(C.ST_RUN, 0.0)
	input.move = Vector2.ZERO
	input.shoot_pressed = true
	sim._manual_keeper_control(p, input, C.TICK)
	input.shoot_pressed = false
	sim._manual_keeper_control(p, input, MatchSim.MANUAL_DIVE_BUFFER + 0.01)
	input.move = Vector2(0.0, 1.0)
	sim._manual_keeper_control(p, input, C.TICK)
	runner.check(p.state == C.ST_RUN, "expired input cannot dive")
	input.shoot_pressed = true
	input.move = Vector2.ZERO
	sim._manual_keeper_control(p, input, C.TICK)
	sim.clear_human_commands()
	input.shoot_pressed = false
	input.move = Vector2(0.0, 1.0)
	sim._manual_keeper_control(p, input, C.TICK)
	runner.check(p.state == C.ST_RUN and p.gk_manual_buffer == 0.0, "pause clears queued dive")


func test_keeper_sequence_live_ticks_reach_final_report() -> void:
	for level in 4:
		var pair := TeamFactory.quick_pair(424)
		var sim := MatchSim.new()
		sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 0, "length": CareerDrill.DURATION})
		var drill := CareerDrill.new()
		drill.configure(sim, {"slot": 0, "key": "kep", "keeper_sequence": true, "difficulty": level})
		for i in 2400:
			drill.prepare_tick(sim)
			drill.before_tick(sim)
			sim.tick()
			drill.after_tick(sim)
			if sim.phase == C.PH_FULLTIME:
				break
		runner.check(drill.outcomes.size() == 5 and sim.phase == C.PH_FULLTIME, "all five actual attempts finish")
		runner.check(int(sim.pstats[11]["released_shots"]) == 5, "five physical kicks released")
		runner.check(drill.summary_text().contains("Tentativas:"), "individual outcome summary")


func test_finishing_precision_real_kick_and_target_geometry() -> void:
	var pair := TeamFactory.quick_pair(425)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 5, "length": CareerDrill.DURATION})
	var drill := CareerDrill.new()
	runner.check(drill.configure(sim, {"slot": 5, "key": "sht", "finishing_sequence": true, "difficulty": 1}), "precision exercise configured")
	sim.phase = C.PH_PLAY
	drill.prepare_tick(sim)
	var target := CareerDrill.finishing_profile(0, 1)
	runner.check(sim.ball.owner == 5 and sim.finishing_drill, "selected shooter owns prepared ball")
	runner.check(CareerDrill.finishing_hit(Vector3(C.HX, 1.0, float(target["target_z"])), target), "inside target")
	runner.check(not CareerDrill.finishing_hit(Vector3(C.HX, 1.0, 1.4), target), "goal outside target")
	var input := InputFrame.new()
	input.move = Vector2(0.0, -0.6)
	input.shoot_pressed = true
	input.shoot_held = true
	sim.tick({0: input})
	drill.after_tick(sim)
	input.shoot_pressed = false
	input.shoot_held = false
	sim.tick({0: input})
	drill.after_tick(sim)
	for i in 30:
		if drill.released or not drill.outcomes.is_empty():
			break
		sim.tick({0: input})
		drill.after_tick(sim)
	runner.check(int(sim.pstats[5]["released_shots"]) == 1, "actual normal shot released")
	runner.check(drill.released or not drill.outcomes.is_empty(), "observed physical release")


func test_finishing_precision_five_attempts_and_reward_validation() -> void:
	var pair := TeamFactory.quick_pair(426)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 5, "length": CareerDrill.DURATION})
	var drill := CareerDrill.new()
	drill.configure(sim, {"slot": 5, "key": "sht", "finishing_sequence": true, "difficulty": 2})
	sim.phase = C.PH_PLAY
	for i in 5:
		drill.prepare_tick(sim)
		var target := CareerDrill.finishing_profile(i, 2)
		var z := float(target["target_z"]) if i < 3 else -float(target["target_z"])
		sim.events = [{"type": "kick", "kind": "shot", "by": 5}, {"type": "goal", "team": 0, "scorer": 5, "position": Vector3(C.HX, 1.0, z)}]
		drill.after_tick(sim)
		drill.after_tick(sim)
		runner.check(drill.outcomes.size() == i + 1, "one result per attempt")
	runner.check(drill.completed() and sim.phase == C.PH_FULLTIME and int(drill.progress) == 3, "three target hits in five attempts")
	runner.check(CareerDrill.passed(drill.result()), "valid precision result")
	var wrong := drill.result()
	wrong["progress"] = 5
	runner.check(not CareerDrill.passed(wrong), "inconsistent hit count rejected")


func test_finishing_precision_idle_session_finishes_without_rewards() -> void:
	var pair := TeamFactory.quick_pair(427)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 5, "length": CareerDrill.DURATION})
	var drill := CareerDrill.new()
	drill.configure(sim, {"slot": 5, "key": "sht", "finishing_sequence": true, "difficulty": 0})
	for i in 3500:
		drill.prepare_tick(sim)
		drill.before_tick(sim)
		sim.tick()
		drill.after_tick(sim)
		if sim.phase == C.PH_FULLTIME:
			break
	runner.check(drill.outcomes.size() == 5 and sim.phase == C.PH_FULLTIME, "idle attempts expire")
	runner.check(not drill.completed() and not CareerDrill.passed(drill.result()), "no free progression")


func test_passing_drill_real_release_and_verified_receiver() -> void:
	var pair := TeamFactory.quick_pair(428)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 2, "length": CareerDrill.DURATION})
	var drill := CareerDrill.new()
	runner.check(drill.configure(sim, {"slot": 2, "key": "pas", "passing_sequence": true, "difficulty": 0}), "passing exercise configured")
	sim.phase = C.PH_PLAY
	drill.prepare_tick(sim)
	var receiver := sim.players[sim.passing_receiver] as SimPlayer
	var original := receiver.pos
	for i in 30:
		sim.tick({0: InputFrame.new()})
		drill.after_tick(sim)
	runner.check(receiver.pos.distance_to(original) > 0.1, "receiver physically moves")
	var input := InputFrame.new()
	input.move = (receiver.pos - sim.passing_origin).normalized()
	input.pass_pressed = true
	sim.tick({0: input})
	drill.after_tick(sim)
	input.pass_pressed = false
	for i in 30:
		if drill.released or not drill.outcomes.is_empty():
			break
		sim.tick({0: input})
		drill.after_tick(sim)
	runner.check(int(sim.pstats[2]["passes"]) == 1 and sim.passing_choice == receiver.index, "real directed pass released")
	if drill.released and drill.outcomes.is_empty():
		sim.ball.owner = -1
		sim.ball.pos = C.v3(receiver.pos, C.BALL_R)
		sim.ball.vel = Vector3.ZERO
		sim._acquire()
		drill.after_tick(sim)
	runner.check(drill.outcomes.size() == 1 and drill.outcomes[0] == "hit", "verified receiver credited")


func test_passing_drill_wrong_recipient_and_interception() -> void:
	var pair := TeamFactory.quick_pair(429)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 0})
	var drill := CareerDrill.new()
	drill.configure(sim, {"slot": 0, "key": "pas", "passing_sequence": true, "difficulty": 3})
	sim.phase = C.PH_PLAY
	drill.prepare_tick(sim)
	runner.check(sim.keeper(0).state == C.ST_HOLD and sim.passing_defender >= 6, "keeper distribution and defender configured")
	sim.events = [{"type": "kick", "kind": "pass", "by": 0}]
	sim.ball.owner = sim.passing_decoy
	sim.pstats[0]["completed_passes"] += 1
	drill.after_tick(sim)
	runner.check(drill.outcomes == ["wrong"] and drill.progress == 0.0, "wrong receiver gives no point")
	drill.prepare_tick(sim)
	sim.events = [{"type": "kick", "kind": "lob", "by": 0}]
	sim.ball.owner = sim.passing_defender
	drill.after_tick(sim)
	runner.check(drill.outcomes == ["wrong", "intercept"] and drill.progress == 0.0, "interception gives no point")
	var report := {"slot": 0, "key": "pas", "passing": true, "difficulty": 3, "progress": 4, "completed": true, "outcomes": ["hit", "hit", "intercept", "hit", "hit"]}
	runner.check(CareerDrill.passed(report), "four expert passes qualify")
	report["progress"] = 5
	runner.check(not CareerDrill.passed(report), "inconsistent score rejected")


func test_passing_drill_idle_session_finishes() -> void:
	var pair := TeamFactory.quick_pair(430)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 1, "length": CareerDrill.DURATION})
	var drill := CareerDrill.new()
	drill.configure(sim, {"slot": 1, "key": "pas", "passing_sequence": true, "difficulty": 2})
	for i in 3500:
		drill.prepare_tick(sim)
		drill.before_tick(sim)
		sim.tick({0: InputFrame.new()})
		drill.after_tick(sim)
		if sim.phase == C.PH_FULLTIME:
			break
	runner.check(drill.outcomes.size() == 5 and sim.phase == C.PH_FULLTIME and not drill.completed(), "five idle attempts expire without reward")


func test_defense_drill_real_opponent_movement_and_pass() -> void:
	var pair := TeamFactory.quick_pair(431)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 1, "length": CareerDrill.DURATION, "street_combat": false})
	var drill := CareerDrill.new()
	runner.check(drill.configure(sim, {"slot": 1, "key": "tkl", "defense_sequence": true, "difficulty": 1}), "defense exercise configured")
	sim.phase = C.PH_PLAY
	drill.prepare_tick(sim)
	var carrier := sim.players[sim.defense_carrier] as SimPlayer
	var original := carrier.pos
	for i in 30:
		sim.tick({0: InputFrame.new()})
		drill.after_tick(sim)
	runner.check(carrier.pos.x < original.x - 0.2 and sim.ball.owner == carrier.index, "opponent dribbles using normal movement")
	drill._resolve_trial(sim, "miss")
	drill.prepare_tick(sim)
	runner.check(sim.defense_pass_trial, "second attempt is interception")
	for i in 180:
		sim.tick({0: InputFrame.new()})
		drill.after_tick(sim)
		if drill.released or not drill.prepared:
			break
	runner.check(int(sim.pstats[sim.defense_carrier]["passes"]) >= 1, "opponent releases a real pass")
	if drill.prepared and drill.released:
		var defender := sim.players[1] as SimPlayer
		sim.ball.owner = -1
		sim.ball.pos = C.v3(defender.pos, C.BALL_R)
		sim.ball.vel = Vector3.ZERO
		sim.events.clear()
		sim._acquire()
		drill.after_tick(sim)
		runner.check(drill.outcomes[1] == "intercept", "normal reception credits interception")
	else:
		runner.check(drill.outcomes.size() == 2, "released pass resolved once")


func test_defense_drill_clean_contact_fouls_and_trial_reset() -> void:
	var pair := TeamFactory.quick_pair(432)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 1, "street_combat": false})
	var drill := CareerDrill.new()
	drill.configure(sim, {"slot": 1, "key": "tkl", "defense_sequence": true, "difficulty": 1})
	sim.phase = C.PH_PLAY
	drill.prepare_tick(sim)
	sim.events = [{"type": "tackle", "by": 1, "won_ball": true}, {"type": "foul", "by": 1}]
	drill.after_tick(sim)
	runner.check(drill.outcomes == ["foul"] and drill.progress == 0.0, "foul overrides tackle")
	(sim.players[1] as SimPlayer).active = false
	drill.prepare_tick(sim)
	runner.check((sim.players[1] as SimPlayer).active and int(sim.humans[0]["player"]) == 1, "sent off athlete restored for next isolated attempt")
	sim.events = [{"type": "tackle", "by": 1, "won_ball": true}]
	drill.after_tick(sim)
	drill.after_tick(sim)
	runner.check(drill.outcomes == ["foul", "tackle"] and drill.progress == 1.0, "clean tackle counts exactly once")
	drill.prepare_tick(sim)
	sim.events = [{"type": "tackle", "by": 2, "won_ball": true}]
	drill.after_tick(sim)
	runner.check(drill.outcomes.size() == 2, "other player cannot score")
	drill.ready_time = 0.0
	sim.events.clear()
	drill.after_tick(sim)
	runner.check(drill.outcomes.back() == "miss", "timeout does not reward")


func test_defense_drill_full_session_and_report_validation() -> void:
	var pair := TeamFactory.quick_pair(433)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 1, "length": CareerDrill.DURATION, "street_combat": false})
	var drill := CareerDrill.new()
	drill.configure(sim, {"slot": 1, "key": "tkl", "defense_sequence": true, "difficulty": 2})
	for i in 2900:
		drill.prepare_tick(sim)
		drill.before_tick(sim)
		sim.tick({0: InputFrame.new()})
		drill.after_tick(sim)
		if sim.phase == C.PH_FULLTIME:
			break
	runner.check(drill.outcomes.size() == 5 and sim.phase == C.PH_FULLTIME, "all five defensive attempts finish")
	var report := {"slot": 1, "key": "tkl", "defending": true, "difficulty": 3, "progress": 4, "completed": true, "outcomes": ["tackle", "intercept", "foul", "intercept", "tackle"]}
	runner.check(CareerDrill.passed(report), "four expert defensive successes qualify")
	report["outcomes"] = ["intercept", "intercept", "foul", "intercept", "tackle"]
	runner.check(not CareerDrill.passed(report), "interception cannot be credited in dribbling attempt")


func test_agility_course_physical_controls_both_positions() -> void:
	for slot_id in [0, 2]:
		var pair := TeamFactory.quick_pair(434)
		var sim := MatchSim.new()
		sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": slot_id, "length": CareerDrill.DURATION, "street_combat": false})
		var drill := CareerDrill.new()
		runner.check(drill.configure(sim, {"slot": slot_id, "key": "spd", "agility_course": true, "difficulty": 0}), "agility configured")
		sim.phase = C.PH_PLAY
		drill.prepare_tick(sim)
		var athlete := sim.players[slot_id] as SimPlayer
		var gates := CareerDrill.agility_gates(slot_id == 0)
		for i in 1200:
			if drill.agility_done:
				break
			var input := InputFrame.new()
			input.move = (gates[mini(int(drill.progress), gates.size() - 1)] - athlete.pos).normalized()
			drill.before_tick(sim)
			sim.tick({0: input})
			drill.after_tick(sim)
		runner.check(drill.completed() and sim.phase == C.PH_FULLTIME and CareerDrill.passed(drill.result()), "actual movement completes ordered course")
		if slot_id == 0:
			runner.check(athlete.pos.x <= -C.HX + C.BOX_DEPTH and sim.ball.owner != 0, "keeper course stays in area without possession")
		else:
			runner.check(sim.ball.owner == slot_id, "outfield athlete maintains real ball possession")


func test_agility_gate_order_cones_and_timeout() -> void:
	var pair := TeamFactory.quick_pair(435)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 2, "street_combat": false})
	var drill := CareerDrill.new()
	drill.configure(sim, {"slot": 2, "key": "spd", "agility_course": true, "difficulty": 3})
	sim.phase = C.PH_PLAY
	drill.prepare_tick(sim)
	var p := sim.players[2] as SimPlayer
	var gates := CareerDrill.agility_gates(false)
	p.pos = gates[3]
	p.control_move = Vector2.RIGHT
	drill.before_tick(sim)
	drill.after_tick(sim)
	runner.check(drill.progress == 0.0, "later gate cannot advance")
	drill.before_tick(sim)
	p.pos = gates[0]
	drill.after_tick(sim)
	runner.check(drill.progress == 0.0, "discontinuous jump cannot advance")
	p.pos = CareerDrill.agility_cones(false)[0]
	for i in 2:
		drill.before_tick(sim)
		p.pos.x += 0.01
		drill.after_tick(sim)
	runner.check(drill.agility_contacts.size() == 1 and drill.agility_total_ticks() == drill.agility_ticks + 90, "one penalty per cone")
	drill.agility_ticks = CareerDrill.agility_limit_ticks(3, false)
	drill.before_tick(sim)
	drill.after_tick(sim)
	runner.check(drill.agility_done and not drill.completed() and drill.agility_reason == "timeout", "timeout ends run without reward")


func test_agility_reports_validate_penalty_and_all_checkpoints() -> void:
	var report := {"slot": 2, "key": "spd", "agility": true, "difficulty": 3, "progress": 5, "elapsed_ticks": 550, "cone_contacts": 1, "reason": "complete", "completed": true}
	runner.check(CareerDrill.passed(report), "complete circuit within budget")
	report["cone_contacts"] = 2
	runner.check(not CareerDrill.passed(report), "penalty pushes result beyond budget")
	report["cone_contacts"] = 0
	report["progress"] = 4
	runner.check(not CareerDrill.passed(report), "all five checkpoints required")
	report["progress"] = 5
	report["elapsed_ticks"] = 0
	runner.check(not CareerDrill.passed(report), "zero-time report rejected")


func test_agility_lost_ball_no_reward() -> void:
	var pair := TeamFactory.quick_pair(436)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "roleplay": true, "drill_slot": 2, "street_combat": false})
	var drill := CareerDrill.new()
	drill.configure(sim, {"slot": 2, "key": "spd", "agility_course": true, "difficulty": 0})
	sim.phase = C.PH_PLAY
	drill.prepare_tick(sim)
	sim.ball.owner = -1
	drill.before_tick(sim)
	drill.after_tick(sim)
	runner.check(drill.agility_done and drill.agility_reason == "lost" and not CareerDrill.passed(drill.result()), "possession loss ends outfield course")


func test_training_records_free_practice_and_save_roundtrip() -> void:
	var c := Career.create(437)
	var pd: PlayerData = c.user().players[1]
	c.opts["difficulty"] = 1
	var before := pd.stat("spd")
	var key := "spd"
	var report := {"slot": 1, "key": key, "agility": true, "difficulty": 1, "progress": 5, "elapsed_ticks": 420, "cone_contacts": 1, "reason": "complete", "completed": true}
	runner.check(c.can_practice(1, key) and not c.can_train(1, key), "free practice allowed before any credits")
	var receipt := c.finish_training_drill(1, key, c.begin_training_drill(1, key), {"aborted": false, "drill": report})
	runner.check(receipt["recorded"] and receipt["personal_best"] and not receipt["awarded"] and pd.stat(key) == before, "free successful attempt only earns record")
	var id := PlayerData.training_record_id(key, 1, false)
	runner.check(int(pd.training_records[id]["best_ticks"]) == 510, "record includes cone penalty")
	report["elapsed_ticks"] = 380
	report["cone_contacts"] = 0
	for i in 3:
		pd.record_rating(7.0)
	receipt = c.finish_training_drill(1, key, c.begin_training_drill(1, key), {"aborted": false, "drill": report})
	runner.check(receipt["recorded"] and receipt["personal_best"] and receipt["awarded"] and pd.stat(key) == before + 1, "credit spent on successful new attempt")
	report["progress"] = 3
	report["elapsed_ticks"] = 900
	report["reason"] = "timeout"
	report["completed"] = false
	receipt = c.finish_training_drill(1, key, c.begin_training_drill(1, key), {"aborted": false, "drill": report})
	var row: Dictionary = pd.training_records[id]
	runner.check(receipt["recorded"] and not receipt["awarded"] and not receipt["personal_best"] and int(row["attempts"]) == 3 and int(row["successes"]) == 2 and int(row["awards"]) == 1 and int(row["best_ticks"]) == 380, "failure recorded without replacing personal best")
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	runner.check(CareerStore.valid(snapshot), "records survive strict save validation")
	var restored := Career.from_dict(snapshot)
	var rp: PlayerData = restored.user().players[1]
	runner.check(rp.training_records[id] == row and restored.training_available(1) == 0, "records and credits survive roundtrip")
	rp.reset_season()
	runner.check(rp.training_records[id] == row, "personal best survives season reset")
	var legacy := c.to_dict().duplicate(true)
	legacy["teams"][c.user_team]["players"][1].erase("training_records")
	runner.check(CareerStore.valid(legacy), "old saves remain valid")
	var invalid := c.to_dict().duplicate(true)
	invalid["teams"][c.user_team]["players"][1]["training_records"][id]["awards"] = 2
	runner.check(not CareerStore.valid(invalid), "record cannot claim excess awarded sessions")


func test_training_report_audit_all_specializations() -> void:
	var cases := [
		{"slot": 0, "key": "kep", "sequence": true, "manual_keeper": true, "outcomes": ["save", "save", "save", "save", "save"]},
		{"slot": 5, "key": "sht", "precision": true, "outcomes": ["hit", "hit", "hit", "hit", "hit"]},
		{"slot": 0, "key": "pas", "passing": true, "outcomes": ["hit", "hit", "hit", "hit", "hit"]},
		{"slot": 1, "key": "tkl", "defending": true, "outcomes": ["tackle", "intercept", "tackle", "intercept", "tackle"]},
		{"slot": 0, "key": "spd", "agility": true, "elapsed_ticks": 300, "cone_contacts": 0, "reason": "complete"},
		{"slot": 5, "key": "spd", "agility": true, "elapsed_ticks": 300, "cone_contacts": 0, "reason": "complete"},
	]
	for level in 4:
		for template in cases:
			var report: Dictionary = template.duplicate(true)
			report["difficulty"] = level
			report["progress"] = 5
			report["completed"] = true
			runner.check(CareerDrill.passed(report) and not CareerDrill.record_summary(report).is_empty(), "valid full report for every specialization and difficulty")
			var malformed := report.duplicate(true)
			malformed["difficulty"] = 1.5
			runner.check(CareerDrill.record_summary(malformed).is_empty(), "fractional difficulty rejected")
			malformed = report.duplicate(true)
			malformed["completed"] = false
			runner.check(CareerDrill.record_summary(malformed).is_empty(), "contradictory success rejected")
			malformed = report.duplicate(true)
			malformed["progress"] = 6
			runner.check(CareerDrill.record_summary(malformed).is_empty(), "out-of-range score rejected")


func test_training_record_difficulty_isolation_and_max_attribute() -> void:
	var c := Career.create(438)
	var pd: PlayerData = c.user().players[1]
	pd.stats["spd"] = C.STAT_MAX
	for i in 6:
		pd.record_rating(7.0)
	for level in [0, 3]:
		c.opts["difficulty"] = level
		var report := {"slot": 1, "key": "spd", "agility": true, "difficulty": level, "progress": 5, "elapsed_ticks": 300, "cone_contacts": 0, "reason": "complete", "completed": true}
		var token := c.begin_training_drill(1, "spd")
		var receipt := c.finish_training_drill(1, "spd", token, {"aborted": false, "drill": report})
		runner.check(receipt["recorded"] and not receipt["awarded"] and receipt["personal_best"], "maxed player can practice without spending credit")
	runner.check(pd.training_records.size() == 2 and c.training_available(1) == 2, "records separate by difficulty; no credits wasted")
