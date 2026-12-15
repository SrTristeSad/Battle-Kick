extends RefCounted
var runner


func _sim(style: int, opponent: int = 1, options: Dictionary = {}) -> MatchSim:
	var pair := TeamFactory.quick_pair(439)
	(pair[opponent] as TeamData).id = 20 + style
	var cfg := {"humans": [{"id": 0, "team": 1 - opponent}], "field_type": C.FIELD_COURT,
		"career_opponent": opponent, "difficulty": [1, 1], "seed": 39}
	cfg.merge(options, true)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], cfg)
	sim.phase = C.PH_PLAY
	return sim


func test_club_identity_is_stable_across_divisions_and_roster_changes() -> void:
	var counts := [0, 0, 0, 0]
	for id in 64:
		counts[ClubTactics.for_club(id)] += 1
	runner.check(counts == [16, 16, 16, 16], "four equally represented club profiles")
	var c := Career.create(440)
	var club := c.team(21)
	var style := ClubTactics.for_club(club.id)
	club.formation = "3-1-1"
	club.name = "Renamed"
	runner.check(ClubTactics.for_club(club.clone().id) == style, "identity independent of roster, formation and name")
	var restored := Career.from_dict(c.to_dict())
	runner.check(ClubTactics.for_club(restored.team(21).id) == style, "legacy-compatible profile derived from existing ID")


func test_club_styles_are_isolated_to_official_opponents() -> void:
	for side in 2:
		var sim := _sim(ClubTactics.POSSESSION, side)
		runner.check(sim.club_style(side) == ClubTactics.POSSESSION and sim.club_style(1 - side) == ClubTactics.BALANCED, "only opponent is styled on either side")
		runner.check(sim.level(side) == sim.level(1 - side), "difficulty not changed")
	var ordinary := _sim(ClubTactics.HIGH_PRESS, 1, {"career_opponent": -1})
	runner.check(ordinary.club_style(1) == ClubTactics.BALANCED, "quick match unchanged")
	var practice := _sim(ClubTactics.HIGH_PRESS, 1, {"practice": true})
	runner.check(practice.club_style(1) == ClubTactics.BALANCED, "practice unchanged")
	var drill := _sim(ClubTactics.HIGH_PRESS, 1, {"drill_slot": 1})
	runner.check(drill.club_style(1) == ClubTactics.BALANCED, "career drill unchanged")
	var street := _sim(ClubTactics.HIGH_PRESS, 1, {"field_type": C.FIELD_STREET})
	runner.check(street.club_style(1) == ClubTactics.BALANCED, "street mode unchanged")
	var cpu := _sim(ClubTactics.HIGH_PRESS, 1, {"humans": []})
	runner.check(cpu.club_style(1) == ClubTactics.BALANCED, "CPU-only unchanged")
	var versus := _sim(ClubTactics.HIGH_PRESS, 1, {"humans": [{"id": 0, "team": 0}, {"id": 1, "team": 1}]})
	runner.check(versus.club_style(1) == ClubTactics.BALANCED, "human opponents not modified")


func test_high_press_and_counter_change_real_defensive_zones() -> void:
	for side in 2:
		var points: Array[Vector2] = []
		var cover_distances: Array[float] = []
		for style in [ClubTactics.BALANCED, ClubTactics.HIGH_PRESS, ClubTactics.COUNTER]:
			var sim := _sim(style, side)
			sim.ball.owner = -1
			sim.ball.pos = Vector3(0.0, C.BALL_R, 0.0)
			var p := sim.players[side * 6 + 1] as SimPlayer
			points.append(TeamAI.defend_spot(sim, p, false))
			cover_distances.append(TeamAI.defensive_cover_spot(sim, p).length())
		var dir := 1.0 if side == 0 else -1.0
		runner.check(points[1].x * dir > points[0].x * dir and points[2].x * dir < points[0].x * dir, "press pushes line up, counter drops it")
		runner.check(absf(points[2].y) <= absf(points[0].y), "counter block compact")
		runner.check(cover_distances[1] < cover_distances[0] and cover_distances[2] > cover_distances[0], "cover distances differ")


func test_style_pass_choices_preserve_safety() -> void:
	var short := ClubTactics.pass_adjustment(ClubTactics.POSSESSION, 3.0, 5.0, 3.0, 3.0, false)
	var long := ClubTactics.pass_adjustment(ClubTactics.POSSESSION, 12.0, 17.0, 3.0, 3.0, false)
	runner.check(short > long and short > 0.0, "possession prefers short safe outlet")
	runner.check(ClubTactics.pass_adjustment(ClubTactics.POSSESSION, 3.0, 5.0, 0.2, 3.0, false) == 0.0, "blocked lane gets no tactical bonus")
	runner.check(ClubTactics.pass_adjustment(ClubTactics.COUNTER, 12.0, 16.0, 3.0, 3.0, true) > 0.0, "open transition favors forward gain")
	runner.check(ClubTactics.pass_adjustment(ClubTactics.COUNTER, 12.0, 16.0, 3.0, 3.0, false) == 0.0, "transition bias expires")
	runner.check(ClubTactics.outlet_depths(ClubTactics.POSSESSION, true, false) == [3.5, 5.0] and ClubTactics.outlet_depths(ClubTactics.COUNTER, true, true) == [6.0, 9.0], "support depths reflect profile")
	runner.check(ClubTactics.recycle_possession(ClubTactics.POSSESSION, 6.0, 2.5, 3.0, 4.0, false), "safe recycle available")
	runner.check(not ClubTactics.recycle_possession(ClubTactics.POSSESSION, 6.0, 2.5, 3.0, 4.0, true), "avoid immediate return loop")


func test_styled_opponents_execute_bounded_live_matches() -> void:
	for style in [ClubTactics.HIGH_PRESS, ClubTactics.POSSESSION, ClubTactics.COUNTER]:
		var sim := _sim(style, 1, {"length": 12.0})
		sim.start_kickoff(1)
		for i in 1800:
			sim.tick({0: InputFrame.new()})
			if sim.phase == C.PH_FULLTIME:
				break
		runner.check(sim.phase == C.PH_FULLTIME and sim.ball.pos.is_finite(), "styled match completes")
		for p in sim.players:
			var athlete := p as SimPlayer
			if athlete.active:
				runner.check(athlete.pos.is_finite() and absf(athlete.pos.x) <= sim.half_length() + 0.01 and absf(athlete.pos.y) <= sim.half_width() + 0.01, "legal physical position")


func test_user_tactic_persistence_and_old_save_compatibility() -> void:
	var c := Career.create(441)
	var fixture := c.fixture_token()
	var initial_rng := c.rng.state
	var team := c.user().to_dict()
	runner.check(c.user_tactic() == ClubTactics.BALANCED, "default strategy is balanced")
	for style in 4:
		runner.check(c.set_user_tactic(style) and c.user_tactic() == style, "all four strategies selectable")
	runner.check(c.user().to_dict() == team and c.fixture_token() == fixture and c.rng.state == initial_rng, "choice does not modify roster, schedule or RNG")
	for invalid in [-1, 4, 1.5, "1", true, NAN]:
		runner.check(not c.set_user_tactic(invalid) and c.user_tactic() == ClubTactics.COUNTER, "invalid strategy rejected")
	c.pending_summary = true
	runner.check(not c.set_user_tactic(ClubTactics.POSSESSION), "pending official result blocks strategy edit")
	c.pending_summary = false
	var saved: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	runner.check(CareerStore.valid(saved), "strategy save accepted")
	var restored := Career.from_dict(saved)
	runner.check(restored.user_tactic() == ClubTactics.COUNTER and restored.opts["tactic"] is int, "strategy restored and canonicalized")
	var legacy := saved.duplicate(true)
	legacy["opts"].erase("tactic")
	runner.check(CareerStore.valid(legacy) and Career.from_dict(legacy).user_tactic() == ClubTactics.BALANCED, "old saves use original behavior")
	var malformed := saved.duplicate(true)
	malformed["opts"]["tactic"] = 2.5
	runner.check(not CareerStore.valid(malformed), "fractional tactic rejected on disk")


func test_user_tactic_independent_of_opponent_home_and_away() -> void:
	for side in 2:
		for style in 4:
			var sim := _sim(ClubTactics.COUNTER, side, {"career_user_style": style})
			runner.check(sim.club_style(side) == ClubTactics.COUNTER and sim.club_style(1 - side) == style, "both sides get independent profiles")
			runner.check(sim.level(side) == sim.level(1 - side), "strategy never modifies difficulty")
			var manual := sim.players[int(sim.humans[0]["player"])] as SimPlayer
			runner.check(manual.team == 1 - side and manual.human == 0, "controller retained")
		var balanced := _sim(ClubTactics.COUNTER, side)
		var pressing := _sim(ClubTactics.COUNTER, side, {"career_user_style": ClubTactics.HIGH_PRESS})
		balanced.ball.owner = -1
		pressing.ball.owner = -1
		balanced.ball.pos = Vector3(0, C.BALL_R, 0)
		pressing.ball.pos = balanced.ball.pos
		var player_side := 1 - side
		var index := player_side * 6 + 1
		var neutral := TeamAI.defend_spot(balanced, balanced.players[index] as SimPlayer, false)
		var aggressive := TeamAI.defend_spot(pressing, pressing.players[index] as SimPlayer, false)
		runner.check((aggressive.x - neutral.x) * pressing.attack_dir(player_side) > 0.0, "selected strategy changes actual team zone")


func test_user_tactics_do_not_leak_into_non_career_games() -> void:
	for options in [{"career_opponent": -1}, {"practice": true}, {"drill_slot": 1}, {"field_type": C.FIELD_STREET}, {"humans": []}, {"humans": [{"id": 0, "team": 0}, {"id": 1, "team": 1}]}]:
		var opts: Dictionary = options.duplicate()
		opts["career_user_style"] = ClubTactics.HIGH_PRESS
		var sim := _sim(ClubTactics.COUNTER, 1, opts)
		runner.check(sim.club_style(0) == ClubTactics.BALANCED and sim.club_style(1) == ClubTactics.BALANCED, "non-career modes keep original team AI")
	var invalid := _sim(ClubTactics.COUNTER, 1, {"career_user_style": 2.5})
	runner.check(invalid.club_style(0) == ClubTactics.BALANCED and invalid.club_style(1) == ClubTactics.COUNTER, "invalid selection falls back without changing opponent")
	var reused := _sim(ClubTactics.COUNTER, 1, {"career_user_style": ClubTactics.POSSESSION})
	var pair := TeamFactory.quick_pair(442)
	reused.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}]})
	runner.check(reused.club_style(0) == ClubTactics.BALANCED and reused.club_style(1) == ClubTactics.BALANCED, "reused simulator resets profiles")
