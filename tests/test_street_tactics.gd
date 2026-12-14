extends RefCounted
var runner


func _sim() -> MatchSim:
	var teams := TeamFactory.quick_pair(109)
	var sim := MatchSim.new()
	sim.setup(teams[0], teams[1], {"field_type": C.FIELD_STREET, "street_combat": true, "traffic": false})
	sim.phase = C.PH_PLAY
	for team in 2:
		var dir := sim.attack_dir(team)
		(sim.players[team * 6 + 1] as SimPlayer).pos = Vector2.ZERO
		(sim.players[team * 6 + 2] as SimPlayer).pos = Vector2(3.5 * dir, 2.1)
		(sim.players[team * 6 + 3] as SimPlayer).pos = Vector2(-3.2 * dir, -2.1)
	return sim


func test_street_triangle_distinct_outlets_for_both_teams() -> void:
	for team in 2:
		var sim := _sim()
		var c := sim.players[team * 6 + 1] as SimPlayer
		sim.ball.owner = c.index
		sim.ball.pos = C.v3(c.pos, C.BALL_R)
		for obj in sim.team_players(1 - team, true):
			(obj as SimPlayer).pos = Vector2(sim.attack_dir(team) * 8.0, 1.0)
		var plan := TeamAI.street_support_plan(sim, c)
		runner.check(plan.size() == 2 and not plan.has(c.index), "two distinct noncarrier supports")
		if plan.size() != 2:
			continue
		var a: Vector2 = plan[team * 6 + 2]
		var b: Vector2 = plan[team * 6 + 3]
		runner.check(a.distance_to(b) >= 2.5, "teammates do not overlap")
		runner.check(a.x * b.x < 0.0, "one outlet ahead and one behind")
		for spot in [a, b]:
			runner.check(absf(spot.x) < C.STREET_HX and absf(spot.y) < C.STREET_HZ, "both targets in street")


func test_support_refreshes_for_human_knockdown_and_pass() -> void:
	var sim := _sim()
	var c := sim.players[1] as SimPlayer
	var q := sim.players[2] as SimPlayer
	var third := sim.players[3] as SimPlayer
	sim.ball.owner = c.index
	sim._update_street_support(0.016)
	runner.check(sim.street_support_targets.size() == 2, "initial coordinated plan")
	q.human = 0
	sim._update_street_support(0.016)
	runner.check(not sim.street_support_targets.has(q.index) and sim.street_support_targets.has(third.index), "human not directed by AI")
	third.knock_down()
	sim._update_street_support(0.016)
	runner.check(sim.street_support_targets.is_empty(), "downed support omitted immediately")
	q.human = -1
	third.set_state(C.ST_RUN, 0.0)
	sim.ball.owner = -1
	sim.pass_target = q.index
	sim._update_street_support(0.016)
	runner.check(sim.street_support_anchor == q.index and not sim.street_support_targets.has(q.index), "next receiver is new anchor")
	sim.pass_target = -1
	sim._update_street_support(0.016)
	runner.check(sim.street_support_targets.is_empty(), "loose ball clears old plan")


func test_street_cover_rotates_and_marks_open_runner() -> void:
	var sim := _sim()
	var a := sim.players[1] as SimPlayer
	var b := sim.players[2] as SimPlayer
	var c := sim.players[3] as SimPlayer
	a.knock_down()
	b.role = "FWD"
	c.role = "FWD"
	sim.ball.owner = 7
	sim.ball.pos = Vector3(-5, C.BALL_R, 0)
	sim._compute_chase_order()
	runner.check(sim.presser[0] in [b.index, c.index] and sim.cover[0] in [b.index, c.index] and sim.presser[0] != sim.cover[0], "available outfield players rotate roles")
	var cover := TeamAI.street_cover_spot(sim, c)
	runner.check(cover.x < -5.0 and cover.x > -C.STREET_HX + 1.0, "cover stays goal side without standing on goal")
	var marker := TeamAI.street_mark_spot(sim, b)
	runner.check(marker.distance_to(cover) >= 2.49 and absf(marker.y) < C.STREET_HZ, "remaining defender marks separately")


func test_street_triangle_stays_in_bounds_at_corner() -> void:
	var sim := _sim()
	var c := sim.players[1] as SimPlayer
	c.pos = Vector2(C.STREET_HX - C.PLAYER_R, C.STREET_HZ - C.PLAYER_R)
	sim.ball.owner = c.index
	var plan := TeamAI.street_support_plan(sim, c)
	runner.check(not plan.is_empty(), "outlet available even at the corner")
	for spot in plan.values():
		var at: Vector2 = spot
		runner.check(absf(at.x) < C.STREET_HX and absf(at.y) < C.STREET_HZ and at.distance_to(c.pos) >= 1.79, "safe support location")
