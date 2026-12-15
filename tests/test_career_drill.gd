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
	runner.check(not CareerDrill.passed({"key": "kep", "progress": 2, "support": 0, "completed": true}), "keeper AI alone insufficient")
