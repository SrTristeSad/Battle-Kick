extends RefCounted
var runner


func test_mode_profiles_are_independent_and_restore_team_identity() -> void:
	var teams := TeamFactory.quick_pair(437)
	var saved := MatchSetupProfile.capture(teams[0], teams[1], 2, 3, true, 2, C.FIELD_STREET)
	var reversed := [teams[1], teams[0]]
	var choices := MatchSetupProfile.read(reversed, saved, {})
	runner.check(choices["home_i"] == 1 and choices["away_i"] == 0, "clubs restored by identity not list index")
	runner.check(choices["length_i"] == 2 and choices["diff_i"] == 3 and choices["roleplay"] and choices["surface_i"] == 2, "match preferences restored")
	runner.check(MatchSetupProfile.key(C.FIELD_COURT, false) != MatchSetupProfile.key(C.FIELD_STREET, false) and MatchSetupProfile.key(C.FIELD_STREET, true) == "practice", "separate profiles")


func test_setup_handles_missing_teams_and_invalid_values() -> void:
	var teams := TeamFactory.quick_pair(21)
	var choices := MatchSetupProfile.read(teams, {"home": {"id": -123, "name": "Missing"}, "length": 17.0, "difficulty": 99, "surface_i": -9}, {})
	runner.check(choices["home_i"] == 0 and choices["away_i"] == 1, "missing teams fall back to available clubs")
	runner.check(choices["length_i"] == 1 and choices["diff_i"] == 3 and choices["surface_i"] == 0, "invalid preferences bounded")
	var legacy := MatchSetupProfile.read(teams, null, {"length": 120.0, "difficulty": 0})
	runner.check(legacy["length_i"] == 0 and legacy["diff_i"] == 0, "legacy settings preserved")


func test_explicit_street_surface_changes_actual_simulation() -> void:
	var teams := TeamFactory.quick_pair(829)
	for surface_i in [1, 2]:
		var cfg := {"field_type": C.FIELD_STREET, "seed": 45}
		MatchSetupProfile.apply_surface(cfg, C.FIELD_STREET, surface_i)
		var sim := MatchSim.new()
		sim.setup(teams[0], teams[1], cfg)
		var expected := C.SURFACE_ASPHALT if surface_i == 1 else C.SURFACE_DIRT
		runner.check(sim.surface_type == expected and sim.ball.surface_type == expected, "selected floor affects ball physics")
	var cfg := {"surface_type": C.SURFACE_DIRT}
	MatchSetupProfile.apply_surface(cfg, C.FIELD_STREET, 0)
	runner.check(not cfg.has("surface_type"), "random surface retains seeded selection")
	MatchSetupProfile.apply_surface(cfg, C.FIELD_COURT, 2)
	runner.check(not cfg.has("surface_type"), "street setting never applies to court")


func test_rematch_device_assignments_keep_explicit_choices() -> void:
	var previous := {"kb1": 1, "joy0": 2, "remote0": 1}
	var available := ["kb1", "joy0", "touch"]
	var assignments := MatchSetupProfile.available_assignments(available, previous, false)
	runner.check(assignments == {"kb1": 1, "joy0": 2, "touch": 0}, "same local assignments restored, absent device omitted")
	var practice := MatchSetupProfile.available_assignments(available, previous, true)
	runner.check(practice["joy0"] == 1, "practice cannot assign visitor")
	var cpu := MatchSetupProfile.available_assignments(available, {}, false)
	runner.check(cpu.values() == [0, 0, 0], "intentional CPU-only configuration remains available")


func test_setup_rejects_more_humans_than_outfield_slots() -> void:
	var assign := {"kb1": 1, "joy0": 1, "joy1": 1, "touch": 1, "kb2": 2}
	runner.check(MatchSetupProfile.assignment_counts(assign) == Vector2i(4, 1), "count both sides")
	runner.check(not MatchSetupProfile.assignments_fit(assign, C.FIELD_STREET, false), "street does not silently discard fourth controller")
	runner.check(MatchSetupProfile.assignments_fit(assign, C.FIELD_COURT, false), "court supports more outfield players")
	runner.check(not MatchSetupProfile.assignments_fit(assign, C.FIELD_COURT, true), "practice has no visiting human")
	assign["touch"] = 0
	runner.check(MatchSetupProfile.assignments_fit(assign, C.FIELD_STREET, false), "corrected assignments can start")
	runner.check(MatchSetupProfile.assignments_fit({}, C.FIELD_STREET, false), "CPU-only still valid")
