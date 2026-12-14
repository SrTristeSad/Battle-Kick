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
		runner.check(street.team_players(t).size() == C.STREET_PLAYERS, "four active outfield players")
		runner.check(not street.keeper(t).active, "keeper slot not fielded")
		for p in street.team_players(t):
			runner.check(not p.is_gk(), "no active goalkeeper")
		runner.check(court.team_players(t).size() == 6 and court.keeper(t).active, "court keeps goalkeeper")
	var practice := _sim(C.FIELD_STREET, -1, true)
	runner.check(practice.team_players(1).is_empty(), "open goal practice has no keeper")

func test_marker_layouts_have_identical_rules() -> void:
	for orientation in [C.SANDALS_LEFT, C.STONES_LEFT]:
		var markers := C.marker_layout(55, orientation)
		runner.check(markers[0] == markers[1] and markers[2] == markers[3] and markers[0] != markers[2], "opposite goals use matched, different pairs")
		runner.check(markers.count(C.MARKER_SANDAL) == 2 and markers.count(C.MARKER_STONE) == 2, "one goal of each type")
		var sim := _sim(C.FIELD_STREET, orientation)
		runner.check(sim.goal_marker_types == C.marker_layout(12345, orientation), "seeded markers stored")
		runner.check(C.goal_half_width(sim.field_type) == C.IMPROVISED_GOAL_HW and C.goal_height(sim.field_type) == C.IMPROVISED_GOAL_H, "identical scoring dimensions")
		runner.check(sim.ball.surface_type == _sim(C.FIELD_STREET, C.SANDALS_LEFT).ball.surface_type, "marker type cannot change friction")


func test_street_dimensions_and_power_limits() -> void:
	var sim := _sim(C.FIELD_STREET)
	var court := _sim(C.FIELD_COURT)
	runner.check(sim.half_width() == 4.0 and sim.half_length() == 14.0, "narrow street dimensions")
	runner.check(court.half_width() == C.HZ and court.half_length() == C.HX, "court unchanged")
	runner.check(C.IMPROVISED_GOAL_HW == 0.75 and C.IMPROVISED_GOAL_H == 0.8, "small goal")
	var p := sim.players[1] as SimPlayer
	var normal := p.max_speed()
	sim.phase = C.PH_PLAY
	runner.check(sim.try_power(p), "street speed ability activates")
	runner.check(is_equal_approx(p.max_speed(), normal * C.STREET_POWER_SPEED_MUL) and p.power_t == C.STREET_POWER_SPEED_TIME, "weaker speed ability")
	runner.check(p.strength_multiplier() == C.STREET_POWER_DAMAGE_MUL, "weaker strength ability")
	runner.check((court.players[1] as SimPlayer).strength_multiplier() == C.POWER_DAMAGE_MUL, "normal strength unchanged")
	p.pos = Vector2(20, 12)
	sim._clamp_player(p)
	runner.check(p.pos.x <= sim.half_length() - C.PLAYER_R and p.pos.y <= sim.half_width() - C.PLAYER_R, "player constrained to street")


func test_street_shot_and_keeper_save_disabled() -> void:
	var sim := _sim(C.FIELD_STREET, C.SANDALS_LEFT)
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
	var sim := _sim(C.FIELD_STREET, C.SANDALS_LEFT)
	for i in 2400:
		sim.tick()
		if sim.phase == C.PH_FULLTIME:
			break
	runner.check(sim.phase == C.PH_FULLTIME, "street match ends")
	runner.check(sim.stats[0]["shots"] + sim.stats[1]["shots"] > 0, "teams still shoot")
	runner.check(sim.stats[0]["saves"] == 0 and sim.stats[1]["saves"] == 0, "no keeper saves")
