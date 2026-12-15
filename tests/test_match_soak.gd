extends RefCounted
var runner


func test_soak_matrix_exercises_interactive_and_cpu_modes() -> void:
	var cases := MatchSoak.scenarios(10.0)
	runner.check(cases.size() == 12, "twelve deterministic cases")
	var modes := {}
	var dirt := 0
	var difficulties := {}
	for config in cases:
		var mode := str(config["controller_mode"])
		modes[mode] = int(modes.get(mode, 0)) + 1
		dirt += int(config["surface_type"] == C.SURFACE_DIRT)
		for difficulty in config["difficulty"]:
			difficulties[difficulty] = true
	runner.check(modes == {"cpu": 3, "solo": 3, "coop": 3, "versus": 3} and dirt == 4, "all four control modes on every surface")
	runner.check(difficulties.size() == 4 and cases[0]["seed"] == 701 and cases[5]["seed"] == 736, "all difficulties and original seeds retained")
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


func test_soak_detects_orphaned_and_duplicate_controllers() -> void:
	var pair := TeamFactory.quick_pair(62)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}, {"id": 1, "team": 0}]})
	runner.check(MatchSoak.invariant_error(sim) == "", "initial cooperative assignments valid")
	var first := int(sim.humans[0]["player"])
	var second := int(sim.humans[1]["player"])
	sim.humans[1]["player"] = first
	runner.check(MatchSoak.invariant_error(sim).contains("controller"), "duplicate controller detected")
	sim.humans[1]["player"] = second
	(sim.players[second] as SimPlayer).human = 1
	sim.humans[1]["player"] = -1
	runner.check(MatchSoak.invariant_error(sim).contains("orphaned"), "reverse mapping detects abandoned controlled athlete")


func test_soak_coop_and_versus_use_independent_input_frames() -> void:
	var cases := MatchSoak.scenarios(12.0)
	for index in [6, 7]:
		var config := cases[index]
		var roster := MatchSoak.controller_roster(config)
		var pair := TeamFactory.quick_pair(80)
		var sim := MatchSim.new()
		var opts := config.duplicate(true)
		opts["humans"] = roster
		sim.setup(pair[0], pair[1], opts)
		sim.phase = C.PH_PLAY
		var left := MatchSoak.controller_input(sim, 0)
		var right := MatchSoak.controller_input(sim, 1)
		runner.check(left != right and sim.humans[0]["player"] != sim.humans[1]["player"], "two distinct input frames and players")
		var expected_team := 0 if config["controller_mode"] == "coop" else 1
		runner.check(sim.humans[1]["team"] == expected_team, "second controller on configured team")
		left.move = Vector2.UP
		runner.check(right.move != Vector2.UP or right != left, "independent frame mutation")
		var result := MatchSoak.run_case(config)
		runner.check(result["passed"], "multi-controller run: " + str(result["error"]))
		var records: Dictionary = result["controllers"]
		runner.check(records.size() == 2 and records["0"]["assigned_play_ticks"] > 0 and records["1"]["assigned_play_ticks"] > 0, "both controllers participate")
		runner.check(not records["0"]["edges"].is_empty() and not records["1"]["edges"].is_empty(), "independent action counts")
		if not bool(config["street_combat"]):
			var events: Dictionary = result["event_counts"]
			var forbidden := false
			for kind in MatchSoak.COMBAT_EVENTS:
				forbidden = forbidden or int(events.get(kind, 0)) > 0
			runner.check(not forbidden, "no combat events when disabled despite controller input")


func test_balance_matrix_swaps_rosters_difficulties_and_controller_timing() -> void:
	var cases := MatchSoak.balance_scenarios(5.0)
	runner.check(cases.size() == 8, "four independent mirrored pairs")
	for i in range(0, cases.size(), 2):
		var a: Dictionary = cases[i]
		var b: Dictionary = cases[i + 1]
		runner.check(a["seed"] == b["seed"] and a["surface_type"] == b["surface_type"] and a["balance_pair"] == b["balance_pair"], "paired seed and surface")
		runner.check(not a["mirror_roster"] and b["mirror_roster"] and b["mirror_input"] and not a["street_combat"] and not b["street_combat"], "mirrored roster and input without combat")
		runner.check(a["difficulty"][0] == b["difficulty"][1] and a["difficulty"][1] == b["difficulty"][0], "difficulty travels with roster")
	var summary := MatchSoak.balance_summary([{"config": cases[0], "score": [4, 1]}, {"config": cases[1], "score": [2, 3]}])
	var record: Dictionary = summary[str(cases[0]["balance_pair"])]
	runner.check(record["roster_goals"] == [7, 3] and record["home_goals"] == 6 and record["away_goals"] == 4 and record["largest_margin"] == 3, "paired aggregation by roster not side")
	var result := MatchSoak.run_case(cases[0])
	runner.check(result["passed"], "short balance experiment: " + str(result["error"]))
	var metrics: Dictionary = result["balance"]
	var assigned_ticks: int = metrics["controlled_possession_ticks"][0] + metrics["controlled_possession_ticks"][1]
	runner.check(assigned_ticks + metrics["ai_possession_ticks"][0] + metrics["ai_possession_ticks"][1] + metrics["loose_play_ticks"] > 0, "possession accounting recorded")
	for team in 2:
		runner.check(metrics["open_central_lane_samples"][team] <= metrics["near_goal_samples"][team] and metrics["no_goal_side_samples"][team] <= metrics["near_goal_samples"][team], "exposure samples bounded")


func test_tactical_matrix_covers_profiles_sides_and_live_switches() -> void:
	var cases := MatchSoak.tactics_scenarios(10.0)
	runner.check(cases.size() == 40, "32 starting pairs and eight live switches")
	var combinations := {}
	var live := {}
	for config in cases:
		var key := "%d:%d:%d" % [int(config["career_user_style"]), int(config["opponent_style"]), int(config["human_team"])]
		var roster := MatchSoak.controller_roster(config)
		runner.check(roster.size() == 1 and int(roster[0]["team"]) == int(config["human_team"]) and int(config["career_opponent"]) == 1 - int(config["human_team"]), "proper controlled and opponent sides")
		runner.check(config["difficulty"] == [1, 1] and config["seed"] == 1301 and not config["street_combat"], "matched difficulty and roster seed")
		if config.has("switch_style"):
			live[key] = true
			runner.check(config["switch_style"] != config["career_user_style"], "distinct replacement")
		else:
			combinations[key] = true
	runner.check(combinations.size() == 32 and live.size() == 8, "every required combination occurs exactly once")


func test_tactical_matrix_executes_short_mirrored_live_matches() -> void:
	var cases := MatchSoak.tactics_scenarios(6.0)
	for index in [32, 33]:
		var result := MatchSoak.run_case(cases[index])
		runner.check(result["passed"], "tactical live match: " + str(result["error"]))
		var metrics: Dictionary = result["tactics"]
		runner.check(int(metrics["user_changes"]) == 1, "single requested change")
		runner.check(int(metrics["user_ticks"][0]) > 0 and int(metrics["user_ticks"][1]) > 0, "both actual strategies observed")
		var count := 0
		for entry in metrics["trace"]:
			if int(entry["team"]) == int(cases[index]["human_team"]):
				count += 1
		runner.check(count == 1, "record exactly one manual tactical instruction")
