extends RefCounted
var runner


func test_soak_matrix_exercises_interactive_and_cpu_modes() -> void:
	var cases := MatchSoak.scenarios(10.0)
	runner.check(cases.size() == 6, "six deterministic cases")
	var controlled := 0
	var dirt := 0
	for config in cases:
		controlled += int(config["controlled"])
		dirt += int(config["surface_type"] == C.SURFACE_DIRT)
	runner.check(controlled == 3 and dirt == 2, "interactive and CPU on both street surfaces and court")
	var result := MatchSoak.run_case(cases[1])
	runner.check(result["passed"], "short interactive run: " + str(result["error"]))
	runner.check(result["controller_edges"].size() > 0 and result["tick"] > 600, "real controller edges and match ticks")
	runner.check(result["recent_events"].size() <= MatchSoak.TRACE_LIMIT, "bounded failure trace")


func test_soak_detects_corrupted_physics_and_ownership() -> void:
	var pair := TeamFactory.quick_pair(41)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": C.FIELD_STREET})
	runner.check(MatchSoak.invariant_error(sim) == "", "valid initial state")
	sim.ball.owner = sim.players.size()
	runner.check(MatchSoak.invariant_error(sim).contains("owner"), "invalid owner detected")
	sim.ball.owner = 0
	runner.check(MatchSoak.invariant_error(sim).contains("inactive"), "inactive street keeper ownership detected")
	sim.ball.owner = -1
	sim.ball.vel = Vector3(INF, 0, 0)
	runner.check(MatchSoak.invariant_error(sim).contains("non-finite"), "infinite velocity detected")
	sim.ball.vel = Vector3.ZERO
	sim.score[0] += 1
	runner.check(MatchSoak.invariant_error(sim).contains("score"), "score corruption detected")
