extends RefCounted
var runner

func _sim(field: int, layout: int = -1, practice: bool = false) -> MatchSim:
	var pair := TeamFactory.quick_pair(55)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "marker_layout": layout, "street_combat": true, "practice": practice, "traffic": false, "length": 20.0})
	return sim

func test_two_modes_and_legacy_migration() -> void:
	runner.check(C.FIELD_NAMES.size() == 2, "only two selectable modes")
	var sim := _sim(C.FIELD_STONES)
	runner.check(sim.field_type == C.FIELD_STREET and sim.ball.field_type == C.FIELD_STREET, "old stone field migrates")
	runner.check(sim.surface_type == C.SURFACE_DIRT, "old dirt surface retained")

func test_no_keeper_in_street_but_court_keeps_both() -> void:
	var street := _sim(C.FIELD_STREET)
	var court := _sim(C.FIELD_COURT)
	for t in 2:
		runner.check(street.team_players(t).size() == 5, "five active outfield players")
		runner.check(not street.keeper(t).active, "keeper slot not fielded")
		for p in street.team_players(t):
			runner.check(not p.is_gk(), "no active goalkeeper")
		runner.check(court.team_players(t).size() == 6 and court.keeper(t).active, "court keeps goalkeeper")
	var practice := _sim(C.FIELD_STREET, -1, true)
	runner.check(practice.team_players(1).is_empty(), "open goal practice has no keeper")

func test_marker_layouts_have_identical_rules() -> void:
	var all_sandals := C.marker_layout(55, C.LAYOUT_SANDALS)
	var all_stones := C.marker_layout(55, C.LAYOUT_STONES)
	var mixed := C.marker_layout(55, C.LAYOUT_MIXED)
	runner.check(all_sandals.count(C.MARKER_SANDAL) == 4, "all sandals")
	runner.check(all_stones.count(C.MARKER_STONE) == 4, "all stones")
	runner.check(mixed[0] != mixed[1] and mixed[2] != mixed[3], "each mixed goal uses both")
	for layout in [C.LAYOUT_SANDALS, C.LAYOUT_STONES, C.LAYOUT_MIXED]:
		var sim := _sim(C.FIELD_STREET, layout)
		runner.check(sim.goal_marker_types == C.marker_layout(12345, layout), "seeded markers stored")
		runner.check(C.goal_half_width(sim.field_type) == C.IMPROVISED_GOAL_HW and C.goal_height(sim.field_type) == C.IMPROVISED_GOAL_H, "identical scoring dimensions")
		runner.check(sim.ball.surface_type == _sim(C.FIELD_STREET, C.LAYOUT_SANDALS).ball.surface_type, "marker type cannot change friction")

func test_street_shot_and_keeper_save_disabled() -> void:
	var sim := _sim(C.FIELD_STREET, C.LAYOUT_MIXED)
	sim.phase = C.PH_PLAY
	var p := sim.players[1] as SimPlayer
	p.pos = sim.goal_pos(p.team) - Vector2(sim.attack_dir(p.team) * 6.0, 0)
	sim.ball.owner = p.index
	sim.ball.pos = C.v3(p.pos, C.BALL_R)
	sim.shoot(p, Vector2.ZERO, 1.0)
	runner.check(sim.shot_live and p.pending_kind == "shot", "shot works without goalkeeper")
	sim.ball.owner = -1
	sim.ball.pos = C.v3(sim.own_goal(1) - Vector2(1.0, 0), C.BALL_R)
	sim.ball.vel = Vector3(20, 0, 0)
	var before := sim.ball.vel
	sim._keeper_saves()
	runner.check(sim.ball.owner == -1 and sim.ball.vel == before, "no hand save")

func test_street_match_finishes_without_goalkeepers() -> void:
	var sim := _sim(C.FIELD_STREET, C.LAYOUT_MIXED)
	for i in 2400:
		sim.tick()
		if sim.phase == C.PH_FULLTIME:
			break
	runner.check(sim.phase == C.PH_FULLTIME, "street match ends")
	runner.check(sim.stats[0]["shots"] + sim.stats[1]["shots"] > 0, "teams still shoot")
	runner.check(sim.stats[0]["saves"] == 0 and sim.stats[1]["saves"] == 0, "no keeper saves")
