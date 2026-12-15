extends RefCounted

var runner

func _sim(enabled: bool = true) -> MatchSim:
	var pair := TeamFactory.quick_pair(73)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"street_combat": enabled})
	sim.phase = C.PH_PLAY
	return sim

func test_speed_activation_and_expiration() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	var normal := p.max_speed()
	runner.check(p.power_kind == C.POWER_SPEED, "slot 1 uses speed")
	runner.check(sim.try_power(p), "speed activation")
	runner.check(is_equal_approx(p.max_speed(), normal * C.POWER_SPEED_MUL), "speed increases")
	runner.check(is_equal_approx(p.power_energy, C.POWER_START - C.POWER_COST), "energy spent")
	runner.check(not sim.try_power(p), "cooldown prevents repeat")
	p.power_tick(C.POWER_SPEED_TIME + 0.1)
	runner.check(is_equal_approx(p.max_speed(), normal), "speed expires")

func test_strength_damage_and_knockdown_cancels() -> void:
	var sim := _sim()
	var p := sim.players[3] as SimPlayer
	var v := sim.players[7] as SimPlayer
	for obj in sim.players:
		(obj as SimPlayer).pos = Vector2(-15, -10)
	p.pos = Vector2.ZERO
	p.facing = Vector2.RIGHT
	v.pos = Vector2.RIGHT
	runner.check(sim.try_power(p), "strength activates")
	sim.try_combat_attack(p)
	runner.check(is_equal_approx(v.resistance, C.COMBAT_MAX - C.COMBAT_HIT * C.POWER_DAMAGE_MUL), "strength damage")
	p.knock_down()
	runner.check(p.power_t == 0.0, "knockdown cancels buff")

func test_fire_requires_ball_and_preserves_shot() -> void:
	var sim := _sim()
	var p := sim.players[2] as SimPlayer
	sim.ball.owner = -1
	runner.check(not sim.try_power(p), "fire without possession rejected")
	runner.check(is_equal_approx(p.power_energy, C.POWER_START), "no energy lost")
	sim.ball.owner = p.index
	sim.ball.pos = C.v3(p.pos, C.BALL_R)
	runner.check(sim.try_power(p), "fire with ball")
	runner.check(p.pending_kind == "fire_shot", "fire shot windup")
	sim._release_kick(p, p.pending_v, p.pending_kind)
	runner.check(sim.shot_live and sim.ball.owner == -1, "counts as normal shot")
	runner.check(sim.ball.vel.length() <= C.BALL_MAX_SPEED + 0.001, "physics cap preserved")

func test_completed_pass_and_energy_cap() -> void:
	var sim := _sim()
	var a := sim.players[1] as SimPlayer
	var b := sim.players[2] as SimPlayer
	sim.ball.owner = a.index
	sim.ball.pos = C.v3(a.pos, C.BALL_R)
	sim.pass_to(a, b)
	sim._release_kick(a, a.pending_v, a.pending_kind)
	sim._gain(b)
	runner.check(is_equal_approx(a.power_energy, C.POWER_START + C.POWER_PASS_GAIN), "passer gains energy")
	runner.check(is_equal_approx(b.power_energy, C.POWER_START + C.POWER_PASS_GAIN * 0.5), "receiver gains energy")
	a.gain_power(1000.0)
	runner.check(is_equal_approx(a.power_energy, C.POWER_MAX), "energy capped")

func test_classic_and_insufficient_energy() -> void:
	var classic := _sim(false)
	runner.check(not classic.try_power(classic.players[1]), "classic mode unchanged")
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	p.power_energy = 0.0
	runner.check(not sim.try_power(p), "insufficient energy")
