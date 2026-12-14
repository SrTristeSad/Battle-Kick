extends RefCounted
var runner

func _sim(enabled: bool = true) -> MatchSim:
	var pair := TeamFactory.quick_pair(81)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"street_combat": enabled})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		(obj as SimPlayer).pos = Vector2(-18, -10)
	return sim

func _duel(sim: MatchSim, attacker: int = 3) -> Array:
	var p := sim.players[attacker] as SimPlayer
	var q := sim.players[7] as SimPlayer
	p.pos = Vector2.ZERO
	p.facing = Vector2.RIGHT
	q.pos = Vector2.RIGHT
	q.facing = Vector2.LEFT
	sim.ball.owner = q.index
	sim.ball.pos = C.v3(q.pos, C.BALL_R)
	sim.presser[p.team] = p.index
	return [p, q]

func test_strength_presser_attacks_carrier() -> void:
	var sim := _sim()
	var pair := _duel(sim)
	var p := pair[0] as SimPlayer
	var q := pair[1] as SimPlayer
	runner.check(TeamAI.street_press(sim, p), "presser uses empowered attack")
	runner.check(p.power_t > 0.0 and q.resistance < C.COMBAT_MAX - C.COMBAT_HIT, "strength damage")

func test_no_brawl_without_ball_or_assigned_presser() -> void:
	var sim := _sim()
	var pair := _duel(sim)
	var p := pair[0] as SimPlayer
	var q := pair[1] as SimPlayer
	sim.presser[p.team] = 1
	runner.check(not TeamAI.street_press(sim, p), "non-presser cannot abandon formation")
	sim.presser[p.team] = p.index
	sim.ball.owner = -1
	runner.check(not TeamAI.street_press(sim, p), "no fight for loose ball")
	runner.check(q.resistance == C.COMBAT_MAX, "opponent unharmed")

func test_guard_and_avoid_blocked_opponents() -> void:
	var sim := _sim()
	var pair := _duel(sim)
	var p := pair[0] as SimPlayer
	var q := pair[1] as SimPlayer
	q.resistance = 35.0
	runner.check(TeamAI.should_block(sim, q), "threatened carrier guards")
	q.blocking = true
	runner.check(not TeamAI.street_press(sim, p), "presser does not waste a hit on guard")

func test_speed_chases_loose_ball() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	p.pos = Vector2.ZERO
	sim.ball.owner = -1
	sim.ball.pos = Vector3(7, C.BALL_R, 0)
	sim.presser[p.team] = p.index
	runner.check(not TeamAI.street_press(sim, p), "speed does not consume movement")
	runner.check(p.power_t > 0.0, "speed activates for reachable chase")

func test_fire_shot_only_in_attacking_position() -> void:
	var sim := _sim()
	var p := sim.players[2] as SimPlayer
	sim.ball.owner = p.index
	p.pos = Vector2.ZERO
	runner.check(not TeamAI.street_carrier_power(sim, p, 24.0, 4.0), "no distant fire shot")
	p.pos = sim.goal_pos(p.team) - Vector2(sim.attack_dir(p.team) * 10.0, 0)
	sim.ball.pos = C.v3(p.pos, C.BALL_R)
	runner.check(TeamAI.street_carrier_power(sim, p, 10.0, 4.0), "fire shot in range")
	runner.check(p.pending_kind == "fire_shot", "fire wind-up")

func test_classic_has_no_street_ai() -> void:
	var sim := _sim(false)
	var pair := _duel(sim)
	runner.check(not TeamAI.street_press(sim, pair[0]), "classic rules preserved")
	runner.check(not TeamAI.should_block(sim, pair[1]), "classic guard disabled")

func test_street_ai_match_stays_finite() -> void:
	var pair := TeamFactory.quick_pair(101)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"street_combat": true, "length": 30.0})
	for i in 3600:
		sim.tick()
		if sim.phase == C.PH_FULLTIME:
			break
	runner.check(sim.phase == C.PH_FULLTIME, "street match reaches full time")
	runner.check(sim.stats[0]["shots"] + sim.stats[1]["shots"] > 0, "teams still shoot")
	for obj in sim.players:
		var p := obj as SimPlayer
		runner.check(p.resistance >= 0.0 and p.resistance <= C.COMBAT_MAX, "resistance bounded")
		runner.check(p.power_energy >= 0.0 and p.power_energy <= C.POWER_MAX, "energy bounded")
