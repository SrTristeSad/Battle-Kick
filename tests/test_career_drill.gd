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
	for i in 3:
		pd.record_rating(7.0)
	var token := c.fixture_token()
	var key := str(c.training_choices(1)[0])
	var report := {"slot": 1, "key": key, "progress": 20.0, "support": 1, "completed": true}
	var result := {"aborted": false, "drill": report}
	var before := pd.stat(key)
	runner.check(not c.finish_training_drill(1, key, token, {"aborted": true, "drill": report}), "abandoned challenge cannot reward")
	runner.check(not c.finish_training_drill(1, key, "old", result), "stale fixture rejected")
	runner.check(c.finish_training_drill(1, key, token, result), "valid challenge spends earned session")
	runner.check(pd.stat(key) == before + 1 and c.fixture_token() == token and c.matchday == 0, "no official match recorded")
	runner.check(not c.finish_training_drill(1, key, token, result), "spent session cannot reward twice")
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
